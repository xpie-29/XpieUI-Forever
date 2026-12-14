-- Quest.lua  (XpieUI_Quest module)
-- Blizzard's own quest, gossip and book windows, kept native, with a few
-- additions (plan: docs/quest-plan.md):
--   * Choice.lua    this module or an incompatible quest-window addon
--                   (INCOMPATIBLE below): only one can run
--   * Position.lua  one shared, saved position for the three windows
--   * Fonts.lua     Font Size for Blizzard's quest fonts
--   * HideUI.lua    the rest of the UI fades while a window is open
--   * Camera.lua    the camera turns to the speaker and zooms in a little
--   * Keys.lua      keyboard controls and tooltips at the cursor (keyboard
--                   & mouse only), Badges.lua their numbers and key hints
--   * Spoken.lua    Spoken's controls on the windows (when Spoken is installed)
--
-- The module has no target addon: it works on Blizzard's frames. It stands
-- down (no hooks act) while one of those is loaded, until the player picks.
-- Picking the other addon turns this module off in the AddOns list.

local addonName, ns = ...
local core = XpieUI

-- Quest-window addons this module can't run beside. Folder names: used to
-- find them and in the text the player reads. Listed in the shell
-- (INCOMPATIBLE in Core/Plugins.lua), which needs them while this module is
-- off; to cover another one, add it there. The choice window, the Quest
-- Module setting and the General page's Quest Windows switch follow.
local INCOMPATIBLE = core:GetIncompatible(addonName)

-- Camera addons the Speaker Camera stands down for: listed in CameraRecovery.lua,
-- next to the crash recovery that needs them too.
local CAMERA_ADDONS = ns.CAMERA_ADDONS

local plugin = core:RegisterPlugin("quest", {
    module      = addonName,
    title       = "Quest Windows",
    description = "Blizzard's quest, gossip and book windows with one shared position you can move.",
    defaults = {
        fontSize = 100,   -- % of Blizzard's quest font sizes
        hideUI   = true,  -- fade the rest of the UI while a window is open
        keyboard = true,  -- keyboard controls, badges and hints (keyboard & mouse only)
        camera   = true,  -- Speaker Camera
        spoken   = true,  -- Spoken Integration (only when Spoken is installed)
        spokenLight = "ffffff",   -- Parchment Highlight: white: Spoken's deep red
        spokenDark  = "ffd100",   -- Dark Highlight: Spoken's gold
        spokenBoxLocked = false,  -- Lock Spoken Box; spokenBoxPos = { x, y } once dragged (its top centre
                                  -- against the screen's; absent = top centre); spokenBoxW/H once sized
                                  -- by its corner (absent = 340 wide, as tall as the line)
        -- cameraBaseline: the player's own camera settings, saved at each clean
        -- logout, to put right a crash mid-conversation
        -- (CameraRecovery.lua)
        -- point: { left, top } of the windows in UIParent units (absent =
        -- where Blizzard puts them). Set by dragging or Move Windows.
    },
})
core.questPlugin = plugin

-- ---------------------------------------------------------------------------
-- Incompatible quest-window addons
-- ---------------------------------------------------------------------------
local function IsInstalled(name)
    local _, _, _, _, reason = C_AddOns.GetAddOnInfo(name)
    return reason ~= "MISSING"
end

local function IsLoaded(name)
    return C_AddOns.IsAddOnLoaded(name) and true or false
end

local function Filter(test)
    local list = {}
    for _, name in ipairs(INCOMPATIBLE) do
        if test(name) then list[#list + 1] = name end
    end
    return list
end

-- The ones in the AddOns folder, and the ones running now.
function plugin:InstalledOthers() return Filter(IsInstalled) end
function plugin:LoadedOthers() return Filter(IsLoaded) end

-- A camera addon loaded, or enabled for this character (the shell's).
function plugin:CameraAddonPresent()
    return ns:CameraAddonPresent()
end

function plugin:OtherAddonLoaded()
    return #self:LoadedOthers() > 0
end

-- "A", "A or B", "A, B or C" (or "and")
function plugin:JoinNames(list, word)
    if #list <= 1 then return list[1] or "" end
    return table.concat(list, ", ", 1, #list - 1) .. " " .. (word or "or") .. " " .. list[#list]
end

-- Running for real: turned on at load, and no other addon is holding the
-- quest windows. Every feature checks this before acting.
function plugin:IsLive()
    return core:IsPluginRunning(self) and not self:OtherAddonLoaded()
end

-- XpieUI's module: every incompatible addon off, for every character
-- (Forever ignores the character argument; the probe showed no-name calls
-- change them all).
function plugin:UseXpieUI()
    for _, name in ipairs(self:InstalledOthers()) do C_AddOns.DisableAddOn(name) end
    C_AddOns.EnableAddOn(addonName)
    C_AddOns.SaveAddOns()
    ReloadUI()
end

-- Another addon's windows: that one on, the rest of the list off, and this
-- module off in the AddOns list. When it's the only one already running (the
-- choice window), nothing of ours was hooked, so no reload is needed.
function plugin:UseOtherAddon(chosen)
    core:TurnOffModule(self)
    local reload = not IsLoaded(chosen)
    C_AddOns.EnableAddOn(chosen)
    for _, name in ipairs(self:InstalledOthers()) do
        if name ~= chosen then
            C_AddOns.DisableAddOn(name)
            if IsLoaded(name) then reload = true end
        end
    end
    C_AddOns.SaveAddOns()
    if reload then
        ReloadUI()
    else
        core:RefreshSettings()   -- nothing hooked: no "reload needed" notice
        core:Print(("Quest windows: using %s. To switch back, turn Quest Windows on on the General page of /xui and reload: that turns %s off too. Turning Quest Windows on in the AddOns list instead, turn %s off there as well."):format(chosen, chosen, chosen))
    end
end

function plugin:GetStatus()
    if self.active and self:OtherAddonLoaded() then
        return ("|cffffd200Waiting: choose XpieUI or %s|r"):format(self:JoinNames(self:LoadedOthers()))
    end
    if not self.active and self:OtherAddonLoaded() then
        return ("|cff808080Off: %s handles quests|r"):format(self:JoinNames(self:LoadedOthers()))
    end
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
-- Returns true when it drew anything (Settings shows the "turned off" note
-- otherwise).
function plugin:BuildModuleSettings(page)
    local installed = self:InstalledOthers()
    if #installed == 0 then return false end
    page:Tab("General")
    page:Header("Quest Module")
    page:Dropdown({
        label = "Quest Module", icon = "INV_Misc_Book_09",
        description = "Which addon draws the quest, gossip and book windows. Switching reloads the UI.",
        confirmOnly = true,   -- every pick reloads the UI: no D-pad stepping
        values = function()
            local values = { { key = "xpieui", label = "XpieUI" } }
            for _, name in ipairs(installed) do values[#values + 1] = { key = name, label = name } end
            return values
        end,
        get = function()
            if plugin.active and plugin:OtherAddonLoaded() then return nil end   -- not chosen yet
            if plugin.active then return "xpieui" end
            return plugin:LoadedOthers()[1] or installed[1]
        end,
        set = function(value)
            if value == "xpieui" then plugin:UseXpieUI() else plugin:UseOtherAddon(value) end
        end,
    })
    page:Note(("XpieUI keeps Blizzard's own windows. %s replace%s them. Only one can run: switching turns the others off and reloads the UI."):format(
        self:JoinNames(installed, "and"), #installed == 1 and "s" or ""))
    return true
end

function plugin:BuildSettings(page)
    if self:OtherAddonLoaded() then return end   -- waiting for the choice
    page:Tab("General")
    page:Header("Reading")
    page:Slider({ key = "fontSize", label = "Font Size", icon = "INV_Misc_Note_01", min = 80, max = 150, step = 5, format = "%d%%",
        description = "Size of the quest text in the quest, gossip and book windows. The windows keep their size; long text scrolls. Quest text in the map and quest log follows." })
    page:Checkbox({ key = "hideUI", label = "Hide UI While Talking", icon = "Ability_Stealth",
        description = "While a quest, gossip or book window is open, the rest of the interface fades out. It comes back when the window closes, or at once if combat starts." })

    page:Header("Camera")
    page:Checkbox({ key = "camera", label = "Speaker Camera", icon = "Ability_Hunter_EagleEye",
        description = "While talking to an NPC, the camera turns to them, moves them to the side away from the window and zooms in a little (never out). It goes back when the window closes, or at once if combat starts. Off while " .. table.concat(CAMERA_ADDONS, " or ") .. " is loaded." })

    if self:SpokenAvailable() then
        page:Tab("Spoken")
        page:Header("Spoken")
        page:Checkbox({ key = "spoken", label = "Spoken Integration", icon = "UI_Chat",
            description = "Spoken's controls (Play/Stop, Previous, Next and Report) sit at the top of the quest, gossip and book windows, and the words being read are highlighted in the window's own text. Spoken's own player and subtitles stay hidden while a window is open. Off: Spoken works exactly as it does on its own." })
        page:Note("For every other line (zone lore, bosses, books and chatter), choose the XpieUI narrator style in Spoken's settings: those lines then show in XpieUI's small box at the top of the screen, with the words highlighted. Lines a quest, gossip or book window shows stay in that window.")
        page:Checkbox({ key = "spokenBoxLocked", label = "Lock Spoken Box", icon = "INV_Misc_Key_03",
            description = "Off: the small box shows while this window is open (and while a line is read): drag it with the left mouse button to put it anywhere, and drag its bottom-right corner to size it. Its size then stays as set, whatever the line; longer lines scroll inside it. On: it stays put at that place and size, and clicks pass through it, except on its buttons." })
        page:Button("Reset Spoken Box Position And Size", function()
            plugin.db.spokenBoxPos = nil
            plugin.db.spokenBoxW, plugin.db.spokenBoxH = nil, nil
            if plugin.PlaceSpokenBox then plugin.PlaceSpokenBox() end
        end)
        local swatches = {
            { hex = "ffffff", name = "White" },
            { hex = "ffd100", name = "Gold" },
            { hex = "0070dd", name = "Bright Blue" },
            { hex = "9c1a1a", name = "Spoken Red" },
            { hex = "1e7a1e", name = "Green" },
            { hex = "2b1a0e", name = "Black-Brown" },
            { hex = "class", name = "Class Colour", boxText = "class",
              rgb = function() return core.HexToRGB(plugin:ClassColorHex() or "ffffff") end },
        }
        page:ColorChoice({ key = "spokenLight", label = "Parchment Highlight", icon = "INV_Scroll_03", swatches = swatches,
            description = "The words being read, on Blizzard's parchment pages. Pick a swatch (the last is your class colour) or type a hex colour (rrggbb)." })
        page:ColorChoice({ key = "spokenDark", label = "Dark Highlight", icon = "INV_Misc_StoneTablet_04", swatches = swatches,
            description = "The words being read on dark pages: Quest Text Contrast's dark parchment, stone and metal books, and the small box that carries on a line after its window closes." })
        page:Button("Reset Colours", function()
            plugin.db.spokenLight, plugin.db.spokenDark = plugin.SPOKEN_LIGHT, plugin.SPOKEN_DARK
            plugin:Apply()
            core:RefreshSettings()
        end)
    end

    page:Tab("General")
    page:Header("Keyboard")
    page:Checkbox({ key = "keyboard", label = "Keyboard Controls", icon = "INV_Misc_Key_13",
        description = "Keyboard & mouse only (off while the controller UI is on): W/S or arrows move the highlight, A/D move across rewards or turn book pages, Space picks or accepts, 1-9 pick directly, Esc closes. Adds number badges and Space/Esc hints." })
    page:Note("While a window is open, tooltips appear at the mouse instead of the screen corner (keyboard & mouse).")

    page:Tab("Position")
    page:Header("Window Position")
    page:Note("The quest, gossip and book windows share one position. Drag any of them by its title bar, or use Move Windows (works with a controller: D-pad moves, A saves, B cancels).")
    page:Button("Move Windows", function() plugin:StartMoveMode() end)
    page:Button("Reset Position", function() plugin:ResetPosition() end)
    local where = page:Note("")
    page.refreshers[#page.refreshers + 1] = function()
        local point = plugin.db.point
        where:SetText(point and ("Saved position: %d, %d"):format(point[1], point[2])
            or "Using Blizzard's position.")
    end
end

-- ---------------------------------------------------------------------------
-- Start-up
-- ---------------------------------------------------------------------------
function plugin:OnLogin()
    -- Leftovers from the probe build (Delivery 0). Its dragged spot becomes
    -- the saved position if none was set yet.
    if XpieUIDB.probeMovePoint and not self.db.point then
        self.db.point = XpieUIDB.probeMovePoint
    end
    XpieUIDB.probeMovePoint = nil
    -- Earlier parchment defaults (Spoken's red, then blue) move to white once.
    if not self.db.spokenLightV3 then
        if self.db.spokenLight == "9c1a1a" or self.db.spokenLight == "0070dd" then self.db.spokenLight = "ffffff" end
        self.db.spokenLightV2, self.db.spokenLightV3 = nil, true
    end
    XpieUIDB.probeLog = nil

    if self:OtherAddonLoaded() then
        self:ShowChoice()
    else
        self:InitPosition()
        self:InitHideUI()
        self:InitCamera()
        self:InitKeys()
        self:InitBadges()
        self:InitSpoken()
        self:Apply()
    end
end

-- After a setting changed (and once at login).
function plugin:Apply()
    if not self:IsLive() then return end
    self:ApplyFonts()
    if self.UpdateHideUI then self.UpdateHideUI() end
    self:CameraSettingChanged()
    if self.UpdateCamera then self.UpdateCamera() end
    if self.UpdateKeys then self.UpdateKeys() end
    if self.UpdateSpoken then self.UpdateSpoken() end
    if self.PlaceSpokenBox then self.PlaceSpokenBox() end
end
