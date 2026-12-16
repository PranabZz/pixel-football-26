-- Club Career: club creation, two divisions, fixtures, goals-first tie-breaks, a full season with
-- promotion/relegation, persistence, and club teams playing the real match engine.
return function(check)
  local Cfg = require("src.career.config")
  local Career = require("src.career.career")
  local Clubs = require("src.career.clubs")
  local League = require("src.competitions.league")
  local Match = require("src.gameplay.match.match")

  local function newCareer()
    math.randomseed(42)
    return Career.new({ name = "Testfield Rovers", primary = "#dc2626", secondary = "#ffffff", identity = "possession",
      formation = "4-3-3", badge = "round" })
  end

  -- 1. Creation: 16 clubs, 8 per division, user in Division 2, stable ids, 16 valid players each.
  local c = newCareer()
  local ids, okPlayers = {}, true
  for _, t in ipairs(c:allTeams()) do
    ids[t.id] = true
    if #t.squad ~= 16 then okPlayers = false end
    for _, p in ipairs(t.squad) do
      if p.id ~= t.id * 100 + p.squadSlot then okPlayers = false end
      for k, v in pairs(p.attrs) do
        if k ~= "weakFoot" and (v < 1 or v > 99) then okPlayers = false end
      end
    end
  end
  local n = 0
  for _ in pairs(ids) do n = n + 1 end
  local user = c:team(c.club.id)
  local d1avg = 0
  for _, id in ipairs(c.divisionIds[1]) do d1avg = d1avg + c:team(id).ratings.ovr / 8 end
  check("career/create: 16 clubs, 8+8, user in Division 2, stable ids, valid 16-man squads, weaker than Div 1",
    n == 16 and #c.divisionIds[1] == 8 and #c.divisionIds[2] == 8 and c:userDivision() == 2 and okPlayers
    and c.club.short == "TER" and Clubs.shortFor("Oak") == "OAK" and Clubs.shortFor("A B C D") == "ABC" and user.tactic == "tiki_taka" and user.ratings.ovr < d1avg)

  -- 2. Fixtures: 14 weeks x 4 = 56 per division, 14 matches per club, every pair home and away.
  local okFix = true
  for d = 1, 2 do
    local lg, count, games, pairs_ = c.leagues[d], 0, {}, {}
    for _, wk in ipairs(lg.weeks) do
      for _, f in ipairs(wk) do
        count = count + 1
        games[f.homeId] = (games[f.homeId] or 0) + 1
        games[f.awayId] = (games[f.awayId] or 0) + 1
        pairs_[f.homeId .. ">" .. f.awayId] = true
      end
    end
    if #lg.weeks ~= 14 or count ~= 56 then okFix = false end
    for _, id in ipairs(lg.teamIds) do if games[id] ~= 14 then okFix = false end end
    for _, a in ipairs(lg.teamIds) do for _, b in ipairs(lg.teamIds) do
      if a ~= b and not pairs_[a .. ">" .. b] then okFix = false end
    end end
  end
  check("career/fixtures: double round-robin, 56 fixtures per division, 14 per club, each pair home+away", okFix)

  -- 3. Tie-break order: points, GD, GF, head-to-head (World League keeps H2H first).
  local function tiny(tiebreak)
    local teams = {}
    for i = 1, 4 do teams[i] = { id = i, name = "T" .. i, short = "T" .. i, rating = { spd = 3, sht = 3, def = 3 } } end
    local lg = League.new(teams, teams[1], { tiebreak = tiebreak })
    local function res(h, a, hg, ag)
      for _, wk in ipairs(lg.weeks) do for _, f in ipairs(wk) do
        if f.homeId == h and f.awayId == a and not f.played then f.played, f.hg, f.ag = true, hg, ag; return end
      end end
    end
    res(2, 1, 1, 0)           -- team 2 beats team 1 head-to-head
    res(1, 3, 6, 0)           -- team 1 has the better goal difference
    res(2, 4, 0, 1); res(1, 4, 0, 1)
    local st = lg:standings()
    local p1, p2
    for _, r in ipairs(st) do if r.id == 1 then p1 = r.pos elseif r.id == 2 then p2 = r.pos end end
    return p1, p2
  end
  local g1, g2 = tiny("goals")
  local h1, h2 = tiny(nil)
  check("career/tiebreak: goals-first puts better GD ahead of the H2H winner; World League keeps H2H first",
    g1 < g2 and h2 < h1)

  -- 4. A full season: the user wins every match -> champions of Division 2 -> promoted; bottom 2 of
  --    Division 1 go down; new fixtures; squads and identities carry over; history recorded.
  local c4 = newCareer()
  local before = c4.club.players[10].attrs.finishing
  local played = 0
  while c4:userFixture() do
    local f = c4:userFixture()
    local home = f.homeId == c4.club.id
    assert(c4:recordUserResult(f, home and 3 or 0, home and 0 or 3, {}))
    played = played + 1
  end
  local over = c4:seasonOver()
  local mv, status = c4:endSeason()
  local fresh = true
  for _, lg in ipairs(c4.leagues) do
    for _, wk in ipairs(lg.weeks) do for _, f in ipairs(wk) do if f.played then fresh = false end end end
  end
  local relegatedNowDiv2 = c4:divisionOf(mv.relegated[1]) == 2 and c4:divisionOf(mv.relegated[2]) == 2
  check("career/season: 14 user games, promotion earned, relegation applied, new season fresh, squad kept",
    played == 14 and over and status == "promoted" and c4:userDivision() == 1 and c4.season == 2
    and relegatedNowDiv2 and #c4.divisionIds[1] == 8 and #c4.divisionIds[2] == 8 and fresh
    and c4.history[1].status == "promoted" and c4.history[1].pos == 1
    and c4.club.players[10].attrs.finishing == before and c4.club.name == "Testfield Rovers")

  -- 5. Persistence: save mid-season, reload, same week + table, play on; bad data is rejected.
  local files = {}
  local fs = { read = function(nm) return files[nm] end, write = function(nm, t) files[nm] = t; return true end }
  local c5 = newCareer()
  for _ = 1, 3 do
    local f = c5:userFixture(); c5:recordUserResult(f, 1, 1, {})
  end
  c5:save(fs); c5:save(fs)   -- second save keeps the first as .bak
  local back = Career.load(fs)
  local same = back and back:userLeague().week == c5:userLeague().week and back.club.name == c5.club.name
  if same then
    local a, b = c5:userLeague():standings(), back:userLeague():standings()
    for i = 1, #a do if a[i].id ~= b[i].id or a[i].pts ~= b[i].pts then same = false end end
    local f = back:userFixture()
    same = same and back:recordUserResult(f, 2, 0, {}) and back.club.players[1].attrs.reflexes == c5.club.players[1].attrs.reflexes
  end
  files[Career.FILE] = "return { broken"
  local fromBak = Career.load(fs) ~= nil
  local rejects = Career.fromTable({ club = {} }) == nil and Career.fromTable("x") == nil
  check("career/save: round trip mid-season, continue playing, .bak fallback, invalid data rejected",
    same and fromBak and rejects and Career.hasSave(fs))

  -- 6. Club teams run in the real match engine (same team shape as nations).
  local a, b = c:team(c.divisionIds[2][1]), c:team(c.divisionIds[2][2])
  local m = Match.new(a, b, { humans = 0, half = 30, difficulty = "normal" })
  local ok = pcall(function() for _ = 1, 60 * 30 do m:update(1 / 60, {}) end end)
  check("career/match: club vs club plays in Match.new headless", ok and m.teams[1].isClub)
end
