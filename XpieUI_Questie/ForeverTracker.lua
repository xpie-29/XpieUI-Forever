-- ForeverTracker.lua  (XpieUI_Questie module)
-- The Forever addons' tracker column (ForeverCore's: Field Guide, Shortest
-- Path Forever, Legacy Forever... each draws a section in it) docked under
-- the Questie list in a box of its own: the quest tracker's gold header bar
-- with your text, the quest list's background look, and each section's
-- heading in Questie's zone heading style. It follows the bottom of the
-- quest list as the list grows, shrinks or folds. Questie's own list (and its
-- scrolling) is left alone; the box sits under it.
--
-- ForeverCore internals used (checked against ForeverCore 1.18.10,
-- UI/TrackerHost.lua):
--   ForeverTrackerHost (its public API): GetPlacement, SetPlacement and
--   SavePosition (a dragged position, so the column stops placing itself
--   under the quest tracker: with the minimap under the tracker it squeezes
--   to nothing).
--   ForeverTrackerCompanion, the column: 260 wide whatever the screen, set
--   on each layout; placed with SetPoint (from SavePosition, clamped to keep
--   all 260 on screen) and sized with SetHeight at the end of each layout.
--   Its backdrop is a "Tooltip-NineSlice-Center" texture on it. Its
--   sections are its children, each with a Header (ObjectiveTracker module
--   header: a Background texture, Text, MinimizeButton).
-- The column lays nothing out in combat (its blocks can hold secure item
-- buttons); nothing here touches it in combat either.

local _, ns = ...
local core = XpieUI
local plugin = ns.plugin

local PAD_TOP, PAD_BOTTOM = 4, 6     -- the box around the column's sections
local BACKDROP_ATLAS = "Tooltip-NineSlice-Center"

local function DB() return plugin.db end
local function API() return rawget(_G, "ForeverTrackerHost") end
local function Column() return rawget(_G, "ForeverTrackerCompanion") end

local function On()
    local db = DB()
    return db and db.forever and core:IsPluginRunning(plugin) and API() and Column() and true or false
end

local box, bar, barText
local bodies = {}           -- [look] = body (false: not in this game)
local taken = false         -- the column docked by us this session
local spot                  -- where we put it: { x, top } in the column's units, from UIParent's bottom left
local placing = false
local clamped               -- the column's own clamp, while we have it off
local backdrop              -- { texture, alpha } while faded
local styled = {}           -- [section header] = what it had

-- ---------------------------------------------------------------------------
-- The section headings, in Questie's zone heading style
-- ---------------------------------------------------------------------------
local function Style(h, zone)
    local s = styled[h]
    if not s then
        s = { textures = {}, point = { h.Text:GetPoint(1) } }
        for _, region in ipairs({ h:GetRegions() }) do
            if region:GetObjectType() == "Texture" then s.textures[#s.textures + 1] = { region, region:GetAlpha() } end
        end
        if h.MinimizeButton then s.min = h.MinimizeButton:GetAlpha() end
        styled[h] = s
    end
    for _, t in ipairs(s.textures) do t[1]:SetAlpha(0) end
    if h.MinimizeButton then h.MinimizeButton:SetAlpha(0) end
    if zone then
        local font, size, flags = zone:GetFont()
        if font then h.Text:SetFont(font, size, flags) end
        h.Text:SetTextColor(zone:GetTextColor())
        h.Text:SetShadowColor(zone:GetShadowColor())
        h.Text:SetShadowOffset(zone:GetShadowOffset())
    end
    h.Text:ClearAllPoints()
    h.Text:SetPoint("LEFT", h, "LEFT", 0, 0)
end

local function Unstyle(h)
    local s = styled[h]
    if not s then return end
    for _, t in ipairs(s.textures) do t[1]:SetAlpha(t[2]) end
    if h.MinimizeButton and s.min then h.MinimizeButton:SetAlpha(s.min) end
    h.Text:SetFontObject(_G.ObjectiveTrackerHeaderFont or GameFontNormalMed2 or GameFontNormal)
    h.Text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
    if s.point[1] then
        h.Text:ClearAllPoints()
        h.Text:SetPoint(unpack(s.point))
    end
    styled[h] = nil
end

local lastZone              -- a Questie zone label, for its font
local function StyleSections(column)
    for _, child in ipairs({ column:GetChildren() }) do
        local h = child ~= box and child.Header
        if h and h.Text then Style(h, lastZone) end
    end
end

local function FadeBackdrop(column, on)
    if on and not backdrop then
        for _, region in ipairs({ column:GetRegions() }) do
            if region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas() == BACKDROP_ATLAS then
                backdrop = { region, region:GetAlpha() }
                region:SetAlpha(0)
                break
            end
        end
    elseif not on and backdrop then
        backdrop[1]:SetAlpha(backdrop[2])
        backdrop = nil
    end
end

-- ---------------------------------------------------------------------------
-- The box: the header bar and the background, around the column
-- ---------------------------------------------------------------------------
local function Body(look)
    if bodies[look] == nil then
        bodies[look] = core.CreateArtBody and core:CreateArtBody(look, box) or false
        if bodies[look] then bodies[look]:SetFrameLevel(box:GetFrameLevel() + 1) end
    end
    return bodies[look] or nil
end

local function Place(column)
    if not spot or InCombatLockdown() then return end
    placing = true
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot[1], spot[2])
    placing = false
end

local function MakeBox(column)
    -- A child of the column, so it shows and hides with it (the column hides
    -- while no Forever addon has anything to track); under it, on LOW.
    box = CreateFrame("Frame", nil, column)
    box:SetFrameStrata("LOW")
    box:SetFrameLevel(1)
    box:EnableMouse(false)
    bar, barText = ns.HeaderBar(box)
    local reach = (core.HEADER_BOX and core.HEADER_BOX.reach) or 6
    bar:SetPoint("BOTTOMLEFT", box, "TOPLEFT", -reach, 0)
    bar:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", reach, 0)
    barText:SetPoint("LEFT", bar, "LEFT", reach + ((core.HEADER_BOX and core.HEADER_BOX.titleLeft) or 7), 0)
    barText:SetPoint("RIGHT", bar, "RIGHT", -reach - 7, 0)

    -- The column places itself on each layout (clamped to keep its 260 on
    -- screen, which by a right-hand tracker pulls it left of the box); ours
    -- goes back on, and its sections get their headings again.
    hooksecurefunc(column, "SetPoint", function(self)
        if placing or not On() then return end
        Place(self)
    end)
    hooksecurefunc(column, "SetHeight", function(self)
        if not On() or InCombatLockdown() then return end
        core:SafeCall(StyleSections, self)
    end)
end

-- Where the quest list's art ends, and its left and right edges, in
-- UIParent's units. Nil while Questie's list isn't on screen.
local function ListEdges(t)
    local base = t.base
    if not (base and base:IsVisible()) then return end
    local left, right, bottom
    local holder = t.running and t.holder
    if holder and holder:GetLeft() then
        left, right = holder:GetLeft(), holder:GetRight()
        if t.expanded then
            bottom = holder:GetBottom()
        elseif t.headerShown and t.header:GetBottom() then
            bottom = t.header:GetBottom()
        else
            bottom = base:GetBottom()
        end
        local k = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return left * k, right * k, bottom * k
    end
    left, right, bottom = base:GetLeft(), base:GetRight(), base:GetBottom()
    if not (left and bottom) then return end
    local k = base:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * k, right * k, bottom * k
end

local function Dock()
    local api, column = API(), Column()
    local db = DB()
    local t = ns.Tracker()
    if not t.base then return end         -- Questie's tracker not built yet
    lastZone = t.zoneLabel or lastZone
    if not box then MakeBox(column) end

    if not taken then
        taken = true
        if db.foreverPrev == nil then
            db.foreverPrev = (api.GetPlacement and api.GetPlacement()) or "under"
        end
        if clamped == nil then
            clamped = column:IsClampedToScreen() and true or false
            column:SetClampedToScreen(false)
        end
    end

    local left, right, bottom = ListEdges(t)
    if left then
        local uiS, cS = UIParent:GetEffectiveScale(), column:GetEffectiveScale()
        local toCol = uiS / cS
        local inset = db.inset or 10
        if not (t.running and t.holder) then inset = 0 end
        -- In UIParent's units: the header bar's top `gap` under the list,
        -- the box under the bar, the sections `PAD_TOP` into the box.
        local barH = 32 / toCol
        local boxTop = bottom - (db.foreverGap or 6) - barH
        local colTop = boxTop - PAD_TOP / toCol
        local colLeft = left + inset
        local newSpot = { colLeft * toCol, colTop * toCol }
        local moved = not spot or math.abs(spot[1] - newSpot[1]) > 0.5 or math.abs(spot[2] - newSpot[2]) > 0.5
        spot = newSpot
        if moved then
            -- Tells ForeverCore it's a dragged spot (it then stops placing it
            -- under the tracker itself, and lays out again); Place puts it
            -- exactly here after.
            if api.SavePosition then
                api.SavePosition(colLeft, colTop - UIParent:GetHeight())
            end
            Place(column)
        end

        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", column, "TOPLEFT", -inset * toCol, PAD_TOP)
        box:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT", -inset * toCol, -PAD_BOTTOM)
        box:SetWidth(math.max(40, (right - left) * toCol))
    end

    local look = db.look or "tooltip"
    local body = look ~= "none" and Body(look) or nil
    for _, b in pairs(bodies) do
        if b then b:SetShown(b == body) end
    end
    if body then body:SetAlpha((db.opacity or 80) / 100) end
    barText:SetText(db.foreverTitle or "")
    box:Show()
    FadeBackdrop(column, true)
    StyleSections(column)
end

local function Release()
    local api, column = API(), Column()
    taken = false
    spot = nil
    if box then box:Hide() end
    if column then
        FadeBackdrop(column, false)
        for h in pairs(styled) do Unstyle(h) end
        if clamped ~= nil then column:SetClampedToScreen(clamped) end
    end
    clamped = nil
    local db = DB()
    local prev = db and db.foreverPrev
    if db then db.foreverPrev = nil end
    -- ForeverCore's own placement back (Under or Left, as it was).
    if api and api.SetPlacement then api.SetPlacement(prev == "left" and "left" or "under") end
end

-- Called after each layout of ours (Questie redrawing, a setting changed).
function ns.ForeverSync()
    if InCombatLockdown() then return end
    if On() then
        core:SafeCall(Dock)
    elseif taken or (DB() and DB().foreverPrev ~= nil and API()) then
        core:SafeCall(Release)
    end
end

-- ---------------------------------------------------------------------------
-- Settings (on the Questie page, after the tracker's own)
-- ---------------------------------------------------------------------------
function ns.BuildForeverSettings(page)
    page:Header("Forever Tracker")
    if not API() then
        page:Note("No Forever addon with a tracker is loaded (Field Guide Forever, Shortest Path Forever, Legacy Forever...).")
        return
    end
    page:Checkbox({ key = "forever", label = "Forever Tracker Under The Quests", icon = "INV_Misc_Book_09",
        description = "The Forever addons' tracker (Field Guide, Shortest Path Forever and the others: each one's section) in a box of its own under the quest list: the gold header bar with the text below, the quest list's background, each section's name as a zone heading. It follows the bottom of the quest list. Off: it goes back where ForeverCore had it." })
    page:TextInput({ key = "foreverTitle", label = "Forever Header Text", icon = "INV_Misc_Note_01", maxLetters = 40,
        description = "What its header bar says. Press Enter to keep it." })
    page:Slider({ key = "foreverGap", label = "Forever Box Gap", icon = "Spell_Magic_FeatherFall", min = -10, max = 40, step = 1, format = "%d",
        description = "The space between the bottom of the quest list's background and the Forever box's header bar. The arrows step 1." })
end
