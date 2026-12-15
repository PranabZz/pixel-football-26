-- Player database + attribute-driven gameplay/AI checks. Called from tests/run.lua.
-- Behaviour checks compare two players that differ ONLY in the attributes under test, in the
-- same situation, over many trials (never one lucky/unlucky action).
return function(check, Match, Teams)
  local Store = require("src.data.db.store")
  local Backend = require("src.data.db.lua_backend")
  local Roster = require("src.data.roster")
  local C = require("src.gameplay.players.attributes.catalog")
  local Attr = require("src.gameplay.players.attributes.attributes")
  local AI = require("src.ai.core.player_ai")
  local Str = require("src.ai.core.strengths")
  local W, H = Match.W, Match.H

  -- Neutral 65 player with selected attributes overridden.
  local function profile(over)
    local a = {}
    for _, k in ipairs(C.KEYS) do a[k] = 65 end
    a.weakFoot = 3
    for k, v in pairs(over or {}) do a[k] = v end
    return a
  end

  ------------------------------------------------------------ database
  do
    local fs = Backend.memoryFs()
    local teams = Roster.allTeams()
    local s1 = Store.open({ fs = fs, teams = teams })
    local created = fs.files[Store.FILE] ~= nil
    local nPlayers, allAttrs, ids = 0, true, {}
    local unique = true
    for _, t in ipairs(teams) do
      local sq = s1:getSquad(t.id)
      if #sq ~= 16 then allAttrs = false end
      for _, p in ipairs(sq) do
        nPlayers = nPlayers + 1
        if ids[p.id] then unique = false end
        ids[p.id] = true
        for _, k in ipairs(C.KEYS) do if type(p.attrs[k]) ~= "number" then allAttrs = false end end
      end
    end
    check("db/create: fresh store is created, saved, and every club + nation has 16 players with all attributes",
      created and allAttrs and unique and nPlayers == #teams * 16 and #s1:checkIntegrity() == 0,
      ("teams=%d players=%d attrs/player=%d"):format(#teams, nPlayers, #C.KEYS))

    -- Persistence + no duplicates on re-open, edits survive a "restart".
    local pid = teams[1].id * 100 + 10
    local okUpd = s1:updateAttr(pid, "heading", 97)
    local s2 = Store.open({ fs = fs, teams = teams })
    local count2 = #s2.db.players
    check("db/persist: reopening keeps edits and never duplicates players",
      okUpd and s2:getPlayer(pid).attrs.heading == 97 and count2 == nPlayers and s2:getPlayer(pid).edited == true,
      ("players=%d heading=%d"):format(count2, s2:getPlayer(pid).attrs.heading))

    -- Validation & graceful failure.
    local badKey = select(2, s2:updateAttr(pid, "teleport", 50))
    local badVal = select(2, s2:updateAttr(pid, "pace", 500))
    local badRange = select(2, s2:updateAttr(pid, "heading", 140))
    local badPlayer = select(2, s2:updateAttr(999999, "heading", 50))
    check("db/validate: unknown attribute, out-of-range value and unknown player are refused",
      badKey and badVal and badRange and badPlayer and s2:getPlayer(pid).attrs.heading == 97)

    -- Corrupt file: backed up, reseeded, warning raised.
    local fs2 = Backend.memoryFs({ [Store.FILE] = "return {{{ not lua" })
    local s3 = Store.open({ fs = fs2, teams = teams })
    check("db/corrupt: unreadable file is backed up and the store reseeds",
      fs2.files[Store.FILE .. ".corrupt"] ~= nil and #s3.db.players == nPlayers and #s3.warnings > 0)

    -- Migration: a v0 file (no schemaVersion, attribute column missing) upgrades and repairs.
    local raw = Backend.decode(fs.files[Store.FILE])
    raw.schemaVersion = 0
    local cols = {}
    for i, k in ipairs(C.KEYS) do if k ~= "curve" then cols[#cols + 1] = k end end
    for _, p in ipairs(raw.players) do p.attrs.curve = nil end
    local fs3 = Backend.memoryFs({ [Store.FILE] = Backend.encode(raw, cols) })
    local s4 = Store.open({ fs = fs3, teams = teams })
    check("db/migrate: old schema version upgrades and a missing attribute column is filled",
      s4.db.schemaVersion == Store.SCHEMA_VERSION and s4:getPlayer(pid).attrs.curve == 50
        and s4:getPlayer(pid).attrs.heading == 97)

    -- Developer edits go to a separate file and never touch the main database.
    local dev = Store.open({ fs = fs, file = Store.DEV_FILE, teams = teams, copyFrom = s2 })
    dev:updateAttr(pid, "heading", 12)
    local main = Store.open({ fs = fs, teams = teams })
    check("db/dev-isolation: dev copy starts from main data, edits stay out of the main file",
      dev:getPlayer(pid).attrs.heading == 12 and main:getPlayer(pid).attrs.heading == 97)

    -- Reset reseeds the original values.
    s2:reset()
    check("db/reset: reseeding restores generated values", s2:getPlayer(pid).attrs.heading ~= 97 and #s2.db.players == nPlayers)

    -- Match squads are copies: in-match changes cannot write into the database.
    local view = Roster.store:getSquad(teams[1].id)[10]
    local before = view.attrs.finishing
    teams[1].squad[10].attrs.finishing = 1
    local after = Roster.store:getPlayer(view.id).attrs.finishing
    teams[1].squad[10].attrs.finishing = before
    check("db/cache: match squads are copies of the cached rows", after == before)
  end

  ------------------------------------------------------------ uniqueness
  do
    local styles, sameRoleDiff, identical = {}, 0, 0
    for _, t in ipairs(Roster.allTeams()) do
      local f1, f2 = t.squad[10], t.squad[11]
      if f1.style ~= f2.style then sameRoleDiff = sameRoleDiff + 1 end
      for i = 2, 16 do
        local p = t.squad[i]
        styles[p.role .. ":" .. p.style] = true
        for j = i + 1, 16 do
          local same = true
          for _, k in ipairs(C.KEYS) do if t.squad[j].attrs[k] ~= p.attrs[k] then same = false; break end end
          if same then identical = identical + 1 end
        end
      end
    end
    local nStyles = 0
    for _ in pairs(styles) do nStyles = nStyles + 1 end
    local n = #Roster.allTeams()
    check("players/unique: varied playing styles, team-mate strikers differ, no identical attribute sets",
      nStyles >= 16 and sameRoleDiff >= n * 0.6 and identical == 0,
      ("styles=%d strikerPairsDifferent=%d/%d identical=%d"):format(nStyles, sameRoleDiff, n, identical))

    local p = Teams[1].squad[10]
    local strengths, weak = C.strengthsWeaknesses(p.role, p.attrs)
    check("players/profile: strengths, weaknesses and an emergent style for every player",
      #strengths == 3 and #weak == 3 and type(p.style) == "string" and p.ovr > 0)
  end

  ------------------------------------------------------------ team strength
  do
    local Nations = require("src.data.nations")
    local byName = {}
    for _, t in ipairs(Nations.all()) do byName[t.name] = t end
    local fra, png, fij = byName["France"], byName["Papua NG"], byName["Fiji"]
    local list = {}
    for _, t in ipairs(Nations.all()) do list[#list + 1] = t end
    table.sort(list, function(a, b) return (a.tier.spd + a.tier.sht + a.tier.def) > (b.tier.spd + b.tier.sht + b.tier.def) end)
    local function avgOvr(from, to)
      local s = 0
      for i = from, to do s = s + list[i].ratings.ovr end
      return s / (to - from + 1)
    end
    local topAvg, botAvg = avgOvr(1, 10), avgOvr(#list - 9, #list)
    -- Exceptions: a weak nation's best player beats a strong nation's weakest starter.
    local weakBest, strongWorst = 0, 99
    for i = 1, 16 do weakBest = math.max(weakBest, png.squad[i].ovr) end
    for i = 1, 11 do strongWorst = math.min(strongWorst, fra.squad[i].ovr) end
    local fraSpread = 0
    for i = 1, 11 do fraSpread = math.max(fraSpread, math.abs(fra.squad[i].ovr - fra.ratings.xi)) end
    check("teams/strength: stronger nations have stronger squads, with individual exceptions",
      fra.ratings.ovr > png.ratings.ovr + 8 and fra.ratings.ovr > fij.ratings.ovr + 8 and topAvg > botAvg + 8
        and weakBest > strongWorst and fraSpread >= 4 and fra.ratings.elite > png.ratings.elite,
      ("FRA=%d PNG=%d FIJ=%d top10=%.1f bottom10=%.1f pngBest=%d fraWorstXI=%d"):format(
        fra.ratings.ovr, png.ratings.ovr, fij.ratings.ovr, topAvg, botAvg, weakBest, strongWorst))
    local r = fra.ratings
    check("teams/ratings: attack/midfield/defence/GK/depth computed from players",
      r.att > 0 and r.mid > 0 and r.def > 0 and r.gk > 0 and r.bench > 0 and fra.rating.sht >= 1 and fra.rating.sht <= 5)
  end

  ------------------------------------------------------------ strikers: runs differ
  do
    local fast = profile({ speed = 95, acceleration = 95, offBall = 92, oneOnOne = 90, heading = 40, aerialFinishing = 40, jumping = 50 })
    local aerial = profile({ heading = 95, aerialFinishing = 94, jumping = 95, strength = 92, speed = 55, acceleration = 55 })
    local function runFor(attrs)
      math.randomseed(5)
      local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
      m.phase = "play"
      local st, wing = m:get(1, 10), m:get(1, 7)
      st.attrs = attrs
      local gx = m:oppGoalX(1)
      local atk = m:atkDir(1)
      wing.x, wing.y = gx - atk * 230, 60 -- ball on the wing in the final third
      m.ball.owner, m.ball.x, m.ball.y = wing, wing.x, wing.y
      st.x, st.y = gx - atk * 260, H / 2 + 40
      AI.updateContext(m, 1 / 60)
      local tx, ty = AI.computeTacticalTarget(m, st, true)
      return st.aiAction, tx, ty, m
    end
    local aAct, ax = runFor(aerial)
    local fAct = runFor(fast)
    check("ai/strikers: aerial striker attacks the cross, fast striker runs the defensive line",
      aAct == "ATTACK_CROSS" and fAct == "RUN_BEHIND", ("aerial=%s fast=%s"):format(tostring(aAct), tostring(fAct)))

    -- Through-ball evaluation: same pass, faster receiver is worth more; better creator sees more.
    local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
    m.phase = "play"
    AI.updateContext(m, 1 / 60)
    local mid, st = m:get(1, 7), m:get(1, 10)
    local atk = m:atkDir(1)
    mid.x, mid.y = W / 2, H / 2
    st.x, st.y = W / 2 + atk * 150, H / 2 - 30
    st.attrs = fast
    local vFast = AI.evalPass(m, mid, st, true)
    st.attrs = aerial
    local vSlow = AI.evalPass(m, mid, st, true)
    mid.attrs = profile({ throughAccuracy = 95, vision = 95 })
    local vCreator = AI.evalPass(m, mid, st, true)
    check("ai/through-balls: fast runners and elite creators raise through-ball value",
      vFast > vSlow and vCreator > vSlow, ("fast=%.2f slow=%.2f creator=%.2f"):format(vFast, vSlow, vCreator))

    -- Crosser picks the aerial threat over an equally placed ordinary forward.
    local mc = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
    mc.phase = "play"
    local gx = mc:oppGoalX(1)
    local cr, f1, f2 = mc:get(1, 7), mc:get(1, 10), mc:get(1, 11)
    cr.x, cr.y = gx - atk * 150, 50
    f1.x, f1.y, f1.vx, f1.vy = gx - atk * 90, H / 2 - 20, 0, 0
    f2.x, f2.y, f2.vx, f2.vy = gx - atk * 90, H / 2 + 20, 0, 0
    f1.attrs, f2.attrs = profile({}), aerial
    for _, q in ipairs(mc.players) do if q.team == 2 and q.role ~= "GK" then q.x = W / 2 end end
    mc.ball.owner = cr
    mc:crossBall(cr, "lofted")
    check("ai/crosses: delivery targets the best header of the ball", f2.runTarget ~= nil and f1.runTarget == nil)
  end

  ------------------------------------------------------------ shooting execution (shared by human + AI)
  do
    local function onTargetRate(attrs, trials)
      local hits = 0
      for t = 1, trials do
        math.randomseed(200 + t)
        local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
        m.phase = "play" -- AI on: the keeper reacts and dives; outfielders start far away
        local p = m:get(1, 10)
        p.attrs = attrs
        local gx, atk = m:oppGoalX(1), m:atkDir(1)
        local gk = m:get(2, 1)
        for _, q in ipairs(m.players) do if q ~= p and q ~= gk then q.x, q.y = W / 2, 20 end end
        gk.x, gk.y = gx - atk * 12, H / 2 -- keeper set on his line
        p.x, p.y, p.dirx, p.diry = gx - atk * 240, H / 2 - 20, atk, 0 -- edge-of-box strike
        m.ball.owner, m.ball.x, m.ball.y, m.ball.z = p, p.x + atk * 6, p.y, 0
        m:shootBall(p, 0.7, true)
        for _ = 1, 120 do
          m:update(1 / 60, {})
          local b = m.ball
          if m.phase == "goal" then hits = hits + 1; break end
          if (b.owner and b.owner ~= p) or (atk > 0 and b.x >= W + 2) or (atk < 0 and b.x <= -2) then break end
        end
      end
      return hits
    end
    local N = 40
    local elite = onTargetRate(profile({ longShots = 95, finishing = 95, composure = 92 }), N)
    local poor = onTargetRate(profile({ longShots = 35, finishing = 35, composure = 35 }), N)
    check("gameplay/shooting: elite shooter beats a live keeper far more often than a poor one (40 shots each)",
      elite > poor + 10 and poor > 0, ("elite=%d/%d poor=%d/%d"):format(elite, N, poor, N))

    -- Human and AI share the formula: the same player gets the same profile either way.
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 60, intro = false })
    local p = m:get(1, 10)
    local q1 = Attr.shotProfile(p, true, 100, 10, false, 1, false)
    m.ctrl = p
    local q2 = Attr.shotProfile(p, true, 100, 10, false, 1, false)
    check("gameplay/shared: attribute formulas are identical for human- and AI-controlled players", q1 == q2)
  end

  ------------------------------------------------------------ passing accuracy
  do
    local function meanErr(attrs, isThrough)
      local p = { role = "MID", attrs = attrs }
      local e = Attr.passProfile(p, isThrough, true)
      return e
    end
    local good = meanErr(profile({ passing = 92, throughAccuracy = 92, composure = 85 }), false)
    local bad = meanErr(profile({ passing = 45, throughAccuracy = 45, composure = 45 }), false)
    local longGood = Attr.passProfile({ role = "MID", attrs = profile({ longPassing = 92, passing = 50 }) }, false, false, true)
    local longBad = Attr.passProfile({ role = "MID", attrs = profile({ longPassing = 45, passing = 92 }) }, false, false, true)
    check("gameplay/passing: short and long passing attributes drive pass error separately",
      good < bad * 0.5 and longGood < longBad * 0.5, ("short %.3f vs %.3f | long %.3f vs %.3f"):format(good, bad, longGood, longBad))
  end

  ------------------------------------------------------------ tackling execution
  do
    local function winRate(attrs, trials)
      local wins = 0
      for t = 1, trials do
        math.randomseed(400 + t)
        local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
        m.phase, m.devFreezeAI = "play", true
        local d, o = m:get(2, 3), m:get(1, 10)
        d.attrs = attrs
        o.x, o.y, o.vx, o.vy = W / 2, H / 2, 0, 0
        d.x, d.y, d.dirx, d.diry = W / 2 + 12, H / 2, -1, 0
        m.ball.owner, m.ball.x, m.ball.y = o, o.x + 6, o.y
        m:startStandTackle(d)
        for _ = 1, 30 do m:updatePlayer(d, 1 / 60, {}) end
        if m.ball.owner == d then wins = wins + 1 end
      end
      return wins
    end
    local N = 40
    local strong = winRate(profile({ tackling = 95, defPositioning = 92 }), N)
    local weak = winRate(profile({ tackling = 35, defPositioning = 35 }), N)
    check("gameplay/tackling: strong tackler wins the ball cleanly more often (40 tackles each)",
      strong > weak + 6, ("strong=%d/%d weak=%d/%d"):format(strong, N, weak, N))
    local p1 = { attrs = profile({ tackling = 95, aggression = 90 }) }
    check("ai/defending: marking & tackling attributes feed AI confidence",
      Str.tackler(p1) > Str.tackler({ attrs = profile({ tackling = 40 }) }) and Str.marker({ attrs = profile({ marking = 95 }) }) > 0.9)
  end

  ------------------------------------------------------------ goalkeepers
  do
    local reflex = { role = "GK", attrs = profile({ reflexes = 95, diving = 92, handling = 50, gkOneOnOne = 55 }) }
    local handler = { role = "GK", attrs = profile({ reflexes = 55, diving = 60, handling = 95, gkOneOnOne = 55 }) }
    local sweeper = { role = "GK", attrs = profile({ gkOneOnOne = 95 }) }
    local kr, kh, ks = Attr.keeperProfile(reflex), Attr.keeperProfile(handler), Attr.keeperProfile(sweeper)
    check("gk/profiles: reflexes -> faster reactions, handling -> catches harder shots, 1v1 -> comes further out",
      kr.reactBonus > kh.reactBonus + 0.03 and kh.catchBonus > kr.catchBonus + 30 and ks.rushDepth > kr.rushDepth + 20)

    -- Same shot speed: the handling specialist catches, the reflex keeper parries.
    local function catches(gkA, speed, trials)
      local caught = 0
      for t = 1, trials do
        math.randomseed(600 + t)
        local m = Match.new(Teams[1], Teams[2], { humans = 0, half = 60, intro = false })
        m.phase, m.devFreezeAI = "play", true
        local g = m:get(2, 1)
        g.attrs = gkA
        local own = m:ownGoalX(2)
        local dir = (own > W / 2) and 1 or -1
        g.x, g.y, g.state = own - dir * 14, H / 2, "idle"
        local shooter = m:get(1, 10)
        m.ball.owner, m.ball.lastTouch = nil, shooter
        m.ball.x, m.ball.y, m.ball.z = g.x - dir * 20, H / 2, 6
        m.ball.vx, m.ball.vy, m.ball.vz = dir * speed, 0, 0
        for _ = 1, 20 do m:update(1 / 60, {}); if m.ball.owner then break end end
        if m.ball.owner == g then caught = caught + 1 end
      end
      return caught
    end
    local cH = catches(handler.attrs, 215, 10)
    local cR = catches(reflex.attrs, 215, 10)
    check("gk/handling: at the same shot speed the handling keeper holds it, the reflex keeper parries",
      cH >= 8 and cR <= 2, ("handler=%d/10 reflex=%d/10"):format(cH, cR))
  end
end
