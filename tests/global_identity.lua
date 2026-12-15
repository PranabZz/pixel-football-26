-- Global identity regression: the Nepal domestic clubs/league/stadiums are gone, Nepal the
-- national team stays, and old saves/databases that still mention clubs load without crashing.
return function(check)
  local Nations = require("src.data.nations")
  local Store = require("src.data.db.store")
  local Backend = require("src.data.db.lua_backend")
  local Roster = require("src.data.roster")
  local League = require("src.competitions.league")
  local Env = require("src.data.environment")

  -- Nepal is still a selectable national team (All + Asia tabs), alongside all 64 nations.
  local nep, inAsia = nil, false
  for _, t in ipairs(Nations.all()) do if t.short == "NEP" then nep = t end end
  for _, t in ipairs(Nations.byContinent("Asia")) do if t.short == "NEP" then inAsia = true end end
  check("global/nepal: Nepal remains a playable national team with a 16-player squad and ratings",
    #Nations.all() == 64 and nep ~= nil and inAsia and nep.squad and #nep.squad == 16 and nep.ratings ~= nil)

  -- No domestic clubs anywhere in the roster.
  local clubs = 0
  for _, t in ipairs(Roster.allTeams()) do if not t.isNation then clubs = clubs + 1 end end
  local okReq = pcall(require, "src.data.teams")
  check("global/no-clubs: roster is national teams only and the club module is gone",
    clubs == 0 and #Roster.allTeams() == 64 and not okReq)

  -- Database migration v1 -> v2: an old file holding club rows drops them, keeps nations + edits.
  local fs = Backend.memoryFs()
  local s1 = Store.open({ fs = fs, teams = Roster.allTeams() })
  local raw = Backend.decode(fs.files[Store.FILE])
  raw.schemaVersion = 1
  raw.teams[#raw.teams + 1] = { id = 1, name = "Old Club", short = "OLD", kind = "club" }
  local proto = raw.players[1]
  for slot = 1, 16 do
    local p = {}
    for k, v in pairs(proto) do p[k] = v end
    p.id, p.teamId, p.squadSlot = 100 + slot, 1, slot
    raw.players[#raw.players + 1] = p
  end
  local nepId = nep.id * 100 + 10
  for _, p in ipairs(raw.players) do if p.id == nepId then p.attrs.finishing = 91; p.edited = true end end
  local cols = {}
  for i, k in ipairs(require("src.gameplay.players.attributes.catalog").KEYS) do cols[i] = k end
  cols[#cols + 1] = "weakFoot"
  local fs2 = Backend.memoryFs({ [Store.FILE] = Backend.encode(raw, cols) })
  local s2 = Store.open({ fs = fs2, teams = Roster.allTeams() })
  check("global/db-migrate: v1 database with club rows upgrades to v2 without clubs, nation edits kept",
    s2.db.schemaVersion == 2 and s2:getTeam(1) == nil and s2:getPlayer(101) == nil
      and #s2.db.players == #s1.db.players and s2:getPlayer(nepId).attrs.finishing == 91
      and #s2:checkIntegrity() == 0)

  -- An old club-league save cannot be resumed but must not crash.
  local oldSave = { teamIds = { 1, 2, 3, 4, 5, 6, 7, 8 }, userId = 1, name = "OLD LEAGUE", weeks = {} }
  local okLoad, lg = pcall(League.deserialize, oldSave, Nations.all())
  check("global/old-saves: a removed-club league save is rejected cleanly (no crash)", okLoad and lg == nil)

  -- Removed venue is gone; no Nepal-specific stadium/competition names remain.
  local banned = { "NEPAL", "HIMALAY", "EVEREST", "KATHMANDU", "BASANTAPUR", "PRAYER" }
  local hits = {}
  local function scan(txt)
    txt = tostring(txt or ""):upper()
    for _, w in ipairs(banned) do if txt:find(w, 1, true) then hits[#hits + 1] = txt end end
  end
  for _, v in pairs(Env.VENUES) do scan(v.name); scan(v.desc) end
  for _, s in pairs(Env.STADIUMS) do scan(s.name) end
  for _, n in ipairs(require("src.competitions.bracket").PRESET_NAMES) do scan(n) end
  scan(League.new(Nations.all(), Nations.all()[1], { size = 8 }).name)
  check("global/branding: no Nepal-specific venue, stadium or competition names remain",
    Env.VENUES.basantapur == nil and #hits == 0, table.concat(hits, ","))
end
