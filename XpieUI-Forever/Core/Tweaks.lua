-- Tweaks.lua  (XpieUI-Forever)
-- Small changes to the game's own UI, set on the settings' Tweaks tab.
--
-- Status bars (XP, reputation and the rest, Edit Mode's Status Bar 1 and 2):
-- any width in 1% steps (Edit Mode's 50-130% in 5% steps is too coarse) and
-- any height, with the game's own art. The game sizes each part itself (the
-- container, each bar inside it 3px smaller, the dividers spaced along it,
-- the rested marker), so all of them are resized here. Edit Mode still places
-- the bars; whenever the game sizes them again, the custom size goes back on.
-- On the game's frames only frame methods (sizes, points) and one getter (the
-- Edit Mode width setting) are used; none of their Lua is written, so Edit
-- Mode isn't tainted. The game's own size is the one it last set: whenever the
-- container isn't at the size we last gave it, the game has just sized it.

local _, addon = ...

local BAR_INSET = 3          -- each bar is the container less 3px each way
local BAR_X, BAR_Y = 1, 2    -- and sits 1px in, 2px up
local DIVIDER_H, NATIVE_H = 10, 17

addon.defaults.tweaks = {
    statusBars = {
        { custom = false },   -- width (% of the full bar) and height: nil = the game's
        { custom = false },
    },
}

local CONTAINERS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local state = {}             -- [index] = { natural = { w, h }, target = { w, h } or nil }
local applying = false
local pending = false

local function Container(i) return _G[CONTAINERS[i]] end
local function BarDB(i)
    local t = XpieUIForeverDB and XpieUIForeverDB.tweaks
    return t and t.statusBars and t.statusBars[i]
end

-- Edit Mode's width for this bar, in % (its setting is stored as 0-16 for 50-130%).
local function EditModePercent(c)
    local setting = Enum and Enum.EditModeStatusTrackingBarSetting and Enum.EditModeStatusTrackingBarSetting.Size
    local ok, value = false, nil
    if setting and c.GetSettingValue then ok, value = pcall(c.GetSettingValue, c, setting) end
    if not (ok and type(value) == "number") then return 100 end
    if value <= 16 then value = 50 + value * 5 end
    return value
end

-- The size the game last gave the bar (Edit Mode's), taken from the frame:
-- if it isn't at the size we gave it, the game sized it since.
local function NaturalSize(i, c)
    local s = state[i]
    if not s then
        s = {}
        state[i] = s
    end
    local w, h = c:GetWidth(), c:GetHeight()
    local t = s.target
    if not s.natural or not t or math.abs(w - t[1]) > 0.5 or math.abs(h - t[2]) > 0.5 then
        if w > 0 and h > 0 then s.natural = { w, h } end
    end
    local n = s.natural or { w, NATIVE_H }
    return n[1], n[2]
end

-- The current width as a % of the full bar, and the height, for the sliders.
function addon:GetStatusBarSize(i)
    local c = Container(i)
    local db = BarDB(i)
    if not c then return (db and db.width) or 100, (db and db.height) or NATIVE_H end
    local _, h = NaturalSize(i, c)
    return (db and db.width) or EditModePercent(c), (db and db.height) or math.floor(h + 0.5)
end

local function IsDivider(child) return child.BarDividerTexture ~= nil end

-- Every part of one container to width w, height h.
local function Resize(c, w, h)
    if math.abs(c:GetWidth() - w) > 0.05 or math.abs(c:GetHeight() - h) > 0.05 then
        c:SetSize(w, h)
    end
    local bw, bh = math.max(1, w - BAR_INSET), math.max(1, h - BAR_INSET)
    local dividers = {}
    for _, child in ipairs({ c:GetChildren() }) do
        if IsDivider(child) then
            if child:IsShown() then dividers[#dividers + 1] = child end
        elseif child.StatusBar then
            local oldW = child:GetWidth()
            child:ClearAllPoints()
            child:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", BAR_X, BAR_Y)
            child:SetSize(bw, bh)
            child.StatusBar:SetSize(bw, bh)
            -- the rested marker and fill: the game places them along the bar
            -- when XP changes; until then, keep them at the same fraction
            local ratio = oldW > 0 and bw / oldW or 1
            local tick = child.ExhaustionTick
            if tick and tick:GetNumPoints() > 0 and ratio ~= 1 then
                local p, rel, rp, x, y = tick:GetPoint(1)
                tick:SetPoint(p, rel, rp, (x or 0) * ratio, y or 0)
            end
            if tick then tick:SetHeight(bh) end
            local fill = child.ExhaustionLevelFillBar
            if fill and ratio ~= 1 and fill:GetWidth() > 0 then fill:SetWidth(fill:GetWidth() * ratio) end
            if fill then fill:SetHeight(math.max(1, bh * 11 / 14)) end
        end
    end
    -- dividers evenly along the bar, as many as the game shows
    table.sort(dividers, function(a, b)
        local _, _, _, ax = a:GetPoint(1)
        local _, _, _, bx = b:GetPoint(1)
        return (ax or 0) < (bx or 0)
    end)
    local n = #dividers
    local dh = math.max(2, math.floor(h * DIVIDER_H / NATIVE_H + 0.5))
    for k, d in ipairs(dividers) do
        d:ClearAllPoints()
        d:SetPoint("LEFT", c, "LEFT", w * k / (n + 1), 0)
        d:SetHeight(dh)
    end
end

local function ApplyBar(i)
    local c = Container(i)
    local db = BarDB(i)
    if not (c and db) then return end
    local w, h = NaturalSize(i, c)
    local s = state[i]
    if db.custom then
        local pct, height = addon:GetStatusBarSize(i)
        local tw = w * 100 / EditModePercent(c) * pct / 100
        s.target = { tw, height }
        Resize(c, tw, height)
    elseif s.target then
        s.target = nil
        Resize(c, w, h)
    end
end

function addon:ApplyTweaks()
    if not XpieUIForeverDB or InCombatLockdown() then return end
    applying = true
    for i = 1, #CONTAINERS do
        self:SafeCall(ApplyBar, i)
    end
    applying = false
end

-- The game sized a bar again (Edit Mode, a layout change, another bar shown):
-- put ours back once it's done (next frame).
local function Reapply()
    if applying or pending then return end
    local any = false
    for i = 1, #CONTAINERS do
        local db = BarDB(i)
        if (db and db.custom) or (state[i] and state[i].target) then any = true end
    end
    if not any then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        if InCombatLockdown() then
            addon.applyPending = true
            return
        end
        addon:ApplyTweaks()
    end)
end

local hooked = false
function addon:HookTweaks()
    if hooked then return end
    hooked = true
    for i = 1, #CONTAINERS do
        local c = Container(i)
        if c then
            for _, method in ipairs({ "UpdateSystem", "UpdateSystemSetting", "ResizeContainerBars",
                    "UpdateDividers", "SetShownBar", "UpdateShownBarAll", "OnEditModeExit" }) do
                if type(c[method]) == "function" then hooksecurefunc(c, method, Reapply) end
            end
            c:HookScript("OnSizeChanged", Reapply)
        end
    end
end
