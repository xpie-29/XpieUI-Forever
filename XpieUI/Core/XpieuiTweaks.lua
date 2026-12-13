-- XpieuiTweaks.lua  (XpieUI)
-- Small changes to the game's own UI, set on the settings' Tweaks tab.
--
-- Status bars (XP, reputation and the rest, Edit Mode's Status Bar 1 and 2):
-- any width in 1% steps (Edit Mode's 50-130% in 5% steps is too coarse) and
-- any height, with the game's own art. The game sizes each part itself (the
-- container, each bar inside it 3px smaller, the dividers spaced along it,
-- the rested marker), so all of them are resized here. Edit Mode still places
-- the bars; whenever the game sizes them again, the custom size goes back on.
--
-- Bag bar: see the section below.
--
-- Action bar art: bar 1's frame (not its gryphons) on every other action bar:
-- the border art behind the buttons (a quarter turn on vertical bars), bar
-- 1's three-slice dividers between buttons, and bar 1's button slot and icon
-- frame. The border and dividers are our own textures on our own frame (a
-- child of the bar, so it shows and hides with it); on the buttons only their
-- textures change (atlas, size, shown), never the protected buttons
-- themselves, and only out of combat.
-- On the game's frames only frame methods (sizes, points) and one getter (the
-- Edit Mode width setting) are used; none of their Lua is written, so Edit
-- Mode isn't tainted. The game's own size is the one it last set: whenever the
-- container isn't at the size we last gave it, the game has just sized it.

local _, addon = ...

local BAR_INSET = 3          -- each bar is the container less 3px each way
local BAR_X, BAR_Y = 1, 2    -- and sits 1px in, 2px up
local DIVIDER_H, NATIVE_H = 10, 17
local FEWER_BELOW = 50       -- under this width (%), every other divider: 10 segments, not 20

addon.defaults.tweaks = {
    statusBars = {
        { custom = false, pos = false },   -- width (% of the full bar) and height: nil = the game's;
        { custom = false, pos = false },   -- pos: placed at x, y (bottom centre from the screen's) instead of Edit Mode's
    },
    bars = {},                -- per action bar (2-8, by frame name): art, artOpacity, mini (ActionBars.lua)
    bagBar = false,           -- the bag bar without its art, folding to backpack and keyring
    bagsFolded = true,
    bagFront = true,          -- the bag bar a layer above action bar 1 (its gryphons)
    addonDrawer = false,      -- the addon button drawer (AddonBar.lua)
    drawerRows = 9,           -- its grid, the chest button at the bottom right cell
    drawerColumns = 2,
    drawerLocked = true,      -- unlocked: the chest moves by left-drag; drawerPos = where it was put (nil: by the micro menu)
    drawerGrowX = "LEFT",     -- the grid's columns from the chest: LEFT or RIGHT
    drawerGrowY = "UP",       -- its rows: UP or DOWN
}

local CONTAINERS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local state = {}             -- [index] = { natural = { w, h }, target = { w, h } or nil }
local applying = false
local pending = false

local function Container(i) return _G[CONTAINERS[i]] end
local function BarDB(i)
    local t = XpieUIDB and XpieUIDB.tweaks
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

-- Every part of one container to width w, height h; fewer = every other
-- divider only. s keeps the dividers we hid, to show them again.
local function Resize(c, w, h, fewer, s)
    if math.abs(c:GetWidth() - w) > 0.05 or math.abs(c:GetHeight() - h) > 0.05 then
        c:SetSize(w, h)
    end
    local bw, bh = math.max(1, w - BAR_INSET), math.max(1, h - BAR_INSET)
    local dividers = {}
    for _, child in ipairs({ c:GetChildren() }) do
        if IsDivider(child) then
            if child:IsShown() or s.hidden[child] then dividers[#dividers + 1] = child end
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
    -- dividers evenly along the bar: as many as the game shows, or every
    -- other one (any order will do: they all look alike)
    local kept = {}
    for k, d in ipairs(dividers) do
        if fewer and k % 2 == 1 then
            d:Hide()
            s.hidden[d] = true
        else
            if s.hidden[d] then
                s.hidden[d] = nil
                d:Show()
            end
            kept[#kept + 1] = d
        end
    end
    local n = #kept
    local dh = math.max(2, math.floor(h * DIVIDER_H / NATIVE_H + 0.5))
    for k, d in ipairs(kept) do
        d:ClearAllPoints()
        d:SetPoint("LEFT", c, "LEFT", w * k / (n + 1), 0)
        d:SetHeight(dh)
    end
end

-- Custom Position: the bar's centre at x, y from the screen's centre, in
-- the bar's own units, 1px at a time, each bar on its own. Edit Mode's anchor is kept
-- (whatever it last set) and put back when this is turned off.
local function ScreenRatio(c)
    local mine = c:GetEffectiveScale()
    return mine > 0 and UIParent:GetEffectiveScale() / mine or 1
end

-- Where the bar is now, as x, y (to start the sliders from).
function addon:GetStatusBarPosition(i)
    local c = Container(i)
    local db = BarDB(i)
    if db and db.posAnchor == "center" and db.x and db.y then return db.x, db.y end
    if not c or not c:GetCenter() then return 0, 0 end
    local cx, cy = c:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local r = ScreenRatio(c)
    return math.floor(cx - ux * r + 0.5), math.floor(cy - uy * r + 0.5)
end

-- The sliders' range: the bar's centre anywhere on the screen, in its units.
function addon:GetStatusBarRange(i)
    local c = Container(i)
    local r = c and ScreenRatio(c) or 1
    return math.floor(UIParent:GetWidth() * r / 2), math.floor(UIParent:GetHeight() * r / 2)
end

-- Width in pixels (the bar's own units): the set one, else what it is now.
function addon:GetStatusBarWidth(i)
    local c = Container(i)
    local db = BarDB(i)
    if db and db.widthPx then return db.widthPx end
    return c and math.floor(c:GetWidth() + 0.5) or 400
end

local function ApplyPosition(i)
    local c = Container(i)
    local db = BarDB(i)
    if not (c and db) then return end
    local s = state[i] or {}
    state[i] = s
    if db.pos then
        -- 0.13 test builds placed it from the screen's bottom: start again from where it is
        if db.posAnchor ~= "center" then
            db.x, db.y, db.posAnchor = nil, nil, "center"
        end
        if not (db.x and db.y) then db.x, db.y = addon:GetStatusBarPosition(i) end
        local p, rel, rp, x, y = c:GetPoint(1)
        local ours = p == "CENTER" and rel == UIParent and rp == "CENTER" and c:GetNumPoints() == 1
            and math.abs((x or 0) - db.x) < 0.01 and math.abs((y or 0) - db.y) < 0.01
        if ours then return end
        -- Not ours: Edit Mode's anchor (all its points), latest kept, to put back later
        s.anchor = {}
        for n = 1, c:GetNumPoints() do s.anchor[n] = { c:GetPoint(n) } end
        s.placed = true
        c:ClearAllPoints()
        c:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
    elseif s.placed then
        s.placed = nil
        if s.anchor and #s.anchor > 0 then
            c:ClearAllPoints()
            for _, point in ipairs(s.anchor) do c:SetPoint(unpack(point)) end
        end
        s.anchor = nil
    end
end

local function ApplyBar(i)
    ApplyPosition(i)
    local c = Container(i)
    local db = BarDB(i)
    if not (c and db) then return end
    local w, h = NaturalSize(i, c)
    local s = state[i]
    s.hidden = s.hidden or {}
    if db.custom then
        local pct, height = addon:GetStatusBarSize(i)
        local full = w * 100 / EditModePercent(c)      -- the 100% bar
        -- width in pixels (widthPx); older settings: a % of the full bar
        local tw = db.widthPx or full * pct / 100
        s.target = { tw, height }
        Resize(c, tw, height, tw < full * FEWER_BELOW / 100, s)
    elseif s.target then
        s.target = nil
        Resize(c, w, h, false, s)
    end
end

-- ---------------------------------------------------------------------------
-- Action bar art
-- ---------------------------------------------------------------------------
local ART_BARS = { "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
    "MultiBar5", "MultiBar6", "MultiBar7" }
local FRAME_ATLAS = "UI-HUD-ActionBar-Frame"
local DIV_TOP = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeTop"
local DIV_BOTTOM = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeBottom"
local DIV_CENTER = "!UI-HUD-ActionBar-Frame-Divider-ThreeSlice-Center"
local DIV_W, DIV_EDGE, DIV_IN = 12, 15, 5   -- bar 1's: 12 wide, 15px caps, 5px over the next button
local SLOT_FRAME, SLOT_DOWN = "UI-HUD-ActionBar-IconFrame", "UI-HUD-ActionBar-IconFrame-Down"
local SLOT_W, SLOT_H = 46, 45
-- A vertical bar's border: the art's two ends at their own proportions and
-- an even slice of its middle stretched between them (stretching all of it
-- that long bends the rails).
local CAP = 0.08                 -- each end: this much of the art's length
local MID0, MID1 = 0.45, 0.55    -- the middle slice

local art = {}       -- [bar] = { frame, border, dividers = { { a, b, center }, ... } }
local saved = {}     -- [button] = the game's own button art, to put back

local function ArtOn() return addon.ActionBarsStyled and addon:ActionBarsStyled() end

-- An atlas a quarter turn round: the art's top edge on the region's right,
-- its left end at the region's top. u0..u1: the part of the art's length
-- shown (0..1, default all of it). Returns the atlas info.
local function SetAtlasTurned(tex, atlas, u0, u1)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    local file = info and (info.file or info.filename)
    if not file then
        tex:SetAtlas(atlas)
        return nil
    end
    tex:SetTexture(file)
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local a, z = l + (r - l) * (u0 or 0), l + (r - l) * (u1 or 1)
    tex:SetTexCoord(a, b, z, b, a, t, z, t)
    return info
end

local function SetArt(tex, atlas, turned)
    if turned then SetAtlasTurned(tex, atlas) else tex:SetAtlas(atlas) end
end

local function Divider(a, k)
    local d = a.dividers[k]
    if not d then
        d = {
            a = a.frame:CreateTexture(nil, "BORDER"),
            b = a.frame:CreateTexture(nil, "BORDER"),
            center = a.frame:CreateTexture(nil, "BORDER"),
        }
        a.dividers[k] = d
    end
    return d
end

-- A divider before button b: upright between buttons side by side, lying
-- down between buttons one above the other.
local function PlaceDivider(d, b, upright)
    for _, t in pairs(d) do
        t:ClearAllPoints()
        t:Show()
    end
    if upright then
        SetArt(d.a, DIV_TOP, false)
        SetArt(d.b, DIV_BOTTOM, false)
        SetArt(d.center, DIV_CENTER, false)
        d.a:SetSize(DIV_W, DIV_EDGE)
        d.a:SetPoint("TOPRIGHT", b, "TOPLEFT", DIV_IN, 0)
        d.b:SetSize(DIV_W, DIV_EDGE)
        d.b:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", DIV_IN, 0)
        d.center:SetPoint("TOPLEFT", d.a, "BOTTOMLEFT")
        d.center:SetPoint("BOTTOMRIGHT", d.b, "TOPRIGHT")
    else
        -- turned: the top cap on the right, the bottom cap on the left
        SetArt(d.a, DIV_TOP, true)
        SetArt(d.b, DIV_BOTTOM, true)
        SetArt(d.center, DIV_CENTER, true)
        d.a:SetSize(DIV_EDGE, DIV_W)
        d.a:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, -DIV_IN)
        d.b:SetSize(DIV_EDGE, DIV_W)
        d.b:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, -DIV_IN)
        d.center:SetPoint("TOPLEFT", d.b, "TOPRIGHT")
        d.center:SetPoint("BOTTOMRIGHT", d.a, "BOTTOMLEFT")
    end
end

local function HideDivider(d)
    for _, t in pairs(d) do t:Hide() end
end

-- Shared (modules use it for bars of their own): action bar 1's border and
-- dividers round a horizontal row of buttons. art:Layout(buttons) draws
-- the border from the first button to the last and a divider before each
-- button after the first; art:Hide() hides it. Drawn under the buttons.
function addon:CreateBarArt(parent)
    local a = { frame = CreateFrame("Frame", nil, parent), dividers = {} }
    a.border = a.frame:CreateTexture(nil, "BACKGROUND")
    function a:Layout(buttons)
        local first, last = buttons[1], buttons[#buttons]
        if not first then self.frame:Hide(); return end
        self.frame:SetFrameLevel(math.max(0, first:GetFrameLevel() - 1))
        self.border:SetAtlas(FRAME_ATLAS)
        self.border:ClearAllPoints()
        self.border:SetPoint("TOPLEFT", first, "TOPLEFT", -6, 6)
        self.border:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", 4, -5)
        local k = 0
        for i = 2, #buttons do
            k = k + 1
            PlaceDivider(Divider(self, k), buttons[i], true)
        end
        for i = k + 1, #self.dividers do HideDivider(self.dividers[i]) end
        self.frame:Show()
    end
    function a:Hide() self.frame:Hide() end
    return a
end

-- One button: bar 1's slot and icon frame, or the game's own art back.
local function ButtonArt(button, on)
    local normal = button.GetNormalTexture and button:GetNormalTexture()
    local pushed = button.GetPushedTexture and button:GetPushedTexture()
    if not (normal and button.SlotArt and button.SlotBackground) then return end
    if on then
        if not saved[button] then
            local nw, nh = normal:GetSize()
            local s = {
                normal = { normal:GetAtlas(), nw, nh },
                slotArt = button.SlotArt:IsShown(),
                slotBackground = button.SlotBackground:IsShown(),
            }
            if pushed then
                local pw, ph = pushed:GetSize()
                s.pushed = { pushed:GetAtlas(), pw, ph }
            end
            saved[button] = s
        end
        button.SlotArt:Show()
        button.SlotBackground:Hide()
        normal:SetAtlas(SLOT_FRAME)
        normal:SetSize(SLOT_W, SLOT_H)
        if pushed then
            pushed:SetAtlas(SLOT_DOWN)
            pushed:SetSize(SLOT_W, SLOT_H)
        end
    elseif saved[button] then
        local s = saved[button]
        saved[button] = nil
        button.SlotArt:SetShown(s.slotArt)
        button.SlotBackground:SetShown(s.slotBackground)
        if s.normal[1] then normal:SetAtlas(s.normal[1]) end
        normal:SetSize(s.normal[2], s.normal[3])
        if pushed and s.pushed then
            if s.pushed[1] then pushed:SetAtlas(s.pushed[1]) end
            pushed:SetSize(s.pushed[2], s.pushed[3])
        end
    end
end

local VERTICAL = false   -- vertical bars: the turned art does not look right yet, left alone

local function LayoutBarArt(bar, on, opacity)
    on = on and (VERTICAL or bar.isHorizontal ~= false)
    local buttons = bar.actionButtons
    if type(buttons) ~= "table" then return end
    for _, button in ipairs(buttons) do ButtonArt(button, on) end
    local a = art[bar]
    if not on then
        if a then a.frame:Hide() end
        return
    end
    if not a then
        a = { frame = CreateFrame("Frame", nil, bar), dividers = {} }
        a.frame:SetAllPoints(bar)
        a.border = a.frame:CreateTexture(nil, "BACKGROUND")
        a.capTop = a.frame:CreateTexture(nil, "BACKGROUND")
        a.capBottom = a.frame:CreateTexture(nil, "BACKGROUND")
        art[bar] = a
    end
    a.frame:SetFrameLevel(bar:GetFrameLevel())
    a.frame:Show()
    a.frame:SetAlpha((opacity or 100) / 100)

    -- the border: bar 1's offsets round the bar (turned with it)
    local horizontal = bar.isHorizontal ~= false
    a.border:ClearAllPoints()
    a.capTop:ClearAllPoints()
    a.capBottom:ClearAllPoints()
    if horizontal then
        a.border:SetAtlas(FRAME_ATLAS)
        a.border:SetPoint("TOPLEFT", bar, "TOPLEFT", -6, 6)
        a.border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 4, -5)
        a.capTop:Hide()
        a.capBottom:Hide()
    else
        -- bar 1's margins turned with the art: its left end (6) on top, its
        -- right end (4) at the bottom, its bottom edge (5) left, top (6) right
        local info = SetAtlasTurned(a.capTop, FRAME_ATLAS, 0, CAP)
        SetAtlasTurned(a.capBottom, FRAME_ATLAS, 1 - CAP, 1)
        SetAtlasTurned(a.border, FRAME_ATLAS, MID0, MID1)
        local thick = bar:GetWidth() + 11
        local cap = thick * 0.5
        if info and info.width and info.height and info.height > 0 then
            cap = CAP * info.width * thick / info.height
        end
        cap = math.min(cap, (bar:GetHeight() + 10) / 2)   -- a short bar: the two ends meet
        a.capTop:SetPoint("TOPLEFT", bar, "TOPLEFT", -5, 6)
        a.capTop:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 6, 6)
        a.capTop:SetHeight(cap)
        a.capBottom:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -5, -4)
        a.capBottom:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -4)
        a.capBottom:SetHeight(cap)
        a.border:SetPoint("TOPLEFT", a.capTop, "BOTTOMLEFT")
        a.border:SetPoint("BOTTOMRIGHT", a.capBottom, "TOPRIGHT")
        a.capTop:Show()
        a.capBottom:Show()
    end

    -- the dividers: between each shown button and the one before it, when
    -- they're side by side (or one under the other) in the same row
    local k, px, py = 0, nil, nil
    for _, button in ipairs(buttons) do
        local x, y
        if button:IsShown() then x, y = button:GetCenter() end
        if x then
            if px then
                local upright = math.abs(y - py) < 2 and x > px
                local lying = math.abs(x - px) < 2 and y < py
                if upright or lying then
                    k = k + 1
                    PlaceDivider(Divider(a, k), button, upright)
                end
            end
            px, py = x, y
        end
    end
    for i = k + 1, #a.dividers do HideDivider(a.dividers[i]) end
end

-- Each bar's own settings (the Action Bars tab, ActionBars.lua): bar 1's
-- art and its opacity, or the mini menu look (which replaces the art).
local function ApplyBarArt()
    local tweaks = XpieUIDB.tweaks
    if tweaks.barArt ~= nil then    -- before per-bar settings: one switch for every bar
        for _, name in ipairs(ART_BARS) do addon:ActionBarConfig(name).art = tweaks.barArt and true or false end
        tweaks.barArt = nil
    end
    for _, name in ipairs(ART_BARS) do
        local bar = _G[name]
        if bar then
            local cfg = addon:ActionBarConfig(name)
            addon:SafeCall(LayoutBarArt, bar, cfg.art and not cfg.mini, cfg.artOpacity)
            addon:ApplyMiniBar(bar, cfg.mini, cfg.art, cfg.artOpacity)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Bag bar: no bar art (the border and dividers faded out, so the game's own
-- updates can't bring them back), and a bag arrow (the buff frame's) that
-- folds the bar down to the backpack and keyring. Folded: the cluster with
-- the four bags and the reagent slot hidden, the keyring moved next to the
-- backpack. Nothing here is protected, so the arrow works in combat too.
-- ---------------------------------------------------------------------------
local ARROW_ATLAS = "bag-arrow"   -- points left
local ARROW_LONG, ARROW_SHORT = 16, 10
local bagArrow
local keyAnchor       -- the keyring's own anchor, while we've moved it

local function BagsOn() return XpieUIDB and XpieUIDB.tweaks and XpieUIDB.tweaks.bagBar end
local function BagsFolded() return XpieUIDB.tweaks.bagsFolded end

-- The arrow's art pointing a way: "right", "left", "up" or "down".
local TURN = { left = 0, down = math.pi / 2, right = math.pi, up = -math.pi / 2 }

-- As Blizzard's bag toggle: the art keeps its own 10x16 and turns in place.
local function PointArrow(tex, way)
    tex:SetAtlas(ARROW_ATLAS)
    tex:SetSize(ARROW_SHORT, ARROW_LONG)
    tex:SetRotation(TURN[way] or 0)
end

-- The bar's art: shown (1) or faded out (0). Only the border and the
-- dividers between slots (three-slice frames), not Edit Mode's selection box
-- (a nine-slice with the same edge names).
local function BagArt(alpha)
    if BagsBar.BorderArt then BagsBar.BorderArt:SetAlpha(alpha) end
    for _, child in ipairs({ BagsBar:GetChildren() }) do
        if child ~= BagsBar.Selection and not child.Label and child.Center
                and (child.LeftEdge or child.TopEdge) and not (child.LeftEdge and child.TopEdge) then
            child:SetAlpha(alpha)
        end
    end
end

-- The keyring's slot frame: Blizzard's is tall and narrow (for a horizontal
-- bar) and stays so on a vertical one, where the slot lies down. There the
-- game's frame is faded out and the same art drawn over the slot, turned a
-- quarter (in place, as the arrow; its rect is the upright art's).
local KEY_FRAME = "UI-HUD-ActionBar-IconFrame-Small"
local keyOverlay

local function KeyFrame(turn)
    local keys = KeyRingButton
    local normal = keys and keys.GetNormalTexture and keys:GetNormalTexture()
    if not normal then return end
    if turn then
        if not keyOverlay then
            local f = CreateFrame("Frame", nil, keys)
            f:SetAllPoints(keys)
            f.art = f:CreateTexture(nil, "ARTWORK")
            f.art:SetPoint("CENTER", keys, "CENTER", 0, 0)
            keyOverlay = f
        end
        keyOverlay:SetFrameLevel(keys:GetFrameLevel() + 2)
        keyOverlay.art:SetAtlas(KEY_FRAME)
        keyOverlay.art:SetSize(keys:GetHeight(), keys:GetWidth() + 1)
        keyOverlay.art:SetRotation(math.pi / 2)
        keyOverlay:Show()
        normal:SetAlpha(0)
    else
        if keyOverlay then keyOverlay:Hide() end
        normal:SetAlpha(1)
    end
end

local function OPPOSITE(way)
    return ({ up = "down", down = "up", left = "right", right = "left" })[way]
end

local ApplyBags

local function MakeArrow()
    local b = CreateFrame("Button", nil, BagsBar)
    b:SetSize(ARROW_LONG, ARROW_LONG)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetPoint("CENTER")
    b.glow = b:CreateTexture(nil, "HIGHLIGHT")
    b.glow:SetPoint("CENTER")
    b.glow:SetBlendMode("ADD")
    b.glow:SetAlpha(0.5)
    b:SetScript("OnClick", function()
        XpieUIDB.tweaks.bagsFolded = not BagsFolded()
        if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
        ApplyBags()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(BagsFolded() and "Show Bags" or "Hide Bags")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- In front of action bar 1's gryphons: the bag bar and action bar 1 share a
-- layer, so where they overlap (the bags grown right, into the right
-- gryphon) the gryphon draws over the bags. The bag bar goes one layer up
-- (its layer only; the game's own kept to put back).
local STRATA_UP = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG" }
local bagStrata
local function BagFront(on)
    local bar = BagsBar
    if not bar then return end
    if on then
        local main = _G.MainMenuBar or _G.MainActionBar
        local under = main and main:GetFrameStrata() or bar:GetFrameStrata()
        local want = STRATA_UP[under] or "HIGH"
        if not bagStrata then bagStrata = bar:GetFrameStrata() end
        if bar:GetFrameStrata() ~= want then bar:SetFrameStrata(want) end
    elseif bagStrata then
        bar:SetFrameStrata(bagStrata)
        bagStrata = nil
    end
end

ApplyBags = function()
    local bar, pack, keys = BagsBar, MainMenuBarBackpackButton, KeyRingButton
    local cluster = BagSlotCluster
    if not (bar and pack and cluster) then return end
    local on = BagsOn()
    BagFront(on and XpieUIDB.tweaks.bagFront)
    if not on then
        if bagArrow then bagArrow:Hide() end
        BagArt(1)
        KeyFrame(false)
        if not cluster:IsShown() then cluster:Show() end
        if keyAnchor and keys then
            keys:ClearAllPoints()
            keys:SetPoint(unpack(keyAnchor))
            keyAnchor = nil
        end
        return
    end
    BagArt(0)
    KeyFrame(not bar.isHorizontal)
    local folded = BagsFolded()
    cluster:SetShown(not folded)

    -- the keyring: next to the backpack while folded, back in its place open
    if keys then
        if folded then
            local p, rel, rp, x, y = keys:GetPoint(1)
            if rel and rel ~= pack then
                keyAnchor = { p, rel, rp, x, y }
                keys:ClearAllPoints()
                keys:SetPoint(p, pack, rp, x, y)
            end
        elseif keyAnchor then
            keys:ClearAllPoints()
            keys:SetPoint(unpack(keyAnchor))
            keyAnchor = nil
        end
    end

    -- the arrow at the bar's open end, pointing the way the bags open (or
    -- back, while open)
    bagArrow = bagArrow or MakeArrow()
    local last = (keys and keys:IsShown()) and keys or pack
    -- the way the bar grows: from the backpack to the keyring where they're
    -- placed, else as Edit Mode says
    local grows
    local px, py = pack:GetCenter()
    local kx, ky
    if last ~= pack then kx, ky = last:GetCenter() end
    if px and kx then
        local dx, dy = kx - px, ky - py
        if math.abs(dy) > math.abs(dx) then
            grows = dy > 0 and "up" or "down"
        else
            grows = dx > 0 and "right" or "left"
        end
    elseif bar.isHorizontal then
        grows = (bar.IsDirectionLeft and bar:IsDirectionLeft()) and "left" or "right"
    else
        grows = (bar.IsDirectionUp and bar:IsDirectionUp()) and "up" or "down"
    end
    local way = folded and grows or OPPOSITE(grows)
    PointArrow(bagArrow.art, way)
    PointArrow(bagArrow.glow, way)
    bagArrow:SetFrameLevel(pack:GetFrameLevel() + 5)
    local buffArrow = BuffFrame and BuffFrame.CollapseAndExpandButton
    local mine = bar:GetEffectiveScale()
    if buffArrow and mine > 0 then bagArrow:SetScale(buffArrow:GetEffectiveScale() / mine) end
    bagArrow:ClearAllPoints()
    if grows == "up" then
        bagArrow:SetPoint("BOTTOM", last, "TOP", 0, 2)
    elseif grows == "down" then
        bagArrow:SetPoint("TOP", last, "BOTTOM", 0, -2)
    elseif grows == "left" then
        bagArrow:SetPoint("RIGHT", last, "LEFT", -2, 0)
    else
        bagArrow:SetPoint("LEFT", last, "RIGHT", 2, 0)
    end
    bagArrow:Show()
end

function addon:ApplyTweaks()
    if not XpieUIDB or InCombatLockdown() then return end
    applying = true
    for i = 1, #CONTAINERS do
        self:SafeCall(ApplyBar, i)
    end
    ApplyBarArt()
    self:SafeCall(ApplyBags)
    applying = false
end

-- The game sized a bar again (Edit Mode, a layout change, another bar shown):
-- put ours back once it's done (next frame).
local function Reapply()
    if applying or pending then return end
    local any = false
    for i = 1, #CONTAINERS do
        local db = BarDB(i)
        if (db and (db.custom or db.pos)) or (state[i] and (state[i].target or state[i].placed)) then any = true end
    end
    if ArtOn() or next(saved) or BagsOn() or (bagArrow and bagArrow:IsShown()) then any = true end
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
            hooksecurefunc(c, "SetPoint", Reapply)   -- Edit Mode placed it: ours back (Custom Position)
        end
    end
    for _, name in ipairs(ART_BARS) do
        local bar = _G[name]
        if bar then
            for _, method in ipairs({ "UpdateSystem", "UpdateSystemSetting", "UpdateGridLayout",
                    "RefreshGridLayout", "UpdateShownButtons", "RefreshBarArt" }) do
                if type(bar[method]) == "function" then hooksecurefunc(bar, method, Reapply) end
            end
            bar:HookScript("OnSizeChanged", Reapply)
            for _, button in ipairs(type(bar.actionButtons) == "table" and bar.actionButtons or {}) do
                -- the game set its own button art again: ours back (next frame)
                if type(button.UpdateButtonArt) == "function" then hooksecurefunc(button, "UpdateButtonArt", Reapply) end
                button:HookScript("OnShow", Reapply)
                button:HookScript("OnHide", Reapply)
            end
        end
    end
    if BagsBar then
        for _, method in ipairs({ "Layout", "UpdateSystem", "UpdateSystemSetting", "UpdateDividers" }) do
            if type(BagsBar[method]) == "function" then hooksecurefunc(BagsBar, method, Reapply) end
        end
        if BagSlotCluster then BagSlotCluster:HookScript("OnShow", Reapply) end
        if KeyRingButton then
            for _, method in ipairs({ "UpdateOrientation", "UpdateTextures" }) do
                if type(KeyRingButton[method]) == "function" then hooksecurefunc(KeyRingButton, method, Reapply) end
            end
        end
    end
end
