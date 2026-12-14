local P = {}
P.skin   = { "#ffdbac", "#f1c27d", "#e0ac69", "#c68642", "#8d5524", "#5c3a21" }
P.hair   = { "#181412", "#2b1d12", "#4a2e1b", "#6b3e26", "#8c5230", "#c9963b", "#e3c57a", "#3a3634" }
P.hairStyles = { "short", "buzz", "long", "ponytail", "bun", "mohawk", "afro", "bald" }
P.colors = { "#d62828", "#2b5fd9", "#f2f2f2", "#16a34a", "#f5c518", "#111827", "#ff7f11", "#7a3fd1", "#00b3b3", "#ff6fa5", "#1d3557" }
P.shoes  = { "#111827", "#f2f2f2", "#d62828", "#f5c518", "#2b5fd9" }
P.jerseyStyles = { "plain", "stripe", "hoops", "sleeves" }
P.numbers = { false, "1", "7", "9", "10", "11", "23", "99" }
P.optional = { false, "#d62828", "#2b5fd9", "#f2f2f2", "#f5c518", "#16a34a", "#111827" }

P.defaultCfg = {
  skin = "#f1c27d", hair = "#2b1d12", hairStyle = "short",
  jersey = "#2b5fd9", jersey2 = "#f2f2f2", jerseyStyle = "plain",
  shorts = "#f2f2f2", socks = "#2b5fd9", shoes = "#111827",
  number = "10", headband = false, cap = false, scarf = false, facepaint = false,
}
return P
