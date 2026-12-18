-- Plugins.lua  (XpieUI)
-- Plugin registry. Each plugin is its own addon, a "module" named
-- XpieUI_<Name> (MODULE_PREFIX), so it can be turned on or off in the
-- AddOns list. Its .toc has "## Dependencies: XpieUI", so this shell
-- has loaded (and XpieUIDB exists) before the module's files run. The
-- module describes itself once:
--
--   local addonName = ...
--   local plugin = XpieUI:RegisterPlugin("zygor", {
--       module      = addonName,                    -- the module's own folder
--       title       = "Zygor Guides",               -- settings page name
--       description = "...",                        -- one line for the main page
--       addon       = "ZygorGuidesViewerForever",   -- target addon folder (optional)
--       defaults    = { ... },                      -- plugin.db is filled from these
--       Migrate     = function(self, db) end,       -- optional, first run only
--       OnTargetLoaded = function(self) end,        -- target's files and the
--                                                   -- module's have run; the
--                                                   -- target's windows aren't built yet
--       OnLogin     = function(self) end,           -- after PLAYER_LOGIN
--       OnLogout    = function(self) end,           -- PLAYER_LOGOUT, even when the
--                                                   -- plugin isn't running
--       Apply       = function(self) end,           -- re-apply after settings / combat
--       BuildSettings = function(self, page) end,   -- optional settings sub-page
--       BuildModuleSettings = function(self, page) return true end, -- optional,
--                                                   -- built even when the plugin isn't
--                                                   -- running; return true if it drew
--                                                   -- anything (hides the "turned off" note)
--       GetStatus   = function(self) end,           -- optional status override
--   })
--
-- Settings stay in the shell's saved variables, XpieUIDB.plugins[id],
-- so they survive a module being turned off.
--
-- On or off is the AddOns list: a module that's off never loads. The General
-- page has a switch per module that sets the same thing (C_AddOns), applied
-- on /reload. A loaded plugin can also stand down for the session
-- (plugin.active = false), e.g. the Quest module when another quest-window
-- addon is picked: nothing of it acts, and it's off in the AddOns list from
-- the next load.
--
-- A module that can't run beside other addons lists them in INCOMPATIBLE
-- below (kept in the shell: the General page needs the list while the module
-- is off and not loaded). Turning the module on there turns those off in the
-- AddOns list too, so the next load doesn't ask to choose again.
--
-- A plugin with a target addon only runs if that addon is loaded.
-- OnTargetLoaded is called once both the target and the module have loaded,
-- whichever comes last, then OnLogin and Apply as usual.

local _, addon = ...

addon.MODULE_PREFIX = "XpieUI_"
addon.plugins = {}

-- [module folder] = addon folders it can't run beside. The module reads its
-- own entry (GetIncompatible) for its choice window and settings.
local INCOMPATIBLE = {
    ["XpieUI_Quest"] = { "DialogueUI", "Immersion" },
}

function addon:GetIncompatible(module)
    return INCOMPATIBLE[module] or {}
end

local turnedOff = {}   -- titles of plugins switched off by the migration below

local function PluginDefaults(plugin)
    return CopyTable(plugin.defaults or {})
end

function addon:InitPluginDB(plugin)
    local all = XpieUIDB.plugins
    local db = all[plugin.id]
    if type(db) ~= "table" then
        db = {}
        all[plugin.id] = db
        if plugin.Migrate then self:SafeCall(plugin.Migrate, plugin, db) end
    end
    self.CopyDefaults(db, PluginDefaults(plugin))
    plugin.db = db
end

-- Before 0.11 every plugin was built into the shell, with an "enabled"
-- setting. One that was off is turned off in the AddOns list instead.
local function MigrateEnabled(plugin)
    if plugin.db.enabled == nil then return end
    local wasOff = plugin.db.enabled == false
    plugin.db.enabled = nil
    if wasOff and plugin.module then
        addon:TurnOffModule(plugin)
        turnedOff[#turnedOff + 1] = plugin.title
    end
end

-- plugin:SetOption(key, value): sets a top-level plugin setting and re-applies.
local function PluginSetOption(plugin, key, value)
    local default = PluginDefaults(plugin)[key]
    if default == nil then return end
    if type(default) == "boolean" then value = not not value end
    plugin.db[key] = value
    addon:SettingsChanged()
end

local function CallTargetLoaded(plugin)
    if plugin.targetLoaded then return end
    plugin.targetLoaded = true
    if plugin.active and plugin.OnTargetLoaded then
        addon:SafeCall(plugin.OnTargetLoaded, plugin)
    end
end

-- Settings ready: the plugin's db, then whether it runs.
local function SetUpPlugin(plugin)
    addon:InitPluginDB(plugin)
    plugin.active = true
    MigrateEnabled(plugin)
end

function addon:RegisterPlugin(id, plugin)
    assert(type(id) == "string" and not self:GetPlugin(id), "XpieUI: bad or duplicate plugin id")
    plugin.id = id
    plugin.title = plugin.title or id
    plugin.SetOption = PluginSetOption
    self.plugins[#self.plugins + 1] = plugin
    -- Normally the shell has loaded already (Dependencies); if not, its own
    -- ADDON_LOADED sets the plugin up.
    if self.shellLoaded then SetUpPlugin(plugin) end
    return plugin
end

function addon:GetPlugin(id)
    for _, plugin in ipairs(self.plugins) do
        if plugin.id == id then return plugin end
    end
end

-- Running = loaded, not stood down, and its target (if any) is loaded.
function addon:IsPluginRunning(plugin)
    return plugin.active and (not plugin.addon or plugin.targetLoaded) or false
end

-- One-line status for a loaded plugin (its page, the General page).
function addon:GetPluginStatus(plugin)
    if plugin.GetStatus then
        local status = plugin:GetStatus()
        if status then return status end
    end
    if plugin.addon and not plugin.targetLoaded then
        local _, _, _, _, reason = C_AddOns.GetAddOnInfo(plugin.addon)
        if reason == "MISSING" then
            return "|cff808080" .. plugin.addon .. " is not installed|r"
        elseif reason == "DISABLED" then
            return "|cff808080" .. plugin.addon .. " is turned off in the AddOns list|r"
        end
        return "|cff808080" .. plugin.addon .. " is not loaded|r"
    end
    if not plugin.active then
        return "|cff808080Off|r"
    end
    return "|cff40ff40Active|r"
end

-- Our own ADDON_LOADED: saved variables are ready.
function addon:OnShellLoaded()
    self.shellLoaded = true
    for _, plugin in ipairs(self.plugins) do
        if not plugin.db then SetUpPlugin(plugin) end
    end
end

-- A module's ADDON_LOADED (all its files have run) or a target's.
function addon:OnOtherAddonLoaded(name)
    for _, plugin in ipairs(self.plugins) do
        if plugin.db and plugin.addon then
            if plugin.addon == name and (not plugin.module or C_AddOns.IsAddOnLoaded(plugin.module)) then
                CallTargetLoaded(plugin)
            elseif plugin.module == name and C_AddOns.IsAddOnLoaded(plugin.addon) then
                CallTargetLoaded(plugin)
            end
        end
    end
end

function addon:OnPlayerLogin()
    for _, title in ipairs(turnedOff) do
        self:Print(("%s was off in XpieUI's settings: it's now turned off in the AddOns list instead."):format(title))
    end
    wipe(turnedOff)
    for _, plugin in ipairs(self.plugins) do
        if plugin.OnLogin and self:IsPluginRunning(plugin) then
            self:SafeCall(plugin.OnLogin, plugin)
        end
    end
end

-- Every loaded plugin, running or not: it may have something to put back.
function addon:OnPlayerLogout()
    for _, plugin in ipairs(self.plugins) do
        if plugin.OnLogout then self:SafeCall(plugin.OnLogout, plugin) end
    end
end

-- ---------------------------------------------------------------------------
-- Modules: every installed XpieUI_* addon, loaded or not
-- ---------------------------------------------------------------------------
-- Switched this session: [folder] = true/false. The AddOns list itself only
-- changes what loads next time, so this remembers what the player picked.
local wanted = {}

-- { name, title, notes, plugin, plugins } for each installed module, in
-- AddOns-list order. A module can hold more than one plugin (XpieUI_Fishing:
-- one per fishing addon): plugins lists them all, plugin is the first, and
-- the title and notes are the module's own (its toc's).
function addon:GetModules()
    local modules = {}
    for i = 1, C_AddOns.GetNumAddOns() do
        local name, title, notes = C_AddOns.GetAddOnInfo(i)
        if name and name:sub(1, #self.MODULE_PREFIX) == self.MODULE_PREFIX then
            local plugins = {}
            for _, p in ipairs(self.plugins) do
                if p.module == name then plugins[#plugins + 1] = p end
            end
            local plugin = plugins[1]
            local single = #plugins == 1
            title = single and plugin.title or (title or name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                :gsub("^XpieUI:%s*", "")
            modules[#modules + 1] = {
                name = name,
                title = title,
                notes = single and plugin.description or notes,
                icon = C_AddOns.GetAddOnMetadata(name, "IconTexture"),
                plugin = plugin,
                plugins = plugins,
            }
        end
    end
    return modules
end

function addon:IsModuleEnabled(name)
    if wanted[name] ~= nil then return wanted[name] end
    local _, _, _, _, reason = C_AddOns.GetAddOnInfo(name)
    return reason ~= "DISABLED"
end

-- Loaded and acting this session.
local function ModuleRunning(module)
    if not C_AddOns.IsAddOnLoaded(module.name) then return false end
    if not module.plugins or #module.plugins == 0 then return true end
    for _, plugin in ipairs(module.plugins) do
        if plugin.active then return true end
    end
    return false
end

-- Saved now, applied on /reload. No StaticPopup: an addon-defined popup
-- taints Blizzard's gamepad UI when it closes (ADDON_ACTION_FORBIDDEN on
-- SetPreferredGamepadInteractTarget). The settings window shows a Reload UI
-- button instead.
-- Turning a module on also turns off the installed addons it can't run
-- beside (as its own "use XpieUI" choice does); turning it back off before a
-- reload turns those on again.
local othersOff = {}   -- [module folder] = addons its switch turned off this session

function addon:SetModuleEnabled(name, enabled)
    enabled = not not enabled
    if enabled then
        C_AddOns.EnableAddOn(name)
        local off = othersOff[name] or {}
        for _, other in ipairs(self:GetIncompatible(name)) do
            local _, _, _, _, reason = C_AddOns.GetAddOnInfo(other)
            if reason ~= "MISSING" and reason ~= "DISABLED" then
                C_AddOns.DisableAddOn(other)
                off[#off + 1] = other
                self:Print(("%s turned off in the AddOns list (after a reload): it can't run beside this module."):format(other))
            end
        end
        othersOff[name] = off
    else
        C_AddOns.DisableAddOn(name)
        for _, other in ipairs(othersOff[name] or {}) do C_AddOns.EnableAddOn(other) end
        othersOff[name] = nil
    end
    C_AddOns.SaveAddOns()
    wanted[name] = enabled
    self:RefreshSettings()
end

-- Called by a plugin that stands down for the session and stays off.
function addon:TurnOffModule(plugin)
    plugin.active = false
    if plugin.module then
        C_AddOns.DisableAddOn(plugin.module)
        C_AddOns.SaveAddOns()
        wanted[plugin.module] = false
    end
end

function addon:NeedsReload()
    for _, module in ipairs(self:GetModules()) do
        if self:IsModuleEnabled(module.name) ~= ModuleRunning(module) then return true end
    end
    return false
end

-- One-line status for any module (General page, /xui status).
function addon:GetModuleStatus(module)
    local enabled, running = self:IsModuleEnabled(module.name), ModuleRunning(module)
    if running and not enabled then return "|cffffd200Off after /reload|r" end
    if not running and enabled then return "|cffffd200On after /reload|r" end
    local plugins = module.plugins or {}
    if #plugins > 1 then
        -- One part per plugin: "Forever Fishing: Active · The Fishing Log: ..."
        local parts = {}
        for _, plugin in ipairs(plugins) do
            parts[#parts + 1] = plugin.title .. ": " .. self:GetPluginStatus(plugin)
        end
        return table.concat(parts, "  ·  ")
    end
    if module.plugin then return self:GetPluginStatus(module.plugin) end
    return "|cff808080Off in the AddOns list|r"
end
