-- CLI for the curve shot lab (src/developer/labs/curve_lab.lua). Usage: luajit tools/curve_lab.lua [trials]
package.path = "./?.lua;" .. package.path
require("src.data.roster").boot()
local Lab = require("src.developer.labs.curve_lab")
if arg and arg[0] and arg[0]:find("curve_lab") then
  local rows = Lab.table(tonumber(arg[1]) or 6)
  print(("%5s %5s %5s %7s %7s %8s"):format("dist", "power", "curve", "bend", "onTgt", "spreadSD"))
  for _, r in ipairs(rows) do
    print(("%5d %5.2f %5d %7.1f %6.0f%% %8.1f"):format(r.dist, r.power, r.curve, r.bend, r.onPct * 100, r.crossSd))
  end
end
