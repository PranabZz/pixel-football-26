-- Red cards, 10-man reshape, keeper dismissal, substitution queue/limits and AI substitutions.
return function(check)
  local Match = require("src.gameplay.match.match")
  local Teams = require("src.data.nations").all()
  local Moments = require("src.presentation.cinematics.match_moments")

  local function newMatch()
    local m = Match.new(Teams[1], Teams[2], { humans = 1, half = 600 })
    m.phase = "play"
    return m
  end
  local function foul(m, team, slot, severity)
    m.phase = "play"
    local off, vic = m:get(team, slot), m:get(3 - team, 10)
    m:whistleFoul(off, vic, m.W / 2, m.H / 2, "TEST", severity)
    return off
  end
  -- run a while and record whether a player ever touched/owned/controlled anything
  local function runAndWatch(m, p, secs)
    local touched = false
    for _ = 1, math.floor(secs * 60) do
      m:update(1 / 60, { mx = 1 })
      local b = m.ball
      if b.owner == p or b.passTarget == p or m.ctrl == p then touched = true end
      for _, list in ipairs(m.chasers or {}) do for _, c in ipairs(list) do if c == p then touched = true end end end
    end
    return touched
  end
  local function shapeSane(m, team)
    local pos = m:shapeOf(team)
    for i = 2, m.TEAM_SIZE do
      local a = m:get(team, i)
      for j = i + 1, m.TEAM_SIZE do
        local b = m:get(team, j)
        if a and b and not a.dismissed and not b.dismissed then
          local dx, dy = pos[i][1] - pos[j][1], pos[i][2] - pos[j][2]
          if math.sqrt(dx * dx + dy * dy) < 0.05 then return false end
        end
      end
    end
    return true
  end

  -- 1. Direct red (human team): out of play at once, walks off, never involved again, 10 men, reshaped
  local m = newMatch()
  local off = foul(m, 1, 3, 3)
  local immediate = off.dismissed and off.sentOff and off.walkOff ~= nil and m:activeCount(1) == 10
  local walkedTowardLine = false
  local y0 = off.y
  local touched = runAndWatch(m, off, 40)
  walkedTowardLine = off.offPitch == true and (off.y < 0 or off.y > m.H)
  local cantSub = not m:requestSubstitution(1, off.slot, 1)
  -- AI never picks him: not as a pass target, not in the offside line
  local AI = require("src.ai.core.player_ai")
  local passer = m:get(1, 6)
  for s2 = 1, 11 do local q = m:get(1, s2); if q ~= passer and q ~= off then q.state = "stun" end end
  off.x, off.y = passer.x + 120, passer.y
  local neverTarget = AI.bestPass(m, passer) == nil and AI.safeResetPass(m, passer) == nil
  for s2 = 1, 11 do local q = m:get(1, s2); if q.state == "stun" then q.state = "idle" end end
  check("rules/red-card: dismissed at once, walks off the pitch, never touches play, cannot be replaced",
    immediate and walkedTowardLine and not touched and cantSub and neverTarget and m.stats[1].redCards == 1 and shapeSane(m, 1),
    ("immediate=%s off=%s y=%.0f->%.0f touched=%s cantSub=%s"):format(tostring(immediate), tostring(off.offPitch), y0, off.y, tostring(touched), tostring(cantSub)))

  -- 2. Second yellow (AI team) + a forward drops into the depleted line
  m = newMatch()
  local fwdsBefore = 0
  for i = 2, 11 do if m:get(2, i).role == "FWD" then fwdsBefore = fwdsBefore + 1 end end
  foul(m, 2, 3, 2)
  local afterOne = not m:get(2, 3).dismissed
  foul(m, 2, 3, 2)
  local p2 = m:get(2, 3)
  local fwdsAfter, defs = 0, 0
  for i = 2, 11 do local q = m:get(2, i); if not q.dismissed then if q.role == "FWD" then fwdsAfter = fwdsAfter + 1 elseif q.role == "DEF" then defs = defs + 1 end end end
  check("rules/second-yellow: two yellows dismiss; a forward drops back so the back line stays whole",
    afterOne and p2.dismissed and m:activeCount(2) == 10 and (fwdsBefore < 2 or fwdsAfter == fwdsBefore - 1) and shapeSane(m, 2),
    ("fwd %d->%d defs=%d"):format(fwdsBefore, fwdsAfter, defs))

  -- 3. Keeper sent off: substitute keeper comes on for an outfield player (uses a sub)
  m = newMatch()
  local gk = foul(m, 2, 1, 3)
  local newGk = m:get(2, 1)
  local okSubGk = newGk ~= gk and not newGk.dismissed and newGk.role == "GK" and m.substitutionsUsed[2] == 1
    and m:activeCount(2) == 10 and gk.dismissed
  -- ... and with no substitutions left, an outfield player goes in goal
  m = newMatch()
  m.substitutionsUsed[1] = 3
  local gk1 = foul(m, 1, 1, 3)
  local stand = m:get(1, 1)
  local okOutfieldGk = stand ~= gk1 and not stand.dismissed and stand.role == "GK" and m.substitutionsUsed[1] == 3
  runAndWatch(m, gk1, 2)
  check("rules/keeper-red: sub keeper replaces an outfielder; with no subs left an outfielder goes in goal",
    okSubGk and okOutfieldGk and m.ctrl ~= gk1, ("subGk=%s outfieldGk=%s"):format(tostring(okSubGk), tostring(okOutfieldGk)))

  -- 4. Substitutions: queued during play, made at the next stoppage, limits and duplicates enforced
  m = newMatch()
  local outP = m:get(1, 7)
  local ok1, msg1 = m:requestSubstitution(1, 7, 2)
  local dupOut = not m:requestSubstitution(1, 7, 3)
  local dupIn = not m:requestSubstitution(1, 8, 2)
  local stillOn = m:get(1, 7) == outP
  m.phase = "setpiece"
  m:update(1 / 60, {})
  local inP = m:get(1, 7)
  local made = inP ~= outP and not inP.dismissed and m.substitutionsUsed[1] == 1 and #m.subEvents >= 1
  local inPlace = math.abs(inP.x - outP.x) < 1 and math.abs(inP.y - outP.y) < 1  -- takes his spot, no walk
  local outGone = true
  for _, q in ipairs(m.players) do if q == outP then outGone = false end end
  m:requestSubstitution(1, 8, 1); m:requestSubstitution(1, 9, 2)
  local limit = not m:requestSubstitution(1, 10, 1) and m:subsLeft(1) == 0
  check("rules/subs: queued until a stoppage, duplicates refused, sub takes the spot (no walk-off), limit of 3",
    ok1 and msg1 == "queued" and dupOut and dupIn and stillOn and made and inPlace and outGone and limit,
    ("queued=%s dup=%s/%s made=%s inPlace=%s gone=%s limit=%s"):format(tostring(msg1), tostring(dupOut), tostring(dupIn), tostring(made), tostring(inPlace), tostring(outGone), tostring(limit)))

  -- 5. AI substitution at a stoppage late on, with the same broadcast moment as the human's
  m = newMatch()
  m.clock = m.half * 2 * 0.8
  local tired = m:get(2, 7)
  tired.stamina = 0.1
  m.phase = "setpiece"; m._subWin = false
  m:update(1 / 60, {})
  local aiMade = m:get(2, 7) ~= tired and m.substitutionsUsed[2] == 1
  local blocking = Moments.poll(m)                      -- subs never hold play
  local n = Moments.pollNotice(m)
  local done, steps = false, 0
  while n and not done and steps < 600 do done = Moments.stepNotice(n, 1 / 60); steps = steps + 1 end
  check("rules/ai-subs: AI replaces an exhausted player at a stoppage; short non-blocking notice (<= 3s)",
    aiMade and blocking == nil and n and n.inn == m:get(2, 7) and done and steps / 60 <= 3,
    ("aiMade=%s steps=%d"):format(tostring(aiMade), steps))

  -- 6. Formation change mid-match applies to positioning; manual positions validated
  m = newMatch()
  m:applyFormation(1, "3-5-2")
  local hx = m:home(m:get(1, 5))
  local roleOk = m:get(1, 5).role == "MID"
  local okMove = m:setShapePos(1, 10, 0.45, 0.3)
  local tooClose = not m:setShapePos(1, 11, 0.45, 0.31)
  local gkLocked = not m:setShapePos(1, 1, 0.3, 0.5)
  local p10 = m:get(1, 10)
  local tx = m:home(p10)
  m:resetShape(1)
  local rx = m:home(p10)
  check("rules/formation: change applies to roles + home positions; manual moves validated and reset",
    roleOk and okMove and tooClose and gkLocked and math.abs(tx - 0.45 * m.W) < 1 and rx ~= tx and hx > 0,
    ("role=%s move=%s close=%s gk=%s"):format(tostring(roleOk), tostring(okMove), tostring(tooClose), tostring(gkLocked)))

  -- Dev Mode Rules Lab buttons drive the real API (headless: no drawing)
  local RulesLab = require("src.developer.labs.rules_lab")
  m = newMatch()
  local red = RulesLab.run(m, "red")
  local yel = RulesLab.run(m, "yellow")
  local gk = RulesLab.run(m, "gkred")
  local ai = RulesLab.run(m, "aired")
  local _, subMsg = RulesLab.run(m, "sub")
  RulesLab.run(m, "aisub")
  local f0 = m.teams[1].formation
  RulesLab.run(m, "form")
  check("devtools/rules-lab: red, 2nd yellow, keeper red, AI red, sub, AI plan, formation via real API",
    red.dismissed and yel.dismissed and gk.dismissed and ai.dismissed and m:get(1, 1) and not m:get(1, 1).dismissed
      and subMsg ~= nil and m.teams[1].formation ~= f0, RulesLab.log .. " | sub: " .. tostring(subMsg))

  -- Pause menu key paths reach the real match (panels only draw with LOVE; keys are headless)
  local PM = require("src.ui.pause.pause_menu")
  m = newMatch()
  PM.open(m)
  local ctx = {}
  PM.openSection(m, "formation")
  local fBefore = m.teams[1].formation
  PM.key(m, "down", ctx); PM.update(1); PM.key(m, "return", ctx)
  local formChanged = m.teams[1].formation ~= fBefore
  PM.openSection(m, "tactics")
  local before = m:tacticOf(1).atkPush
  PM.key(m, "down", ctx); PM.key(m, "right", ctx)
  local tacticChanged = m:tacticOf(1).atkPush ~= before
  m.phase = "out_of_play"
  PM.openSection(m, "subs")
  local used0 = m.substitutionsUsed[1] or 0
  -- keyboard: pick on-pitch row 7, enter; bench row 2, enter (select) + enter (confirm)
  local st = PM.state.panel.subs
  st.focus, st.cur = 1, 7
  PM.key(m, "return", ctx)
  PM.key(m, "down", ctx); PM.key(m, "return", ctx); PM.key(m, "return", ctx)
  local subbed = (m.substitutionsUsed[1] or 0) == used0 + 1 or #m.subQueue[1] == 1
  check("ui/pause: formation apply, tactic step and sub confirm reach the match",
    formChanged and tacticChanged and subbed,
    ("form=%s tactic=%s sub=%s"):format(tostring(formChanged), tostring(tacticChanged), tostring(subbed)))

  -- Captain: best-rated starter; armband passes on when he is sent off, and stays put otherwise
  local Catalog = require("src.gameplay.players.attributes.catalog")
  local Attr = require("src.gameplay.players.attributes.attributes")
  m = newMatch()
  local cap = m:captainOf(1)
  local bestOvr = 0
  for _, q in ipairs(m.players) do
    if q.team == 1 then bestOvr = math.max(bestOvr, Catalog.overall(q.role, Attr.attrsOf(q))) end
  end
  local isBest = Catalog.overall(cap.role, Attr.attrsOf(cap)) == bestOvr
  local stable = m:captainOf(1) == cap
  m:sendOff(cap, "TEST")
  local nextCap = m:captainOf(1)
  check("rules/captain: best-rated starter wears the armband; passes on when he leaves",
    isBest and stable and nextCap ~= cap and not nextCap.dismissed and nextCap.team == 1)
end
