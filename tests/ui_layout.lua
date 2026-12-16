-- UI overhaul regression (headless): search filter, 11-item main-menu focus graph,
-- pixel-art icon library, animation utilities, responsive viewport across aspect ratios,
-- and desktop vs mobile touch target sizing.
return function(check)
  local TeamSelect = require("src.ui.team_select_ui")
  local Title      = require("src.ui.title_ui")
  local MenuUI     = require("src.ui.menu_ui")
  local UI         = require("src.ui.components")
  local Icons      = require("src.ui.icons")
  local Anim       = require("src.ui.anim")
  local Touch      = require("src.input.mobile.touch")
  local Nations    = require("src.data.nations")

  -- 1. Team search filter
  local all = Nations.all()
  local nep = TeamSelect.filter(all, "nep")
  local bra = TeamSelect.filter(all, "BRA")
  check("ui/team-search: case-insensitive name/code filter, empty query keeps all, no match = empty",
    #TeamSelect.filter(all, "") == #all and #nep >= 1 and nep[1].short == "NEP" and #bra >= 1
      and #TeamSelect.filter(all, "ZZZQ") == 0)

  -- 2. Main menu 11-item navigation (big mode list of 6 + bottom text row of 5)
  local seen, sel = { [1] = true }, 1
  local path = { "down", "down", "down", "down", "down", "down", "right", "right", "right", "right", "up", "up" }
  for _, k in ipairs(path) do
    sel = Title.move(sel, k)
    seen[sel] = true
    assert(sel >= 1 and sel <= #Title.ITEMS)
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  check("ui/main-menu: mode list + bottom row (powers/progression/profile/settings/dev), keyboard reaches all 11",
    n == 11 and #Title.ITEMS == 11
      and Title.ITEMS[1].id == "ko" and Title.ITEMS[2].id == "wc" and Title.ITEMS[3].id == "lg"
      and Title.ITEMS[4].id == "cc" and Title.ITEMS[5].id == "pvp" and Title.ITEMS[6].id == "powers"
      and Title.ITEMS[7].id == "progression" and Title.ITEMS[8].id == "profile" and Title.ITEMS[9].id == "tr")

  -- 3. Pixel-art icon library completeness (25 core + 9 pixel arrows/indicators + all 20 unique power icons)
  local requiredIcons = {
    "kickoff", "worldcup", "league", "career", "pvp", "powerlab", "progression", "profile",
    "settings", "squad", "tactics", "training", "facilities", "recruitment", "fixtures",
    "standings", "statistics", "achievements", "attack", "movement", "defence", "special",
    "controls", "audio", "graphics",
    "arrow_left", "arrow_right", "arrow_fwd", "arrow_up", "arrow_down", "diamond_on", "diamond_off", "pause", "captain",
  }
  local Catalog = require("src.gameplay.abilities.powers.catalog")
  for _, p in ipairs(Catalog.POWERS) do requiredIcons[#requiredIcons + 1] = p.id end
  local allIconsOK = true
  for _, id in ipairs(requiredIcons) do
    local def = Icons.DEFS[id]
    if not def or #def ~= 16 then allIconsOK = false; break end
  end
  check("ui/icons: all core, pixel-arrow and 20 unique power 16x16 icons defined", allIconsOK and Icons.count() >= 54,
    "count=" .. Icons.count())

  -- 4. Animation engine (damping, stagger, XP bar, sliding tabs)
  Anim.reset()
  Anim.enterScreen("test_screen", 0.20)
  Anim.update(0.10)
  local aMid = Anim.screenAlpha()
  local d1 = Anim.damp("btn", 1, 14, 0.05)
  local bar1 = Anim.bar("xp", 0.8, 0.05)
  local tx, tw = Anim.tabSlide("tabs", 200, 120, 0.05)
  check("ui/anim: screen transition, damped hover, XP bar and tab slide advance smoothly",
    aMid > 0 and aMid < 1 and d1 > 0 and d1 <= 1 and bar1 > 0 and tx == 200 and tw == 120)

  -- 5. Responsive viewport across aspect ratios (16:9, 20:9 phone, 4:3 tablet, 21:9 ultrawide)
  local aspectsOK = true
  for _, res in ipairs({ { 1280, 720 }, { 2400, 1080 }, { 1024, 768 }, { 2560, 1080 }, { 844, 390 } }) do
    local ox, oy, sc, vw, vh = UI.viewport(res[1], res[2])
    if sc <= 0 or ox < 0 or oy < 0 or (ox + vw * sc) > res[1] + 1 or (oy + vh * sc) > res[2] + 1 then
      aspectsOK = false
    end
  end
  check("ui/viewport: responsive 1280x720 scaling fits cleanly across desktop, phone & tablet ratios", aspectsOK)

  -- 6. Mobile footer buttons are bigger than desktop ones (both legacy & HD), both clickable
  local function hdFooterH(mobile)
    Touch.enabled = mobile
    MenuUI.begin(true)
    UI.footer({ { "ESC", "BACK" } }, { "BACK", function() end }, { "OK", function() end })
    local h = MenuUI.buttons[1] and MenuUI.buttons[1].h or 0
    Touch.enabled = false
    return h
  end
  check("ui/footer: mobile HD touch targets >= 44px and larger than desktop", hdFooterH(true) >= 44 and hdFooterH(false) < hdFooterH(true))

  check("ui/team-grid: mobile shows fewer, larger cards than desktop", (function()
    Touch.enabled = true; local m = TeamSelect.perPage(); Touch.enabled = false
    return m < TeamSelect.perPage()
  end)())

  -- 7. Headless draw smoke test for new HD screens (registers hit rects inside 1280x720)
  local PowerLab = require("src.ui.power_lab_ui")
  local Progression = require("src.ui.progression_ui")
  local Profile = require("src.ui.profile_ui")
  local function smoke(fn)
    MenuUI.begin(true)
    fn()
    if #MenuUI.buttons == 0 then return false end
    for _, b in ipairs(MenuUI.buttons) do
      if b.x < -1 or b.y < -1 or b.x + b.w > UI.W + 2 or b.y + b.h > UI.H + 2 then return false end
    end
    return true
  end
  local okSmoke = smoke(function() Title.draw(1, {}, function() end) end)
    and smoke(function() Touch.enabled = true; Title.draw(1, {}, function() end); Touch.enabled = false end)
    and smoke(function() PowerLab.draw(function() end) end)
    and smoke(function() Progression.draw(function() end, function() end) end)
    and smoke(function() Profile.draw({}, function() end, function() end) end)
  check("ui/hd-screens: Main Menu (desktop+mobile), Power Lab, Progression & Profile render headless with in-bounds hit rects", okSmoke)
end
