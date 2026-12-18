-- ShortestPath.lua  (XpieUI_ForeverCore module: the ForeverCore page's Shortest Path tab)
-- Quick switches for which guide Shortest Path Forever follows: Zygor's or
-- RestedXP's. Its own options (Options > AddOns > Shortest Path Forever >
-- Guides: "Follow Zygor guides", "Follow RestedXP guides") flipped through
-- the game's Settings system, exactly as ticking them there does (their own
-- refresh runs). Shortest Path's saved settings are never written directly.
--
--   /xui follow zygor   Follow Zygor guides on / off
--   /xui follow rxp     Follow RestedXP guides on / off
--   /xui follow         what it follows now
-- "Make Macros" (on the tab) puts a "Follow Zygor" and a "Follow RXP" macro
-- in your account macros, to drag onto an action bar.
--
-- Shortest Path Forever internals used (checked against 1.59.3,
-- UI/Settings.lua, UI/SettingsGuides.lua): its options are Settings API
-- settings named "ShortestPathForever_<key>", keys "zygor" and "restedxp".

local _, ns = ...
local core = XpieUI

local TARGET = "ShortestPathForever"

local GUIDES = {
    zygor = { key = "zygor", name = "Zygor", macro = "Follow Zygor", icon = "INV_Misc_Book_09" },
    rxp   = { key = "restedxp", name = "RestedXP", macro = "Follow RXP", icon = "INV_Misc_Book_08" },
}

ns:AddPart({
    id    = "shortestpath",
    title = "Shortest Path",
    addon = TARGET,
    BuildTab = function(part, page) ns.BuildShortestPathTab(page) end,
})

local function Setting(guide)
    local get = Settings and Settings.GetSetting
    return get and get("ShortestPathForever_" .. guide.key) or nil
end

local function Following(guide)
    local setting = Setting(guide)
    if setting then return setting:GetValue() and true or false end
end

local function SetFollowing(guide, on)
    local setting = Setting(guide)
    if not setting then
        core:Print("Shortest Path Forever's settings aren't ready (is it turned on?).")
        return
    end
    setting:SetValue(on and true or false)
end

local function Report()
    local parts = {}
    for _, id in ipairs({ "zygor", "rxp" }) do
        local guide = GUIDES[id]
        local on = Following(guide)
        parts[#parts + 1] = guide.name .. " " .. (on == nil and "?" or (on and "|cff20ff20on|r" or "|cffff4040off|r"))
    end
    core:Print("Shortest Path follows: " .. table.concat(parts, ", "))
end

core:RegisterCommand("follow", function(arg)
    if not C_AddOns.IsAddOnLoaded(TARGET) then
        core:Print("Shortest Path Forever isn't loaded.")
        return
    end
    local guide = GUIDES[strtrim(arg or ""):lower()]
    if guide then SetFollowing(guide, not Following(guide)) end
    Report()
end, "Shortest Path: /xui follow zygor or /xui follow rxp turns following that guide on or off")

-- The two macros, account-wide (made or updated; out of combat).
local function MakeMacros()
    if InCombatLockdown() then core:Print("Not in combat.") return end
    for _, id in ipairs({ "zygor", "rxp" }) do
        local guide = GUIDES[id]
        local body = "/xui follow " .. id
        local index = GetMacroIndexByName(guide.macro)
        if index and index > 0 then
            EditMacro(index, guide.macro, guide.icon, body)
        else
            local ok = pcall(CreateMacro, guide.macro, guide.icon, body, false)
            if not ok then core:Print("No room for the \"" .. guide.macro .. "\" macro (account macros are full).") end
        end
    end
    core:Print("Macros \"Follow Zygor\" and \"Follow RXP\" are in your account macros (/macro): drag them onto a bar.")
end

function ns.BuildShortestPathTab(page)
    page:Header("Guides")
    page:Note("Which guide Shortest Path Forever plans its journeys to: its own \"Follow ... guides\" options, here for quick switching. Each one only follows while that guide is on (Zygor's window open, RestedXP's guide shown): the Zygor and RestedXP modules' Closing options keep it that way when you close their windows.")
    for _, id in ipairs({ "zygor", "rxp" }) do
        local guide = GUIDES[id]
        page:Checkbox({ label = "Follow " .. guide.name .. " Guides", icon = guide.icon,
            get = function() return Following(guide) or false end,
            set = function(value) SetFollowing(guide, value) end,
            description = ("Shortest Path Forever plans journeys to %s's current step. Also: /xui follow %s, or the \"%s\" macro."):format(guide.name, id, guide.macro) })
    end
    page:Button("Make Macros", MakeMacros)
end
