-- Fishing.lua  (XpieUI-Forever_Fishing module)
-- Forever Fishing in the native WoW Forever style. Style "xpieui" (default):
--   * Size: every Forever Fishing window (bar, icons, Settings, Journal)
--     scaled down together, by scaling the parent they all hang from
--   * the fishing bar: its navy fill (recoloured per state), gold dialog
--     border and cyan stripe faded out; a native background panel behind it
--     (Core/Panels.lua: black, with an opacity slider, as the other modules);
--     its title in GameFontNormal instead of Large
--   * the Fishing Key button as Blizzard's red panel button, its key in gold
--   * the bar's icons in the action button frame instead of the old
--     Quickslot ring
-- Style "original" puts Forever Fishing's own look back (live).
--
-- A first delivery (a preview of restyling in place): the Settings window,
-- Journal and the smaller windows come next.
--
-- Forever Fishing internals used (checked against 0.9.264):
--   _G.ForeverFishing (FF)
--   FF:InitializeUI()                   builds the bar and icons (at login)
--   FF:UpdateFishingVisibilityRoot()    sets FF.visibilityRoot's scale (the
--                                       parent of every Forever Fishing window)
--   FF.castButton (ForeverFishingStatusButton)  the bar: .surface (fill),
--     .stripe, .label, .hint; its gold border is a child frame whose backdrop
--     edge is UI-DialogBox-Gold-Border
--   FF.bindButton (ForeverFishingBindButton)  the Fishing Key: .surface, a
--     child backdrop frame (UI-Tooltip-Border), :SetFishingKeyUnbound(bool)
--   FF.gearButton .lureButton .masterChefButton .journalButton
--     .settingsButton .utilityButton   icons: .icon, .quickslotBorder
-- The bar and key are secure frames: only textures, fonts and alpha change
-- here, and only out of combat (the shell's ApplyAll waits for it).

local addonName = ...
local core = XpieUI

local TARGET = "ForeverFishing"
local ICON_FRAME = "UI-HUD-ActionBar-IconFrame"
local ICON_FIELDS = { "gearButton", "lureButton", "masterChefButton", "journalButton", "settingsButton", "utilityButton" }

local PANEL_DEFAULTS = CopyTable(core.PANEL_DEFAULTS)
PANEL_DEFAULTS.header = false

local plugin = core:RegisterPlugin("fishing", {
    module      = addonName,
    title       = "Forever Fishing",
    description = "Forever Fishing in Blizzard's native style: a smaller interface, the fishing bar on a native panel, a red Fishing Key button and action-button icon frames.",
    addon       = TARGET,
    defaults = {
        -- "xpieui": native style. "original": leave Forever Fishing's look alone.
        style = "xpieui",
        size  = 80,                 -- % of Forever Fishing's own size
        panel = PANEL_DEFAULTS,
    },
})

local function FF() return _G.ForeverFishing end
local function XpieStyle() return plugin.db and plugin.db.style == "xpieui" and FF() ~= nil end

local styled = false
local saved = {}            -- [region] = alpha before we faded it
local hooked = false

local function Fade(region, on)
    if not region then return end
    if on then
        if saved[region] == nil then saved[region] = region:GetAlpha() end
        region:SetAlpha(0)
    elseif saved[region] ~= nil then
        region:SetAlpha(saved[region])
        saved[region] = nil
    end
end

-- A child frame of `frame` whose backdrop edge is `edgeName`.
local function BackdropChild(frame, edgeName)
    for _, child in ipairs({ frame:GetChildren() }) do
        local backdrop = child.GetBackdrop and child:GetBackdrop()
        if backdrop and type(backdrop.edgeFile) == "string" and backdrop.edgeFile:find(edgeName, 1, true) then
            return child
        end
    end
end

-- ---------------------------------------------------------------------------
-- Size: the parent of every Forever Fishing window, scaled after Forever
-- Fishing sets its scale (it works it out from scratch each time, so this
-- never compounds). Saved positions are in UIParent's units, so windows keep
-- their place relative to the screen's centre.
-- ---------------------------------------------------------------------------
local function ApplySize()
    local ff = FF()
    local root = ff and ff.visibilityRoot
    if not root or InCombatLockdown() then return end   -- it holds secure buttons
    local factor = XpieStyle() and (plugin.db.size or 100) / 100 or 1
    if factor == 1 and not root.xuiScaled then return end
    if ff.UpdateFishingVisibilityRoot and root.xuiScaled and factor == 1 then
        root.xuiScaled = nil
        ff:UpdateFishingVisibilityRoot()   -- Forever Fishing's own scale back
        return
    end
    local base = root.xuiBase or root:GetScale()
    root.xuiBase = base
    root:SetScale(base * factor)
    root:SetSize(UIParent:GetWidth() / factor, UIParent:GetHeight() / factor)
    root.xuiScaled = true
end

-- ---------------------------------------------------------------------------
-- The bar: native panel behind it, Forever Fishing's fill, border and stripe
-- faded, a smaller title.
-- ---------------------------------------------------------------------------
local function StyleBar(on)
    local cast = FF().castButton
    if not cast then return end
    Fade(cast.surface, on)
    Fade(cast:GetHighlightTexture(), on)   -- its cyan hover tint
    Fade(cast.stripe, on)
    Fade(BackdropChild(cast, "UI-DialogBox-Gold-Border"), on)
    if cast.label then
        if on then
            cast.xuiFont = cast.xuiFont or cast.label:GetFontObject()
            cast.label:SetFontObject("GameFontNormal")
        elseif cast.xuiFont then
            cast.label:SetFontObject(cast.xuiFont)
            cast.label:SetTextColor(1, 0.84, 0.52)
        end
    end
    if on and not plugin.panel then plugin.panel = core:CreatePanel() end
    if plugin.panel then
        plugin.panel:Attach(cast)
        plugin.panel:SetStyle(plugin.db.panel)
        plugin.panel:SetActive(on)
    end
end

-- ---------------------------------------------------------------------------
-- The Fishing Key: Blizzard's red panel button under Forever Fishing's own
-- (which keeps the click and its text), pressed and lit with it.
-- ---------------------------------------------------------------------------
local function KeyText(bind)
    local font = bind:GetFontString()
    if not font then return end
    if styled then
        if bind.xuiUnbound then font:SetTextColor(1, 1, 1) else font:SetTextColor(1, 0.82, 0) end
    end
end

local function StyleKey(on)
    local bind = FF().bindButton
    if not bind then return end
    Fade(bind.surface, on)
    Fade(bind:GetHighlightTexture(), on)
    Fade(BackdropChild(bind, "UI-Tooltip-Border"), on)
    local red = bind.xuiRed
    if on and not red then
        red = CreateFrame("Button", nil, bind:GetParent(), "UIPanelButtonTemplate")
        red:EnableMouse(false)
        red:SetAllPoints(bind)
        red:SetText("")
        bind.xuiRed = red
        bind:HookScript("OnMouseDown", function() if styled then red:SetButtonState("PUSHED") end end)
        bind:HookScript("OnMouseUp", function() red:SetButtonState("NORMAL") end)
        bind:HookScript("OnEnter", function() if styled then red:LockHighlight() end end)
        bind:HookScript("OnLeave", function() red:UnlockHighlight() end)
        if bind.SetFishingKeyUnbound then
            hooksecurefunc(bind, "SetFishingKeyUnbound", function(self, unbound)
                self.xuiUnbound = unbound
                KeyText(self)
            end)
        end
    end
    if red then
        red:SetFrameStrata(bind:GetFrameStrata())
        red:SetFrameLevel(math.max(0, bind:GetFrameLevel() - 1))
        red:SetShown(on)
    end
    if on then
        KeyText(bind)
    elseif bind.SetFishingKeyUnbound then
        bind:SetFishingKeyUnbound(bind.xuiUnbound)   -- Forever Fishing's colours
    end
end

-- ---------------------------------------------------------------------------
-- Icons: the action button's frame (and its rounded mask) instead of the
-- Quickslot ring.
-- ---------------------------------------------------------------------------
local function StyleIcons(on)
    local ff = FF()
    local hasFrame = core.Kit.HasAtlas(ICON_FRAME)
    for _, field in ipairs(ICON_FIELDS) do
        local button = ff[field]
        if button and button.icon then
            Fade(button.quickslotBorder, on and hasFrame)
            local art = button.xuiFrame
            if on and hasFrame and not art then
                art = { border = button:CreateTexture(nil, "OVERLAY", nil, 1) }
                art.border:SetAtlas(ICON_FRAME)
                art.border:SetAllPoints(button)
                if core.Kit.HasAtlas(ICON_FRAME .. "-Mask") then
                    art.mask = button:CreateMaskTexture()
                    art.mask:SetAtlas(ICON_FRAME .. "-Mask")
                    art.mask:SetAllPoints(button)
                end
                button.xuiFrame = art
            end
            if art then
                local show = on and hasFrame
                art.border:SetShown(show)
                if art.mask then
                    if show and not art.masked then button.icon:AddMaskTexture(art.mask); art.masked = true
                    elseif not show and art.masked then button.icon:RemoveMaskTexture(art.mask); art.masked = false end
                end
                if show then
                    button.xuiIconPoints = button.xuiIconPoints or { button.icon:GetPoint(1) }
                    button.icon:ClearAllPoints()
                    button.icon:SetAllPoints(button)
                elseif button.xuiIconPoints then
                    -- Forever Fishing's inset (it bleeds under the Quickslot ring)
                    button.icon:ClearAllPoints()
                    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -3)
                    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 2)
                    button.xuiIconPoints = nil
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Apply
-- ---------------------------------------------------------------------------
local function Style()
    local ff = FF()
    if not ff then return end
    local on = XpieStyle() and true or false
    ApplySize()
    if not ff.castButton then return end   -- not built yet (InitializeUI)
    if not on and not styled then return end
    styled = on
    StyleBar(on)
    StyleKey(on)
    StyleIcons(on)
end

local function Hook()
    local ff = FF()
    if hooked or not ff then return end
    hooked = true
    if ff.UpdateFishingVisibilityRoot then
        hooksecurefunc(ff, "UpdateFishingVisibilityRoot", function(self)
            local root = self.visibilityRoot
            if root then root.xuiBase = root:GetScale(); root.xuiScaled = nil end
            if XpieStyle() then ApplySize() end
        end)
    end
    if ff.InitializeUI then
        hooksecurefunc(ff, "InitializeUI", function()
            if not InCombatLockdown() then Style() end
        end)
    end
end

function plugin:OnTargetLoaded()
    if self.db.panel then core.CopyDefaults(self.db.panel, PANEL_DEFAULTS) end
    Hook()
    ApplySize()   -- before Forever Fishing places its windows, if its root exists already
end

function plugin:Apply()
    Hook()
    Style()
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
    page:Slider({
        key = "size", label = "Size", icon = "INV_Misc_Spyglass_02", min = 50, max = 100, step = 5, format = "%d%%",
        description = "Every Forever Fishing window (bar, icons, Settings, Journal) together, as a share of Forever Fishing's own size. Its resize grips still work on top of this. After a change, windows drift toward the screen's centre until a /reload puts them back in place.",
    })
    page:Note("So far the fishing bar is styled: a native panel behind it, a red Fishing Key button and action-button icon frames. Settings and the Journal come next.")

    page:Tab("Panel")
    page:PanelStyle(function() return plugin.db.panel end, PANEL_DEFAULTS)
end

core:RegisterCommand("fishing", function()
    local ff = FF()
    local root = ff and ff.visibilityRoot
    core:Print(("Fishing: %s, FF %s, bar %s, root scale %s (base %s), panel %s"):format(
        core:GetPluginStatus(plugin), tostring(ff ~= nil), tostring(ff and ff.castButton ~= nil),
        root and ("%.3f"):format(root:GetScale()) or "-", root and root.xuiBase and ("%.3f"):format(root.xuiBase) or "-",
        tostring(plugin.panel ~= nil and plugin.panel.frame:IsShown())))
end, "Check the Forever Fishing module can see Forever Fishing (testing)")
