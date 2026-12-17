-- Core.lua  (XpieUI)
-- Namespace, saved variables, slash commands and the re-apply loop.
-- Ported from XpieHUD_Core/Core.lua (quest window features left out).

local addonName, addon = ...

_G.XpieUI = addon

addon.name = addonName
local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
addon.version = GetMetadata and GetMetadata(addonName, "Version") or "?"

-- ---------------------------------------------------------------------------
-- Game version. XpieUI runs on every WoW: Retail, Forever and the Classic
-- versions. A tool or module that only fits some of them checks these flags
-- (and still checks for the API or art it uses: a patch can add or remove it).
--   addon.GAME         "Retail" | "Forever" | "Classic Era" | "TBC" | "Wrath"
--                      | "Cata" | "Mists" | "Unknown"
--   addon.IS_RETAIL    the current retail expansion (WOW_PROJECT_MAINLINE)
--   addon.IS_FOREVER   WoW Forever (WOW_PROJECT_CAMELOT, 18)
--   addon.IS_CLASSIC   any Classic version (Era, TBC, Wrath, Cata, Mists)
--   addon.IS_CLASSIC_ERA / IS_TBC / IS_WRATH / IS_CATA / IS_MISTS
--   addon.INTERFACE    the client's toc number (16001, 120107, 11509, ...)
-- ---------------------------------------------------------------------------
do
    local project = WOW_PROJECT_ID
    local function Is(constant, fallback)
        local value = _G[constant] or fallback
        return value ~= nil and project == value
    end
    addon.IS_RETAIL      = Is("WOW_PROJECT_MAINLINE", 1)
    addon.IS_FOREVER     = Is("WOW_PROJECT_CAMELOT", 18)
    addon.IS_CLASSIC_ERA = Is("WOW_PROJECT_CLASSIC", 2)
    addon.IS_TBC         = Is("WOW_PROJECT_BURNING_CRUSADE_CLASSIC", 5)
    addon.IS_WRATH       = Is("WOW_PROJECT_WRATH_CLASSIC", 11)
    addon.IS_CATA        = Is("WOW_PROJECT_CATACLYSM_CLASSIC", 14)
    addon.IS_MISTS       = Is("WOW_PROJECT_MISTS_CLASSIC", 19)
    addon.IS_CLASSIC = addon.IS_CLASSIC_ERA or addon.IS_TBC or addon.IS_WRATH or addon.IS_CATA or addon.IS_MISTS
    addon.GAME = addon.IS_RETAIL and "Retail" or addon.IS_FOREVER and "Forever"
        or addon.IS_CLASSIC_ERA and "Classic Era" or addon.IS_TBC and "TBC"
        or addon.IS_WRATH and "Wrath" or addon.IS_CATA and "Cata"
        or addon.IS_MISTS and "Mists" or "Unknown"
    addon.INTERFACE = select(4, GetBuildInfo())
end

-- Shell-level settings. Plugin (module) settings live in XpieUIDB.plugins[id].
addon.defaults = {
    plugins = {},
}

-- Fill missing settings from defaults. Tables are deep-copied, and merged into
-- existing tables, so new fields added later appear without overwriting the
-- player's choices.
local function CopyDefaults(db, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(db[key]) ~= "table" then
                db[key] = CopyTable(value)
            else
                CopyDefaults(db[key], value)
            end
        elseif db[key] == nil then
            db[key] = value
        end
    end
end
addon.CopyDefaults = CopyDefaults

function addon:Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff70d5ffXpieUI:|r " .. tostring(message))
    end
end

-- Run fn, reporting any error to the error handler (BugSack) without stopping
-- the caller, so one broken plugin can't break the others.
function addon:SafeCall(fn, ...)
    return xpcall(fn, geterrorhandler(), ...)
end

-- ---------------------------------------------------------------------------
-- Slash commands: shell + plugin subcommands
-- ---------------------------------------------------------------------------
addon.commands = {}   -- ordered: { verb, fn, help }

function addon:RegisterCommand(verb, fn, help)
    self.commands[#self.commands + 1] = { verb = verb:lower(), fn = fn, help = help }
end

local function HandleSlashCommand(input)
    -- Lowercase only the command word; arguments keep their case.
    local verb, rest = strtrim(input or ""):match("^(%S*)%s*(.-)$")
    local command = string.lower(verb or "")
    local arg = rest ~= "" and rest or nil
    if command == "" then
        addon:OpenSettings()
        return
    end
    for _, entry in ipairs(addon.commands) do
        if entry.verb == command then
            entry.fn(arg)
            return
        end
    end
    addon:Print("Commands:")
    addon:Print("  |cffffffff/xui|r - open settings")
    for _, entry in ipairs(addon.commands) do
        addon:Print(("  |cffffffff/xui %s|r - %s"):format(entry.verb, entry.help or ""))
    end
end

SLASH_XPIEUI1 = "/xui"
SLASH_XPIEUI2 = "/xpieui"
SlashCmdList.XPIEUI = HandleSlashCommand

addon:RegisterCommand("reset", function()
    local now = GetTime()
    if addon.resetPendingUntil and now <= addon.resetPendingUntil then
        addon:Reset()
    else
        addon.resetPendingUntil = now + 15
        addon:Print("Type |cffffffff/xui reset|r again within 15 seconds to confirm.")
    end
end, "Reset all settings (confirm twice)")

addon:RegisterCommand("status", function()
    addon:Print(("version %s on %s (interface %s)"):format(addon.version, addon.GAME, tostring(addon.INTERFACE)))
    local modules = addon:GetModules()
    if #modules == 0 then
        addon:Print("  No modules installed.")
    end
    for _, module in ipairs(modules) do
        addon:Print(("  %s: %s"):format(module.title, addon:GetModuleStatus(module)))
    end
end, "Show each module's state")

-- ---------------------------------------------------------------------------
-- Options
-- ---------------------------------------------------------------------------
-- Central re-apply entry point: settings changes and post-combat catch-up.
-- Waits until combat ends so nothing is changed while frames are protected.
function addon:ApplyAll()
    if not self.ready or not XpieUIDB then return end
    if InCombatLockdown() then
        self.applyPending = true
        return
    end
    self:SafeCall(self.ApplyTweaks, self)
    self:SafeCall(self.ApplyAddonDrawer, self)
    self:SafeCall(self.ApplyBarStack, self)
    self:SafeCall(self.ApplyChat, self)
    self:SafeCall(self.ApplyMinimap, self)
    self:SafeCall(self.ApplyArtPanels, self)
    for _, plugin in ipairs(self.plugins) do
        if plugin.Apply and self:IsPluginRunning(plugin) then
            self:SafeCall(plugin.Apply, plugin)
        end
    end
end

-- Called after a setting changed (directly or nested, e.g. a panel style).
function addon:SettingsChanged()
    self:ApplyAll()
    self:RefreshSettings()
end

function addon:Reset()
    wipe(XpieUIDB)
    CopyDefaults(XpieUIDB, self.defaults)
    for _, plugin in ipairs(self.plugins) do self:InitPluginDB(plugin) end
    self.resetPendingUntil = nil
    self:SettingsChanged()
    self:Print("Settings reset to defaults. Modules stay on or off as set in the AddOns list.")
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_LOGOUT")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            XpieUIDB = type(XpieUIDB) == "table" and XpieUIDB or {}
            CopyDefaults(XpieUIDB, addon.defaults)
            XpieUIDB.barsProbe = nil   -- left by a 0.11 test build
            XpieUIDB.microProbe = nil  -- left by a Fishing test build
            XpieUIDB.minimapProbe = nil -- left by the minimap test build
            XpieUIDB.scaleProbe = nil   -- left by the action bar scale test build
            addon:OnShellLoaded()
        else
            addon:OnOtherAddonLoaded(arg1)
        end
    elseif event == "PLAYER_LOGIN" then
        addon.ready = true
        addon:CreateSettings()
        addon:SafeCall(addon.HookTweaks, addon)
        addon:SafeCall(addon.HookBarStack, addon)
        addon:OnPlayerLogin()
        addon:ApplyAll()
    elseif event == "PLAYER_REGEN_ENABLED" and addon.applyPending then
        addon.applyPending = nil
        addon:ApplyAll()
    elseif event == "PLAYER_LOGOUT" then
        -- Each plugin's OnLogout puts back what it changed (the Quest
        -- module's camera, then its crash-recovery baseline).
        addon:OnPlayerLogout()
    end
end)
