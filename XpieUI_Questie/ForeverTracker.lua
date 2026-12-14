-- ForeverTracker.lua  (XpieUI_Questie module)
-- The Forever addons' tracker column (ForeverCore's: Field Guide, Shortest
-- Path Forever, Legacy Forever... each draws a section in it) docked under
-- the Questie list in a box of its own: the quest tracker's gold header bar
-- with your text, the quest list's background look, and each section's
-- heading in Questie's zone heading style. It follows the bottom of the
-- quest list as the list grows, shrinks or folds. Questie's own list (and its
-- scrolling) is left alone; the box sits under it.
--
-- Sizes: the box is never taller than its Max Height. Its sections share
-- that: a short one gets all it needs, the long one what's left, and scrolls
-- inside it (ForeverCore's own section scrolling). With less to show the box
-- is shorter. ForeverCore lays its sections out 260 wide whatever the
-- screen; each section is given the box's width instead (it then wraps its
-- lines there, at full size).
--
-- Lining up: the column sits left by its blocks' indent, so an entry's name
-- (a creature, a journey) starts where the quest titles do, and the section
-- headings are moved right by the same, onto the zone names' edge.
--
-- ForeverCore internals used (checked against ForeverCore 1.18.10,
-- UI/TrackerHost.lua):
--   ForeverTrackerHost (its public API): GetPlacement, SetPlacement,
--   SavePosition (a dragged position, so the column stops placing itself
--   under the quest tracker: with the minimap under the tracker it squeezes
--   to nothing) and SetSectionMaxHeight (a section's cap; it scrolls past
--   it, if it's a scrolling section: trackerScrollable).
--   ForeverTrackerCompanion, the column: on each layout it sets its place
--   (SetPoint, clamped to keep its 260 on screen), each section's width
--   (section:SetWidth, section.Header:SetWidth; a section builds its lines
--   again when its width changes) and, last, its height (SetHeight). Its
--   backdrop is a "Tooltip-NineSlice-Center" texture on it. Its sections are
--   its children, each with a Header (Background texture, Text,
--   MinimizeButton), headerHeight, contentsHeight (header and all its
--   lines) and usedBlocks ([template][id] = block), 10 apart.
-- The column lays nothing out in combat (its blocks can hold secure item
-- buttons); nothing here touches it in combat either.

local _, ns = ...
local core = XpieUI
local plugin = ns.plugin

local PAD_TOP, PAD_BOTTOM = 4, 6     -- the box around the column's sections
local PAD_RIGHT = 6                  -- room right of the sections, in the box
local SECTION_GAP = 10               -- ForeverCore's, between sections
local BAR_HEIGHT = 32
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
local geo                   -- where it goes, in UIParent's units: { left, right, top, inset }
local indent = 0            -- the blocks' indent in a section, column units
local saved                 -- the dragged spot last given ForeverCore: { x, y }
local placing, sizing = false, false
local clamped               -- the column's own clamp, while we have it off
local backdrop              -- { texture, alpha } while faded
local styled = {}           -- [section header] = what it had
local capped = {}           -- [section] = the cap we gave it
local widthHooked = {}      -- [section] = true
local folded = false         -- the quest list folded: the box hidden, the column off screen

local function ToCol(column) return UIParent:GetEffectiveScale() / column:GetEffectiveScale() end

-- The sections' width (column units): the box's text width, plus the indent
-- the column sits left by.
local function SectionWidth(column)
    if not geo then return end
    return math.max(60, (geo.right - geo.left - geo.inset - PAD_RIGHT) * ToCol(column) + indent)
end

-- ---------------------------------------------------------------------------
-- The section headings, in Questie's zone heading style
-- ---------------------------------------------------------------------------
local function Style(h, zone)
    local s = styled[h]
    if not s then
        s = { textures = {}, frames = {}, point = { h.Text:GetPoint(1) } }
        for _, region in ipairs({ h:GetRegions() }) do
            if region:GetObjectType() == "Texture" then s.textures[#s.textures + 1] = { region, region:GetAlpha() } end
        end
        -- its buttons (fold "-", menus): Questie's zone headings have none
        for _, child in ipairs({ h:GetChildren() }) do s.frames[#s.frames + 1] = { child, child:GetAlpha() } end
        styled[h] = s
    end
    for _, t in ipairs(s.textures) do t[1]:SetAlpha(0) end
    for _, f in ipairs(s.frames) do f[1]:SetAlpha(0) end
    if zone then
        local font, size, flags = zone:GetFont()
        if font then h.Text:SetFont(font, size, flags) end
        h.Text:SetTextColor(zone:GetTextColor())
        h.Text:SetShadowColor(zone:GetShadowColor())
        h.Text:SetShadowOffset(zone:GetShadowOffset())
    end
    h.Text:ClearAllPoints()
    h.Text:SetPoint("LEFT", h, "LEFT", indent, 0)
end

local function Unstyle(h)
    local s = styled[h]
    if not s then return end
    for _, t in ipairs(s.textures) do t[1]:SetAlpha(t[2]) end
    for _, f in ipairs(s.frames) do f[1]:SetAlpha(f[2]) end
    h.Text:SetFontObject(_G.ObjectiveTrackerHeaderFont or GameFontNormalMed2 or GameFontNormal)
    h.Text:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
    if s.point[1] then
        h.Text:ClearAllPoints()
        h.Text:SetPoint(unpack(s.point))
    end
    styled[h] = nil
end

local function Sections(column)
    local list = {}
    for _, child in ipairs({ column:GetChildren() }) do
        if child.Header and child.usedBlocks ~= nil or (child.Header and child.headerHeight) then
            list[#list + 1] = child
        end
    end
    return list
end

-- Each section at our width: set back each time ForeverCore sets 260.
local function SetSectionWidth(section, width)
    sizing = true
    section:SetWidth(width)
    if section.Header then section.Header:SetWidth(width) end
    sizing = false
end

local function HookWidth(section)
    if widthHooked[section] then return end
    widthHooked[section] = true
    local function Again(frame)
        if sizing or not On() then return end
        local column = Column()
        local width = column and SectionWidth(column)
        if width and math.abs(frame:GetWidth() - width) > 0.5 then SetSectionWidth(section, width) end
    end
    hooksecurefunc(section, "SetWidth", Again)
    if section.Header then hooksecurefunc(section.Header, "SetWidth", function() Again(section.Header) end) end
end

-- How far in a section's entries start (Blizzard's block offset).
local function MeasureIndent(column)
    for _, section in ipairs(Sections(column)) do
        local left = section:IsShown() and section:GetLeft()
        if left then
            for _, blocks in pairs(section.usedBlocks or {}) do
                for _, block in pairs(blocks) do
                    local bl = block.IsShown and block:IsShown() and block:GetLeft()
                    if bl and bl - left > 0 then return bl - left end
                end
            end
        end
    end
end

local lastZone              -- a Questie zone label, for its font
local function StyleSections(column)
    for _, section in ipairs(Sections(column)) do
        HookWidth(section)
        if section.Header.Text then Style(section.Header, lastZone) end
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
-- Heights: the box's Max Height shared out between the sections
-- ---------------------------------------------------------------------------
-- A short section gets all it needs, the rest share what's left evenly (so
-- only a long one is cut, and scrolls). One that can't scroll keeps its own.
local function ShareHeights(column)
    local api = API()
    if not (api and api.SetSectionMaxHeight) then return end
    local room = (DB().foreverMax or 250) * ToCol(column) - PAD_TOP - PAD_BOTTOM
    local scrolling = {}
    for _, s in ipairs(Sections(column)) do
        local need = s.contentsHeight or 0
        if need > 0 then
            if s.trackerScrollable then
                scrolling[#scrolling + 1] = { s, need }
            else
                room = room - (s:GetHeight() or 0)
            end
            room = room - SECTION_GAP
        end
    end
    room = room + SECTION_GAP           -- no gap after the last
    table.sort(scrolling, function(a, b) return a[2] < b[2] end)
    for i, entry in ipairs(scrolling) do
        local share = math.max(0, room) / (#scrolling - i + 1)
        local cap = math.floor(math.min(entry[2], share))
        room = room - cap
        local s = entry[1]
        if not capped[s] or math.abs(capped[s] - cap) > 1 then
            capped[s] = cap
            api.SetSectionMaxHeight(s, cap)  -- lays the column out again
        end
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

-- The column at our spot (left by the indent), the box around it, from
-- `geo` (UIParent's units).
local function Place(column)
    if InCombatLockdown() then return end
    local toCol = ToCol(column)
    if folded then
        -- off screen (not just unseen: its lines would still catch clicks)
        placing = true
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -5000 * toCol, -5000 * toCol)
        placing = false
        box:Hide()
        return
    end
    if not geo then return end
    placing = true
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (geo.left + geo.inset) * toCol - indent, geo.top * toCol)
    placing = false
    -- The box is on UIParent (not the column's scale or clipping): its
    -- top and bottom from the column's, its sides from the quest list's.
    -- (box units are UIParent's; its left edge on the quest list's)
    local dx = -(geo.inset - indent / toCol)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", column, "TOPLEFT", dx, PAD_TOP)
    box:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT", dx, -PAD_BOTTOM)
    box:SetWidth(math.max(40, geo.right - geo.left))
end

local function MakeBox(column)
    -- On UIParent, LOW (under the column's text); it shows and hides with
    -- the column (which hides while no Forever addon has anything to track).
    box = CreateFrame("Frame", nil, UIParent)
    box:SetFrameStrata("LOW")
    box:SetFrameLevel(1)
    box:EnableMouse(false)
    box:Hide()
    bar, barText = ns.HeaderBar(box)
    local reach = (core.HEADER_BOX and core.HEADER_BOX.reach) or 6
    bar:SetPoint("BOTTOMLEFT", box, "TOPLEFT", -reach, 0)
    bar:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", reach, 0)
    barText:SetPoint("LEFT", bar, "LEFT", reach + ((core.HEADER_BOX and core.HEADER_BOX.titleLeft) or 7), 0)
    barText:SetPoint("RIGHT", bar, "RIGHT", -reach - 7, 0)

    column:HookScript("OnShow", function() if taken and not folded then box:Show() end end)
    column:HookScript("OnHide", function() box:Hide() end)

    -- Each layout ForeverCore sets the column's place: ours goes back on.
    -- Last it sets its height: the headings styled again, the indent
    -- measured, and the heights shared out (a new cap lays it out once more,
    -- then settles).
    hooksecurefunc(column, "SetPoint", function(self)
        if placing or not On() then return end
        Place(self)
    end)
    hooksecurefunc(column, "SetHeight", function(self)
        if not On() or InCombatLockdown() then return end
        local measured = MeasureIndent(self)
        if measured and math.abs(measured - indent) > 0.5 then
            indent = measured
            Place(self)
            self:MarkDirty()                 -- the sections' width changes with it
        end
        core:SafeCall(StyleSections, self)
        core:SafeCall(ShareHeights, self)
    end)
end

-- Where the quest list's art ends, and its left and right edges, in
-- UIParent's units. Nil while Questie's list isn't on screen.
local function ListEdges(t)
    local base = t.base
    if not (base and base:IsVisible()) then return end
    local holder = t.running and t.holder
    local frame, bottom = base, nil
    if holder and holder:GetLeft() then
        frame = holder
        if t.expanded then
            bottom = holder:GetBottom()
        elseif t.headerShown and t.header:GetBottom() then
            bottom = t.header:GetBottom()
        end
    end
    local left, right = frame:GetLeft(), frame:GetRight()
    bottom = bottom or base:GetBottom()
    if not (left and right and bottom) then return end
    local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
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

    -- The quest list folded: the Forever box goes with it.
    local wasFolded = folded
    folded = not t.expanded
    if folded then
        Place(column)
        FadeBackdrop(column, true)
        return
    end
    if wasFolded then geo = nil end   -- placed again below

    local left, right, bottom = ListEdges(t)
    if left then
        local inset = (t.running and t.holder) and (db.inset or 10) or 0
        -- In UIParent's units: the header bar's top `gap` under the list,
        -- the box under the bar, the sections PAD_TOP into the box.
        local top = bottom - (db.foreverGap or 6) - BAR_HEIGHT - PAD_TOP
        local oldWidth = geo and (geo.right - geo.left - geo.inset)
        geo = { left = left, right = right, top = top, inset = inset }

        -- Tells ForeverCore it's a dragged spot (it then stops placing it
        -- under the tracker itself, and lays out again); Place puts it
        -- exactly here after.
        local x, y = left + inset, top - UIParent:GetHeight()
        if api.SavePosition and (not saved or math.abs(saved[1] - x) > 0.5 or math.abs(saved[2] - y) > 0.5) then
            saved = { x, y }
            api.SavePosition(x, y)
        end
        Place(column)
        -- a new width: the sections built again at it
        if not oldWidth or math.abs(oldWidth - (right - left - inset)) > 0.5 then
            for _, s in ipairs(Sections(column)) do HookWidth(s); SetSectionWidth(s, SectionWidth(column)) end
            column:MarkDirty()
        end
    end

    local look = db.look or "tooltip"
    local body = look ~= "none" and Body(look) or nil
    for _, b in pairs(bodies) do
        if b then b:SetShown(b == body) end
    end
    if body then body:SetAlpha((db.opacity or 80) / 100) end
    barText:SetText(db.foreverTitle or "")
    box:SetShown(column:IsShown() and not folded)
    FadeBackdrop(column, true)
    StyleSections(column)
    ShareHeights(column)
end

local function Release()
    local api, column = API(), Column()
    taken = false
    folded = false
    geo, saved = nil, nil
    if box then box:Hide() end
    if column then
        FadeBackdrop(column, false)
        for h in pairs(styled) do Unstyle(h) end
        if clamped ~= nil then column:SetClampedToScreen(clamped) end
        column:MarkDirty()                  -- its own widths and place back
    end
    clamped = nil
    indent = 0
    if api and api.SetSectionMaxHeight then
        for s in pairs(capped) do api.SetSectionMaxHeight(s, nil) end
    end
    wipe(capped)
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

-- What the box has (testing).
core:RegisterCommand("forever", function()
    local column = Column()
    if not column then core:Print("Forever: no ForeverCore tracker column.") return end
    core:Print(("Forever: column %s, %dx%d, scale %.2f, indent %.1f, section width %s, docked %s."):format(
        column:IsShown() and "shown" or "hidden", column:GetWidth() or 0, column:GetHeight() or 0,
        column:GetScale(), indent, tostring(SectionWidth(column)), tostring(taken)))
    if box then
        core:Print(("  box %s %dx%d %s/%d; bar %s %dx%d, art %s a%.2f"):format(
            box:IsVisible() and "visible" or "not visible", box:GetWidth() or 0, box:GetHeight() or 0,
            box:GetFrameStrata(), box:GetFrameLevel(), bar:IsVisible() and "visible" or "not visible",
            bar:GetWidth() or 0, bar:GetHeight() or 0, tostring(bar.art:GetAtlas()), bar.art:GetAlpha()))
    end
    for _, s in ipairs(Sections(column)) do
        core:Print(("  section %s: %d wide, needs %d, cap %s, scrolls %s, shown %s"):format(
            s:GetName() or "?", s:GetWidth() or 0, s.contentsHeight or 0, tostring(capped[s] or s.trackerMaxHeight),
            tostring(s.trackerScrollable), tostring(s:IsShown())))
    end
end, "List the Forever box: the column, its indent and sections (testing)")

-- ---------------------------------------------------------------------------
-- Settings (on the Questie page, after the tracker's own)
-- ---------------------------------------------------------------------------
function ns.BuildForeverSettings(page)
    page:Header("Heights")
    page:Slider({ label = "Quest List Max Height", icon = "Spell_Nature_Earthquake", min = 100, max = 1200, step = 1, format = "%d",
        get = function()
            local p = Questie and Questie.db and Questie.db.profile
            if not p then return 400 end
            if (p.TrackerHeight or 0) > 0 then return math.floor(p.TrackerHeight + 0.5) end
            return math.floor(GetScreenHeight() * (p.trackerHeightRatio or 0.5) + 0.5)
        end,
        set = function(value)
            local p = Questie and Questie.db and Questie.db.profile
            if not p then return end
            p.TrackerHeight = value
            ns.UpdateQuestie()
        end,
        description = "Questie's own setting (its tracker's height, header included): the quest list is never taller than this. With fewer quests it's shorter; with more it scrolls. The arrows step 1." })
    if not API() then
        page:Header("Forever Tracker")
        page:Note("No Forever addon with a tracker is loaded (Field Guide Forever, Shortest Path Forever, Legacy Forever...).")
        return
    end
    page:Slider({ key = "foreverMax", label = "Forever Box Max Height", icon = "Spell_Nature_Earthquake", min = 60, max = 800, step = 1, format = "%d",
        description = "The Forever box is never taller than this (its header bar not counted). Its sections share it: a short one shows whole, a long one (a journey) gets the rest and scrolls inside it. With less to show the box is shorter. The arrows step 1." })

    page:Header("Forever Tracker")
    page:Checkbox({ key = "forever", label = "Forever Tracker Under The Quests", icon = "INV_Misc_Book_09",
        description = "The Forever addons' tracker (Field Guide, Shortest Path Forever and the others: each one's section) in a box of its own under the quest list: the gold header bar with the text below, the quest list's background, each section's name as a zone heading, its lines at the box's width. It follows the bottom of the quest list. Off: it goes back where ForeverCore had it." })
    page:TextInput({ key = "foreverTitle", label = "Forever Header Text", icon = "INV_Misc_Note_01", maxLetters = 40,
        description = "What its header bar says. Press Enter to keep it." })
    page:Slider({ key = "foreverGap", label = "Forever Box Gap", icon = "Spell_Magic_FeatherFall", min = -10, max = 40, step = 1, format = "%d",
        description = "The space between the bottom of the quest list's background and the Forever box's header bar. The arrows step 1." })
end
