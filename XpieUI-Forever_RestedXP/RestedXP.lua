-- RestedXP.lua  (XpieUI-Forever_RestedXP module)
-- RestedXP Guides (RXPGuides) in the native WoW Forever style. Style "xpieui"
-- (default):
--   * the guide window's own backgrounds and borders transparent, its banner
--     art and logo hidden (the class icon stays)
--   * a native background panel behind the whole window (Core/Panels.lua),
--     its gold header bar on top titled "RestedXP"; the guide name in gold.
--     RestedXP stacks, top to bottom: current steps (CurrentStepFrame, above
--     RXPFrame itself), the guide-name bar, the step list (RXPFrame), so the
--     panel attaches to our own frame spanning all of them
--   * step boxes in RestedXP's theme colours at an adjustable opacity, no edges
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
-- Art on the guide-name bar and footer: RestedXP sets their images, never
-- their alpha, so hiding by alpha sticks.
-- ---------------------------------------------------------------------------
local function ApplyArt()
    local window = Window()
    local name, footer = window and window.GuideName, window and window.Footer
    if not name then return end
    local xpie = XpieStyle()
    local shown = xpie and 0 or 1
    if name.bg then name.bg:SetAlpha(shown) end
    if name.icon then name.icon:SetAlpha(shown) end
    if footer and footer.bg then footer.bg:SetAlpha(shown) end
    -- Guide name in Blizzard's gold, like a tracker section header.
    if name.text then
        if xpie then
            name.text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
            name.text:SetShadowColor(0, 0, 0, 1)
            name.text:SetShadowOffset(1, -1)
        else
            local rxp = RXP()
            local color = rxp and rxp.activeTheme and rxp.activeTheme.textColor
            if color then name.text:SetTextColor(unpack(color)) end
        end
    end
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
            ApplyArt()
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
    ApplyArt()

    -- Native background panel behind the guide window; it resizes, fades and
    -- hides with the window. It follows our span frame: a plain child of
    -- RXPFrame (no art, no mouse) from the top of the current steps, which
    -- grow and shrink with the step, to the bottom of the window.
    if not self.span then
        local span = CreateFrame("Frame", nil, window)
        local top = window.CurrentStepFrame or window.GuideName or window
        span:SetPoint("TOPLEFT", top, "TOPLEFT")
        span:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT")
        self.span = span
    end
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
