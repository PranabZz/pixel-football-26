-- data/power_profile.lua — Persistence for power progression (account level, power levels/XP, unlocks,
-- loadout, progression stats). Own file in the save folder; never the player DB or competition saves.
-- Versioned + validated through progression.normalize. Headless (tests) = in memory only.
local Save = require("src.data.save_file")
local Prog = require("src.gameplay.abilities.powers.progression")

local PP = {}
PP.FILE = "power_profile.lua"

local mem

function PP.load(fs)
  mem = Prog.normalize(Save.read(PP.FILE, fs))
  return mem
end

function PP.get(fs) return mem or PP.load(fs) end

function PP.save(profile, fs)
  mem = profile or mem or Prog.newProfile()
  return Save.write(PP.FILE, Save.serialize(mem), fs)
end

-- Tests / dev reset: forget the in-memory copy (does not touch files).
function PP.reset() mem = nil end

return PP
