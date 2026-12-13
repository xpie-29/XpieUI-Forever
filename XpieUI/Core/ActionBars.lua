-- ActionBars.lua  (XpieUI)
-- The Action Bars tab on the General page: one section per action bar from
-- 2 up (bar 1 stays as Edit Mode has it). The only place action bar
-- settings live. Per bar:
--   Show Bar        the game's own setting (Options > Action Bars), set
--                   from here; not in combat.
--   Bar Art         action bar 1's frame behind it (XpieuiTweaks.lua draws
--                   it), and its opacity.
--   Mini Menu Look  each button drawn like a micro menu button (the
--                   micro menu's button background, the icon inside it),
--                   as the bottom-right menu and the addon drawer.
-- How many buttons, their size and padding stay Edit Mode's; the art and
-- the look follow whatever it sets. Only art is changed on the buttons
-- (they're secure): never their size, place or scripts, and nothing in
-- combat (it's put on after).

local _, addon = ...

-- Edit Mode's action bars 2-8, with the game's setting that shows each.
addon.ACTION_BARS = {
    { name = "MultiBarBottomLeft",  number = 2 },
    { name = "MultiBarBottomRight", number = 3 },
    { name = "MultiBarRight",       number = 4 },
    { name = "MultiBarLeft",        number = 5 },
    { name = "MultiBar5",           number = 6 },
    { name = "MultiBar6",           number = 7 },
    { name = "MultiBar7",           number = 8 },
}

local BAR_DEFAULTS = { art = false, artOpacity = 100, mini = false }

-- One bar's settings (XpieUIDB.tweaks.bars[name]), filled with defaults.
function addon:ActionBarConfig(name)
    local tweaks = XpieUIDB and XpieUIDB.tweaks
    if not tweaks then return BAR_DEFAULTS end
    tweaks.bars = tweaks.bars or {}
    local cfg = tweaks.bars[name]
    if not cfg then
        cfg = CopyTable(BAR_DEFAULTS)
        tweaks.bars[name] = cfg
    end
    for k, v in pairs(BAR_DEFAULTS) do if cfg[k] == nil then cfg[k] = v end end
    return cfg
end

-- Any bar with our art or look on (the tweaks' redraw hooks only run then).
function addon:ActionBarsStyled()
    local bars = XpieUIDB and XpieUIDB.tweaks and XpieUIDB.tweaks.bars
    if not bars then return false end
    for _, cfg in pairs(bars) do
        if cfg.art or cfg.mini then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Show Bar: the game's setting for it
-- ---------------------------------------------------------------------------
local function SettingName(number) return "PROXY_SHOW_ACTIONBAR_" .. number end

local function GetBarShown(entry)
    if Settings and Settings.GetValue then
        local ok, value = pcall(Settings.GetValue, SettingName(entry.number))
        if ok and value ~= nil then return value and true or false end
    end
    if GetActionBarToggles and entry.number <= 5 then
        local toggles = { GetActionBarToggles() }
        return toggles[entry.number - 1] and true or false
    end
    local bar = _G[entry.name]
    return bar and bar:IsShown() or false
end

local function SetBarShown(entry, on)
    if InCombatLockdown() then
        addon:Print("Action bars can't be turned on or off in combat.")
        return
    end
    if Settings and Settings.SetValue then
        local ok = pcall(Settings.SetValue, SettingName(entry.number), on and true or false)
        if ok then return end
    end
    if GetActionBarToggles and SetActionBarToggles and entry.number <= 5 then
        local t = { GetActionBarToggles() }
        t[entry.number - 1] = on and true or false
        SetActionBarToggles(t[1], t[2], t[3], t[4], t[5])
        if MultiActionBar_Update then MultiActionBar_Update() end
        return
    end
    addon:Print(("Action bar %d: this game didn't take the change; use Options > Action Bars."):format(entry.number))
end

-- ---------------------------------------------------------------------------
-- Mini Menu Look (AddonBar.lua's micro button art on action buttons)
-- ---------------------------------------------------------------------------
local ATLAS_BG = "UI-HUD-MicroMenu-ButtonBG-Up"
local ATLAS_BG_PUSHED = "UI-HUD-MicroMenu-ButtonBG-Down"
local MICRO_W, MICRO_H = 32, 40         -- Blizzard's micro button
local ICON_FRAC = 0.66                  -- the icon's width, of the button's
local HOVER_ALPHA = 0.35

local mini = {}      -- [button] = { bg, pushed, glow, saved = {...} }

local function Points(region)
    local list = {}
    for i = 1, region:GetNumPoints() do list[i] = { region:GetPoint(i) } end
    return list
end

local function PutPoints(region, list)
    region:ClearAllPoints()
    for _, p in ipairs(list) do region:SetPoint(unpack(p)) end
end

local function Hidden(region) return region and { region, region:GetAlpha() } end

local function MiniOn(button)
    local m = mini[button]
    if not m then
        m = {}
        m.bg = button:CreateTexture(nil, "BACKGROUND", nil, -7)
        m.bg:SetAtlas(ATLAS_BG)
        m.pushed = button:CreateTexture(nil, "BACKGROUND", nil, -7)
        m.pushed:SetAtlas(ATLAS_BG_PUSHED)
        m.glow = button:CreateTexture(nil, "BACKGROUND", nil, -6)
        m.glow:SetAtlas(ATLAS_BG)
        m.glow:SetBlendMode("ADD")
        m.glow:SetAlpha(HOVER_ALPHA)
        for _, t in ipairs({ m.bg, m.pushed, m.glow }) do t:SetPoint("CENTER") end
        button:HookScript("OnMouseDown", function() if m.on then m.bg:Hide(); m.pushed:Show() end end)
        button:HookScript("OnMouseUp", function() if m.on then m.pushed:Hide(); m.bg:Show() end end)
        button:HookScript("OnEnter", function() if m.on then m.glow:Show() end end)
        button:HookScript("OnLeave", function() m.glow:Hide() end)
        mini[button] = m
    end

    local icon = button.icon or button.Icon
    if not m.saved then
        -- the game's own: put back when the look is turned off
        m.saved = { fades = {} }
        local normal = button.GetNormalTexture and button:GetNormalTexture()
        local pushedTex = button.GetPushedTexture and button:GetPushedTexture()
        for _, region in ipairs({ normal, pushedTex, button.SlotArt, button.SlotBackground }) do
            if region then m.saved.fades[#m.saved.fades + 1] = Hidden(region) end
        end
        if icon then m.saved.icon = Points(icon) end
        if button.cooldown then m.saved.cooldown = Points(button.cooldown) end
        local hl = button.GetHighlightTexture and button:GetHighlightTexture()
        if hl then m.saved.highlight = { hl, Points(hl) } end
        local checked = button.GetCheckedTexture and button:GetCheckedTexture()
        if checked then m.saved.checked = { checked, Points(checked) } end
    end

    for _, f in ipairs(m.saved.fades) do f[1]:SetAlpha(0) end

    -- the micro button background at the button's width, its own shape
    local w = button:GetWidth()
    local h = w * MICRO_H / MICRO_W
    for _, t in ipairs({ m.bg, m.pushed, m.glow }) do t:SetSize(w, h) end
    m.bg:Show()
    m.pushed:Hide()
    m.glow:Hide()

    -- the icon inside it, and what's drawn over the icon kept on it
    if icon then
        local size = w * ICON_FRAC
        icon:ClearAllPoints()
        icon:SetPoint("CENTER")
        icon:SetSize(size, size)
        if button.cooldown then button.cooldown:ClearAllPoints(); button.cooldown:SetAllPoints(icon) end
        if m.saved.highlight then m.saved.highlight[1]:ClearAllPoints(); m.saved.highlight[1]:SetAllPoints(icon) end
        if m.saved.checked then m.saved.checked[1]:ClearAllPoints(); m.saved.checked[1]:SetAllPoints(icon) end
    end
    m.on = true
end

local function MiniOff(button)
    local m = mini[button]
    if not (m and m.on) then return end
    m.on = false
    m.bg:Hide(); m.pushed:Hide(); m.glow:Hide()
    local s = m.saved
    for _, f in ipairs(s.fades) do f[1]:SetAlpha(f[2]) end
    local icon = button.icon or button.Icon
    if icon and s.icon then PutPoints(icon, s.icon) end
    if button.cooldown and s.cooldown then PutPoints(button.cooldown, s.cooldown) end
    if s.highlight then PutPoints(s.highlight[1], s.highlight[2]) end
    if s.checked then PutPoints(s.checked[1], s.checked[2]) end
    m.saved = nil
end

-- One bar's buttons in the mini look, or back to the game's. Out of combat
-- only (XpieuiTweaks.lua's ApplyTweaks, which calls this, never runs in it).
function addon:ApplyMiniBar(bar, on)
    local buttons = type(bar.actionButtons) == "table" and bar.actionButtons or {}
    for _, button in ipairs(buttons) do
        if on then addon:SafeCall(MiniOn, button) else addon:SafeCall(MiniOff, button) end
    end
end

-- ---------------------------------------------------------------------------
-- Settings: the Action Bars tab
-- ---------------------------------------------------------------------------
local function Changed() addon:SettingsChanged() end

function addon:BuildActionBarsTab(page)
    page:Tab("Action Bars", { columns = 1 })
    page:Note("Action bars 2 and up (bar 1 stays as Edit Mode has it). How many buttons a bar has, their size and padding are Edit Mode's; the art and the look here follow them. A bar is turned on or off out of combat.")
    for _, entry in ipairs(addon.ACTION_BARS) do
        if _G[entry.name] then
            local function Cfg() return addon:ActionBarConfig(entry.name) end
            page:Header(("Action Bar %d"):format(entry.number))
            page:Checkbox({ label = "Show Bar", icon = "INV_Misc_Book_09",
                description = "The game's own setting (Options > Action Bars), set from here.",
                get = function() return GetBarShown(entry) end,
                set = function(value) SetBarShown(entry, value); C_Timer.After(0.1, Changed) end })
            page:Checkbox({ label = "Bar Art", icon = "INV_Misc_Gear_02",
                description = "Action bar 1's frame (not its gryphons) behind this bar: the border, a divider between buttons and bar 1's button slots. Horizontal bars only. Off with the Mini Menu Look.",
                get = function() return Cfg().art end,
                set = function(value) Cfg().art = value and true or false; Changed() end })
            page:Slider({ label = "Bar Art Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
                description = "How solid the bar art's border and dividers are.",
                get = function() return Cfg().artOpacity end,
                set = function(value) Cfg().artOpacity = value; Changed() end })
            page:Checkbox({ label = "Mini Menu Look", icon = "INV_Misc_Bag_08",
                description = "Each button drawn like the micro menu's buttons (bottom right): the micro button background, the icon inside it, no action button frame. Use Edit Mode's padding to pack them like the menu.",
                get = function() return Cfg().mini end,
                set = function(value) Cfg().mini = value and true or false; Changed() end })
        end
    end
end
