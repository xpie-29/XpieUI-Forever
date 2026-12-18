-- ForeverCore.lua  (XpieUI_ForeverCore module, loaded first)
-- cjber's Forever addons (built on ForeverCore) as one settings page,
-- "ForeverCore", with one tab per addon. Each addon's file adds a part:
--
--   ns:AddPart({
--       id       = "tweaksforever",     -- tab order is file order
--       title    = "Tweaks Forever",    -- the tab's name
--       addon    = "TweaksForever",     -- runs only while this is loaded
--       defaults = { ... },             -- merged into the plugin's settings
--       OnLogin  = function(part) end,
--       Apply    = function(part) end,
--       BuildTab = function(part, page) end,   -- after page:Tab(title)
--   })
--
-- Settings live in XpieUIDB.plugins.forevercore, flat (each part's keys are
-- its own names; a later part prefixes its keys if they would clash).

local addonName, ns = ...
local core = XpieUI

local parts = {}

local plugin = core:RegisterPlugin("forevercore", {
    module      = addonName,
    title       = "ForeverCore",
    description = "cjber's Forever addons in XpieUI, one tab each. Tweaks Forever: its range strip's place, size, art and labels.",
    defaults    = {},
    -- 0.13 test builds kept Tweaks Forever's settings as their own plugin.
    Migrate = function(_, db)
        local old = XpieUIDB.plugins.tweaksforever
        if type(old) == "table" then
            for key, value in pairs(old) do db[key] = value end
            XpieUIDB.plugins.tweaksforever = nil
        end
    end,
})
ns.plugin = plugin

local function Loaded(part)
    return C_AddOns.IsAddOnLoaded(part.addon)
end

function ns:AddPart(part)
    parts[#parts + 1] = part
    for key, value in pairs(part.defaults or {}) do plugin.defaults[key] = value end
    if plugin.db then core.CopyDefaults(plugin.db, part.defaults or {}) end
    part.db = function() return plugin.db end
    return part
end

function plugin:OnLogin()
    for _, part in ipairs(parts) do
        if part.OnLogin and Loaded(part) then core:SafeCall(part.OnLogin, part) end
    end
end

function plugin:Apply()
    for _, part in ipairs(parts) do
        if part.Apply and Loaded(part) then core:SafeCall(part.Apply, part) end
    end
end

-- One tab per Forever addon; the tab row shows even with one, so the page
-- reads the same as more addons join.
function plugin:BuildSettings(page)
    page.showTabs = true
    for _, part in ipairs(parts) do
        page:Tab(part.title)
        if Loaded(part) then
            if part.BuildTab then core:SafeCall(part.BuildTab, part, page) end
        else
            page:Note(part.title .. " isn't loaded: install it or turn it on in the AddOns list, then reload.")
        end
    end
end
