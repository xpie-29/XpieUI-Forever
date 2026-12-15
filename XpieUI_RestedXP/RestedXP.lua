-- RestedXP.lua  (XpieUI_RestedXP module)
-- RestedXP Guides (RXPGuides) in the native WoW Forever style. Style "xpieui"
-- (default):
--   * RestedXP's own backgrounds and borders transparent; its banner art,
--     logo, class icon and resize grip hidden (the grip still works)
--   * a native background panel behind the whole window (Core/AddonPanels.lua),
--     its gold header bar on top titled "RestedXP"
--   * the guide-name bar as a tracker section header (the art behind
--     "Quests"): the name on one line, left, in gold, the bar moved up so it
--     no longer overlaps the top of the step list (RestedXP hid that overlap
--     under its banner art)
--   * the step list in a tooltip-style box, with its own background and
--     border opacity; its rows tinted at the Step Box Opacity
--   * each current step: its "Step N" label on the same section-header art,
--     and a box behind the step's text only
--   * the step list's scrollbar like the Zygor module's (Zygor's own
--     Starlight scrollbar art, read from Zygor's folder when Zygor is
--     installed; a flat grey thumb otherwise)
--   * every fill in Zygor's Starlight step colour, #202020
-- Style "original" leaves RestedXP's look alone (restored live).
-- RestedXP's text already uses Blizzard's font (its themes take GameFontNormal's).
--
-- RestedXP's two layouts ("Anchor" in its settings, and it flips by itself
-- near the screen edge): the current steps (CurrentStepFrame) sit either
--   top     above the guide-name bar, above RXPFrame itself
--   bottom  below RXPFrame (under the footer)
-- so the panel attaches to our own span frame, re-anchored to cover the
-- guide-name bar, step list and current steps whenever RestedXP moves them.
--
-- RestedXP internals used (checked against RXPGuides v4.11.40):
--   _G.RXP                      RestedXP's addon table ("debug purposes", set at load)
--   RXP.RXPFrame (global RXPFrame, GuideWindow.lua), the v1 guide window:
--     .BottomFrame / .GuideName / .Footer   BackdropTemplate frames
--     .GuideName.bg / .icon / .classIcon / .text, .Footer.bg / .icon (grip)
--     .ScrollFrame.ScrollBar (UIPanelScrollFrameTemplate)
--     .CurrentStepFrame.framePool[i] (+ .number, .number.text)   current steps
--     .ScrollChild.framePool[i] (.bottom = true)                  the step list
--   RXPFrame:UpdateSubTheme()   re-themes the window (backdrops, banner, logo)
--   RXPFrame.UpdateScrollBar()  re-textures the scrollbar
--   RXP.SetStep / RXP:LoadGuide build or re-colour the step frames (pooled)
--   RXP.colors (the active theme): background, bottomFrameBG, bottomFrameHighlight
--   RXP.v2:IsEnabled()          RestedXP's beta "V2" window: not styled
-- RestedXP builds the v1 window when its files load and themes it on its own
-- ADDON_LOADED. None of these frames is secure, so styling is safe in combat.
--
-- Load order: "RXPGuides" loads first (OptionalDeps and alphabetical), so
-- OnTargetLoaded runs at this module's ADDON_LOADED, with the window built.

local addonName, ns = ...
local core = XpieUI

local TARGET = "RXPGuides"

-- Zygor's Starlight style (the Zygor default): step colour, scrollbar art.
local STEP_COLOR  = { 0x20 / 255, 0x20 / 255, 0x20 / 255 }   -- #202020
local HOVER_COLOR = { 0x40 / 255, 0x40 / 255, 0x40 / 255 }   -- a list row under the mouse
local SCROLL_COLOR = { 0x66 / 255, 0x66 / 255, 0x66 / 255 }  -- #666666
local ZYGOR = "ZygorGuidesViewerForever"
local ZYGOR_ART = "Interface\\AddOns\\" .. ZYGOR .. "\\Skins\\Default\\Starlight\\"

local SECTION_HEADER_ATLAS = "UI-QuestTracker-Secondary-Objective-Header"

-- RestedXP's panel defaults: the core's, titled "RestedXP".
local PANEL_DEFAULTS = CopyTable(core.PANEL_DEFAULTS)
PANEL_DEFAULTS.title = "RestedXP"

local plugin = core:RegisterPlugin("restedxp", {
    module      = addonName,
    title       = "RestedXP Guides",
    description = "RestedXP's guide window in Blizzard's native style: native panel, tooltip-style step list, section headers, Zygor-style scrollbar, gold arrow and native Active Targets and Active Items windows.",
    addon       = TARGET,
    defaults = {
        -- "xpieui": native style. "original": leave RestedXP's look alone.
        style       = "xpieui",
        stepAlpha   = 50,    -- step boxes and list rows, %
        listOpacity = 80,    -- step list box background, %
        listBorder  = 100,   -- step list box border, %
        goldArrow   = true,  -- gold waypoint arrow (XpieUI style)
        keepOpen    = true,  -- closing the guide hides its window instead (Shortest Path keeps following)
        panel       = PANEL_DEFAULTS,   -- deep-copied into the saved settings
    },
})

local function RXP()
    return _G.RXP
end

local function V2()
    local rxp = RXP()
    return rxp and rxp.v2 and rxp.v2.IsEnabled and rxp.v2:IsEnabled() and true or false
end

local function Window()
    local rxp = RXP()
    return rxp and rxp.RXPFrame or _G.RXPFrame
end

local function XpieStyle()
    return plugin.db and plugin.db.style == "xpieui" and Window() ~= nil and not V2()
end

local function StepAlpha()
    return (plugin.db.stepAlpha or 50) / 100
end

local function SectionArtInfo()
    return C_Texture.GetAtlasInfo(SECTION_HEADER_ATLAS)
end

-- Section-header art spanning `region`, centred on it vertically. The atlas is
-- wider than the tracker's 260px header frame; the extra overhangs both ends,
-- as in the tracker. nil when the art is missing in this client.
local function CreateSectionArt(owner, region, sublevel, height)
    local info = SectionArtInfo()
    if not info then return nil end
    local art = owner:CreateTexture(nil, "BACKGROUND", nil, sublevel or 1)
    art:SetAtlas(SECTION_HEADER_ATLAS, false)
    local overhang = info.width and math.max(0, (info.width - 260) / 2) or 0
    art:SetPoint("LEFT", region, "LEFT", -overhang, 0)
    art:SetPoint("RIGHT", region, "RIGHT", overhang, 0)
    art:SetHeight(height or info.height or 26)
    return art
end

local function SameColor(r, g, b, color)
    return color and r and math.abs(r - color[1]) < 0.01 and math.abs(g - color[2]) < 0.01
        and math.abs(b - color[3]) < 0.01
end

-- ---------------------------------------------------------------------------
-- Backdrops. Each frame's own SetBackdropColor / SetBackdropBorderColor is
-- post-hooked, so RestedXP's re-colouring keeps ours:
--   "window"   BottomFrame, GuideName, Footer   transparent
--   "current"  current step frames and labels  transparent (we draw the box)
--   "row"      step list rows                  #202020 at Step Box Opacity,
--                                              lighter while RestedXP shows
--                                              its hover highlight
-- Borders always transparent.
-- ---------------------------------------------------------------------------
local clearing = false     -- re-entrancy guard for the setter post-hooks
local kinds = {}           -- [frame] = "window" | "current" | "row"

local function SetFill(f, hover)
    clearing = true
    if kinds[f] == "row" then
        local c = hover and HOVER_COLOR or STEP_COLOR
        f:SetBackdropColor(c[1], c[2], c[3], StepAlpha())
    else
        local r, g, b = f:GetBackdropColor()
        if r then f:SetBackdropColor(r, g, b, 0) end
    end
    clearing = false
end

local function ClearBorder(f)
    clearing = true
    local r, g, b = f:GetBackdropBorderColor()
    if r then f:SetBackdropBorderColor(r, g, b, 0) end
    clearing = false
end

-- RestedXP just set this colour: hover is when it matches its highlight.
local function OnSetColor(f, r, g, b)
    if clearing or not XpieStyle() then return end
    local rxp = RXP()
    SetFill(f, kinds[f] == "row" and SameColor(r, g, b, rxp and rxp.colors and rxp.colors.bottomFrameHighlight))
    ClearBorder(f)
end

local function OnSetBorder(f)
    if clearing or not XpieStyle() then return end
    ClearBorder(f)
end

local function Track(f, kind)
    if not (f and f.SetBackdropColor) then return end
    if not kinds[f] then
        hooksecurefunc(f, "SetBackdropColor", OnSetColor)
        hooksecurefunc(f, "SetBackdropBorderColor", OnSetBorder)
    end
    kinds[f] = kind
end

local function Restyle(f)
    if not f.GetBackdropColor then return end
    SetFill(f, kinds[f] == "row" and f:IsMouseOver() and f:IsVisible())
    ClearBorder(f)
end

-- ---------------------------------------------------------------------------
-- Current steps: a "Step N" row like the guide-name bar (14px, the 9pt
-- label on section-header art squeezed to 18px, 8px in), then a #202020 box
-- behind the step's text only. The row is the top STEP_ROW_HEIGHT px of the
-- step frame; RestedXP's label frame (7px in, 5px above the step) stays put
-- with its backdrop cleared, its text moved onto our row. When a step shows
-- no label the row is hidden and the box starts at the frame's top.
-- RestedXP's own text layout, put back for Original: CENTER on the label
-- frame at (2, 1), centred; its font is remembered when we change the size.
-- ---------------------------------------------------------------------------
local STEP_ROW_HEIGHT = 14
local STEP_ART_HEIGHT = 18
local STEP_FONT_SIZE  = 9
local STEP_INSET      = 8

local function DecorateStep(stepframe)
    if stepframe.xui then return stepframe.xui end
    local number = stepframe.number
    if not number then return nil end
    local x = {}
    x.row = CreateFrame("Frame", nil, stepframe)
    x.row:SetFrameLevel(stepframe:GetFrameLevel())
    x.row:EnableMouse(false)
    x.row:SetPoint("TOPLEFT", stepframe, "TOPLEFT")
    x.row:SetPoint("TOPRIGHT", stepframe, "TOPRIGHT")
    x.row:SetHeight(STEP_ROW_HEIGHT)
    x.art = CreateSectionArt(x.row, x.row, 1, STEP_ART_HEIGHT)
    x.box = stepframe:CreateTexture(nil, "BACKGROUND", nil, -1)
    stepframe.xui = x
    return x
end

-- The label text: on our row at 9pt (XpieUI), or back on RestedXP's label.
local function LayOutLabel(x, number, xpie)
    local text = number.text
    if not text then return end
    local path, size, flags = text:GetFont()
    if xpie then
        if path and size and math.abs(size - STEP_FONT_SIZE) > 0.01 then
            x.font = { path, size, flags }
            text:SetFont(path, STEP_FONT_SIZE, flags or "")
        end
        if not x.moved then
            x.moved = true
            text:ClearAllPoints()
            text:SetPoint("LEFT", x.row, "LEFT", STEP_INSET, 0)
            text:SetJustifyH("LEFT")
        end
        text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
    else
        if x.font and path then
            text:SetFont(x.font[1], x.font[2], x.font[3] or "")
            x.font = nil
        end
        if x.moved then
            x.moved = false
            text:ClearAllPoints()
            text:SetPoint("CENTER", number, 2, 1)
            text:SetJustifyH("CENTER")
        end
        local rxp = RXP()
        local color = rxp and rxp.activeTheme and rxp.activeTheme.textColor
        if color then text:SetTextColor(unpack(color)) end
    end
end

local function ApplyStep(stepframe)
    local x = DecorateStep(stepframe)
    if not x then return end
    local number = stepframe.number
    local xpie = XpieStyle()
    -- RestedXP hides the label (alpha 0) on sticky steps without a title;
    -- its relayout (UpdateText) still writes "Step N" into it. In our style
    -- every step on screen gets its label: shown whenever the step is
    -- (frame alpha > 0) and the label has text. Original keeps RestedXP's.
    if xpie then
        local label = number.text and number.text:GetText()
        local want = (label and label ~= "" and stepframe:GetAlpha() > 0) and 1 or 0
        if number:GetAlpha() ~= want then number:SetAlpha(want) end
    elseif stepframe.xuiLabel then
        local step = stepframe.step
        local title = step and (step.sticky and (step.title or "") or "Step") or ""
        number:SetAlpha(title ~= "" and 1 or 0)
    end
    stepframe.xuiLabel = xpie
    local labelShown = number:GetAlpha() > 0
    x.row:SetShown(xpie and labelShown)
    x.box:SetShown(xpie)
    if xpie then
        x.box:ClearAllPoints()
        if labelShown then
            x.box:SetPoint("TOPLEFT", x.row, "BOTTOMLEFT")
        else
            x.box:SetPoint("TOPLEFT", stepframe, "TOPLEFT")
        end
        x.box:SetPoint("BOTTOMRIGHT", stepframe, "BOTTOMRIGHT")
        x.box:SetColorTexture(STEP_COLOR[1], STEP_COLOR[2], STEP_COLOR[3], StepAlpha())
    end
    LayOutLabel(x, number, xpie)
end

-- ---------------------------------------------------------------------------
-- Room for the label row: the step's text moves down LABEL_GAP px (the
-- row's height) and the step grows to match (and the current-steps frame by
-- the sum, so the panel still fits).
-- RestedXP lays the text out again on every step change and progress update
-- (CurrentStepFrame.UpdateText, post-hooked); we only add to the values it
-- last wrote. A value differing from the one we wrote means RestedXP wrote
-- it again, so it becomes the new base: running this twice never adds twice.
-- ---------------------------------------------------------------------------
local LABEL_GAP = STEP_ROW_HEIGHT

local function Rebase(x, key, current)
    if x[key .. "Set"] == nil or math.abs(current - x[key .. "Set"]) > 0.01 then
        x[key .. "Base"] = current
    end
    return x[key .. "Base"]
end

local function ShiftStep(stepframe, extra)
    local x = stepframe.xui
    if not x then return 0 end
    local first = stepframe.elements and stepframe.elements[1]
    if first then
        -- RestedXP pins the first line's TOPLEFT and TOPRIGHT to the frame.
        local points = {}
        for i = 1, first:GetNumPoints() do points[i] = { first:GetPoint(i) } end
        for i, p in ipairs(points) do
            if p[2] == stepframe then
                local base = Rebase(x, "y" .. i, p[5] or 0)
                local want = base - extra
                if math.abs((p[5] or 0) - want) > 0.01 then first:SetPoint(p[1], p[2], p[3], p[4], want) end
                x["y" .. i .. "Set"] = want
            end
        end
    end
    local base = Rebase(x, "h", stepframe:GetHeight())
    local want = base + extra
    if math.abs(stepframe:GetHeight() - want) > 0.01 then stepframe:SetHeight(want) end
    x.hSet = want
    return extra
end

local function ShiftSteps(window)
    local current = window.CurrentStepFrame
    local pool = current and current.framePool
    if not pool then return end
    local xpie, total = XpieStyle(), 0
    for _, stepframe in pairs(pool) do
        local number = stepframe.number
        local tip = stepframe.step and stepframe.step.tip
        local on = xpie and number and number:GetAlpha() > 0 and not tip
        local added = ShiftStep(stepframe, on and LABEL_GAP or 0)
        if stepframe:IsShown() and not tip then total = total + added end
    end
    current.xui = current.xui or {}
    local base = Rebase(current.xui, "h", current:GetHeight())
    local want = base > 0 and base + total or base
    if math.abs(current:GetHeight() - want) > 0.01 then current:SetHeight(want) end
    current.xui.hSet = want
end

-- Every frame we style, hooked once; new pooled step frames picked up.
local function TrackFrames()
    local window = Window()
    if not window then return end
    Track(window.BottomFrame, "window")
    Track(window.GuideName, "window")
    Track(window.Footer, "window")
    local current = window.CurrentStepFrame and window.CurrentStepFrame.framePool
    if current then
        for _, stepframe in pairs(current) do
            Track(stepframe, "current")
            Track(stepframe.number, "current")
        end
    end
    local list = window.ScrollChild and window.ScrollChild.framePool
    if list then
        for _, row in pairs(list) do Track(row, "row") end
    end
end

-- Everything we track, ours (XpieUI) or RestedXP's (Original).
local stripped = false
local function ApplySteps()
    TrackFrames()
    local window = Window()
    local current = window and window.CurrentStepFrame and window.CurrentStepFrame.framePool
    if XpieStyle() then
        for f in pairs(kinds) do Restyle(f) end
        stripped = true
    elseif stripped then
        -- Original style: RestedXP's own colours, at their own alpha.
        stripped = false
        if window and window.UpdateSubTheme and not V2() then window:UpdateSubTheme() end
        local rxp = RXP()
        local colors = rxp and rxp.colors
        for f, kind in pairs(kinds) do
            if colors and kind ~= "window" then
                local color = kind == "row" and colors.bottomFrameBG or colors.background
                if color then f:SetBackdropColor(unpack(color)) end
            end
            f:SetBackdropBorderColor(1, 1, 1, 1)
        end
    end
    if current then
        for _, stepframe in pairs(current) do ApplyStep(stepframe) end
        ShiftSteps(window)
    end
end

-- ---------------------------------------------------------------------------
-- Guide-name bar as a tracker section header. RestedXP sets the bar's images
-- but never their alpha, so hiding by alpha sticks; it sets the bar's anchors,
-- height and text anchors once, at load (GuideWindow.lua), so ours stick too.
-- Its own values, put back for the Original style:
--   GuideName  BOTTOMLEFT/BOTTOMRIGHT on BottomFrame's top, y -9; height 35
--   text       LEFT 29 / RIGHT 0 on the bar, centred, wrapping
-- RestedXP writes the name as "<guide>\n<subgroup>"; we show it on one line.
-- ---------------------------------------------------------------------------
local NAME_HEIGHT    = 14  -- our bar: just the 9pt name, close under the header
local NAME_ART_HEIGHT = 18 -- the section art squeezed to suit a 9pt line
local NAME_FONT_SIZE = 9   -- RestedXP's is 11 (or its font-size setting + 2)
local NAME_INSET     = 8   -- text inset, like the tracker's "Quests"
local RXP_NAME_Y, RXP_NAME_HEIGHT, RXP_TEXT_LEFT = -9, 35, 29

local nameLayout = false   -- our layout is applied
local rawName              -- the name as RestedXP last wrote it
local rxpFont              -- { path, size, flags } as RestedXP last set it
local settingName = false  -- re-entrancy guard for the SetText / SetFont post-hooks
local nameArt

local function ShowName(text)
    if not rawName then return end
    settingName = true
    if XpieStyle() then
        text:SetText((rawName:gsub("%s*\n%s*", " - ")))
    else
        text:SetText(rawName)
    end
    settingName = false
end

-- RestedXP sets this font in several places (load, its font-size setting,
-- custom themes); ours keeps its face and flags at NAME_FONT_SIZE.
local function ShowNameFont(text)
    if not (rxpFont and rxpFont[1]) then return end
    settingName = true
    if XpieStyle() then
        text:SetFont(rxpFont[1], NAME_FONT_SIZE, rxpFont[3] or "")
    else
        text:SetFont(rxpFont[1], rxpFont[2] or 11, rxpFont[3] or "")
    end
    settingName = false
end

local function HookNameText(text)
    if text.xuiHooked then return end
    text.xuiHooked = true
    rawName = text:GetText()
    rxpFont = { text:GetFont() }
    hooksecurefunc(text, "SetText", function(self, value)
        if settingName then return end
        rawName = value
        if XpieStyle() then ShowName(self) end
    end)
    hooksecurefunc(text, "SetFont", function(self, path, size, flags)
        if settingName then return end
        rxpFont = { path, size, flags }
        if XpieStyle() then ShowNameFont(self) end
    end)
    hooksecurefunc(text, "SetFontObject", function(self)
        if settingName then return end
        rxpFont = { self:GetFont() }
        if XpieStyle() then ShowNameFont(self) end
    end)
end

local function ApplyNameBar()
    local window = Window()
    local name, list = window and window.GuideName, window and window.BottomFrame
    if not (name and list) then return end
    local text = name.text
    local xpie = XpieStyle()

    if xpie and not nameLayout then
        nameLayout = true
        name:ClearAllPoints()
        name:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, 0)
        name:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", 0, 0)
        name:SetHeight(NAME_HEIGHT)
        if text then
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
        end
    elseif not xpie and nameLayout then
        nameLayout = false
        name:ClearAllPoints()
        name:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, RXP_NAME_Y)
        name:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", 0, RXP_NAME_Y)
        name:SetHeight(RXP_NAME_HEIGHT)
        if text then
            text:ClearAllPoints()
            text:SetPoint("LEFT", name, RXP_TEXT_LEFT, 0)
            text:SetPoint("RIGHT", name, 0, 0)
            text:SetJustifyH("CENTER")
            text:SetWordWrap(true)
        end
    end

    -- The row you see runs from the panel's header bar down to the list: the
    -- bar plus the panel's padding (the header sits `padding` above the bar,
    -- see AddonPanels.lua ApplyAnchors). The name is centred in that, so it moves
    -- up half the padding; re-done every time, as padding is a setting.
    if xpie and text then
        local pad = plugin.db.panel and plugin.db.panel.padding or 0
        text:ClearAllPoints()
        text:SetPoint("LEFT", name, NAME_INSET, pad / 2)
        text:SetPoint("RIGHT", name, -NAME_INSET, pad / 2)
    end

    nameArt = nameArt or CreateSectionArt(name, name, 1, NAME_ART_HEIGHT)
    if nameArt then nameArt:SetShown(xpie) end
    local alpha = xpie and 0 or 1
    if name.bg then name.bg:SetAlpha(alpha) end
    if name.icon then name.icon:SetAlpha(alpha) end
    if name.classIcon then name.classIcon:SetAlpha(alpha) end
    local footer = window.Footer
    if footer and footer.bg then footer.bg:SetAlpha(alpha) end

    if text then
        HookNameText(text)
        ShowName(text)
        ShowNameFont(text)
        if xpie then
            text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
            text:SetShadowColor(0, 0, 0, 1)
            text:SetShadowOffset(1, -1)
        else
            local rxp = RXP()
            local color = rxp and rxp.activeTheme and rxp.activeTheme.textColor
            if color then text:SetTextColor(unpack(color)) end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Footer: the version line ("RestedXP Guides v4.11.40") and the resize grip
-- at 0% (the grip still resizes), the cog (moved to the header) at 100%.
-- RestedXP sets all three alphas itself (addon:SortTimers fades them while
-- timer bars use the footer row, and it runs after every step-anchor change),
-- so each one's SetAlpha is post-hooked: whatever writes it, ours follows.
-- Original lets RestedXP decide again (SortTimers re-run).
-- ---------------------------------------------------------------------------
local FOOTER_ALPHA = { text = 0, icon = 0, cog = 1 }   -- XpieUI style
local settingAlpha = false
local footerHooked = false

local function ApplyFooter()
    local window = Window()
    local footer = window and window.Footer
    if not footer then return end
    local xpie = XpieStyle()
    if not footerHooked then
        footerHooked = true
        for key in pairs(FOOTER_ALPHA) do
            local region = footer[key]
            if region then
                hooksecurefunc(region, "SetAlpha", function(self)
                    if settingAlpha or not XpieStyle() then return end
                    settingAlpha = true
                    self:SetAlpha(FOOTER_ALPHA[key])
                    settingAlpha = false
                end)
            end
        end
    end
    if xpie then
        settingAlpha = true
        for key, alpha in pairs(FOOTER_ALPHA) do
            if footer[key] then footer[key]:SetAlpha(alpha) end
        end
        settingAlpha = false
    elseif footer.xuiStyled then
        local rxp = RXP()
        if rxp and rxp.SortTimers then rxp:SortTimers() end
    end
    footer.xuiStyled = xpie
end

-- ---------------------------------------------------------------------------
-- Scrollbar like Zygor's (ZGV.Skins:AddStyleToBlizzardScrollBar with the
-- Starlight style): a 40% black track, the thumb drawn as two 16px caps from
-- scroll-bar.tga in #666666 over a hidden 12x30 thumb, and the arrows from
-- scroll-arrows.tga (2 columns: up, down; 4 rows: normal, pushed, highlight,
-- disabled), 16x16. Zygor's files are only read, from Zygor's own folder,
-- when Zygor is installed; otherwise a flat #666666 thumb and RestedXP's arrows.
-- RestedXP re-textures the bar in UpdateScrollBar (post-hooked); it only calls
-- SetTexture, so the Original style resets the tex coords itself.
-- ---------------------------------------------------------------------------
local BUTTON_STATES = { "Normal", "Pushed", "Highlight", "Disabled" }
-- each bar's state (StyleBar): { track, top, bottom, thumbSize = {w, h}, buttonSize = {w, h} }

local function ZygorInstalled()
    local _, _, _, _, reason = C_AddOns.GetAddOnInfo(ZYGOR)
    return reason ~= "MISSING"
end

local function ButtonTexture(button, state)
    return button[state] or (button["Get" .. state .. "Texture"] and button["Get" .. state .. "Texture"](button))
end

local function StyleArrows(button, column, zygor)
    if not button then return end
    for row, state in ipairs(BUTTON_STATES) do
        local tex = ButtonTexture(button, state)
        if tex then
            if zygor then
                tex:SetTexture(ZYGOR_ART .. "scroll-arrows")
                tex:SetTexCoord((column - 1) / 2, column / 2, (row - 1) / 4, row / 4)
            else
                tex:SetTexCoord(0, 1, 0, 1)
            end
        end
    end
end

-- One scrollbar (`bar`, a Slider with ScrollUp / ScrollDown buttons) in the
-- XpieUI look or back; `scroll` keeps what it had (one table per bar).
local function StyleBar(bar, xpie, scroll)
    local thumb = bar and bar.GetThumbTexture and bar:GetThumbTexture()
    if not thumb then return end
    local zygor = ZygorInstalled()

    if not scroll.track then
        scroll.track = bar:CreateTexture(nil, "BACKGROUND")
        scroll.track:SetAllPoints(bar)
        scroll.track:SetColorTexture(0, 0, 0, 0.4)
        scroll.top = bar:CreateTexture(nil, "ARTWORK", nil, 1)
        scroll.bottom = bar:CreateTexture(nil, "ARTWORK", nil, 1)
        scroll.thumbSize = { thumb:GetSize() }
        local up = bar.ScrollUpButton
        scroll.buttonSize = up and { up:GetSize() }
    end

    local up, down = bar.ScrollUpButton, bar.ScrollDownButton
    scroll.track:SetShown(xpie)
    if xpie then
        thumb:SetSize(12, 30)
        thumb:SetAlpha(0)
        local top, bottom = scroll.top, scroll.bottom
        top:ClearAllPoints()
        bottom:ClearAllPoints()
        if zygor then
            top:SetTexture(ZYGOR_ART .. "scroll-bar")
            top:SetTexCoord(0, 1, 0, 1 / 4)
            top:SetPoint("TOP", thumb, "TOP")
            top:SetSize(12, 16)
            bottom:SetTexture(ZYGOR_ART .. "scroll-bar")
            bottom:SetTexCoord(0, 1, 2 / 4, 3 / 4)
            bottom:SetPoint("BOTTOM", thumb, "BOTTOM")
            bottom:SetSize(12, 16)
            top:SetVertexColor(SCROLL_COLOR[1], SCROLL_COLOR[2], SCROLL_COLOR[3], 1)
            bottom:SetVertexColor(SCROLL_COLOR[1], SCROLL_COLOR[2], SCROLL_COLOR[3], 1)
            bottom:Show()
        else
            top:SetColorTexture(SCROLL_COLOR[1], SCROLL_COLOR[2], SCROLL_COLOR[3], 1)
            top:SetPoint("TOPLEFT", thumb, "TOPLEFT", 2, 0)
            top:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", -2, 0)
            bottom:Hide()
        end
        top:Show()
        if zygor then
            if up then up:SetSize(16, 16) end
            if down then down:SetSize(16, 16) end
            StyleArrows(up, 1, true)
            StyleArrows(down, 2, true)
        end
    else
        scroll.top:Hide()
        scroll.bottom:Hide()
        thumb:SetAlpha(1)
        if scroll.thumbSize[1] then thumb:SetSize(scroll.thumbSize[1], scroll.thumbSize[2]) end
        if scroll.buttonSize and scroll.buttonSize[1] then
            if up then up:SetSize(scroll.buttonSize[1], scroll.buttonSize[2]) end
            if down then down:SetSize(scroll.buttonSize[1], scroll.buttonSize[2]) end
        end
        StyleArrows(up, 1, false)
        StyleArrows(down, 2, false)
    end
end

local scrollV1 = {}
local function ApplyScrollBar()
    local window = Window()
    StyleBar(window and window.ScrollFrame and window.ScrollFrame.ScrollBar, XpieStyle(), scrollV1)
end
ns.StyleBar = StyleBar

-- ---------------------------------------------------------------------------
-- Span: our plain child of RXPFrame (no art, no mouse) that the panel follows,
-- from the top of whichever comes first (current steps or guide-name bar) to
-- the bottom of whichever comes last (step list/footer or current steps). The
-- current steps grow and shrink with the step, and the span follows them.
-- ---------------------------------------------------------------------------
local function UpdateSpan()
    local window, span = Window(), plugin.span
    if not (window and span) then return end
    local current, name = window.CurrentStepFrame, window.GuideName
    local top, bottom = name or window, window
    if current then
        -- Top layout: anchored to the guide-name bar. Bottom: to RXPFrame.
        local _, relativeTo = current:GetPoint(1)
        if relativeTo == name then top = current else bottom = current end
    end
    span:ClearAllPoints()
    span:SetPoint("TOP", top, "TOP")
    span:SetPoint("BOTTOM", bottom, "BOTTOM")
    span:SetPoint("LEFT", window, "LEFT")
    span:SetPoint("RIGHT", window, "RIGHT")
end

-- Bottom layout: RestedXP hangs the current steps from RXPFrame's bottom,
-- under the footer. We hang them from the step list instead, so the first
-- "Step N" bar takes the footer row (its line is hidden, the gear moved to
-- the header): the first visible step's top (its 14px label row, the
-- name-bar twin) sits LIST_GAP px under the list's bottom edge, re-worked
-- after each layout (AlignCurrentSteps).
local LIST_GAP = 0         -- the Step N row starts at the list's bottom edge
local placeY = 0           -- current steps' top below the list
local placing = false

local function PlaceCurrentSteps()
    local window = Window()
    local current, list = window and window.CurrentStepFrame, window and window.BottomFrame
    if placing or not (current and list) or not XpieStyle() then return end
    local _, relativeTo = current:GetPoint(1)
    if relativeTo == window.GuideName then return end   -- top layout: leave it
    placing = true
    current:ClearAllPoints()
    current:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, placeY)
    current:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 0, placeY)
    placing = false
end

-- How far the first step on screen sits above CurrentStepFrame's top (so
-- 0 or negative). RestedXP pins the first non-tip step's top to the frame's
-- top, but keeps steps it hides (done sticky steps) in the layout at alpha 0
-- and 1px tall, so the first step on screen can sit lower: that drop is read
-- back as a difference of two edges, which doesn't depend on where the frame
-- is on screen. The label row is inside the step, so it adds nothing.
local function FirstStepRise(current)
    for _, stepframe in ipairs(current.framePool or {}) do
        if stepframe:IsShown() and stepframe:GetAlpha() > 0 and not (stepframe.step and stepframe.step.tip) then
            local drop = 0
            local top, frameTop = current:GetTop(), stepframe:GetTop()
            if top and frameTop then drop = top - frameTop end
            return -drop
        end
    end
    return 0
end

local function AlignCurrentSteps()
    local window = Window()
    local current, list = window and window.CurrentStepFrame, window and window.BottomFrame
    if not (current and list and XpieStyle()) then return end
    local _, relativeTo = current:GetPoint(1)
    if relativeTo ~= list then return end   -- not our bottom placement
    local want = -(LIST_GAP + FirstStepRise(current))
    if math.abs(want - placeY) > 0.01 then
        placeY = want
        PlaceCurrentSteps()
    end
end

-- Measured once layout has settled (positions update on the next frame).
local alignPending = false
local function QueueAlign()
    if alignPending then return end
    alignPending = true
    C_Timer.After(0, function()
        alignPending = false
        AlignCurrentSteps()
    end)
end

-- RestedXP moves the current steps (layout setting, flips near the screen
-- edge, after drags) by re-anchoring them; it sets two points, and each call
-- is followed here, so ours always win.
local function OnCurrentMoved()
    if placing then return end
    PlaceCurrentSteps()
    UpdateSpan()
    QueueAlign()
end

-- Re-run RestedXP's own placement (its setting, the screen-edge flip):
-- switching style puts its anchors back or lets ours replace them.
local function ReplaceCurrentSteps()
    local window = Window()
    -- RestedXP's placement reads the frame's position (screen-edge check).
    local current = window and window.CurrentStepFrame
    if current and current:GetTop() and window.SetStepFrameAnchor and not V2() then
        window.SetStepFrameAnchor()
    end
end

local function EnsureSpan(window)
    if plugin.span then return end
    plugin.span = CreateFrame("Frame", nil, window)
    if window.CurrentStepFrame then
        hooksecurefunc(window.CurrentStepFrame, "SetPoint", OnCurrentMoved)
    end
    UpdateSpan()
end

-- ---------------------------------------------------------------------------
-- Step list box: a second core panel in the tooltip look around RestedXP's
-- step list (BottomFrame), filled #202020. It hides with the list (RestedXP
-- hides the list when the window is collapsed) and sits one level above the
-- main panel, under the rows.
-- ---------------------------------------------------------------------------
local function ListStyle()
    return {
        look = "tooltip", header = false, title = "", padding = 0, border = true,
        opacity = plugin.db.listOpacity or 80,
        borderOpacity = plugin.db.listBorder or 100,
        fill = STEP_COLOR,
    }
end

-- ---------------------------------------------------------------------------
-- Settings gear on the header bar, like the Zygor module: Blizzard's gold
-- gear (the Damage Meter's settings button art, 27px, 4px in, 2px down as
-- Blizzard nudges it), its hover in the HIGHLIGHT layer, the pressed art on
-- mouse down. It's RestedXP's own cog button (Footer.cog, it opens
-- RestedXP's menu), moved; RestedXP re-textures it on every theme update, so
-- its own art is hidden by alpha each time. The title starts after it.
-- Original puts back RestedXP's size, anchors, level and art.
-- ---------------------------------------------------------------------------
local GEAR = {
    normal = "common-dropdown-a-button-settings-shadowless",
    pushed = "common-dropdown-a-button-settings-pressed-shadowless",
    hover  = "common-dropdown-a-button-settings-hover-shadowless",
    size = 27, x = 4, y = -2,
}
local TITLE_LEFT = GEAR.x + GEAR.size + 5
local gear   -- { art, glow, on, saved }

local function GearArtExists()
    if GEAR.ok == nil then
        local function has(name) return C_Texture.GetAtlasInfo(name) ~= nil end
        GEAR.ok = has(GEAR.normal) and has(GEAR.pushed) and has(GEAR.hover)
    end
    return GEAR.ok
end

local function SetCogArtShown(cog, shown)
    for _, tx in ipairs({ cog:GetNormalTexture(), cog:GetPushedTexture(),
                          cog:GetHighlightTexture(), cog:GetDisabledTexture() }) do
        if tx then tx:SetAlpha(shown and 1 or 0) end
    end
end

local function ApplyGear(panel)
    local window = Window()
    local cog = window and window.Footer and window.Footer.cog
    if not (cog and panel and GearArtExists()) then return end
    if not gear then
        gear = {}
        gear.art = cog:CreateTexture(nil, "ARTWORK")
        gear.art:SetAllPoints()
        gear.art:SetAtlas(GEAR.normal)
        gear.glow = cog:CreateTexture(nil, "HIGHLIGHT")
        gear.glow:SetAllPoints()
        gear.glow:SetAtlas(GEAR.hover)
        gear.art:Hide()
        gear.glow:Hide()
        cog:HookScript("OnMouseDown", function()
            if gear.on then gear.art:SetAtlas(GEAR.pushed) end
        end)
        local function Release() gear.art:SetAtlas(GEAR.normal) end
        cog:HookScript("OnMouseUp", Release)
        cog:HookScript("OnHide", Release)
    end

    if XpieStyle() then
        if not gear.saved then
            local points = {}
            for i = 1, cog:GetNumPoints() do points[i] = { cog:GetPoint(i) } end
            gear.saved = { points = points, level = cog:GetFrameLevel(), size = { cog:GetSize() } }
        end
        gear.on = true
        SetCogArtShown(cog, false)
        gear.art:SetAtlas(GEAR.normal)
        gear.art:Show()
        gear.glow:Show()
        local header = panel.headerFrame
        cog:SetSize(GEAR.size, GEAR.size)
        cog:ClearAllPoints()
        cog:SetPoint("LEFT", header, "LEFT", GEAR.x, GEAR.y)
        local headerLevel = header:GetFrameLevel()
        if cog:GetFrameLevel() <= headerLevel then cog:SetFrameLevel(headerLevel + 2) end
        panel:SetTitleInsets(TITLE_LEFT, nil)
    elseif gear.on then
        gear.on = false
        gear.art:Hide()
        gear.glow:Hide()
        SetCogArtShown(cog, true)
        local saved = gear.saved
        if saved then
            cog:ClearAllPoints()
            for _, p in ipairs(saved.points) do cog:SetPoint(unpack(p)) end
            if saved.level then cog:SetFrameLevel(saved.level) end
            if saved.size[1] then cog:SetSize(saved.size[1], saved.size[2]) end
            gear.saved = nil
        end
        panel:SetTitleInsets(nil, nil)
    end
end

-- ---------------------------------------------------------------------------
-- Waypoint arrow: the gold arrowhead the Zygor module uses (Media/arrow.tga,
-- a copy, so this works without Zygor): 160 frames 2.25 deg apart
-- counter-clockwise from pointing up, in 96x64 cells, 10 per row of a
-- 1024x1024 sheet. RestedXP draws one image and turns it with SetRotation
-- (map.lua, every frame); that call is post-hooked: the turn becomes the
-- nearest frame of the sheet, drawn unrotated at the cell's 1.5 aspect
-- (48x32, centred on RestedXP's 32x32 arrow). The distance text is in
-- Blizzard's font, white with a shadow. RestedXP sets its image and font in
-- the arrow's UpdateSubTheme, post-hooked too. Original (or the Gold Arrow
-- setting off) puts back RestedXP's image, size and font.
-- ---------------------------------------------------------------------------
local ARROW_MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\arrow"
local ARROW_FRAMES, ARROW_COLS = 160, 10
local ARROW_CELL_W, ARROW_CELL_H, ARROW_SHEET = 96, 64, 1024
local ARROW_W, ARROW_H = 48, 32
local arrowOn = false
local settingArrow = false
local arrowHooked = false

local function GoldArrow()
    return XpieStyle() and plugin.db.goldArrow ~= false
end

local function ArrowFrameFor(angle)
    local step = 2 * math.pi / ARROW_FRAMES
    local index = math.floor((angle or 0) % (2 * math.pi) / step + 0.5) % ARROW_FRAMES
    local col, row = index % ARROW_COLS, math.floor(index / ARROW_COLS)
    return col * ARROW_CELL_W / ARROW_SHEET, (col + 1) * ARROW_CELL_W / ARROW_SHEET,
           row * ARROW_CELL_H / ARROW_SHEET, (row + 1) * ARROW_CELL_H / ARROW_SHEET
end

local function StyleArrowImage(af)
    local texture, text = af.texture, af.text
    settingArrow = true
    texture:SetTexture(ARROW_MEDIA)
    texture:SetRotation(0)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", af, "CENTER")
    texture:SetSize(ARROW_W, ARROW_H)
    texture:SetTexCoord(ArrowFrameFor(af.xuiAngle))
    settingArrow = false
    if text then
        local _, size = text:GetFont()
        text:SetFont(STANDARD_TEXT_FONT, size or 12, "")
        text:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
    end
end

local function ApplyArrow()
    local rxp = RXP()
    local af = rxp and rxp.arrowFrame
    if not (af and af.texture) then return end
    if not arrowHooked then
        arrowHooked = true
        hooksecurefunc(af.texture, "SetRotation", function(self, angle)
            if settingArrow or not arrowOn then return end
            af.xuiAngle = angle
            settingArrow = true
            self:SetRotation(0)
            self:SetTexCoord(ArrowFrameFor(angle))
            settingArrow = false
        end)
        if af.UpdateSubTheme then
            hooksecurefunc(af, "UpdateSubTheme", function(self)
                if arrowOn then StyleArrowImage(self) end
            end)
        end
    end
    if GoldArrow() then
        arrowOn = true
        StyleArrowImage(af)
    elseif arrowOn then
        arrowOn = false
        settingArrow = true
        af.texture:SetTexCoord(0, 1, 0, 1)
        af.texture:ClearAllPoints()
        af.texture:SetAllPoints(af)
        settingArrow = false
        if af.UpdateSubTheme then af:UpdateSubTheme() end   -- RestedXP's image, font and colour
    end
end

-- ---------------------------------------------------------------------------
-- Active Targets / Active Items: RestedXP's small windows (its
-- "RXPV2MiniFrame" widget, UI/V2/Core.lua): a backdrop box, shadow, and a
-- title tab poking out above it. Ours: the title as a 14px label row on the
-- section-header art (9pt gold, like the Step N rows), the box as a #202020
-- tooltip box with the step list's Background / Border settings, no shadow.
-- RestedXP's "hide background" setting for each window hides our box too.
-- RestedXP redraws both in the widget's UpdateSubTheme, post-hooked.
-- Its own title layout, put back for Original: TOPLEFT on the box (5, 8),
-- 19 tall, text centred.
-- ---------------------------------------------------------------------------
local miniWindows = {}   -- [widget] = { box, art, styled }

local function MiniWidgets()
    local rxp = RXP()
    local list = {}
    if rxp and rxp.activeItemWindow then list[#list + 1] = rxp.activeItemWindow end
    local targeting = rxp and rxp.targeting
    if targeting and targeting.activeTargetWindow then list[#list + 1] = targeting.activeTargetWindow end
    return list
end

local function MiniStyle() return XpieStyle() or (ns.V2Style and ns.V2Style()) or false end

local function StyleMini(widget)
    local m = miniWindows[widget]
    local frame, title = widget.frame, widget.title
    if not (m and frame and title) then return end
    local rxp = RXP()
    local ui = rxp and rxp.ui and rxp.ui.v2
    local xpie = MiniStyle()

    if xpie then
        m.styled = true
        if ui and ui.SetFrameBackdropShown then
            ui:SetFrameBackdropShown(frame, false)
            ui:SetFrameBackdropShown(title, false)
        end
        title:ClearAllPoints()
        title:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 0)
        title:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 0)
        title:SetHeight(STEP_ROW_HEIGHT)
        local text = title.text
        if text then
            text:ClearAllPoints()
            text:SetPoint("LEFT", title, "LEFT", STEP_INSET, 0)
            text:SetJustifyH("LEFT")
            text:SetFont(STANDARD_TEXT_FONT, STEP_FONT_SIZE, "")
            text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
            text:SetShadowColor(0, 0, 0, 1)
            text:SetShadowOffset(1, -1)
        end
        m.art = m.art or CreateSectionArt(title, title, 1, STEP_ART_HEIGHT)
        if m.art then m.art:Show() end
    elseif m.styled then
        m.styled = false
        if m.art then m.art:Hide() end
        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", frame, 5, 8)
        title:SetHeight(19)
        if title.text then
            title.text:ClearAllPoints()
            title.text:SetPoint("CENTER", title)
            title.text:SetJustifyH("CENTER")
        end
        -- RestedXP's backdrops, font and colour (re-entry is safe: not styled now).
        if widget.UpdateSubTheme then widget:UpdateSubTheme() end
    end

    local hidden = rxp and rxp.settings and rxp.settings.profile and widget.hideBackgroundSetting
        and rxp.settings.profile[widget.hideBackgroundSetting]
    m.box:Attach(frame)
    m.box:SetStyle(ListStyle())
    m.box:SetActive(xpie and not hidden)
end

-- Shrink to fit: RestedXP sizes each window to max(title tab width + 10,
-- its icon grid) (Targeting.lua ResizeTargetsFrame, ActiveItemFrame.lua
-- UpdateItemFrame). Our title row spans the window, so that would only ever
-- grow; after each of its SetWidth calls the width becomes the grid (same
-- maths, from the icons shown) or the label, whichever is wider.
local TARGETS_PER_ROW, ICON_STEP = 4, 27
local settingMiniWidth = false

local function CountShown(buttons)
    local n = 0
    for _, b in ipairs(buttons or {}) do if b:IsShown() then n = n + 1 end end
    return n
end

local function FitMiniWidth(widget)
    local frame, title = widget.frame, widget.title
    if settingMiniWidth or not (frame and MiniStyle()) then return end
    local grid
    if widget.buttonList then   -- Active Items: one row
        grid = CountShown(widget.buttonList) * ICON_STEP + 8
    else                        -- Active Targets: rows of four, enemies and friends
        local e = math.min(CountShown(widget.enemyTargetButtons), TARGETS_PER_ROW)
        local f = math.min(CountShown(widget.friendlyTargetButtons), TARGETS_PER_ROW)
        grid = math.max(e > 0 and e * ICON_STEP + 10 or 0, f > 0 and f * ICON_STEP + 10 or 0)
    end
    local label = title and title.text and (title.text:GetStringWidth() + 2 * STEP_INSET) or 0
    local want = math.max(grid, label)
    if want > 0 and math.abs(frame:GetWidth() - want) > 0.5 then
        settingMiniWidth = true
        widget:SetWidth(want)
        settingMiniWidth = false
    end
end

local function ApplyMiniWindows()
    for _, widget in ipairs(MiniWidgets()) do
        if not miniWindows[widget] then
            miniWindows[widget] = { box = core:CreatePanel() }
            if widget.UpdateSubTheme then
                hooksecurefunc(widget, "UpdateSubTheme", function(self)
                    if MiniStyle() then StyleMini(self) end
                end)
            end
            if widget.SetWidth then hooksecurefunc(widget, "SetWidth", FitMiniWidth) end
        end
        StyleMini(widget)
        FitMiniWidth(widget)
    end
end

-- ---------------------------------------------------------------------------
-- Hooks and Apply
-- ---------------------------------------------------------------------------
local hooked = false
local function HookRestedXP()
    local rxp, window = RXP(), Window()
    if hooked or not (rxp and window) then return end
    hooked = true
    -- Theme re-applied (RestedXP settings, theme change).
    if window.UpdateSubTheme then
        hooksecurefunc(window, "UpdateSubTheme", function()
            ApplySteps()
            ApplyNameBar()
            ApplyFooter()
            if plugin.panel then ApplyGear(plugin.panel) end
            QueueAlign()
        end)
    end
    if window.UpdateScrollBar then hooksecurefunc(window, "UpdateScrollBar", ApplyScrollBar) end
    -- Step frames built, re-coloured, relabelled or their text laid out
    -- again; their height changes, so the bottom-layout offset is re-measured.
    local function StepsChanged()
        ApplySteps()
        QueueAlign()
    end
    -- The small windows are built on demand; style each when it appears.
    if rxp.CreateActiveItemFrame then hooksecurefunc(rxp, "CreateActiveItemFrame", ApplyMiniWindows) end
    if rxp.targeting and rxp.targeting.CreateTargetFrame then
        hooksecurefunc(rxp.targeting, "CreateTargetFrame", ApplyMiniWindows)
    end
    if rxp.SetStep then hooksecurefunc(rxp, "SetStep", StepsChanged) end
    if rxp.LoadGuide then hooksecurefunc(rxp, "LoadGuide", StepsChanged) end
    local current = window.CurrentStepFrame
    if current and current.UpdateText then hooksecurefunc(current, "UpdateText", StepsChanged) end
end

-- ---------------------------------------------------------------------------
-- Closing Hides The Window: RestedXP's toggle (its minimap button, /rxp,
-- the map button) turns the guide off (profile.showEnabled), and Shortest
-- Path Forever stops following a guide that's off. Wrapped (RestedXP isn't
-- secure code) so closing uses RestedXP's own Hide Window
-- (profile.hideGuideWindow, the same as its option) instead: the window
-- goes, the guide and its arrow keep running; the same toggle brings it
-- back. Only RXP.settings.ToggleActive is wrapped: places that kept their
-- own copy of it (the V2 window's close button, its menu) work as before.
-- ---------------------------------------------------------------------------
local toggleWrapped = false
local function SetWindowHidden(rxp, hidden)
    local profile = rxp.settings.profile
    profile.hideGuideWindow = hidden
    if rxp.RXPFrame then rxp.RXPFrame:SetShown(not hidden) end
    if rxp.v2 and rxp.v2.events and rxp.v2.events.Trigger then
        rxp.v2.events:Trigger("GuideWindowRefresh", "visibility", not hidden and profile.showEnabled ~= false)
    end
end

local function WrapToggle()
    local rxp = RXP()
    local settings = rxp and rxp.settings
    if toggleWrapped or not (settings and type(settings.ToggleActive) == "function") then return end
    toggleWrapped = true
    local toggle = settings.ToggleActive
    settings.ToggleActive = function(...)
        local profile = settings.profile
        if core:IsPluginRunning(plugin) and plugin.db.keepOpen and profile and profile.showEnabled ~= false then
            SetWindowHidden(rxp, not profile.hideGuideWindow)
            return
        end
        return toggle(...)
    end
end

-- Shared with V2.lua (RestedXP's V2 window).
ns.plugin, ns.core, ns.RXP, ns.V2 = plugin, core, RXP, V2
ns.ListStyle, ns.PANEL_DEFAULTS, ns.GEAR, ns.STEP_COLOR = ListStyle, PANEL_DEFAULTS, GEAR, STEP_COLOR

function plugin:Apply()
    local window = Window()
    core:SafeCall(WrapToggle)
    if ns.ApplyV2 then core:SafeCall(ns.ApplyV2) end
    if not window then return end
    HookRestedXP()
    ApplySteps()
    ApplyNameBar()
    ApplyScrollBar()
    local xpie = XpieStyle()

    -- Native background panel behind the guide window (see Span above); it
    -- resizes, fades and hides with the window.
    EnsureSpan(window)
    UpdateSpan()
    self.panel = self.panel or core:CreatePanel()
    self.panel:Attach(self.span)
    self.panel:SetStyle(self.db.panel)
    self.panel:SetActive(xpie)
    ApplyGear(self.panel)
    ApplyFooter()

    -- Current steps: ours under the list (bottom layout), measured into
    -- place; switching to Original lets RestedXP place them again.
    if xpie then
        PlaceCurrentSteps()
        QueueAlign()
    elseif self.placedOurs then
        ReplaceCurrentSteps()
    end
    self.placedOurs = xpie

    if window.BottomFrame then
        self.listBox = self.listBox or core:CreatePanel()
        self.listBox:Attach(window.BottomFrame)
        self.listBox:SetLevelOffset(1)
        self.listBox:SetStyle(ListStyle())
        self.listBox:SetActive(xpie)
    end

    ApplyArrow()
    ApplyMiniWindows()
end

-- RestedXP's files have run and its window is themed.
function plugin:OnTargetLoaded()
    if self.db.panel then core.CopyDefaults(self.db.panel, PANEL_DEFAULTS) end
    HookRestedXP()
end

-- RestedXP loads the saved guide a frame or two after login (or a default
-- guide a few seconds after entering the world); the step hooks catch those,
-- these passes are a safety net.
function plugin:OnLogin()
    for _, delay in ipairs({ 1, 3, 6 }) do
        C_Timer.After(delay, function() core:ApplyAll() end)
    end
end

function plugin:GetStatus()
    if self.targetLoaded and V2() then
        return nil
    end
end

function plugin:BuildSettings(page)
    page:Tab("Look")
    page:Header("Style")
    page:Dropdown({
        key = "style", label = "Style", icon = "INV_Shirt_GuildTabard_01",
        description = "XpieUI: the native look below. Original: the addon's own look.",
        values = function()
            return {
                { key = "xpieui",   label = "XpieUI" },
                { key = "original", label = "Original" },
            }
        end,
    })
    page:Note("XpieUI: RestedXP's guide window in Blizzard's native style: native panel, section headers, a tooltip-style step list and a Zygor-style scrollbar. Original: RestedXP's own look. Only RestedXP's standard window is styled; its V2 (beta) window keeps its own look.")

    page:Checkbox({ key = "goldArrow", label = "Gold Waypoint Arrow", icon = "Ability_Marksmanship", description = "Draw RestedXP's waypoint arrow as the XpieUI gold arrowhead (the same one as the Zygor module), with its text in Blizzard's font. Off keeps RestedXP's arrow." })
    page:Checkbox({ key = "keepOpen", label = "Closing Hides The Window", icon = "INV_Misc_Spyglass_02", description = "Closing RestedXP (its minimap button, /rxp, the map button) hides its window with RestedXP's own Hide Window instead of turning the guide off, so Shortest Path Forever keeps following it (it stops when the guide is off). The same button brings the window back. Off: closing turns the guide off." })

    page:Header("Step List")
    page:Slider({ key = "listOpacity", label = "List Background", icon = "INV_Fabric_Linen_01", description = "How solid the step list's tooltip-style box is.", min = 0, max = 100, step = 5, format = "%d%%" })
    page:Slider({ key = "listBorder", label = "List Border", icon = "INV_Shield_06", description = "How visible the step list box's tooltip border is. Also used by the Active Targets and Active Items windows.", min = 0, max = 100, step = 5, format = "%d%%" })
    page:Slider({ key = "stepAlpha", label = "Step Box Opacity", icon = "INV_Misc_Note_02", description = "Tint behind the current step's text and each row of the step list, in Zygor's step colour.", min = 0, max = 100, step = 5, format = "%d%%" })

    page:Tab("Panel")
    page:PanelStyle(function() return plugin.db.panel end, PANEL_DEFAULTS)
end

core:RegisterCommand("rxp", function()
    local window = Window()
    core:Print(("RestedXP: %s, RXP %s, window %s, V2 %s, panel %s, list box %s, Zygor art %s"):format(
        core:GetPluginStatus(plugin), tostring(RXP() ~= nil), tostring(window ~= nil),
        tostring(V2()), tostring(plugin.panel ~= nil and plugin.panel.frame:IsShown()),
        tostring(plugin.listBox ~= nil and plugin.listBox.frame:IsShown()), tostring(ZygorInstalled())))
    -- Each current step's label: RestedXP's alpha, our bar, the offset under the list.
    local pool = window and window.CurrentStepFrame and window.CurrentStepFrame.framePool
    for i, stepframe in ipairs(pool or {}) do
        if stepframe:IsShown() then
            local number, x = stepframe.number, stepframe.xui
            core:Print(("  step %d (frame alpha %.2f): label %q alpha %.2f, bar %s, art %s, tip %s, offset %.1f"):format(
                i, stepframe:GetAlpha(), number and number.text and number.text:GetText() or "", number and number:GetAlpha() or -1,
                tostring(x ~= nil and x.row:IsShown()), tostring(x ~= nil and x.art ~= nil and x.art:GetHeight()),
                tostring(stepframe.step and stepframe.step.tip or false)
                    .. ", sticky " .. tostring(stepframe.step and stepframe.step.sticky or false), placeY))
        end
    end
end,"Check the RestedXP module can see RestedXP (testing)")
