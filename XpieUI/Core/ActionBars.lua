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

local BAR_DEFAULTS = { art = false, artOpacity = 100, mini = false, iconSize = 64, iconBlend = false, artPad = 0, scale = 100 }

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
local MICRO_OVERLAP = 5                 -- the micro menu's -5 padding
local INNER_RATIO = 1.22                -- the micro frame's dark middle: this much taller than wide
local HOVER_ALPHA = 0.35
local ICON_TRIM = 0.08                  -- spell icons' built-in border, cut off each edge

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

local function MiniOn(button, pitch, vertical, iconSize, iconBlend)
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
        if icon then m.saved.icon = Points(icon); m.saved.texCoord = { icon:GetTexCoord() }; m.saved.blend = icon:GetBlendMode() end
        if button.cooldown then m.saved.cooldown = Points(button.cooldown) end
        local hl = button.GetHighlightTexture and button:GetHighlightTexture()
        if hl then m.saved.highlight = { hl, Points(hl) } end
        local checked = button.GetCheckedTexture and button:GetCheckedTexture()
        if checked then m.saved.checked = { checked, Points(checked) } end
    end

    for _, f in ipairs(m.saved.fades) do f[1]:SetAlpha(0) end

    -- the micro button background, its own shape (32x40), sized so
    -- neighbours overlap as the micro menu packs them (-5 on 32): its
    -- width from the buttons' spacing (Edit Mode's size and padding), not
    -- the button's own width
    local w, h
    if pitch and pitch > 0 then
        if vertical then
            h = pitch * MICRO_H / (MICRO_H - MICRO_OVERLAP)
            w = h * MICRO_W / MICRO_H
        else
            w = pitch * MICRO_W / (MICRO_W - MICRO_OVERLAP)
            h = w * MICRO_H / MICRO_W
        end
    else
        w = button:GetWidth()
        h = w * MICRO_H / MICRO_W
    end
    for _, t in ipairs({ m.bg, m.pushed, m.glow }) do t:SetSize(w, h) end
    m.bg:Show()
    m.pushed:Hide()
    m.glow:Hide()

    -- the icon filling the background's inside as the micro menu's do: the
    -- micro shape (taller than wide), the square icon cut to it, without
    -- the action button's rounded mask
    if icon then
        -- the icon inside the frame's dark middle (taller than wide), Icon Size of its width
        local iw = w * (iconSize or 64) / 100
        local ih = math.min(h * 0.92, iw * INNER_RATIO)
        icon:ClearAllPoints()
        icon:SetPoint("CENTER")
        icon:SetSize(iw, ih)
        -- trim the icon art's own bevelled edge (its light top line) on
        -- every side, then cut what's left to the micro shape
        local lo, span = ICON_TRIM, 1 - 2 * ICON_TRIM
        local cut = span * (1 - iw / ih) / 2
        if cut > 0 then
            icon:SetTexCoord(lo + cut, 1 - lo - cut, lo, 1 - lo)
        else
            icon:SetTexCoord(lo, 1 - lo, lo - cut, 1 - lo + cut)
        end
        -- Blend Icons: added onto the frame's dark middle, so the icon's
        -- black shows the frame through and only the picture stays
        icon:SetBlendMode(iconBlend and "ADD" or (m.saved.blend or "BLEND"))
        if button.IconMask and icon.RemoveMaskTexture and not m.unmasked then
            icon:RemoveMaskTexture(button.IconMask)
            m.unmasked = true
        end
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
    if icon and s.texCoord then icon:SetTexCoord(unpack(s.texCoord)) end
    if icon and s.blend then icon:SetBlendMode(s.blend) end
    if icon and m.unmasked and button.IconMask and icon.AddMaskTexture then
        icon:AddMaskTexture(button.IconMask)
        m.unmasked = nil
    end
    if button.cooldown and s.cooldown then PutPoints(button.cooldown, s.cooldown) end
    if s.highlight then PutPoints(s.highlight[1], s.highlight[2]) end
    if s.checked then PutPoints(s.checked[1], s.checked[2]) end
    m.saved = nil
end

-- The micro menu's own panel behind a mini bar: its border (bar 1's frame
-- art) and dark background, at the micro menu's own offsets round its
-- buttons, scaled from its 40-high buttons to ours. Read off MicroMenu
-- (BorderArt, BackgroundArt) so it matches whatever the game draws there.
local PANEL_PARTS = { "BackgroundArt", "BorderArt" }
local PANEL_FALLBACK = {            -- MicroMenu 302x40 (measured): border 318x55, background 345x51
    BorderArt     = { atlas = "UI-HUD-ActionBar-Frame", l = -8, r = 8, t = 7.5, b = -7.5 },
    BackgroundArt = { atlas = "UI-HUD-ActionBar-IconFrame-Background", l = -21.5, r = 21.5, t = 5.5, b = -5.5 },
}
local panels = {}                   -- [bar] = { frame, BorderArt = tex, BackgroundArt = tex }

local function MicroPart(key)
    local menu = _G.MicroMenu
    local art = menu and menu[key]
    local fb = PANEL_FALLBACK[key]
    if not (art and art.GetAtlas) then return fb end
    local ml, mr, mt, mb = menu:GetLeft(), menu:GetRight(), menu:GetTop(), menu:GetBottom()
    local al, ar, at, ab = art:GetLeft(), art:GetRight(), art:GetTop(), art:GetBottom()
    local layer, sub = art:GetDrawLayer()
    local part = { atlas = art:GetAtlas() or fb.atlas, layer = layer, sub = sub }
    if ml and al then
        part.l, part.r, part.t, part.b = al - ml, ar - mr, at - mt, ab - mb
    else
        part.l, part.r, part.t, part.b = fb.l, fb.r, fb.t, fb.b
    end
    return part
end

local function MiniPanel(bar, shown, opacity, pad)
    local p = panels[bar]
    if not shown then
        if p then p.frame:Hide() end
        return
    end
    local first, last
    for _, button in ipairs(bar.actionButtons) do
        local m = mini[button]
        -- shown with art (an empty slot with Edit Mode's Always Show Buttons off is only faded)
        if m and m.on and button:IsShown() and button:GetAlpha() > 0.01 then
            first = first or m
            last = m
        end
    end
    if not first then
        if p then p.frame:Hide() end
        return
    end
    if not p then
        p = { frame = CreateFrame("Frame", nil, bar) }
        p.frame:EnableMouse(false)
        panels[bar] = p
    end
    p.frame:SetFrameLevel(math.max(0, bar:GetFrameLevel()))
    p.frame:SetAllPoints(bar)
    local k = first.bg:GetHeight() / MICRO_H          -- the micro menu's units to ours
    for i, key in ipairs(PANEL_PARTS) do
        -- both pieces on the border's rect (the background art is the dark
        -- inside it), out by Bar Art Padding
        local part, edge = MicroPart(key), MicroPart("BorderArt")
        local d = pad or 0
        local tex = p[key]
        if not tex then
            tex = p.frame:CreateTexture(nil, part.layer or "BACKGROUND", nil, part.sub or (i - 8))
            p[key] = tex
        end
        tex:SetAtlas(part.atlas)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", first.bg, "TOPLEFT", edge.l * k - d, edge.t * k + d)
        tex:SetPoint("BOTTOMRIGHT", last.bg, "BOTTOMRIGHT", edge.r * k + d, edge.b * k - d)
    end
    p.frame:SetAlpha((opacity or 100) / 100)
    p.frame:Show()
end

-- One bar's buttons in the mini look, or back to the game's. Out of combat
-- only (XpieuiTweaks.lua's ApplyTweaks, which calls this, never runs in it).
-- Scale: fine steps on top of Edit Mode's (whose Icon Size jumps 10%), on
-- the bar's buttons. Not on the bar: the game sets the side bars' scale
-- (MultiBarLeft, MultiBarRight) back to its own whenever a bar is shown or
-- hidden (EditModeManager:UpdateRightActionBarPositions), in combat too,
-- where ours can't be put back. Each button's own scale is kept to go back
-- to at 100, and taken again when the game sets it.
local scaling = false
local scaleHooked = {}

local function ScaleButtons(bar, scale)
    -- earlier versions scaled the bar: give it back its own
    if bar.xpieBaseScale then
        bar:SetScale(bar.xpieBaseScale)
        bar.xpieBaseScale = nil
    end
    local buttons = type(bar.actionButtons) == "table" and bar.actionButtons or {}
    scaling = true
    for _, button in ipairs(buttons) do
        if not scaleHooked[button] then
            scaleHooked[button] = true
            hooksecurefunc(button, "SetScale", function(self, value)
                if scaling then return end
                self.xpieBaseScale = nil      -- the game's new own scale
                if InCombatLockdown() then addon.applyPending = true
                else C_Timer.After(0, function() addon:ApplyAll() end) end
            end)
        end
        if scale ~= 100 or button.xpieBaseScale then
            if not button.xpieBaseScale then button.xpieBaseScale = button:GetScale() end
            button:SetScale(button.xpieBaseScale * scale / 100)
            if scale == 100 then button.xpieBaseScale = nil end
        end
    end
    scaling = false
end

function addon:ApplyMiniBar(bar, on, cfg)
    ScaleButtons(bar, cfg.scale or 100)

    local buttons = type(bar.actionButtons) == "table" and bar.actionButtons or {}
    -- the spacing between neighbours (Edit Mode's size and padding)
    local pitch, vertical
    if on then
        local ax, ay, bx, by
        for _, button in ipairs(buttons) do
            if button:IsShown() then
                local x, y = button:GetCenter()
                if x then
                    if not ax then ax, ay = x, y else bx, by = x, y; break end
                end
            end
        end
        if bx then
            local dx, dy = math.abs(bx - ax), math.abs(by - ay)
            vertical = dy > dx
            pitch = vertical and dy or dx
        end
    end
    for _, button in ipairs(buttons) do
        if on then addon:SafeCall(MiniOn, button, pitch, vertical, cfg.iconSize, cfg.iconBlend) else addon:SafeCall(MiniOff, button) end
    end
    addon:SafeCall(MiniPanel, bar, on and cfg.art, cfg.artOpacity, cfg.artPad)
end

-- What the micro menu's own frames draw (for the bar background behind
-- them): /xui microart lists each texture's atlas or file and size.
addon:RegisterCommand("microart", function()
    local seen = 0
    local function Dump(frame, depth, label)
        if not frame or depth > 3 then return end
        addon:Print(("%s%s %s %dx%d"):format(string.rep("  ", depth), label or (frame:GetName() or "frame"),
            frame:GetObjectType(), frame:GetWidth() or 0, frame:GetHeight() or 0))
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "Texture" and seen < 40 then
                seen = seen + 1
                local key
                for k, v in pairs(frame) do if v == region then key = k end end
                addon:Print(("%s  tex %s: %s %dx%d %s a%.2f"):format(string.rep("  ", depth), tostring(key or "-"),
                    tostring(region:GetAtlas() or region:GetTexture() or "?"), region:GetWidth() or 0, region:GetHeight() or 0,
                    region:IsShown() and "shown" or "hidden", region:GetAlpha() or 0))
            end
        end
        for _, child in ipairs({ frame:GetChildren() }) do
            local name = child:GetName() or ""
            if not name:find("MicroButton") then Dump(child, depth + 1) end
        end
    end
    Dump(_G.MicroMenuContainer, 0, "MicroMenuContainer")
    if _G.MicroMenu and _G.MicroMenu:GetParent() ~= _G.MicroMenuContainer then Dump(_G.MicroMenu, 0, "MicroMenu") end
end, "List the micro menu's background art (testing)")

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
                description = "The bar's background art. Normal look: action bar 1's frame (not its gryphons), with a divider between buttons and bar 1's button slots (horizontal bars only). Mini Menu Look: the micro menu's own panel (its dark background and bronze border) behind the row.",
                get = function() return Cfg().art end,
                set = function(value) Cfg().art = value and true or false; Changed() end })
            page:Slider({ label = "Bar Art Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
                description = "How solid the background art is.",
                get = function() return Cfg().artOpacity end,
                set = function(value) Cfg().artOpacity = value; Changed() end })
            page:Checkbox({ label = "Mini Menu Look", icon = "INV_Misc_Bag_08",
                description = "Each button drawn like the micro menu's buttons (bottom right): the micro button background, the icon inside it, no action button frame, packed like the menu whatever Edit Mode's padding. Bar Art puts the micro menu's panel behind them. Turn off Edit Mode's Always Show Buttons to hide empty slots, as the menu has none.",
                get = function() return Cfg().mini end,
                set = function(value) Cfg().mini = value and true or false; Changed() end })
            page:Slider({ label = "Icon Size", icon = "INV_Misc_Spyglass_02", min = 40, max = 100, step = 1, format = "%d%%",
                description = "Mini Menu Look: how wide the icon is, of the button's frame (it's cut a little taller than wide, like the frame's dark middle). Lower keeps the bronze edge clear.",
                get = function() return Cfg().iconSize end,
                set = function(value) Cfg().iconSize = value; Changed() end })
            page:Checkbox({ label = "Blend Icons", icon = "Spell_Holy_MagicalSentry",
                description = "Mini Menu Look: each icon's black background goes see-through, so only the picture shows on the button, like the micro menu's. The icons come out a little brighter and lighter.",
                get = function() return Cfg().iconBlend end,
                set = function(value) Cfg().iconBlend = value and true or false; Changed() end })
            page:Slider({ label = "Bar Art Padding", icon = "Trade_Engineering", min = -20, max = 20, step = 1, format = "%d",
                description = "Mini Menu Look: the panel's edge out (+) from or in (-) towards the buttons, from the micro menu's own margin. The arrows step 1.",
                get = function() return Cfg().artPad end,
                set = function(value) Cfg().artPad = value; Changed() end })
            page:Slider({ label = "Scale", icon = "Ability_Warrior_Charge", min = 50, max = 150, step = 1, format = "%d%%",
                description = "The whole bar, in 1% steps on top of Edit Mode's Icon Size (which jumps 10%). It grows from where Edit Mode anchors it; nudge it in Edit Mode after. Not in combat.",
                get = function() return Cfg().scale end,
                set = function(value) Cfg().scale = value; Changed() end })
        end
    end
end

