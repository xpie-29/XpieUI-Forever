-- GoFishing.lua  (XpieUI_Fishing module, loaded first)
-- One fishing system out of the module's two halves, so Forever Fishing and
-- The Fishing Log read as one feature Blizzard added, with either addon alone
-- or both. ForeverFishing.lua and FishingLog.lua never read each other: each
-- tells this hub what it has (ns.Fishing), and the hub joins them up.
--
--   * Go Fishing: one switch. The "Go Fishing" macro (/xui fish) starts or
--     stops both halves together. Each registers a part:
--       ns.Fishing:Register(id, {
--           title   = "...",
--           order   = 10,                 -- start order (low first)
--           casting = true,               -- it casts (one key) when on
--           leads   = false,              -- its own "on" doesn't start the others
--           IsOn    = function() end,     -- its own real state
--           Start   = function() end,     -- both safe to call when already so
--           Stop    = function() end,
--       })
--     and reports its own changes (its close button, its slash command) with
--     Changed(id, on), so the others follow.
--   * Rows: a module with something to show on the fishing window publishes it
--     (SetInfo); a module whose window shows it says so (SetHost) and listens
--     (OnInfo). Actions (SetAction / Run) are what a row's button does.

local _, ns = ...
local core = XpieUI

local F = {
    parts = {}, order = {}, reported = {},
    info = {}, listeners = {},
    actions = {}, hosts = {},
}
ns.Fishing = F

local MACRO = "Go Fishing"
local MACRO_ICON = 136245          -- Interface\Icons\Trade_Fishing
local MACRO_BODY = "/xui fish"
local SETTLE = 3                   -- s after login before a part's own "on" pulls the others in

local busy = false                 -- inside Start / Stop: parts' own reports are ours
local settledAt                    -- GetTime() after which "on" reports are followed

-- ---------------------------------------------------------------------------
-- Parts
-- ---------------------------------------------------------------------------
function F:Register(id, part)
    part.id = id
    if not self.parts[id] then self.order[#self.order + 1] = id end
    self.parts[id] = part
    table.sort(self.order, function(a, b)
        return (self.parts[a].order or 50) < (self.parts[b].order or 50)
    end)
end

function F:HasParts() return next(self.parts) ~= nil end

local function PartOn(part)
    local ok, on = pcall(part.IsOn)
    return ok and on and true or false
end

function F:IsOn()
    for _, id in ipairs(self.order) do
        if PartOn(self.parts[id]) then return true end
    end
    return false
end

-- Another part that casts: a part that also could stands its casting down.
function F:OtherCaster(id)
    for _, other in ipairs(self.order) do
        if other ~= id and self.parts[other].casting then return other end
    end
end

local function Each(method)
    busy = true
    for _, id in ipairs(F.order) do
        local part = F.parts[id]
        if part[method] then core:SafeCall(part[method], part) end
    end
    busy = false
    for _, id in ipairs(F.order) do F.reported[id] = PartOn(F.parts[id]) end
end

function F:Start()
    if InCombatLockdown() then
        core:Print("You can't start fishing in combat.")
        return
    end
    Each("Start")
end

function F:Stop()
    if InCombatLockdown() then
        core:Print("You can't stop fishing in combat.")
        return
    end
    Each("Stop")
end

function F:Toggle()
    if not self:HasParts() then
        core:Print("Go Fishing needs Forever Fishing or The Fishing Log turned on in the AddOns list.")
        return
    end
    if self:IsOn() then self:Stop() else self:Start() end
end

-- A part turned itself on or off (its own close button, its own command):
-- the others follow. Off always; on only once login has settled, so an addon
-- reopening its window at login doesn't start fishing (and swap gear).
-- A part with leads = false only follows: its own "on" (an addon opening its
-- window by itself) starts nothing else.
function F:Changed(id, on)
    on = on and true or false
    if busy or (self.reported[id] or false) == on then return end
    self.reported[id] = on
    if InCombatLockdown() then return end
    if on then
        local part = self.parts[id]
        if part and part.leads ~= false and settledAt and GetTime() >= settledAt then self:Start() end
    else
        self:Stop()
    end
end

-- ---------------------------------------------------------------------------
-- Rows on the fishing window
-- ---------------------------------------------------------------------------
function F:SetInfo(key, value)
    if self.info[key] == value then return end
    self.info[key] = value
    for _, fn in ipairs(self.listeners) do core:SafeCall(fn, key, value) end
end

function F:GetInfo(key) return self.info[key] end

-- fn(key, value); key "host" when a window starts or stops showing the rows.
function F:OnInfo(fn) self.listeners[#self.listeners + 1] = fn end

function F:SetHost(id, on)
    on = on and true or nil
    if self.hosts[id] == on then return end
    self.hosts[id] = on
    for _, listener in ipairs(self.listeners) do core:SafeCall(listener, "host", self:HasHost()) end
end

function F:HasHost()
    return next(self.hosts) ~= nil
end

function F:SetAction(name, fn) self.actions[name] = fn end
function F:HasAction(name) return self.actions[name] ~= nil end

function F:Run(name, ...)
    local fn = self.actions[name]
    if fn then core:SafeCall(fn, ...) end
end

-- ---------------------------------------------------------------------------
-- The Go Fishing macro: made once (account-wide), then put on the cursor to
-- drop on an action bar.
-- ---------------------------------------------------------------------------
F.MACRO = MACRO

function F:PickupMacro()
    if InCombatLockdown() then
        core:Print("Macros can't be picked up in combat.")
        return
    end
    local index = GetMacroIndexByName(MACRO)
    if not index or index == 0 then
        local ok, made = pcall(CreateMacro, MACRO, MACRO_ICON, MACRO_BODY)
        if not ok or not made or made == 0 then
            core:Print("There's no room for the " .. MACRO .. " macro: delete one of your account macros, then try again.")
            return
        end
        index = made
    end
    PickupMacro(index)
end

core:RegisterCommand("fish", function() F:Toggle() end, "Go Fishing: start or stop fishing (the " .. MACRO .. " macro)")

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
    settledAt = GetTime() + SETTLE
    C_Timer.After(SETTLE, function()
        for _, id in ipairs(F.order) do F.reported[id] = PartOn(F.parts[id]) end
    end)
end)
