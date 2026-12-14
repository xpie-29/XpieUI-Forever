-- V2.lua  (XpieUI_RestedXP module)
-- RestedXP's V2 guide window in the same native style as its standard one
-- (RestedXP.lua), when the style is XpieUI and RestedXP's V2 window is on:
--   * an "XpieUI" colour theme: RestedXP's V2 draws everything (step rows,
--     the current-step box, checkboxes, tabs, map pins) from its theme, so
--     ours swaps the RXP blues for the Zygor step grey (#202020), gold
--     titles and checks, white text, the tooltip's grey edges. Given by
--     wrapping RXP.v2:GetTheme while the style is on (RestedXP isn't secure
--     code); RestedXP's own theme choice is untouched.
--   * the guide window's own backgrounds, borders and shadows off, and ours
--     behind it: the native panel with its gold header bar over the guide's
--     name (the module's Panel tab), the step list in a tooltip-style box
--     (List Background / List Border).
--   * the header's settings cog as Blizzard's gold gear, its close button as
--     Blizzard's red close button, the guide's name in gold.
--
-- RestedXP internals used (checked against RXPGuides v4.11.43, UI/V2/Core.lua,
-- Themes.lua): RXP.v2:IsEnabled(), :GetTheme(), .state.guideWindow (the
-- AceGUI "RXPV2GuideWindow" widget: .frame, .upperFrame, .header, .banner,
-- .guideNameFrame, .guideName, .settingsButton, .guideSelectButton,
-- .closebutton, .guideStepsFrame, .footer, .footerBackground; its
-- UpdateSubTheme re-themes it), :UpdateGuideWindow(), :UpdateActiveStepTheme();
-- RXP.ui.v2:SetFrameBackdropShown(frame, shown) (background, border, shadow);
-- theme tables as 'RXP Blue V2' (backgroundColors, borderColors, textColor,
-- headerTexture, guideWindow, mapPins).

local _, ns = ...
local core = ns.core
local plugin = ns.plugin

local GOLD = { 1, 0.82, 0, 1 }
local CLOSE = {
    normal = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up",
    pushed = "Interface\\Buttons\\UI-Panel-MinimizeButton-Down",
    lit    = "Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight",
}

local function RXP() return ns.RXP() end
local function V2On() return ns.V2() end

-- The style is on for the V2 window.
function ns.V2Style()
    return core:IsPluginRunning(plugin) and plugin.db and plugin.db.style == "xpieui" and V2On() or false
end

-- ---------------------------------------------------------------------------
-- The theme
-- ---------------------------------------------------------------------------
local theme              -- ours, built from RestedXP's 'RXP Blue V2'
local function StepColor(alpha)
    local c = ns.STEP_COLOR
    return { c[1], c[2], c[3], alpha }
end

local function BuildTheme()
    local rxp = RXP()
    local base = rxp and rxp.v2 and rxp.v2.themes and rxp.v2.themes["RXP Blue V2"]
    if not base then return nil end
    local t = theme or CopyTable(base)
    t.name, t.displayName, t.author = "XpieUI", "XpieUI", "XpieUI"
    local step = (plugin.db.stepAlpha or 50) / 100
    local border = (plugin.db.listBorder or 100) / 100
    t.backgroundColors = {
        common = StepColor(step),                       -- step rows, the current-step box
        guideName = { 0, 0, 0, 0 },                     -- our header bar instead
        guideWindow = { 0, 0, 0, 0 },                   -- our panel instead
        scrollbar = { 0, 0, 0, 0 },
        guideSelector = StepColor(1),
        inactivePartyTab = { 0.08, 0.08, 0.08, 1 },
        activeStepCheckbox = { 0, 0, 0, 0.6 },
        activeStepCheckboxChecked = GOLD,
    }
    t.borderColors = {
        common = { 0.5, 0.5, 0.5, border },             -- the tooltip's grey edge
        commonEdge = { 0.5, 0.5, 0.5, 0 },              -- the step rows' (and their number badges') edges: none
        inactivePartyTab = { 0.3, 0.3, 0.3, 1 },
        activeStepCheckboxChecked = GOLD,
    }
    t.textColor = {
        common = { 1, 1, 1, 1 },
        title = GOLD,
        inactivePartyTab = { 0.6, 0.6, 0.6, 1 },
    }
    t.mapPins = { 0.08, 0.08, 0.08, 0.95 }
    theme = t
    return t
end

local wrapped = false
local function WrapTheme()
    local rxp = RXP()
    local v2 = rxp and rxp.v2
    if wrapped or not (v2 and type(v2.GetTheme) == "function") then return end
    wrapped = true
    local getTheme = v2.GetTheme
    v2.GetTheme = function(self, ...)
        if ns.V2Style() and (theme or BuildTheme()) then return theme end
        return getTheme(self, ...)
    end
end

-- RestedXP drawing its V2 windows again with the theme it now gets.
local function Retheme()
    local rxp = RXP()
    local v2 = rxp and rxp.v2
    if not (v2 and v2.state and v2.state.guideWindow) then return end
    if v2.UpdateGuideWindow then core:SafeCall(v2.UpdateGuideWindow, v2) end
    local gw = v2.state.guideWindow
    if gw.UpdateTheme then core:SafeCall(gw.UpdateTheme, gw, {}) end
    if v2.UpdateActiveStepTheme then core:SafeCall(v2.UpdateActiveStepTheme, v2) end
end

-- ---------------------------------------------------------------------------
-- The guide window
-- ---------------------------------------------------------------------------
local panel, listBox
local saved = {}           -- what we changed on RestedXP's frames, to put back

local function Shown(region, shown) if region then region:SetAlpha(shown and 1 or 0) end end

local function StyleButtons(gw, on)
    local cog, close = gw.settingsButton, gw.closebutton
    local GEAR = ns.GEAR
    if cog and cog.SetNormalAtlas and GEAR then
        if on then
            cog:SetNormalAtlas(GEAR.normal)
            cog:SetPushedAtlas(GEAR.pushed)
            cog:SetHighlightAtlas(GEAR.hover)
        end
        -- off: RestedXP's own art comes back with its next theme update
    end
    if close and not close.xpieToggle then
        -- RestedXP gave it its toggle when the window was built; this looks
        -- the toggle up when clicked, so the Closing Hides The Window
        -- option (RestedXP.lua) applies to it too.
        close.xpieToggle = true
        close:SetScript("OnClick", function(...)
            local rxp = RXP()
            local toggle = rxp and rxp.settings and rxp.settings.ToggleActive
            if toggle then return toggle(...) end
        end)
    end
    if close then
        if on then
            if not saved.close then
                local function Tex(t) return t and t:GetTexture() end
                saved.close = { size = { close:GetSize() }, normal = Tex(close:GetNormalTexture()),
                    pushed = Tex(close:GetPushedTexture()), lit = Tex(close:GetHighlightTexture()) }
            end
            close:SetNormalTexture(CLOSE.normal)
            close:SetPushedTexture(CLOSE.pushed)
            close:SetHighlightTexture(CLOSE.lit, "ADD")
            close:SetSize(32, 32)
            close:ClearAllPoints()
            close:SetPoint("RIGHT", gw.header, "RIGHT", 6, 0)
        elseif saved.close then
            if saved.close.normal then close:SetNormalTexture(saved.close.normal) end
            if saved.close.pushed then close:SetPushedTexture(saved.close.pushed) end
            if saved.close.lit then close:SetHighlightTexture(saved.close.lit, "ADD") end
            close:SetSize(unpack(saved.close.size))
            close:ClearAllPoints()
            close:SetPoint("TOPRIGHT", gw.upperFrame.rxpShadow or gw.upperFrame, "TOPRIGHT", 8, 4)
            saved.close = nil
        end
    end
    -- the cog and guide button sit left of the close button
    if cog and on then
        cog:ClearAllPoints()
        cog:SetPoint("RIGHT", gw.guideNameFrame, "RIGHT", -26, 0)
    elseif cog then
        cog:ClearAllPoints()
        cog:SetPoint("RIGHT", gw.guideNameFrame, "RIGHT", -16, 0)
    end
end

local function StyleWindow(gw)
    local rxp = RXP()
    local ui = rxp and rxp.ui and rxp.ui.v2
    local on = ns.V2Style()
    if ui and ui.SetFrameBackdropShown then
        for _, f in ipairs({ gw.upperFrame, gw.guideStepsFrame, gw.guideNameFrame }) do
            if f then ui:SetFrameBackdropShown(f, not on) end
        end
    end
    Shown(gw.banner, not on)
    Shown(gw.footerBackground, not on)
    Shown(gw.footer, not on)                -- the "RestedXP Guides v..." line
    -- the list down into the footer's room (RestedXP leaves 16 for it)
    local list = gw.guideSteps and gw.guideSteps.frame
    if list and gw.guideStepsFrame then
        list:SetPoint("BOTTOMRIGHT", gw.guideStepsFrame, "BOTTOMRIGHT", -2, on and 2 or 16)
    end
    if on and gw.guideName then gw.guideName:SetTextColor(unpack(GOLD)) end
    StyleButtons(gw, on)

    -- Our panel behind the whole window, its header bar over the guide name
    -- (no title on it: the guide's name is the title).
    panel = panel or core:CreatePanel()
    panel:Attach(gw.frame)
    panel:SetHeaderAnchor(gw.header)
    local style = CopyTable(plugin.db.panel or ns.PANEL_DEFAULTS)
    style.title = ""
    panel:SetStyle(style)
    panel:SetActive(on)

    if gw.guideStepsFrame then
        listBox = listBox or core:CreatePanel()
        listBox:Attach(gw.guideStepsFrame)
        listBox:SetLevelOffset(1)
        listBox:SetStyle(ns.ListStyle())
        listBox:SetActive(on and gw.guideStepsFrame:IsShown())
    end
end

-- The step list's scrollbar (RestedXP's blue V2 art): greyed, as the
-- standard window's (#666666), its track clear.
local SCROLL_GREY = 0x66 / 255
local function StyleScrollBar(scroll)
    local bar = scroll and scroll.scrollbar
    if not bar then return end
    local on = ns.V2Style()
    local parts = { bar.ThumbTexture, bar.ScrollUpButton and bar.ScrollUpButton.Normal,
                    bar.ScrollDownButton and bar.ScrollDownButton.Normal }
    for _, t in ipairs(parts) do
        if on then
            t:SetDesaturated(true)
            t:SetVertexColor(SCROLL_GREY, SCROLL_GREY, SCROLL_GREY, 1)
        end
        -- off: RestedXP's own UpdateSubTheme puts its colours back
    end
    if on and scroll.scrollbg then scroll.scrollbg:SetAlpha(0) elseif scroll.scrollbg then scroll.scrollbg:SetAlpha(1) end
end

local hookedWindow
local function HookWindow(gw)
    if hookedWindow == gw then return end
    hookedWindow = gw
    if gw.UpdateSubTheme then
        hooksecurefunc(gw, "UpdateSubTheme", function(self) core:SafeCall(StyleWindow, self) end)
    end
    -- the guide's name, gold each time RestedXP sets it
    if gw.SetTitle then
        hooksecurefunc(gw, "SetTitle", function(self)
            if ns.V2Style() and self.guideName then self.guideName:SetTextColor(unpack(GOLD)) end
        end)
    end
    local scroll = gw.guideSteps and gw.guideSteps.scroll
    if scroll and scroll.UpdateSubTheme then
        hooksecurefunc(scroll, "UpdateSubTheme", function(self) core:SafeCall(StyleScrollBar, self) end)
        StyleScrollBar(scroll)
    end
    if gw.guideStepsFrame then
        gw.guideStepsFrame:HookScript("OnShow", function() if listBox then listBox:SetActive(ns.V2Style()) end end)
        gw.guideStepsFrame:HookScript("OnHide", function() if listBox then listBox:SetActive(false) end end)
    end
end

-- ---------------------------------------------------------------------------
local wasOn
function ns.ApplyV2()
    local rxp = RXP()
    if not (rxp and rxp.v2) then return end
    WrapTheme()
    local on = ns.V2Style()
    if on then BuildTheme() end            -- the sliders feed its colours
    local gw = rxp.v2.state and rxp.v2.state.guideWindow
    if gw then
        HookWindow(gw)
        StyleWindow(gw)
    end
    -- the colours changed, or the style went on / off: RestedXP draws again
    if on or wasOn then Retheme() end
    wasOn = on
end
