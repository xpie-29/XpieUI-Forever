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

-- The header's buttons: sizes so their drawn art comes out alike (Blizzard's
-- gear and close art have margins in them, RestedXP's guide-list icon fills
-- its box), centred on the row, the same gap apart.
local HEAD = { close = 28, closeX = 2, cog = 24, cogX = -24, select = 19, gap = -1 }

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
            close:SetSize(HEAD.close, HEAD.close)
            close:ClearAllPoints()
            close:SetPoint("RIGHT", gw.header, "RIGHT", HEAD.closeX, 0)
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
    -- The header row as the standard window's and Zygor's: the gold gear at
    -- the header bar's left end (27px, 4 in, 2 down), the guide's name after
    -- it, the guide list button then close at the right end; RestedXP's logo
    -- and class icon hidden. Off: RestedXP's own places (Core.lua's
    -- constructor).
    local select, logo, class, name = gw.guideSelectButton, gw.iconLogo, gw.classIcon, gw.guideName
    local GEAR, bar = ns.GEAR, panel and panel.headerFrame
    if cog then
        cog:ClearAllPoints()
        if on and bar then
            cog:SetPoint("LEFT", bar, "LEFT", GEAR.x, GEAR.y)
            cog:SetSize(GEAR.size, GEAR.size)
        else
            cog:SetPoint("RIGHT", gw.guideNameFrame, "RIGHT", -16, 0)
            cog:SetSize(27, 27)
        end
    end
    if select then
        select:ClearAllPoints()
        if on and close then
            select:SetPoint("RIGHT", close, "LEFT", HEAD.gap, 0)
            select:SetSize(HEAD.select, HEAD.select)
        elseif cog then
            select:SetPoint("RIGHT", cog, "LEFT", -7, 0)
            select:SetSize(27, 27)
        end
    end
    Shown(logo, not on)
    Shown(class, not on)
    if name then
        if on and bar then name:SetPoint("LEFT", bar, "LEFT", GEAR.x + GEAR.size + 5, 0)
        else name:SetPoint("LEFT", gw.guideNameFrame, "LEFT", 46, 0) end
    end
end

-- The current-step box ("Step 1") clear of our panel: RestedXP puts it 5 off
-- the window (RXP.v2:SetActiveStepsFrameAnchor), and our panel reaches its
-- padding past the window's edge. Moved out by the padding plus a gap.
local STEP_GAP = 1
local function PlaceStepBox()
    local rxp = RXP()
    local v2 = rxp and rxp.v2
    if not (v2 and ns.V2Style()) then return end
    local state = v2.state and v2.state.player and rxp.player and v2.state.player[rxp.player.name]
    local stepFrame = state and state.activeStepFrame
    local window = v2.GetGuideWindowAnchorFrame and v2:GetGuideWindowAnchorFrame()
    if not (stepFrame and window) then return end
    local layout = v2:GetTheme().layout
    local inset = layout and layout.activeStepFrameInset or {}
    local l, r = inset.left or 0, inset.right or 0
    -- just under the panel's edge (its V2 padding: the Panel tab's + 4)
    local pad = ((plugin.db.panel and plugin.db.panel.padding) or 6) + 4 + STEP_GAP
    stepFrame:ClearAllPoints()
    if rxp.settings.profile.anchorOrientation == "bottom" then
        stepFrame:SetPoint("TOPLEFT", window, "BOTTOMLEFT", l + 3, -pad)
        stepFrame:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -r - 3, -pad)
    else
        stepFrame:SetPoint("BOTTOMLEFT", window, "TOPLEFT", l, pad)
        stepFrame:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -r, pad)
    end
end
ns.PlaceStepBox = PlaceStepBox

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
    -- Our panel behind the whole window, its header bar over the guide name
    -- (no title on it: the guide's name is the title).
    panel = panel or core:CreatePanel()
    panel:Attach(gw.frame)
    panel:SetHeaderAnchor(gw.header)
    local style = CopyTable(plugin.db.panel or ns.PANEL_DEFAULTS)
    style.title = ""
    style.border = false                    -- no edge round the whole window (the list box has its own)
    style.padding = (style.padding or 6) + 4   -- 4 more room round the V2 window than the standard one
    panel:SetStyle(style)
    panel:SetActive(on)
    StyleButtons(gw, on)                    -- after the panel: the gear sits on its header bar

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
local v2Bar = {}             -- StyleBar's state for this bar
local function StyleScrollBar(scroll)
    local bar = scroll and scroll.scrollbar
    if not bar then return end
    local on = ns.V2Style()
    -- the standard window's scrollbar look (RestedXP.lua StyleBar: Zygor's
    -- scrollbar art in grey, or a plain grey thumb without Zygor)
    if bar.ThumbTexture then
        bar.ThumbTexture:SetDesaturated(false)
        bar.ThumbTexture:SetVertexColor(1, 1, 1, 1)
    end
    if ns.StyleBar then ns.StyleBar(bar, on, v2Bar) end
    if on and scroll.scrollbg then scroll.scrollbg:SetAlpha(0) elseif scroll.scrollbg then scroll.scrollbg:SetAlpha(1) end
end

-- The step numbers' shaded badges (each row's numberFrame): clear while the
-- style is on, the number kept. Done after RestedXP fills the list (SetRows)
-- or re-themes it.
local function ClearBadges(steps)
    local on = ns.V2Style()
    for _, item in pairs(steps and steps.items or {}) do
        local bg = item.numberFrame and item.numberFrame.rxpBackground
        if bg then bg:SetAlpha(on and 0 or 1) end
    end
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
    local steps = gw.guideSteps
    if steps then
        for _, method in ipairs({ "SetRows", "UpdateSubTheme" }) do
            if steps[method] then hooksecurefunc(steps, method, function(self) core:SafeCall(ClearBadges, self) end) end
        end
        ClearBadges(steps)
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
-- RestedXP's drop shadows (step rows, the step box, the small windows: the
-- dark edge round each): hidden while the style is on. Each row adds its
-- shadow again on every theme pass (RXP.ui.v2:AddFrameShadow), so it's
-- hidden each time; off, the next pass shows them again.
local shadowHooked = false
local function HookShadows(ui)
    if shadowHooked or not (ui and ui.AddFrameShadow) then return end
    shadowHooked = true
    hooksecurefunc(ui, "AddFrameShadow", function(_, frame)
        local shadow = frame and frame.rxpShadow
        if shadow then shadow:SetShown(not ns.V2Style()) end
    end)
end

local wasOn, stepHooked
function ns.ApplyV2()
    local rxp = RXP()
    if not (rxp and rxp.v2) then return end
    WrapTheme()
    local on = ns.V2Style()
    HookShadows(rxp.ui and rxp.ui.v2)
    if on then BuildTheme() end            -- the sliders feed its colours
    local gw = rxp.v2.state and rxp.v2.state.guideWindow
    if gw then
        HookWindow(gw)
        StyleWindow(gw)
    end
    -- the colours changed, or the style went on / off: RestedXP draws again
    if on or wasOn then Retheme() end
    -- the current-step box: ours each time RestedXP places it, its own back when off
    if not stepHooked and rxp.v2.SetActiveStepsFrameAnchor then
        stepHooked = true
        hooksecurefunc(rxp.v2, "SetActiveStepsFrameAnchor", function() core:SafeCall(PlaceStepBox) end)
    end
    if on then core:SafeCall(PlaceStepBox)
    elseif wasOn and rxp.v2.SetActiveStepsFrameAnchor then core:SafeCall(rxp.v2.SetActiveStepsFrameAnchor, rxp.v2) end
    wasOn = on
end
