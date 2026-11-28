-- RestedXP.lua  (XpieUI-Forever_RestedXP module)
-- RestedXP Guides (RXPGuides) in the native WoW Forever style. Style "xpieui"
-- (default):
--   * the guide window's own backgrounds and borders transparent, its banner
--     art, logo and class icon hidden
--   * a native background panel behind the whole window (Core/Panels.lua),
--     its gold header bar on top titled "RestedXP"
--   * the guide-name bar as a tracker section header (the art behind "Quests"):
--     the guide name on one line, left, in gold, the bar moved up so it no
--     longer overlaps the top of the step list (RestedXP hid that overlap
--     under its banner art)
--   * step boxes in RestedXP's theme colours at an adjustable opacity, no edges
--
-- RestedXP's two layouts ("Anchor" in its settings, and it flips by itself
-- near the screen edge): the current steps (CurrentStepFrame) sit either
--   top     above the guide-name bar, above RXPFrame itself
--   bottom  below RXPFrame (under the footer)
-- so the panel attaches to our own span frame, re-anchored to cover the
-- guide-name bar, step list and current steps whenever RestedXP moves them.
-- Style "original" leaves RestedXP's look alone (restored live).
-- RestedXP's text already uses Blizzard's font (its themes take GameFontNormal's).
--
-- RestedXP internals used (checked against RXPGuides v4.11.40):
--   _G.RXP                      RestedXP's addon table ("debug purposes", set at load)
--   RXP.RXPFrame (global RXPFrame, GuideWindow.lua), the v1 guide window:
--     .BottomFrame / .GuideName / .Footer   BackdropTemplate frames
--     .GuideName.bg / .icon / .text, .Footer.bg
--     .CurrentStepFrame.framePool[i] (+ .number)   current steps
--     .ScrollChild.framePool[i]                    the step list
--   RXPFrame:UpdateSubTheme()   re-themes the window (backdrops, banner, logo)
--   RXP.SetStep / RXP:LoadGuide build or re-colour the step frames (pooled)
--   RXP.colors (the active theme): background, bottomFrameBG, textColor
--   RXP.v2:IsEnabled()          RestedXP's beta "V2" window: not styled yet
-- RestedXP builds the v1 window when its files load and themes it on its own
-- ADDON_LOADED. None of these frames is secure, so styling is safe in combat.
--
-- Load order: "RXPGuides" loads first (OptionalDeps and alphabetical), so
-- OnTargetLoaded runs at this module's ADDON_LOADED, with the window built.

local addonName = ...
local core = XpieUI

local TARGET = "RXPGuides"

-- RestedXP's panel defaults: the core's, titled "RestedXP".
local PANEL_DEFAULTS = CopyTable(core.PANEL_DEFAULTS)
PANEL_DEFAULTS.title = "RestedXP"

local plugin = core:RegisterPlugin("restedxp", {
    module      = addonName,
    title       = "RestedXP Guides",
    description = "RestedXP's guide window in Blizzard's native style: transparent window, native panel and see-through step boxes.",
    addon       = TARGET,
    defaults = {
        -- "xpieui": native style. "original": leave RestedXP's look alone.
        style     = "xpieui",
        stepAlpha = 50,     -- step box tint, %
        panel     = PANEL_DEFAULTS,   -- deep-copied into the saved settings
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

-- ---------------------------------------------------------------------------
-- Backdrops: RestedXP's colour kept, alpha ours. "chrome" frames go fully
-- transparent; "step" frames take the Step Box Opacity. Each frame's own
-- SetBackdropColor is post-hooked, so RestedXP's re-colouring (theme changes,
-- hover highlight on the step list) keeps our alpha.
-- ---------------------------------------------------------------------------
local clearing = false     -- re-entrancy guard for the setter post-hooks
local kinds = {}           -- [frame] = "chrome" | "step"

local function StyleBackdrop(f)
    if clearing or not XpieStyle() or not (f and f.GetBackdropColor) then return end
    local alpha = kinds[f] == "step" and (plugin.db.stepAlpha or 50) / 100 or 0
    clearing = true
    local r, g, b = f:GetBackdropColor()
    if r then f:SetBackdropColor(r, g, b, alpha) end
    local br, bg, bb = f:GetBackdropBorderColor()
    if br then f:SetBackdropBorderColor(br, bg, bb, 0) end
    clearing = false
end

local function Track(f, kind)
    if not (f and f.SetBackdropColor) then return end
    if not kinds[f] then
        hooksecurefunc(f, "SetBackdropColor", StyleBackdrop)
        hooksecurefunc(f, "SetBackdropBorderColor", StyleBackdrop)
    end
    kinds[f] = kind
end

-- Every frame we style, hooked once; new pooled step frames picked up.
local function TrackFrames()
    local window = Window()
    if not window then return end
    Track(window.BottomFrame, "chrome")
    Track(window.GuideName, "chrome")
    Track(window.Footer, "chrome")
    local current = window.CurrentStepFrame and window.CurrentStepFrame.framePool
    if current then
        for _, stepframe in pairs(current) do
            Track(stepframe, "step")
            Track(stepframe.number, "step")
        end
    end
    local list = window.ScrollChild and window.ScrollChild.framePool
    if list then
        for _, row in pairs(list) do Track(row, "step") end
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
local SECTION_HEADER_ATLAS = "UI-QuestTracker-Secondary-Objective-Header"
local NAME_HEIGHT = 26     -- our bar: the section header's height, roughly
local NAME_INSET  = 8      -- text inset, like the tracker's "Quests"
local RXP_NAME_Y, RXP_NAME_HEIGHT, RXP_TEXT_LEFT = -9, 35, 29

local nameLayout = false   -- our layout is applied
local rawName              -- the name as RestedXP last wrote it
local settingName = false  -- re-entrancy guard for the SetText post-hook
local sectionArt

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

local function HookNameText(text)
    if text.xuiHooked then return end
    text.xuiHooked = true
    rawName = text:GetText()
    hooksecurefunc(text, "SetText", function(self, value)
        if settingName then return end
        rawName = value
        if XpieStyle() then ShowName(self) end
    end)
end

local function SectionArt(name)
    if sectionArt then return sectionArt end
    local info = C_Texture.GetAtlasInfo(SECTION_HEADER_ATLAS)
    if not info then return nil end   -- art missing in this client: plain bar
    sectionArt = name:CreateTexture(nil, "BACKGROUND", nil, 1)
    sectionArt:SetAtlas(SECTION_HEADER_ATLAS, false)
    -- The atlas is wider than the tracker's 260px header frame; the extra
    -- overhangs both ends, as in the tracker.
    local overhang = info.width and math.max(0, (info.width - 260) / 2) or 0
    sectionArt:SetPoint("LEFT", name, "LEFT", -overhang, 0)
    sectionArt:SetPoint("RIGHT", name, "RIGHT", overhang, 0)
    sectionArt:SetHeight(info.height or NAME_HEIGHT)
    return sectionArt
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
            text:ClearAllPoints()
            text:SetPoint("LEFT", name, NAME_INSET, 0)
            text:SetPoint("RIGHT", name, -NAME_INSET, 0)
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

    local art = SectionArt(name)
    if art then art:SetShown(xpie) end
    local alpha = xpie and 0 or 1
    if name.bg then name.bg:SetAlpha(alpha) end
    if name.icon then name.icon:SetAlpha(alpha) end
    if name.classIcon then name.classIcon:SetAlpha(alpha) end
    if window.Footer and window.Footer.bg then window.Footer.bg:SetAlpha(alpha) end

    if text then
        HookNameText(text)
        ShowName(text)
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

local function EnsureSpan(window)
    if plugin.span then return end
    plugin.span = CreateFrame("Frame", nil, window)
    -- RestedXP moves the current steps (layout setting, flips near the
    -- screen edge, after drags) by re-anchoring them: follow every move.
    if window.CurrentStepFrame then
        hooksecurefunc(window.CurrentStepFrame, "SetPoint", UpdateSpan)
    end
    UpdateSpan()
end

-- Everything we track, at our alpha (XpieUI) or RestedXP's (Original).
local stripped = false
local function ApplyBackdrops()
    TrackFrames()
    if XpieStyle() then
        for f in pairs(kinds) do StyleBackdrop(f) end
        stripped = true
    elseif stripped then
        -- Original style: RestedXP's own colours, at their own alpha.
        stripped = false
        local rxp, window = RXP(), Window()
        if window and window.UpdateSubTheme and not V2() then window:UpdateSubTheme() end
        local colors = rxp and rxp.colors
        if colors then
            for f, kind in pairs(kinds) do
                if kind == "step" then
                    local color = f.bottom and colors.bottomFrameBG or colors.background
                    if color then f:SetBackdropColor(unpack(color)) end
                end
                f:SetBackdropBorderColor(1, 1, 1, 1)
            end
        end
    end
end

local hooked = false
local function HookRestedXP()
    local rxp, window = RXP(), Window()
    if hooked or not (rxp and window) then return end
    hooked = true
    -- Theme re-applied (RestedXP settings, theme change).
    if window.UpdateSubTheme then
        hooksecurefunc(window, "UpdateSubTheme", function()
            ApplyBackdrops()
            ApplyNameBar()
        end)
    end
    -- Step frames built or re-coloured.
    if rxp.SetStep then hooksecurefunc(rxp, "SetStep", ApplyBackdrops) end
    if rxp.LoadGuide then hooksecurefunc(rxp, "LoadGuide", ApplyBackdrops) end
end

function plugin:Apply()
    local window = Window()
    if not window then return end
    HookRestedXP()
    ApplyBackdrops()
    ApplyNameBar()

    -- Native background panel behind the guide window (see Span above); it
    -- resizes, fades and hides with the window.
    EnsureSpan(window)
    UpdateSpan()
    self.panel = self.panel or core:CreatePanel()
    self.panel:Attach(self.span)
    self.panel:SetStyle(self.db.panel)
    self.panel:SetActive(XpieStyle())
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
        return "|cffffd200RestedXP's V2 (beta) window isn't styled yet|r"
    end
end

function plugin:BuildSettings(page)
    page:Header("Style")
    page:Dropdown({
        key = "style", label = "Style",
        values = function()
            return {
                { key = "xpieui",   label = "XpieUI" },
                { key = "original", label = "Original" },
            }
        end,
    })
    page:Note("XpieUI: RestedXP's guide window in Blizzard's native style: native panel, transparent window and see-through step boxes. Original: RestedXP's own look. Only RestedXP's standard window is styled; its V2 (beta) window keeps its own look.")

    page:Header("XpieUI Style")
    page:Slider({ key = "stepAlpha", label = "Step Box Opacity", description = "Tint behind each guide step. RestedXP's theme colours are kept.", min = 0, max = 100, step = 5, format = "%d%%" })

    page:PanelStyle(function() return plugin.db.panel end, PANEL_DEFAULTS)
end

core:RegisterCommand("rxp", function()
    local window = Window()
    core:Print(("RestedXP: %s, RXP %s, window %s, V2 %s, panel %s"):format(
        core:GetPluginStatus(plugin), tostring(RXP() ~= nil), tostring(window ~= nil),
        tostring(V2()), tostring(plugin.panel ~= nil and plugin.panel.frame:IsShown())))
end, "Check the RestedXP module can see RestedXP (testing)")
