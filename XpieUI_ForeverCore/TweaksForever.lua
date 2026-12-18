-- TweaksForever.lua  (XpieUI_ForeverCore module: the ForeverCore page's first tab)
-- Tweaks Forever's range strip (Interface > Bars and alerts > Range strip),
-- placed and labelled our way. Tweaks Forever itself only turns the strip
-- and its parts on or off; its own saved settings are never changed here.
--
-- The strip: segments (one per attack, each with its icon and its name
-- inside, "Melee" / "Dead zone" / "Auto Shot") and, under them, the band
-- label: one line naming the band the target is in now, in its colour.
--
-- Tweaks Forever internals used (checked against 2.9.31, UI/RangeStrip.lua):
--   the strip is an unnamed frame on UIParent (strata MEDIUM) whose segment
--   textures use the atlas "ui-swingtimerbar-background". It is found by
--   that, once it has segments (its first attackable target).
--   It docks 6px under the lowest shown swing timer (SwingTimerMainHandFrame
--   / SwingTimerRangedFrame) with SetPoint, only when that timer changes;
--   with none shown it sits under the screen centre and sets its width.
--   Every update (5 a second while shown) it sets its scale.
--   The band label is its GameFontNormal font string (anchored to its
--   bottom); segment names are GameFontHighlightSmall, made per segment.
-- So SetPoint, SetWidth and SetScale are hooked: each time Tweaks Forever
-- sets one, ours is put back on top (dock offset, width, scale).

local _, ns = ...
local core = XpieUI

local TARGET = "TweaksForever"
local DOCK_GAP = 6                       -- Tweaks Forever's gap under the timer
local SEGMENT_ATLAS = "ui-swingtimerbar-background"
local BORDER_ATLAS = "ui-swingtimerbar-frame"
local FILL_ATLAS = "UI-HUD-CoolDownManager-Bar"   -- a lit segment's fill
local LABEL_HEIGHT = 20                  -- Tweaks Forever's band label row

-- The ForeverCore page's Tweaks Forever tab (ForeverCore.lua).
local part = ns:AddPart({
    id       = "tweaksforever",
    title    = "Tweaks Forever",
    addon    = TARGET,
    defaults = {
        stripX      = 0,        -- offset from where Tweaks Forever docks it
        stripY      = 0,
        stripWidth  = 0,        -- 0: the swing timer's width (Tweaks Forever's)
        stripScale  = 100,      -- %, on top of the timer's scale
        labelPos    = "below",  -- "below" | "above" | "hidden"
        labelX      = 0,
        labelY      = 0,
        labelSize   = 12,       -- band label (GameFontNormal's size)
        nameSize    = 10,       -- segment names (GameFontHighlightSmall's size)
        fixArt      = true,     -- segment frame art in three pieces (end caps unsquished)
        capWidth    = 8,        -- end cap width, in the art's pixels
        segHeight   = 0,        -- segment height; 0: Tweaks Forever's (15, 17 with icons)
        alwaysShow  = true,     -- keep the strip up with no attackable target
        questReady  = 90,       -- quest XP overlay: quests ready to hand in, opacity % (Tweaks Forever's 90)
        questLog    = 45,       -- the rest of the quest log, opacity % (Tweaks Forever's 45)
        questBright = true,     -- our bright fill in questColor (off: Tweaks Forever's grey-tinted XP fill)
        questColor  = "ffd100",
        noTarget    = "text",   -- then the band label: "text" (No Target) or "hide"
    },
})

local strip, label
local dock                  -- the anchor Tweaks Forever last chose
local baseScale = 1         -- the scale Tweaks Forever last set
local applying = false      -- inside our own SetPoint / SetWidth / SetScale

-- ---------------------------------------------------------------------------
-- Finding the strip
-- ---------------------------------------------------------------------------
local function IsStrip(frame)
    if frame:GetName() or frame:GetObjectType() ~= "Frame" or frame:GetFrameStrata() ~= "MEDIUM" then
        return false
    end
    local hasSegment, bandLabel = false, nil
    for _, region in ipairs({ frame:GetRegions() }) do
        local kind = region:GetObjectType()
        if kind == "Texture" and region.GetAtlas and region:GetAtlas() == SEGMENT_ATLAS then
            hasSegment = true
        elseif kind == "FontString" and region:GetFontObject() == GameFontNormal then
            bandLabel = region
        end
    end
    return hasSegment and bandLabel ~= nil, bandLabel
end

local function FindStrip()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        local ok, found, bandLabel = pcall(IsStrip, child)
        if ok and found then return child, bandLabel end
    end
end

-- ---------------------------------------------------------------------------
-- Placing it
-- ---------------------------------------------------------------------------
local function DB() return ns.plugin.db end

local function Place()
    if not (strip and dock) then return end
    local db = DB()
    applying = true
    local x, y = db.stripX or 0, db.stripY or 0
    local width = db.stripWidth or 0
    strip:ClearAllPoints()
    if dock.rel and dock.rel ~= UIParent then
        -- Docked under a swing timer. Width 0 keeps both edges on the timer's.
        if width > 0 then
            strip:SetPoint("TOP", dock.rel, "BOTTOM", x, -DOCK_GAP + y)
            strip:SetWidth(width)
        else
            strip:SetPoint("TOPLEFT", dock.rel, "BOTTOMLEFT", x, -DOCK_GAP + y)
            strip:SetPoint("TOPRIGHT", dock.rel, "BOTTOMRIGHT", x, -DOCK_GAP + y)
        end
    else
        -- No swing timer shown: Tweaks Forever's spot under the screen centre.
        strip:SetPoint(dock.point or "TOP", UIParent, dock.relPoint or "CENTER", (dock.x or 0) + x, (dock.y or 0) + y)
        if width > 0 then strip:SetWidth(width) end
    end
    applying = false
end

local function ApplyScale()
    if not strip then return end
    applying = true
    strip:SetScale(baseScale * (DB().stripScale or 100) / 100)
    applying = false
end

local function PlaceLabel()
    if not label then return end
    local db = DB()
    local x, y = db.labelX or 0, db.labelY or 0
    label:ClearAllPoints()
    if db.labelPos == "above" then
        label:SetPoint("BOTTOMLEFT", strip, "TOPLEFT", x, y)
        label:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT", x, y)
    else
        label:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", x, y)
        label:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", x, y)
    end
    label:SetAlpha(db.labelPos == "hidden" and 0 or 1)
end

local function SetFontSize(fs, size)
    if not (fs and size) then return end
    local file, current, flags = fs:GetFont()
    if file and math.abs((current or 0) - size) > 0.05 then
        fs:SetFont(file, size, flags or "")
    end
end

-- Segment names are made as segments appear, so this runs on every show.
local function ApplyFonts()
    if not strip then return end
    local db = DB()
    SetFontSize(label, db.labelSize)
    for _, region in ipairs({ strip:GetRegions() }) do
        if region ~= label and region:GetObjectType() == "FontString" then
            SetFontSize(region, db.nameSize)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Segment art: Tweaks Forever stretches the swing timer's whole frame (end
-- caps and all, 213 x 15 art) across each short segment, so the caps come
-- out squeezed. This client has no texture slicing, so each of its frame and
-- background textures is drawn again here in three pieces cut from the same
-- art: a left cap and a right cap at their own width (capWidth, in the art's
-- pixels), and the middle stretched between them. Tweaks Forever's own
-- texture stays (its show and hide drive ours) at alpha 0.
-- ---------------------------------------------------------------------------
local ART = { [SEGMENT_ATLAS] = true, [BORDER_ATLAS] = true }
local pieces = {}           -- [Tweaks Forever's texture] = { left, mid, right, info, Sync }
local infoOf = {}

local function AtlasInfo(atlas)
    if infoOf[atlas] == nil then
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
        infoOf[atlas] = (info and (info.file or info.filename) and (info.width or 0) > 0) and info or false
    end
    return infoOf[atlas]
end

local function Cut(tex, info, from, to)
    tex:SetTexture(info.file or info.filename)
    local l, r = info.leftTexCoord or 0, info.rightTexCoord or 1
    tex:SetTexCoord(l + (r - l) * from, l + (r - l) * to, info.topTexCoord or 0, info.bottomTexCoord or 1)
end

local function PiecesFor(tex, atlas)
    local p = pieces[tex]
    if p then return p end
    local info = AtlasInfo(atlas)
    if not info then return nil end
    local layer, sublevel = tex:GetDrawLayer()
    p = { info = info, background = atlas == SEGMENT_ATLAS }
    for _, key in ipairs({ "left", "mid", "right" }) do
        p[key] = strip:CreateTexture(nil, layer, nil, sublevel)
    end
    function p.Sync()
        local on = DB().fixArt and tex:IsShown()
        p.left:SetShown(on); p.mid:SetShown(on); p.right:SetShown(on)
    end
    hooksecurefunc(tex, "Show", p.Sync)
    hooksecurefunc(tex, "Hide", p.Sync)
    hooksecurefunc(tex, "SetShown", p.Sync)
    pieces[tex] = p
    return p
end

local function LayoutPieces(tex, p)
    local info = p.info
    -- The background art is the frame's inside (211 x 13 in 213 x 15): its
    -- caps are a pixel narrower.
    local cap = math.max(1, (DB().capWidth or 8) - (p.background and 1 or 0))
    local cut = math.min(0.45, cap / info.width)
    -- Drawn at the swing timer's own stretch: the game draws the 213-wide
    -- art at the timer's width (283 for Ranged), so its caps are that much
    -- wider than the art; ours match them.
    local stretch = 1
    local timer = dock and dock.rel ~= UIParent and dock.rel
    if timer and timer.GetWidth and (timer:GetWidth() or 0) > 0 then stretch = timer:GetWidth() / info.width end
    local capUI = cap * stretch
    Cut(p.left, info, 0, cut)
    Cut(p.mid, info, cut, 1 - cut)
    Cut(p.right, info, 1 - cut, 1)
    p.left:ClearAllPoints()
    p.left:SetPoint("TOPLEFT", tex, "TOPLEFT")
    p.left:SetPoint("BOTTOMLEFT", tex, "BOTTOMLEFT")
    p.left:SetWidth(capUI)
    p.right:ClearAllPoints()
    p.right:SetPoint("TOPRIGHT", tex, "TOPRIGHT")
    p.right:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT")
    p.right:SetWidth(capUI)
    p.mid:ClearAllPoints()
    p.mid:SetPoint("TOPLEFT", p.left, "TOPRIGHT")
    p.mid:SetPoint("BOTTOMRIGHT", p.right, "BOTTOMLEFT")
end

local function FixArt()
    if not strip then return end
    local on = DB().fixArt
    for _, region in ipairs({ strip:GetRegions() }) do
        local atlas = region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas()
        if atlas and ART[atlas] then
            local p = PiecesFor(region, atlas)
            if p then
                LayoutPieces(region, p)
                region:SetAlpha(on and 0 or 1)
                p.Sync()
            end
        end
    end
end

-- Segment height: Tweaks Forever sets the strip's height to its segments
-- (15, or 17 with icons) plus the 20-high label row when the label is on,
-- and pins each segment's bottom that far above the strip's bottom. So a
-- taller strip is taller segments, with the label row unchanged under them.
local theirHeight
local function ApplyHeight()
    if not (strip and theirHeight) then return end
    local want = DB().segHeight or 0
    local height = theirHeight
    if want > 0 then
        local labelRow = theirHeight >= LABEL_HEIGHT + 15 and LABEL_HEIGHT or 0
        height = labelRow + want
    end
    if math.abs((strip:GetHeight() or 0) - height) > 0.01 then
        applying = true
        strip:SetHeight(height)
        applying = false
    end
end

local function ApplyAllParts()
    Place()
    ApplyScale()
    ApplyHeight()
    PlaceLabel()
    ApplyFonts()
    FixArt()
end

-- ---------------------------------------------------------------------------
-- Always shown: with no attackable target Tweaks Forever hides the strip
-- (and stops its ticker). Kept up instead, idle: no segment lit, names in
-- its unlit grey, and the band label saying "No Target" or hidden. Its next
-- update with a target lights a band and names it again as usual.
-- ---------------------------------------------------------------------------
local UNLIT = { 0.5, 0.5, 0.5 }          -- Tweaks Forever's unlit name colour

local function Idle()
    if not strip then return end
    applying = true
    strip:Show()
    applying = false
    for _, region in ipairs({ strip:GetRegions() }) do
        local kind = region:GetObjectType()
        local atlas = kind == "Texture" and region.GetAtlas and region:GetAtlas()
        if type(atlas) == "string" and atlas:lower() == FILL_ATLAS:lower() then
            region:Hide()
        elseif kind == "FontString" and region ~= label then
            region:SetTextColor(UNLIT[1], UNLIT[2], UNLIT[3])
        end
    end
    if label then
        if DB().noTarget == "text" then
            label:SetText("No Target")
            label:SetTextColor(UNLIT[1], UNLIT[2], UNLIT[3])
            label:Show()
        else
            label:Hide()
        end
    end
end

local function HasTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and true or false
end

-- The Bar Stack tab's swing timer Show "With An Enemy Targeted" fades the
-- strip with the timers (alpha only; the strip keeps its own show/hide).
local fadedByUs = false
local alphaGuard = false

local function ApplyFade()
    local want = not core.SwingTimersWanted or core:SwingTimersWanted()
    alphaGuard = true
    if not want then
        fadedByUs = true
        strip:SetAlpha(0)
    elseif fadedByUs then
        fadedByUs = false
        strip:SetAlpha(1)
    end
    alphaGuard = false
end

local function ApplyVisibility()
    if not strip then return end
    if DB().alwaysShow then
        if not HasTarget() then Idle() end
    elseif strip:IsShown() and not HasTarget() then
        applying = true
        strip:Hide()
        applying = false
    end
    ApplyFade()
end

local function Adopt(frame, bandLabel)
    strip, label = frame, bandLabel
    -- Tweaks Forever's current anchor, before ours replaces it.
    local point, rel, relPoint, x, y = strip:GetPoint(1)
    dock = { point = point, rel = rel, relPoint = relPoint, x = x, y = y }
    baseScale = strip:GetScale() or 1
    theirHeight = strip:GetHeight()

    hooksecurefunc(strip, "SetPoint", function(_, p, r, rp, px, py)
        if applying then return end
        dock = { point = p, rel = r, relPoint = rp, x = px, y = py }
        Place()
        FixArt()            -- the caps follow the new timer's stretch
    end)
    hooksecurefunc(strip, "Hide", function()
        if applying or not DB().alwaysShow then return end
        Idle()
    end)
    hooksecurefunc(strip, "SetWidth", function()
        if applying or (DB().stripWidth or 0) <= 0 then return end
        Place()
    end)
    hooksecurefunc(strip, "SetScale", function(_, scale)
        if applying then return end
        baseScale = scale or 1
        ApplyScale()
    end)
    hooksecurefunc(strip, "SetHeight", function(_, height)
        if applying then return end
        theirHeight = height
        ApplyHeight()
    end)
    hooksecurefunc(strip, "SetAlpha", function(self)
        if alphaGuard or not fadedByUs then return end
        alphaGuard = true
        self:SetAlpha(0)
        alphaGuard = false
    end)
    -- New segments (art and names) appear as Tweaks Forever builds them.
    hooksecurefunc(strip, "Show", function()
        ApplyFonts()
        FixArt()
    end)
    ApplyAllParts()
    ApplyVisibility()
end

local finder = CreateFrame("Frame")
local function TryFind()
    if strip then return end
    local frame, bandLabel = FindStrip()
    if frame then
        Adopt(frame, bandLabel)
        finder:UnregisterAllEvents()
    end
end

-- ---------------------------------------------------------------------------
-- Plugin
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- Quest XP on the experience bar (Tweaks Forever's UI/QuestXPBar.lua, 2.9.31):
-- an unnamed frame on UIParent, fixed on the LOW layer, with two textures:
-- the XP fill (UI-HUD-ExperienceBar-Fill-Experience) for quests ready to
-- hand in and the prediction fill (...-Fill-Prediction) for the rest of the
-- log, both desaturated and tinted gold. With the bar stack raised above
-- LOW it sits behind the XP bar, so it's kept on the status bars' layer,
-- just above them, and its two fills' opacity is ours.
-- ---------------------------------------------------------------------------
-- Lower case: the game hands an atlas name back in its own case, not the one it was set with.
local QXP_READY, QXP_LOG = "ui-hud-experiencebar-fill-experience", "ui-hud-experiencebar-fill-prediction"
local questOverlay, questReady, questLog

-- One frame: its ready and log textures, if it's the overlay.
local function OverlayParts(child)
    if child.IsForbidden and child:IsForbidden() then return nil end
    if child:GetName() or child:GetObjectType() ~= "Frame" then return nil end
    local ready, log
    for _, region in ipairs({ child:GetRegions() }) do
        local atlas = region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas()
        atlas = type(atlas) == "string" and atlas:lower()
        if atlas == QXP_READY then ready = region elseif atlas == QXP_LOG then log = region end
    end
    if ready and log then return ready, log end
end

-- Each of UIParent's frames on its own: some are the game's forbidden frames,
-- which raise an error when addon code touches them.
local function FindQuestOverlay()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        local ok, ready, log = pcall(OverlayParts, child)
        if ok and ready then return child, ready, log end
    end
end

-- A bar fill made to be tinted (the one Tweaks Forever lights range strip
-- segments with): the colour comes out as picked. Tweaks Forever's own is the
-- blue XP fill made grey and tinted, which can only come out a dark gold.
local QXP_BRIGHT = "UI-HUD-CoolDownManager-Bar"
local questArt = {}       -- [texture] = Tweaks Forever's atlas, to put back

local function QuestArt(tex, bright)
    if bright then
        if not questArt[tex] then questArt[tex] = tex:GetAtlas() or false end
        if C_Texture.GetAtlasInfo(QXP_BRIGHT) then tex:SetAtlas(QXP_BRIGHT) else tex:SetTexture("Interface\\Buttons\\WHITE8X8") end
        tex:SetDesaturated(false)
    elseif questArt[tex] ~= nil then
        if questArt[tex] then tex:SetAtlas(questArt[tex]) end
        tex:SetDesaturated(true)
        questArt[tex] = nil
    end
end

local function ApplyQuestOverlay()
    if not questOverlay then
        local ok, frame, ready, log = pcall(FindQuestOverlay)
        if not (ok and frame) then return end
        questOverlay, questReady, questLog = frame, ready, log
    end
    -- On the XP bar's own layer, just above its fill: under the bar's border
    -- and dividers (they're on its container, a layer up), as the fill is.
    -- Tweaks Forever anchors it to the shown bar's fill (a StatusBar).
    local _, fill = questOverlay:GetPoint(1)
    if fill and fill.GetFrameStrata then
        questOverlay:SetFrameStrata(fill:GetFrameStrata())
        questOverlay:SetFrameLevel(fill:GetFrameLevel() + 1)
    end
    local db = DB()
    local bright = db.questBright ~= false
    QuestArt(questReady, bright)
    QuestArt(questLog, bright)
    local r, g, b = 1, 0.82, 0.05
    if bright and core.HexToRGB then
        local cr, cg, cb = core.HexToRGB(db.questColor or "ffd100")
        if cr then r, g, b = cr, cg, cb end
    end
    questReady:SetVertexColor(r, g, b, (db.questReady or 90) / 100)
    questLog:SetVertexColor(r, g, b, (db.questLog or 45) / 100)
end

function part:OnLogin()
    -- the Bar Stack tab's swing timer visibility (target changes) fades the strip too
    if core.OnSwingVisibility then
        core:OnSwingVisibility(function() if strip then ApplyVisibility() end end)
    end
    -- The strip gets its segments with the first attackable target.
    finder:RegisterEvent("PLAYER_TARGET_CHANGED")
    finder:SetScript("OnEvent", function() C_Timer.After(0.1, TryFind) end)
    -- Tweaks Forever builds its quest XP overlay at login; the stack's layer can change after
    C_Timer.After(1, function() core:SafeCall(ApplyQuestOverlay) end)
    TryFind()
end

function part:Apply()
    core:SafeCall(ApplyQuestOverlay)
    if strip then
        ApplyAllParts()
        ApplyVisibility()
    end
end

function part:BuildTab(page)
    page:Note("Tweaks Forever's range strip (its Interface > Bars and alerts > Range strip option must be on). It docks under the swing timer; these move it from there. The strip appears with an attackable target.")

    page:Header("Strip")
    page:Slider({ key = "stripX", label = "X Offset", icon = "Ability_Rogue_Sprint", min = -400, max = 400, step = 1, format = "%d",
        description = "Left or right of where Tweaks Forever docks it under the swing timer." })
    page:Slider({ key = "stripY", label = "Y Offset", icon = "Spell_Magic_FeatherFall", min = -400, max = 400, step = 1, format = "%d",
        description = "Up or down from where Tweaks Forever docks it (6 under the swing timer)." })
    page:Slider({ key = "stripWidth", label = "Width", icon = "Trade_Engineering", min = 0, max = 800, step = 1, format = "%d",
        description = "0: the swing timer's width, as Tweaks Forever sizes it. Otherwise this width, centred under the timer." })
    page:Slider({ key = "stripScale", label = "Scale", icon = "INV_Misc_Spyglass_02", min = 50, max = 200, step = 1, format = "%d%%",
        description = "On top of the swing timer's own scale, which the strip follows." })
    page:Checkbox({ key = "alwaysShow", label = "Always Show", icon = "Ability_Hunter_EagleEye",
        description = "Keeps the strip up without an attackable target: no segment lit. (It first appears with your first attackable target after logging in, when Tweaks Forever builds it.)" })
    page:Dropdown({ key = "noTarget", label = "Without a Target", icon = "Ability_Hunter_SniperShot",
        description = "What the band label shows while the strip is up with no attackable target.",
        values = function()
            return { { key = "text", label = "Say \"No Target\"" }, { key = "hide", label = "Hide the Label" } }
        end })

    page:Header("Segments")
    page:Note("For no icons and equal segments, turn off Tweaks Forever's own Show icons option (Interface > Bars and alerts > Range strip): its icon tile is taken out of a segment's bar, so segments with icons come out shorter.")
    page:Slider({ key = "segHeight", label = "Segment Height", icon = "Spell_Nature_Earthquake", min = 0, max = 40, step = 1, format = "%d",
        description = "0: Tweaks Forever's height (15, or 17 with icons). Taller segments squash the swing timer art less." })
    page:Checkbox({ key = "fixArt", label = "Unsquash Segment Art", icon = "INV_Fabric_Silk_02",
        description = "Draws each segment's swing timer frame in three pieces, so its end caps keep their shape instead of being squeezed with the bar. Off: Tweaks Forever's stretched art." })
    page:Slider({ key = "capWidth", label = "End Cap Width", icon = "INV_Misc_Gear_01", min = 2, max = 40, step = 1, format = "%d",
        description = "How much of the art's ends is kept unstretched, in the art's pixels (the frame art is 213 wide). Raise it until the ends look like the swing timer's; too far and the middle starts to repeat the ends." })

    page:Header("Band Label")
    page:Note("The band label is the one coloured line naming the band your target is in now (\"Dead zone\", \"Auto Shot\"). Segment names are the small names inside each segment. Tweaks Forever's Show band label and Show segment names options turn them on.")
    page:Dropdown({ key = "labelPos", label = "Position", icon = "INV_Misc_Note_01",
        description = "Below the segments (Tweaks Forever's place), above them, or hidden.",
        values = function()
            return { { key = "below", label = "Below" }, { key = "above", label = "Above" }, { key = "hidden", label = "Hidden" } }
        end })
    page:Slider({ key = "labelX", label = "Label X Offset", icon = "Ability_Rogue_Sprint", min = -200, max = 200, step = 1, format = "%d",
        description = "Moves the band label left or right from its position." })
    page:Slider({ key = "labelY", label = "Label Y Offset", icon = "Spell_Magic_FeatherFall", min = -200, max = 200, step = 1, format = "%d",
        description = "Moves the band label up or down from its position." })
    page:Slider({ key = "labelSize", label = "Label Font Size", icon = "INV_Misc_Book_09", min = 6, max = 32, step = 1, format = "%d",
        description = "The band label's size (the game's is 12)." })
    page:Slider({ key = "nameSize", label = "Segment Name Size", icon = "INV_Misc_Book_11", min = 6, max = 24, step = 1, format = "%d",
        description = "The names inside each segment (the game's is 10)." })
    page:Header("Quest XP On The XP Bar")
    page:Note("Tweaks Forever's quest XP on the experience bar (its Quest XP on the experience bar option): gold for quests ready to hand in, fainter gold for the rest of your log. Kept on the XP bar's own layer just above its fill, under the bar's border and dividers.")
    page:Slider({ key = "questReady", label = "Ready To Hand In", icon = "INV_Misc_Note_01", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the gold is for quests ready to hand in (Tweaks Forever's is 90%)." })
    page:Slider({ key = "questLog", label = "Rest Of The Log", icon = "INV_Misc_Book_09", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the fainter gold is for the rest of your quest log (Tweaks Forever's is 45%)." })
    page:Checkbox({ key = "questBright", label = "Bright Fill", icon = "INV_Fabric_Silk_02",
        description = "Draws the quest XP with a bar fill made to be coloured, in the colour below. Off: Tweaks Forever's own (the XP bar's blue fill made grey and tinted gold, which comes out dark)." })
    page:ColorChoice({ key = "questColor", label = "Quest XP Colour", icon = "INV_Misc_Gem_Topaz_02",
        description = "The quest XP's colour while Bright Fill is on: a swatch, or type a hex colour (rrggbb). The rest of the log is the same colour, fainter.",
        swatches = {
            { hex = "ffd100", name = "Gold" },
            { hex = "ffb000", name = "Amber" },
            { hex = "ff8000", name = "Orange" },
            { hex = "40c040", name = "Green" },
            { hex = "a335ee", name = "Purple" },
        } })
    page:Button("Reset Range Strip", function()
        local db = ns.plugin.db
        for key, value in pairs({ stripX = 0, stripY = 0, stripWidth = 0, stripScale = 100,
            labelPos = "below", labelX = 0, labelY = 0, labelSize = 12, nameSize = 10,
            fixArt = true, capWidth = 8, segHeight = 0, alwaysShow = true, noTarget = "text" }) do
            db[key] = value
        end
        core:SettingsChanged()
    end)
end

core:RegisterCommand("rangestrip", function()
    if not strip then TryFind() end
    if not strip then
        core:Print("Range strip: not found yet (it appears with an attackable target; Tweaks Forever's Range strip option must be on).")
        return
    end
    local _, rel = strip:GetPoint(1)
    core:Print(("Range strip: found, %s, docked to %s, width %d, scale %.2f, label %s.")
        :format(strip:IsShown() and "shown" or "hidden", rel and (rel:GetName() or "a frame") or "nothing",
        strip:GetWidth() or 0, strip:GetScale() or 1, DB().labelPos))
    -- The art's own sizes, and how the game's swing timer draws it (to tune
    -- the end caps).
    for _, atlas in ipairs({ SEGMENT_ATLAS, BORDER_ATLAS }) do
        local info = C_Texture.GetAtlasInfo(atlas)
        core:Print(("  atlas %s: %s x %s, cap %d, slicing API %s"):format(atlas, info and info.width or "?",
            info and info.height or "?", DB().capWidth or 0, (next(pieces) or {}).SetTextureSliceMargins and "yes" or "no"))
    end
    for _, name in ipairs({ "SwingTimerRangedFrame", "SwingTimerMainHandFrame", "SwingTimerOffHandFrame" }) do
        local timer = _G[name]
        if timer then
            core:Print(("  %s: %d x %d"):format(name, timer:GetWidth() or 0, timer:GetHeight() or 0))
            local function Dump(frame, depth)
                for _, region in ipairs({ frame:GetRegions() }) do
                    local atlas = region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas()
                    if atlas then
                        local l, t, r, b
                        if region.GetTextureSliceMargins then l, t, r, b = region:GetTextureSliceMargins() end
                        core:Print(("    %s%s %d x %d%s"):format(string.rep("  ", depth), atlas, region:GetWidth() or 0,
                            region:GetHeight() or 0, l and (" slice %s,%s,%s,%s"):format(l, t, r, b) or ""))
                    end
                end
                if depth < 2 then
                    for _, child in ipairs({ frame:GetChildren() }) do Dump(child, depth + 1) end
                end
            end
            Dump(timer, 0)
        end
    end
end, "Check the Forever Addons module can see Tweaks Forever's range strip (testing)")

core:RegisterCommand("questxp", function()
    core:SafeCall(ApplyQuestOverlay)
    if not questOverlay then
        core:Print("Quest XP overlay: not found (Tweaks Forever's Quest XP on the experience bar option on?)")
        -- why: every UIParent frame with experience bar art, and how many couldn't be read
        local kids, failed, shown = { UIParent:GetChildren() }, 0, 0
        for _, child in ipairs(kids) do
            local ok = pcall(function()
                for _, region in ipairs({ child:GetRegions() }) do
                    local atlas = region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas()
                    if type(atlas) == "string" and atlas:lower():find("experiencebar", 1, true) and shown < 8 then
                        shown = shown + 1
                        core:Print(("  frame %s (%s, strata %s): atlas %s, %s"):format(child:GetName() or "unnamed",
                            child:GetObjectType(), child:GetFrameStrata(), atlas, region:IsShown() and "shown" or "hidden"))
                    end
                end
            end)
            if not ok then failed = failed + 1 end
        end
        core:Print(("  %d frames on UIParent, %d couldn't be read, %d experience bar textures listed"):format(#kids, failed, shown))
        return
    end
    local o = questOverlay
    local p, rel, rp, x, y = o:GetPoint(1)
    core:Print(("Quest XP overlay: %s, strata %s level %d, %dx%d, alpha %.2f, point %s %s %s %.0f %.0f"):format(
        o:IsShown() and "shown" or "hidden", o:GetFrameStrata(), o:GetFrameLevel(), o:GetWidth() or 0, o:GetHeight() or 0,
        o:GetEffectiveAlpha() or 0, tostring(p), rel and (rel:GetName() or tostring(rel)) or "nil", tostring(rp), x or 0, y or 0))
    for label, t in pairs({ ready = questReady, log = questLog }) do
        local r, g, b, a = t:GetVertexColor()
        core:Print(("  %s: %s, %dx%d, layer %s, colour %.2f %.2f %.2f %.2f"):format(label, t:IsShown() and "shown" or "hidden",
            t:GetWidth() or 0, t:GetHeight() or 0, (t:GetDrawLayer()), r or 0, g or 0, b or 0, a or 0))
    end
    for _, name in ipairs({ "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }) do
        local c = _G[name]
        if c then
            core:Print(("  %s: strata %s level %d, %s"):format(name, c:GetFrameStrata(), c:GetFrameLevel(),
                c:IsShown() and "shown" or "hidden"))
            for _, child in ipairs({ c:GetChildren() }) do
                if child.StatusBar and child:IsShown() then
                    core:Print(("    bar strata %s level %d, StatusBar level %d"):format(child:GetFrameStrata(),
                        child:GetFrameLevel(), child.StatusBar:GetFrameLevel()))
                end
            end
        end
    end
end, "Check Tweaks Forever's quest XP overlay on the XP bar (testing)")
