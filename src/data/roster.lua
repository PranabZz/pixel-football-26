-- roster.lua — Boots the player database and attaches squads to every national team.
-- main.lua calls Roster.boot(loveFs) once at startup; tests call Roster.boot() (in memory).
local Store = require("src.data.db.store")
local Backend = require("src.data.db.lua_backend")
local Roster = {}

function Roster.allTeams() return require("src.data.nations").all() end

function Roster.boot(fs, file)
  Roster.store = Store.open({ fs = fs or Backend.memoryFs(), file = file, teams = Roster.allTeams() })
  Roster.store:attach(Roster.allTeams())
  return Roster.store
end

-- Re-attach after an edit so the next match sees the new attributes.
function Roster.refresh() if Roster.store then Roster.store:attach(Roster.allTeams()) end end

return Roster
