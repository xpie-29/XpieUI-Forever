-- Questie.lua  (XpieUI_Questie module)
-- Questie's quest tracker in the native look:
--   * a background of your choice (Tooltip, Dialog, Quest Tracker, Window,
--     Action Bar or none) instead of Questie's silver-edged backdrop;
--   * the quest tracker's gold header bar with your own text, in place of
--     "Questie Tracker: 16/40" (clicking it still folds the tracker);
--   * the background starting just left of the quest titles, so the focus,
--     +/- and quest item buttons sit outside it, to its left, and the titles,
--     zone names and header text share one left edge.
--
-- Questie's lines and buttons are never moved (its lines sit in a scroll
-- frame, which would clip anything moved left of it, and quest item buttons
-- can't move in combat): our background is drawn behind them, inset. Only
-- font strings (zone names, the header text) and Questie's header buttons
-- are touched.
--
-- Questie internals used (checked against v12.20.0, Modules/Tracker):
--   Questie_BaseFrame (TrackerBaseFrame.baseFrame), its backdrop colours
--   reset by TrackerBaseFrame:Update; TrackerHeaderFrame.headerFrame with
--   .questieIcon (options button) and .trackedQuests (fold button, its
--   label on the header frame); lines "linePool<n>" (mode "zone" | "quest"
--   | ...) at 10px in (TrackerLine.lua lineMarginLeft), quest titles at
--   TrackerLayout.GetMargins().quest within the line.

local addonName, ns = ...
local core = XpieUI

local HEADER_ATLAS = "ui-questtracker-primary-objective-header"
local TRACKER_WIDTH = 260      -- the native tracker's width (its header art overhangs it)
local LINE_MARGIN = 10         -- Questie's lines, in from its frame's left
local GAP = 2                  -- between the "?" button and the header bar

local plugin = core:RegisterPlugin("questie", {
    module      = addonName,
    title       = "Questie",
    addon       = "Questie",
    description = "Questie's quest tracker in the native look: the quest tracker header with your own text, the background of your choice, its buttons outside the background.",
    defaults    = {
        header         = true,       -- the quest tracker's header bar
        title          = "Quests",   -- its text
        look           = "tooltip",  -- an ART_PANEL_LOOKS key, or "none"
        opacity        = 80,         -- %
        buttonsOutside = true,       -- background starts at the quest titles
        inset          = 10,         -- the text in from the background's left edge
        headerY        = 0,          -- the header bar up (+) or down from the background's top
        bodyTop        = 6,          -- the background's top, up (+) from under Questie's header row
        padBottom      = 4,          -- the background below the last line
        buttonGrow     = 4,          -- the icons this much bigger than Questie's
        iconGap        = 2,          -- the first icon left of the quest title
        iconSpacing    = 2,          -- between the icons
        hideExpand     = false,      -- hide the quests' +/- buttons
        forever        = false,      -- ForeverCore's tracker in its own box under the list (ForeverTracker.lua)
        foreverTitle   = "Tracking", -- that box's header text
        foreverGap     = 6,          -- between the quest list's background and that box's header
        foreverMax     = 250,        -- the Forever box's most height (its sections scroll inside)
    },
})
ns.plugin = plugin

local function DB() return plugin.db end

local Q = {}                  -- Questie's modules, once found
local base, qHeader           -- Questie_BaseFrame, its header frame
local holder, header, title   -- ours
local bodies = {}             -- [look] = body (false: not in this game)
local setting = false         -- inside our own backdrop / anchor changes

local function Running() return core:IsPluginRunning(plugin) and base ~= nil end

-- In combat Questie's quest item buttons (secure) are anchored to its
-- tracker lines, which makes the tracker protected: nothing of ours moves,
-- sizes or hides its pieces then. That would be blocked, and blamed on
-- Questie, since our hooks run inside its redraw. Done when combat ends.
local afterCombat = false
local function InCombat()
    if InCombatLockdown() then afterCombat = true return true end
    return false
end

-- ---------------------------------------------------------------------------
-- Our frames
-- ---------------------------------------------------------------------------
-- The quest tracker's gold header bar (also the Forever box's, in
-- ForeverTracker.lua). Like ObjectiveTrackerContainerHeaderTemplate: the gold
-- art at its own size, overhanging a 260-wide tracker's ends; the middle
-- stretched here.
function ns.HeaderBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(32)
    bar:SetFrameLevel(parent:GetFrameLevel() + 20)
    bar:EnableMouse(false)
    local art = bar:CreateTexture(nil, "BACKGROUND")
    art:SetAtlas(HEADER_ATLAS, false)
    local info = C_Texture.GetAtlasInfo(HEADER_ATLAS)
    local overhang = info and info.width and math.max(0, (info.width - TRACKER_WIDTH) / 2) or 0
    art:SetPoint("LEFT", -overhang, 0)
    art:SetPoint("RIGHT", overhang, 0)
    art:SetHeight(info and info.height or 32)
    bar.art = art

    local text = bar:CreateFontString(nil, "ARTWORK")
    text:SetFontObject(_G.ObjectiveTrackerHeaderFont or GameFontNormalMed2 or GameFontNormal)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return bar, text
end

local function MakeFrames()
    -- Under Questie's frame (MEDIUM) on its own layer, so the art never
    -- covers its text; a child of it, so it fades and hides with it.
    holder = CreateFrame("Frame", nil, base)
    holder:SetFrameStrata("LOW")
    holder:SetFrameLevel(1)
    holder:EnableMouse(false)

    header, title = ns.HeaderBar(holder)
end

local function Body(look)
    if bodies[look] == nil then
        bodies[look] = core.CreateArtBody and core:CreateArtBody(look, holder) or false
        if bodies[look] then bodies[look]:SetFrameLevel(holder:GetFrameLevel() + 1) end
    end
    return bodies[look] or nil
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
-- Where the quest titles start, from Questie's frame's left edge.
local function TitleX()
    local ok, margins = pcall(Q.TrackerLayout.GetMargins)
    return LINE_MARGIN + (ok and margins and margins.quest or 0)
end

local function QuestMargin()
    local ok, margins = pcall(Q.TrackerLayout.GetMargins)
    return ok and margins and margins.quest or 0
end

-- Zone names ("Elwynn Forest", "Hunter") on the quest titles' edge.
local function PlaceZoneNames(shift)
    local i = 1
    while true do
        local line = _G["linePool" .. i]
        if not line then break end
        if line.mode == "zone" and line.label then
            line.label:SetPoint("TOPLEFT", line, "TOPLEFT", shift, 0)
        end
        i = i + 1
    end
end

-- Questie's options button ("?") as Blizzard's gold settings gear (the
-- Damage Meter's, as on the Zygor module's title bar): its own icon hidden,
-- the gear drawn on the button, pressed art while held. Clicks stay Questie's.
local GEAR = {
    normal = "common-dropdown-a-button-settings-shadowless",
    pushed = "common-dropdown-a-button-settings-pressed-shadowless",
    hover  = "common-dropdown-a-button-settings-hover-shadowless",
}
local GEAR_SIZE = 27            -- Blizzard's (the Damage Meter's settings button), as on Zygor's bar
local GEAR_X, GEAR_Y = 4, -2      -- in from the bar's left end; the art sits high in its box

local function Gear(icon)
    if icon.texture then icon.texture:SetAlpha(0) end
    if not icon.xpieGear then
        local art = icon:CreateTexture(nil, "ARTWORK")
        art:SetAtlas(GEAR.normal)
        art:SetAllPoints()
        local glow = icon:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAtlas(GEAR.hover)
        glow:SetAllPoints()
        glow:SetBlendMode("BLEND")
        icon:HookScript("OnMouseDown", function() art:SetAtlas(GEAR.pushed) end)
        icon:HookScript("OnMouseUp", function() art:SetAtlas(GEAR.normal) end)
        icon.xpieGear = art
    end
    icon:SetSize(GEAR_SIZE, GEAR_SIZE)
end

-- The icons in front of a quest title: +/- (expand), the Spoken / VoiceOver
-- play button and quest focus. Questie gives each a fixed slot, so a hidden
-- one leaves a hole. Here they're laid out from the title leftwards, in that
-- order, skipping hidden ones: the first shown sits next to the title. A
-- quest item button (Questie's secure button, which can't be moved in
-- combat) keeps its place; the icons start left of it.
-- Each is `buttonGrow` px bigger than Questie draws it, centred on the
-- title's first line. Re-done whenever Questie anchors, sizes, shows or hides
-- one.
local ICONS = { "expandQuest", "playButton", "questFocus" }
local placing = false

local function ItemButtonLeft(line)
    for _, child in ipairs({ line:GetChildren() }) do
        if child:IsShown() and child.GetAttribute then
            local ok, kind = pcall(child.GetAttribute, child, "type")
            if ok and kind == "item" then return child:GetLeft() end
        end
    end
end

local function PlaceIcons(line)
    if placing or not (line and line.label) or line.mode ~= "quest" then return end
    if InCombat() then return end
    local db = DB()
    local extra = db.buttonGrow or 0
    local fs = Questie.db.profile.trackerFontSizeQuest or 12
    local y = 1 - (fs + 3) / 2            -- Questie's row centre, from the title's top
    local x = -(db.iconGap or 2)          -- from the title's left edge
    local itemLeft, labelLeft = ItemButtonLeft(line), line.label:GetLeft()
    if itemLeft and labelLeft then x = math.min(x, itemLeft - labelLeft - (db.iconSpacing or 2)) end
    placing = true
    for _, key in ipairs(ICONS) do
        local button = line[key]
        if button then
            if not button.xpieBase then button.xpieBase = button:GetHeight() end
            -- Hide +/- Buttons: kept hidden each time Questie shows one.
            if key == "expandQuest" and db.hideExpand and button:IsShown() then button:Hide() end
            if button:IsShown() then
                local size = button.xpieBase + extra
                button:SetSize(size, size)
                button:ClearAllPoints()
                button:SetPoint("CENTER", line.label, "TOPLEFT", x - size / 2, y)
                x = x - size - (db.iconSpacing or 2)
            end
        end
    end
    placing = false
end

local watched = {}
local function WatchLine(line)
    if watched[line] then return end
    watched[line] = true
    local function Again() if not placing then PlaceIcons(line) end end
    for _, key in ipairs(ICONS) do
        local button = line[key]
        if button then
            button.xpieBase = button:GetHeight()
            local function Sized(self, size)
                if placing then return end
                if type(size) == "number" then self.xpieBase = size end
                PlaceIcons(line)
            end
            hooksecurefunc(button, "SetWidth", Sized)
            hooksecurefunc(button, "SetHeight", Sized)
            hooksecurefunc(button, "SetSize", Sized)
            hooksecurefunc(button, "SetPoint", Again)
            hooksecurefunc(button, "Show", Again)
            hooksecurefunc(button, "Hide", Again)
            hooksecurefunc(button, "SetShown", Again)
        end
    end
    hooksecurefunc(line.label, "SetPoint", Again)
end

local function SizeButtons()
    local i = 1
    while true do
        local line = _G["linePool" .. i]
        if not line then break end
        WatchLine(line)
        PlaceIcons(line)
        i = i + 1
    end
end

local function Expanded()
    return Questie and Questie.db and Questie.db.char and Questie.db.char.isTrackerExpanded
end

-- Minimise button at the header's right end (where the Zygor module's
-- close button sits): the native tracker's collapse / expand art. It folds
-- the tracker the way Questie's own header click does (the list hides, the
-- header stays). On Questie's frame, above its fold button that covers the bar.
local MIN_SIZE, MIN_X = 20, 7
local MIN_ART = {
    collapse = { "ui-questtrackerbutton-collapse-all", "ui-questtrackerbutton-secondary-collapse" },
    expand   = { "ui-questtrackerbutton-expand-all", "ui-questtrackerbutton-secondary-expand" },
}
local minButton

local function FirstAtlas(list, suffix)
    for _, name in ipairs(list) do
        if C_Texture.GetAtlasInfo(name .. (suffix or "")) then return name .. (suffix or "") end
    end
end

local function MinButton(tq)
    if not tq then return end
    if not minButton then
        minButton = CreateFrame("Button", nil, base)
        minButton:SetSize(MIN_SIZE, MIN_SIZE)
        minButton:RegisterForClicks("LeftButtonUp")
        minButton.art = minButton:CreateTexture(nil, "ARTWORK")
        minButton.art:SetAllPoints()
        local glow = minButton:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints()
        local hover = C_Texture.GetAtlasInfo("ui-questtrackerbutton-yellow-highlight") and "ui-questtrackerbutton-yellow-highlight"
        if hover then glow:SetAtlas(hover) glow:SetBlendMode("ADD") end
        minButton:SetScript("OnClick", function()
            local click = tq:GetScript("OnClick")
            if click then click(tq, "LeftButton") end
        end)
        minButton:HookScript("OnMouseDown", function(self) if self.pushed then self.art:SetAtlas(self.pushed) end end)
        minButton:HookScript("OnMouseUp", function(self) if self.normal then self.art:SetAtlas(self.normal) end end)
        minButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(Expanded() and "Hide Quests" or "Show Quests")
            GameTooltip:Show()
        end)
        minButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local list = Expanded() and MIN_ART.collapse or MIN_ART.expand
    minButton.normal = FirstAtlas(list)
    minButton.pushed = FirstAtlas(list, "-pressed") or minButton.normal
    if minButton.normal then minButton.art:SetAtlas(minButton.normal) end
    minButton:ClearAllPoints()
    minButton:SetPoint("RIGHT", header, "RIGHT", -MIN_X, 0)
    minButton:SetFrameLevel(tq:GetFrameLevel() + 2)
    minButton:Show()
end

local function Refresh()
    if not Running() or InCombat() then return end
    local db = DB()
    if not holder then MakeFrames() end

    local outside = db.buttonsOutside
    local inset = db.inset or 8
    local left = outside and math.max(0, TitleX() - inset) or 0

    -- The background starts under Questie's header row (its text is hidden;
    -- our header bar sits above the background instead), so the quests
    -- start near its top.
    local top = 0
    local headerShown = db.header and qHeader and qHeader:IsShown()
    if headerShown and Expanded() and not (Questie.db.profile and Questie.db.profile.moveHeaderToBottom) then
        local qb, bt = qHeader:GetBottom(), base:GetTop()
        if qb and bt then top = math.min(0, qb - bt + (db.bodyTop or 4)) end
    end
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", base, "TOPLEFT", left, top)
    holder:SetPoint("BOTTOMRIGHT", base, "BOTTOMRIGHT", 0, -(db.padBottom or 4))
    holder:Show()
    -- Its open width, for the header bar while folded (kept over a reload).
    if Expanded() then
        local w = (base:GetWidth() or 0) - left
        if w > 40 then db.openWidth = math.floor(w + 0.5) end
    end

    -- Body: the chosen look, only while the tracker is open (Questie's own
    -- backdrop shows then too).
    local look = db.look or "tooltip"
    local body = look ~= "none" and Body(look) or nil
    for key, b in pairs(bodies) do
        if b then b:SetShown(b == body and Expanded() and true or false) end
    end
    if body then body:SetAlpha((db.opacity or 80) / 100) end

    -- Header bar: on top of the background (its own piece, like the native
    -- tracker's header over its list), reaching past it on both sides like
    -- every module's header box (the Zygor module's); Header Y moves it.
    -- Folded, it stays on Questie's header row.
    local reach = (core.HEADER_BOX and core.HEADER_BOX.reach) or 6
    header:SetShown(headerShown and true or false)
    if headerShown then
        header:ClearAllPoints()
        if Expanded() then
            local y = db.headerY or 0
            header:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", -reach, y)
            header:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", reach, y)
        else
            -- Folded: where it sits open (Questie's header row is 10 down,
            -- the header font + 5 high), so only the list goes away.
            local hfs = Questie.db.profile.trackerFontSizeHeader or 12
            local y = -10 - (hfs + 5) + (db.bodyTop or 4) + (db.headerY or 0)
            -- Questie shrinks its frame to its header text when folded: the
            -- bar keeps the open width, from the side the tracker is
            -- anchored by (that edge doesn't move).
            local width = (db.openWidth or 200) + 2 * reach
            local loc = Questie.db.profile.TrackerLocation
            header:SetWidth(width)
            if type(loc) == "table" and type(loc[1]) == "string" and loc[1]:find("RIGHT") then
                header:SetPoint("BOTTOMRIGHT", base, "TOPRIGHT", reach, y)
            else
                header:SetPoint("BOTTOMLEFT", base, "TOPLEFT", left - reach, y)
            end
        end
        -- The gear at the bar's left end, the title after it and the
        -- minimise button at its right end, as on the Zygor module's bar.
        title:ClearAllPoints()
        title:SetPoint("LEFT", header, "LEFT", GEAR_X + GEAR_SIZE + 5, 0)
        title:SetPoint("RIGHT", header, "RIGHT", -(MIN_X + MIN_SIZE + 6), 0)
        title:SetText(db.title or "")

        -- Questie's text hidden; its buttons kept: the fold button over our
        -- bar, the options button as the gear on it, above the fold button.
        local tq = qHeader.trackedQuests
        if tq and tq.label then tq.label:SetAlpha(0) end
        setting = true
        if tq then
            tq:ClearAllPoints()
            tq:SetAllPoints(header)
        end
        local icon = qHeader.questieIcon
        if icon then
            Gear(icon)
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", header, "LEFT", GEAR_X, GEAR_Y)
            if tq then icon:SetFrameLevel(tq:GetFrameLevel() + 2) end
        end
        setting = false
        MinButton(tq)
    else
        if minButton then minButton:Hide() end
        if qHeader and qHeader.trackedQuests and qHeader.trackedQuests.label then
            qHeader.trackedQuests.label:SetAlpha(1)
        end
    end

    PlaceZoneNames(outside and QuestMargin() or 0)
    SizeButtons()
    if ns.ForeverSync then ns.ForeverSync() end
end

-- Questie redrawing its list (a max height changed).
function ns.UpdateQuestie()
    if Q.QuestieTracker and Q.QuestieTracker.Update and not InCombatLockdown() then
        core:SafeCall(Q.QuestieTracker.Update, Q.QuestieTracker)
    end
end

-- What ForeverTracker.lua docks under: Questie's frame, our background
-- holder and header bar, whether the list is open, and a Questie zone line's
-- label (for its font).
function ns.Tracker()
    local zone
    local i = 1
    while true do
        local line = _G["linePool" .. i]
        if not line then break end
        if line.mode == "zone" and line.label and line:IsShown() then zone = line.label break end
        i = i + 1
    end
    return {
        running = Running(), base = base, holder = holder, header = header,
        headerShown = header and header:IsShown(), expanded = Expanded() and true or false,
        zoneLabel = zone,
    }
end

-- Questie redraws in bursts: once now (no flicker) and once after it's done.
local pending = false
local function RefreshSoon()
    core:SafeCall(Refresh)
    if pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        core:SafeCall(Refresh)
    end)
end

-- Questie's own backdrop: kept clear while ours is drawn.
local function ClearBackdrop(frame)
    if setting or not Running() then return end
    setting = true
    frame:SetBackdropColor(0, 0, 0, 0)
    frame:SetBackdropBorderColor(0, 0, 0, 0)
    setting = false
end

-- ---------------------------------------------------------------------------
-- Finding Questie's tracker (built after login, or later when turned on)
-- ---------------------------------------------------------------------------
local hooked = false
local function TryHook()
    if hooked then return true end
    if not (QuestieLoader and _G.Questie_BaseFrame) then return false end
    local ok = pcall(function()
        Q.TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
        Q.TrackerHeaderFrame = QuestieLoader:ImportModule("TrackerHeaderFrame")
        Q.QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
    end)
    if not (ok and Q.TrackerLayout and Q.TrackerLayout.GetMargins and Q.TrackerHeaderFrame) then return false end
    base = _G.Questie_BaseFrame
    qHeader = Q.TrackerHeaderFrame.headerFrame or _G.Questie_HeaderFrame
    hooked = true

    hooksecurefunc(base, "SetBackdropColor", ClearBackdrop)
    hooksecurefunc(base, "SetBackdropBorderColor", ClearBackdrop)
    base:HookScript("OnSizeChanged", RefreshSoon)
    base:HookScript("OnShow", RefreshSoon)
    hooksecurefunc(Q.TrackerHeaderFrame, "Update", RefreshSoon)
    if Q.QuestieTracker then
        for _, method in ipairs({ "Update", "UpdateFormatting" }) do
            if type(Q.QuestieTracker[method]) == "function" then hooksecurefunc(Q.QuestieTracker, method, RefreshSoon) end
        end
    end
    ClearBackdrop(base)
    RefreshSoon()
    return true
end

-- What combat held back, laid out once it ends.
local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", function()
    if not afterCombat then return end
    afterCombat = false
    if hooked then RefreshSoon() end
end)

function plugin:OnLogin()
    -- The first test build's padding was 2px tight: settings from it get 2 more.
    local db = DB()
    if not db.pad2 then
        db.pad2 = true
        if db.inset == 8 then db.inset = 10 end
        if db.bodyTop == 4 then db.bodyTop = 6 end
    end
    if TryHook() then return end
    local tries = 0
    local ticker
    ticker = C_Timer.NewTicker(1, function()
        tries = tries + 1
        if TryHook() or tries >= 60 then ticker:Cancel() end
    end)
end

function plugin:Apply()
    if ns.ForeverSync then core:SafeCall(ns.ForeverSync) end
    if not hooked then return end
    ClearBackdrop(base)
    RefreshSoon()
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
local function Looks()
    local list = {}
    for _, look in ipairs(core.ART_PANEL_LOOKS or {}) do list[#list + 1] = look end
    list[#list + 1] = { key = "none", label = "None" }
    return list
end

function plugin:BuildSettings(page)
    page:Header("Header")
    page:Checkbox({ key = "header", label = "Quest Tracker Header", icon = "INV_Misc_Book_08",
        description = "The quest tracker's gold header bar in place of Questie's \"Questie Tracker\" line, with Questie's settings gear at its left end and a minimise button at its right end that hides and shows the quest list (the header stays)." })
    page:TextInput({ key = "title", label = "Header Text", icon = "INV_Misc_Note_01", maxLetters = 40,
        description = "What the header says. Press Enter to keep it." })
    page:Slider({ key = "headerY", label = "Header Y Offset", icon = "Spell_Magic_FeatherFall", min = -40, max = 40, step = 1, format = "%d",
        description = "The header bar sits on top of the background; this moves it up or down from there. The arrows step 1." })

    page:Header("Background")
    page:Dropdown({ key = "look", label = "Background", icon = "INV_Fabric_Silk_02",
        description = "What's drawn behind the tracker, in place of Questie's own background.",
        values = Looks })
    page:Slider({ key = "opacity", label = "Background Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the background is." })
    page:Checkbox({ key = "buttonsOutside", label = "Buttons Outside The Background", icon = "Ability_Rogue_Sprint",
        description = "The background starts just left of the quest titles: the focus, +/- and quest item buttons sit outside it, to its left, and the titles and zone names line up. Off: the background covers the whole tracker, as Questie's does." })
    page:Slider({ key = "inset", label = "Text Inset", icon = "Trade_Engineering", min = 0, max = 30, step = 1, format = "%d",
        description = "How far the text sits in from the background's left edge." })
    page:Slider({ key = "padBottom", label = "Background Bottom", icon = "Spell_Magic_FeatherFall", min = 0, max = 30, step = 1, format = "%d",
        description = "How far the background reaches below the last line." })
    page:Slider({ key = "buttonGrow", label = "Bigger Buttons", icon = "INV_Misc_Spyglass_02", min = 0, max = 12, step = 1, format = "+%d px",
        description = "Makes the icons in front of the quest titles (+/-, play, quest focus) this much bigger than Questie draws them (it sizes them to the quest font). 0: Questie's size." })
    page:Checkbox({ key = "hideExpand", label = "Hide +/- Buttons", icon = "Ability_Hunter_EagleEye",
        description = "Hides the +/- button in front of each quest (Questie can only fade it). The next icon (play, or quest focus) moves into its place next to the title." })
    page:Slider({ key = "iconGap", label = "Icon X Offset", icon = "Ability_Rogue_Sprint", min = -10, max = 30, step = 1, format = "%d",
        description = "How far left of the quest title the first icon sits. The icons are laid out from the title leftwards (+/-, play, quest focus), skipping any that are off, so the first shown is always next to the title. The arrows step 1." })
    page:Slider({ key = "iconSpacing", label = "Icon Spacing", icon = "Trade_Engineering", min = 0, max = 12, step = 1, format = "%d",
        description = "The space between the icons. The arrows step 1." })
    page:Slider({ key = "bodyTop", label = "Background Top", icon = "Spell_Nature_Earthquake", min = -20, max = 40, step = 1, format = "%d",
        description = "Moves the background's top edge (and the header bar on it) up or down; it starts just above the first line. The arrows step 1." })
    if ns.BuildForeverSettings then ns.BuildForeverSettings(page) end
end

core:RegisterCommand("questie", function()
    if not hooked then TryHook() end
    if not base then
        core:Print("Questie: tracker not found (is Questie's tracker on?).")
        return
    end
    core:Print(("Questie: tracker %s, %dx%d, strata %s level %d; titles at %d, header %s."):format(
        base:IsShown() and "shown" or "hidden", base:GetWidth() or 0, base:GetHeight() or 0,
        base:GetFrameStrata(), base:GetFrameLevel(), TitleX(), qHeader and (qHeader:IsShown() and "shown" or "hidden") or "missing"))
end, "Check the Questie module can see Questie's tracker (testing)")
