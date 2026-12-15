-- UI redesign regression (headless): search filter, main-menu focus graph, footer hit targets per layout.
return function(check)
  local TeamSelect = require("src.ui.team_select_ui")
  local Title = require("src.ui.title_ui")
  local MenuUI = require("src.ui.menu_ui")
  local Touch = require("src.input.mobile.touch")
  local Nations = require("src.data.nations")

  local all = Nations.all()
  local nep = TeamSelect.filter(all, "nep")
  local bra = TeamSelect.filter(all, "BRA")
  check("ui/team-search: case-insensitive name/code filter, empty query keeps all, no match = empty",
    #TeamSelect.filter(all, "") == #all and #nep >= 1 and nep[1].short == "NEP" and #bra >= 1
      and #TeamSelect.filter(all, "ZZZQ") == 0)

  -- every item reachable; arrows never leave the item set
  local seen, sel = { [1] = true }, 1
  for _, k in ipairs({ "right", "right", "right", "up", "right", "down", "up", "left", "down", "left" }) do
    sel = Title.move(sel, k); seen[sel] = true
    assert(sel >= 1 and sel <= #Title.ITEMS)
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  check("ui/main-menu: 4 mode cards + settings/developer, keyboard reaches all 6", n == 6 and #Title.ITEMS == 6
    and Title.ITEMS[1].id == "ko" and Title.ITEMS[2].id == "wc" and Title.ITEMS[3].id == "lg" and Title.ITEMS[4].id == "tr")

  -- mobile footer buttons are bigger than desktop ones (touch targets), both clickable
  local function footerH(mobile)
    Touch.enabled = mobile
    MenuUI.begin()
    MenuUI.navBar("ESC:BACK", "BACK", function() end, "OK", function() end)
    local h = MenuUI.buttons[1] and MenuUI.buttons[1].h or 0
    Touch.enabled = false
    return h
  end
  check("ui/footer: mobile touch targets >= 20px canvas (~60px on 720p), desktop compact", footerH(true) >= 20 and footerH(false) < footerH(true))
  check("ui/team-grid: mobile shows fewer, larger cards than desktop", (function()
    Touch.enabled = true; local m = TeamSelect.perPage(); Touch.enabled = false
    return m < TeamSelect.perPage()
  end)())
end
