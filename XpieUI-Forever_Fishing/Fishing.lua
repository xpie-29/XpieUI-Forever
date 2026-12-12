-- Fishing.lua  (XpieUI-Forever_Fishing module)
-- Forever Fishing in the native WoW Forever style. Style "xpieui" (default):
--   * Size: every Forever Fishing window (bar, icons, Settings, Journal)
--     scaled together, by scaling the parent they all hang from; Forever
--     Fishing's own bar scale (Ctrl + drag) is set back to 1 so this governs
--   * the fishing bar as Blizzard might have drawn it, like the Zygor module:
--     a tracker header bar with an editable title (Core/AddonPanels.lua), the
--     content in a tooltip-style box under it (background and border
--     opacity), compact: a 32px fish icon, the skill line in GameFontNormal,
--     the status line small, the Fishing Key as Blizzard's red panel button,
--     the close button on the header, a width setting
--   * the fishing timer on the game's own channel cast bar fill
--   * moving: Forever Fishing's Ctrl / Shift / Alt drags on the bar are
--     replaced by ours (Lock Bar off: drag it anywhere), and its hover
--     tooltip loses the drag lines
--   * the tool bar as a Blizzard action bar: action button art, flyout
--     arrows on the buttons' edges, bar 1's border, each flyout tray a
--     spell flyout strip (one column); our Button Size and Lock Tool Bar
-- Style "original" puts Forever Fishing's own look back (live).
--
-- Forever Fishing internals used (checked against 0.9.264):
--   _G.ForeverFishing (FF)
--   FF:InitializeUI()                   builds the bar and icons (at login)
--   FF:UpdateFishingVisibilityRoot()    sets FF.visibilityRoot's scale (the
--                                       parent of every Forever Fishing window)
--   FF:ResetFishingLayouts()            puts its windows back in place
--   FF.bar (ForeverFishingBar)          holds the status button, centred
--   FF.castButton (ForeverFishingStatusButton)  .surface (fill, recoloured per
--     state), .stripe, .label (skill), .hint (status; re-anchored by a local
--     layout function, so its SetPoint / SetWidth are post-hooked), .statusIcon,
--     .fishingGold (gold per hour), .fishingSeconds, .fishingProgressTrack and
--     .fishingProgressFill (width = 418 * fraction), a 64px fish texture with
--     no field (found by size), a gold-border child frame (UI-DialogBox-Gold-Border)
--   FF.bindButton (ForeverFishingBindButton)  the Fishing Key: .surface, a
--     tooltip-border child frame, :SetFishingKeyUnbound(bool)
--   FF.closeButton                      secure close (anchored to the cast button only)
--   FF.gearButton .lureButton .masterChefButton .journalButton
--     .settingsButton .utilityButton   icons: .icon, .quickslotBorder
--   FF:AddFishingInformationTooltip(), FF:LocalizedText(key)  (the tooltip)
-- The bar, key and close are secure frames: they're only resized, re-anchored
-- (to each other) and re-scripted out of combat (the shell's ApplyAll waits),
-- and never anchored to one of our frames (that would make ours protected).

local addonName = ...
local core = XpieUI

local TARGET = "ForeverFishing"
local ICON_FRAME = "UI-HUD-ActionBar-IconFrame"
local ICON_FIELDS = { "gearButton", "lureButton", "masterChefButton", "journalButton", "settingsButton", "utilityButton" }

-- The bar's content box (cast button), px
local PAD = 6                -- content inset in the box (Zygor's LIST_PAD)
local FISH = 32              -- the fish icon (Forever Fishing draws it at 64)
local KEY_W, KEY_H = 84, 22  -- the Fishing Key (UIPanelButtonTemplate's height)
local TEXT_DEFAULT = 11       -- Text Size's default
local TextSize               -- below: the Text Size setting

-- One item per row, top down (y of each row's top, px), spaced for the text
-- size, under a casting note of `lines` lines:
--   1 skill and 2 "Gold per hour:" beside the fish icon, 3 the casting note
--   full width, 4 "Fishing Key" and its button, 5 the cast bar.
local function Geometry(lines)
    local size = TextSize()
    local line = math.ceil(size + 3)
    local g = { size = size, line = line }
    g.skill = -PAD
    g.gold = g.skill - line - 2
    g.status = math.min(g.gold - line, -PAD - FISH) - 6
    g.key = g.status - line * lines - 6
    g.timer = g.key - KEY_H - 6
    g.height = -g.timer + 9 + PAD
    return g
end
-- The header's close button and title: the shell's standard (core.HEADER_BOX).
local CLOSE_SIZE = core.HEADER_BOX.closeSize
local TITLE_LEFT, TITLE_RIGHT = core.HEADER_BOX.titleLeft, core.HEADER_BOX.titleRight
local CloseArt, HeaderInsets, HeaderAnchor
local GOLD_LABEL = "Gold per hour:"
local KEY_LABEL = "Fishing Key"
local TIMER_H = 9
local FF_TRACK_W = 418       -- Forever Fishing's timer track (its fill = 418 * fraction)
local TEXT_X = PAD + FISH + 8
local STATUS_ICON = 16
-- The game's cast bar art (the channel fill: fishing is a channel), with
-- older fallbacks.
local CAST_FILL = { "UI-CastingBar-Filling-Channel", "ui-castingbar-filling-channel" }
local CAST_BG = { "UI-CastingBar-Background", "ui-castingbar-background" }
local CAST_FRAME = { "UI-CastingBar-Frame", "ui-castingbar-frame" }

local PANEL_DEFAULTS = CopyTable(core.PANEL_DEFAULTS)
PANEL_DEFAULTS.title = "Forever Fishing"
PANEL_DEFAULTS.header = true
PANEL_DEFAULTS.opacity = 0       -- the header only; the box below carries the background
PANEL_DEFAULTS.padding = 0

local plugin = core:RegisterPlugin("fishing", {
    module      = addonName,
    title       = "Forever Fishing",
    description = "Forever Fishing in Blizzard's native style: a compact fishing bar under a header, the game's cast bar for the timer, our own size and position controls.",
    addon       = TARGET,
    defaults = {
        -- "xpieui": native style. "original": leave Forever Fishing's look alone.
        style      = "xpieui",
        size       = 100,           -- % of Forever Fishing's own size
        width      = 340,           -- the fishing bar, px
        locked     = false,         -- Lock Bar; barPos = { x, y } once dragged (nil: where Forever Fishing put it)
        boxOpacity = 80,            -- the content box's background, %
        boxBorder  = 100,           -- its border, %
        textSize   = 11,            -- the rows' text (Blizzard's font): match Zygor's Font Size for the same look
        toolSize   = 100,           -- the tool bar's buttons, % of Blizzard's action button (45px)
        toolsLocked = false,        -- Lock Tool Bar; toolsPos = { x, y } (UIParent units off its centre)
        panel      = PANEL_DEFAULTS,
    },
})

local function FF() return _G.ForeverFishing end
local function XpieStyle() return plugin.db and plugin.db.style == "xpieui" and FF() ~= nil end

local styled = false
local hooked = false
local guard = false            -- our own SetPoint / SetWidth calls
local savedAlpha = {}          -- [region] = alpha before we faded it
local savedPoints = {}         -- [region] = its points before we moved it
local savedScripts = {}        -- [frame] = { [script] = handler }

local function Fade(region, on)
    if not region then return end
    if on then
        if savedAlpha[region] == nil then savedAlpha[region] = region:GetAlpha() end
        region:SetAlpha(0)
    elseif savedAlpha[region] ~= nil then
        region:SetAlpha(savedAlpha[region])
        savedAlpha[region] = nil
    end
end

local function SavePoints(region)
    if not region or savedPoints[region] then return end
    local points = {}
    for i = 1, region:GetNumPoints() do points[i] = { region:GetPoint(i) } end
    savedPoints[region] = { points = points, w = region:GetWidth(), h = region:GetHeight() }
end

local function RestorePoints(region, size)
    local s = region and savedPoints[region]
    if not s then return end
    guard = true
    region:ClearAllPoints()
    for _, p in ipairs(s.points) do region:SetPoint(unpack(p)) end
    if size then region:SetSize(s.w, s.h) end
    guard = false
    savedPoints[region] = nil
end

local function Place(region, ...)
    if not region then return end
    SavePoints(region)
    guard = true
    region:ClearAllPoints()
    region:SetPoint(...)
    guard = false
end

local function SetScript(frame, script, handler)
    if not frame then return end
    savedScripts[frame] = savedScripts[frame] or {}
    if savedScripts[frame][script] == nil then savedScripts[frame][script] = frame:GetScript(script) or false end
    frame:SetScript(script, handler)
end

local function RestoreScripts(frame)
    local s = frame and savedScripts[frame]
    if not s then return end
    for script, handler in pairs(s) do frame:SetScript(script, handler or nil) end
    savedScripts[frame] = nil
end

local function FirstAtlas(list)
    for _, name in ipairs(list) do
        if core.Kit.HasAtlas(name) then return name end
    end
end

-- A child frame of `frame` whose backdrop edge is `edgeName`.
local function BackdropChild(frame, edgeName)
    for _, child in ipairs({ frame:GetChildren() }) do
        local backdrop = child.GetBackdrop and child:GetBackdrop()
        if backdrop and type(backdrop.edgeFile) == "string" and backdrop.edgeFile:find(edgeName, 1, true) then
            return child
        end
    end
end

-- Forever Fishing's fish icon on the bar (a 64px texture with no field).
local function FishIcon(cast)
    if cast.xuiFish then return cast.xuiFish end
    for _, region in ipairs({ cast:GetRegions() }) do
        if region:IsObjectType("Texture") and region ~= cast.surface and region ~= cast.statusIcon then
            local w, h = region:GetSize()
            if math.abs(w - 64) < 1 and math.abs(h - 64) < 1 then cast.xuiFish = region; return region end
        end
    end
end

local function Width() return math.max(180, math.min(600, plugin.db.width or 260)) end

-- ---------------------------------------------------------------------------
-- Size: the parent of every Forever Fishing window, scaled after Forever
-- Fishing sets its scale (it works it out from scratch each time, so this
-- never compounds).
-- ---------------------------------------------------------------------------
local function ApplySize()
    local ff = FF()
    local root = ff and ff.visibilityRoot
    if not root or InCombatLockdown() then return end   -- it holds secure buttons
    local factor = XpieStyle() and (plugin.db.size or 100) / 100 or 1
    if factor == 1 and not root.xuiScaled then return end
    if ff.UpdateFishingVisibilityRoot and root.xuiScaled and factor == 1 then
        root.xuiScaled = nil
        ff:UpdateFishingVisibilityRoot()   -- Forever Fishing's own scale back
        return
    end
    local base = root.xuiBase or root:GetScale()
    root.xuiBase = base
    root:SetScale(base * factor)
    root:SetSize(UIParent:GetWidth() / factor, UIParent:GetHeight() / factor)
    root.xuiScaled = true
end

-- ---------------------------------------------------------------------------
-- Position: the bar's centre as an offset from the screen's centre, in
-- UIParent's units (as Forever Fishing keeps its own).
-- ---------------------------------------------------------------------------
local function PlaceBar()
    local bar, pos = FF().bar, plugin.db.barPos
    if not (bar and type(pos) == "table" and pos.x and pos.y) then return end
    local rel = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", UIParent, "CENTER", pos.x / rel, pos.y / rel)
end

local function SaveBar()
    local bar = FF().bar
    local x, y = bar:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local rel = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
    plugin.db.barPos = { x = x * rel - ux, y = y * rel - uy }
    PlaceBar()
end

local function DragStart()
    local bar = FF().bar
    if plugin.db.locked or InCombatLockdown() or not bar then return end
    bar.xuiMoving = true
    GameTooltip:Hide()
    bar:StartMoving()
end

local function DragStop()
    local bar = FF().bar
    if not (bar and bar.xuiMoving) then return end
    bar.xuiMoving = nil
    bar:StopMovingOrSizing()
    SaveBar()
end

-- The hover tooltip without Forever Fishing's drag lines.
local function CastTooltip(button)
    local ff = FF()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(ff:LocalizedText("bar.title-command"))
    if ff.AddFishingInformationTooltip then ff:AddFishingInformationTooltip() end
    GameTooltip:AddLine(ff:LocalizedText("bar.preparation-help"), 1, 1, 1, true)
    if not plugin.db.locked then GameTooltip:AddLine("Drag to move (Lock Bar in /xui stops it)", 0.5, 0.5, 0.5, true) end
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- The timer: the game's cast bar over Forever Fishing's own (faded), its
-- fraction read off Forever Fishing's fill width.
-- ---------------------------------------------------------------------------
local function TimerBar(cast)
    if cast.xuiTimer then return cast.xuiTimer end
    local t = CreateFrame("StatusBar", nil, cast)
    t:SetMinMaxValues(0, 1)
    t:SetValue(0)
    local fill = FirstAtlas(CAST_FILL)
    if fill then
        t:SetStatusBarTexture(fill)   -- an atlas name works here
        t.fillAtlas = fill
    else
        t:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        t:SetStatusBarColor(0, 1, 0)  -- the classic channel colour
    end
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    local bg = FirstAtlas(CAST_BG)
    if bg then t.bg:SetAtlas(bg) else t.bg:SetColorTexture(0, 0, 0, 0.5) end
    local frame = FirstAtlas(CAST_FRAME)
    if frame then
        t.border = t:CreateTexture(nil, "OVERLAY")
        t.border:SetAtlas(frame)
        t.border:SetPoint("TOPLEFT", -2, 2)
        t.border:SetPoint("BOTTOMRIGHT", 2, -2)
    end
    t:Hide()
    cast.xuiTimer = t

    local ffFill = cast.fishingProgressFill
    if ffFill then
        hooksecurefunc(ffFill, "SetWidth", function(_, w)
            t:SetValue(math.max(0, math.min(1, (w or 0) / FF_TRACK_W)))
        end)
        local function Sync() t:SetShown(styled and ffFill:IsShown()) end
        hooksecurefunc(ffFill, "Show", Sync)
        hooksecurefunc(ffFill, "Hide", Sync)
        hooksecurefunc(ffFill, "SetShown", Sync)
    end
    return t
end

-- ---------------------------------------------------------------------------
-- Layout of the content box (the cast button), re-run when Forever Fishing
-- moves the status text.
-- ---------------------------------------------------------------------------
local function TextWidth()
    return Width() - TEXT_X - PAD
end

-- Row 2's value: Forever Fishing's gold per hour after our label, or a dash
-- while it has nothing to show (it hides its own then).
local function PlaceGold(cast)
    local gold, row = cast.fishingGold, cast.xuiGoldRow
    if not (gold and row) then return end
    Place(gold, "LEFT", row.label, "RIGHT", 4, 0)
    guard = true
    gold:SetWidth(math.max(20, TextWidth() - row.label:GetStringWidth() - 4))
    if gold.text then gold.text:SetJustifyH("LEFT") end
    guard = false
    row.none:SetShown(styled and not gold:IsShown())
end

local Layout

-- Row 3. One line; two when the note doesn't fit, which grows the bar (out
-- of combat only: the bar is a secure frame; in combat a long note is cut).
local function LayoutStatus(cast, fromLayout)
    if not styled then return end
    local iconShown = cast.statusIcon and cast.statusIcon:IsShown()
    local x = PAD + (iconShown and (STATUS_ICON + 4) or 0)
    local width = Width() - x - PAD
    local lines = cast.xuiLines or 1
    local g = Geometry(lines)
    guard = true
    if cast.statusIcon then
        cast.statusIcon:ClearAllPoints()
        cast.statusIcon:SetPoint("LEFT", cast, "TOPLEFT", PAD, g.status - g.line / 2)
        cast.statusIcon:SetSize(STATUS_ICON, STATUS_ICON)
    end
    cast.hint:ClearAllPoints()
    cast.hint:SetPoint("TOPLEFT", cast, "TOPLEFT", x, g.status)
    cast.hint:SetWidth(width)
    cast.hint:SetWordWrap(lines > 1)
    cast.hint:SetHeight(g.line * lines)
    guard = false
    local want = (cast.hint:GetStringWidth() or 0) > width + 1 and 2 or 1
    if want ~= lines and not fromLayout and not InCombatLockdown() then
        cast.xuiLines = want
        Layout()
    end
end

-- The close button as the Zygor module draws its own: Blizzard's red exit
-- art at 20px, its hover and pressed art (Forever Fishing's old-style X
-- faded; the button keeps its secure click).
CloseArt = function(close, on)
    local art = close.xuiArt
    if on and not art then
        art = {
            normal = close:CreateTexture(nil, "ARTWORK", nil, 5),
            pushed = close:CreateTexture(nil, "ARTWORK", nil, 5),
            hover = close:CreateTexture(nil, "HIGHLIGHT"),
        }
        art.normal:SetAtlas("RedButton-Exit")
        art.pushed:SetAtlas("RedButton-exit-pressed")
        art.hover:SetAtlas("RedButton-Highlight")
        art.hover:SetBlendMode("ADD")
        for _, t in pairs(art) do t:SetAllPoints() end
        art.pushed:Hide()
        close:HookScript("OnMouseDown", function()
            if styled then art.normal:Hide(); art.pushed:Show() end
        end)
        close:HookScript("OnMouseUp", function()
            if styled then art.pushed:Hide(); art.normal:Show() end
        end)
        close.xuiArt = art
    end
    if not art then return end
    for _, tx in ipairs({ close:GetNormalTexture(), close:GetPushedTexture(),
                          close:GetHighlightTexture(), close:GetDisabledTexture() }) do
        Fade(tx, on)
    end
    art.normal:SetShown(on)
    art.pushed:Hide()
    art.hover:SetShown(on)
end

-- The header's reach past the box and the close button's gap from the
-- header's right end: the shell's standard (core.HEADER_BOX), shared by every
-- module without one reading another's frames.
function HeaderInsets()
    local s = core.HEADER_BOX
    return { left = s.reach, right = s.reach, close = s.close }
end

-- A frame on the cast button the header bar lies over: the box's width plus
-- the insets, the header's height, right above the box.
function HeaderAnchor(cast)
    local a = cast.xuiHeaderAnchor
    if not a then
        a = CreateFrame("Frame", nil, cast)
        a:EnableMouse(false)
        cast.xuiHeaderAnchor = a
    end
    local inset = HeaderInsets()
    local h = plugin.panel and plugin.panel.headerFrame:GetHeight() or 32
    a:ClearAllPoints()
    a:SetPoint("BOTTOMLEFT", cast, "TOPLEFT", -inset.left, 0)
    a:SetPoint("BOTTOMRIGHT", cast, "TOPRIGHT", inset.right, 0)
    a:SetHeight(h)
    return a
end

-- Our labels for rows 2 and 4.
local function Rows(cast)
    if cast.xuiGoldRow then return end
    local gold = { label = cast:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") }
    gold.label:SetText(GOLD_LABEL)
    gold.none = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gold.none:SetText("-")
    gold.none:SetPoint("LEFT", gold.label, "RIGHT", 4, 0)
    cast.xuiGoldRow = gold
    cast.xuiKeyLabel = cast:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cast.xuiKeyLabel:SetText(KEY_LABEL)
end

-- The bar's own Text Size setting. Zygor's steps use the same font, so the
-- same number (Zygor's own font size option, at Size 100%) draws the same.
TextSize = function()
    return math.max(7, math.min(17, tonumber(plugin.db.textSize) or TEXT_DEFAULT))
end

-- Every row's text at that size, in Blizzard's font (the Zygor module's
-- steps use it too); labels gold, values white.
local function TextFonts(cast, size)
    local font = STANDARD_TEXT_FONT
    for _, fs in ipairs({ cast.label, cast.hint, cast.xuiGoldRow.label, cast.xuiGoldRow.none, cast.xuiKeyLabel,
                          cast.fishingGold and cast.fishingGold.text }) do
        if fs then
            local _, _, flags = fs:GetFont()
            fs:SetFont(font, size, flags or "")
        end
    end
end

local function ShowRows(cast, on)
    if not cast.xuiGoldRow then return end
    cast.xuiGoldRow.label:SetShown(on)
    cast.xuiGoldRow.none:SetShown(on and not (cast.fishingGold and cast.fishingGold:IsShown()))
    cast.xuiKeyLabel:SetShown(on)
end

Layout = function()
    local ff = FF()
    local cast, bar, bind, close = ff.castButton, ff.bar, ff.bindButton, ff.closeButton
    local w = Width()
    local g = Geometry(cast.xuiLines or 1)
    local ROW_KEY, ROW_TIMER = g.key, g.timer
    SavePoints(cast)
    SavePoints(bar)
    guard = true
    bar:SetSize(w, g.height)
    cast:SetSize(w, g.height)
    guard = false

    local fish = FishIcon(cast)
    if fish then
        Place(fish, "TOPLEFT", cast, "TOPLEFT", PAD, -PAD)
        fish:SetSize(FISH, FISH)
    end
    Rows(cast)
    TextFonts(cast, g.size)
    -- row 1: skill
    Place(cast.label, "TOPLEFT", cast, "TOPLEFT", TEXT_X, g.skill)
    guard = true
    cast.label:SetWidth(TextWidth())
    guard = false
    -- row 2: gold per hour
    cast.xuiGoldRow.label:ClearAllPoints()
    cast.xuiGoldRow.label:SetPoint("TOPLEFT", cast, "TOPLEFT", TEXT_X, g.gold)
    PlaceGold(cast)
    -- row 3: casting note
    LayoutStatus(cast, true)
    -- row 4: Fishing Key
    cast.xuiKeyLabel:ClearAllPoints()
    cast.xuiKeyLabel:SetPoint("LEFT", cast, "TOPLEFT", PAD, ROW_KEY - KEY_H / 2)
    if bind then
        Place(bind, "TOPRIGHT", cast, "TOPRIGHT", -PAD, ROW_KEY)
        bind:SetSize(KEY_W, KEY_H)
    end
    ShowRows(cast, true)

    -- row 5: the cast bar
    local timer = TimerBar(cast)
    timer:ClearAllPoints()
    timer:SetPoint("TOPLEFT", cast, "TOPLEFT", PAD + 2, ROW_TIMER)
    timer:SetPoint("TOPRIGHT", cast, "TOPRIGHT", -PAD - 2, ROW_TIMER)
    timer:SetHeight(TIMER_H)
    timer:SetFrameLevel(cast:GetFrameLevel() + 2)
    if cast.fishingProgressFill then timer:SetShown(cast.fishingProgressFill:IsShown()) end
    if cast.fishingSeconds then
        Place(cast.fishingSeconds, "CENTER", timer, "CENTER", 0, 0)
        cast.fishingSeconds:SetParent(timer)   -- above the bar's fill
    end

    -- The close button on the header bar (anchored to the cast button: a
    -- secure frame must not hang from ours).
    if close then
        local panel = plugin.panel
        local hf = panel and panel.headerFrame
        SavePoints(close)
        guard = true
        close:ClearAllPoints()
        if hf and hf:IsShown() then
            local inset = HeaderInsets()
            close:SetPoint("RIGHT", cast, "TOPRIGHT", inset.right - inset.close, hf:GetHeight() / 2)
        else
            close:SetPoint("TOPRIGHT", cast, "TOPRIGHT", -4, -4)
        end
        close:SetSize(CLOSE_SIZE, CLOSE_SIZE)
        guard = false
        CloseArt(close, true)
    end
    LayoutStatus(cast)   -- one line or two for the note now showing
end

-- ---------------------------------------------------------------------------
-- The bar: header and box, Forever Fishing's fill, border and stripe faded.
-- ---------------------------------------------------------------------------
local function BoxStyle()
    return {
        look = "tooltip", header = false, title = "", padding = 0, border = true,
        opacity = plugin.db.boxOpacity or 80,
        borderOpacity = plugin.db.boxBorder or 100,
    }
end

local function StyleBar(on)
    local ff = FF()
    local cast, bar = ff.castButton, ff.bar
    Fade(cast.surface, on)
    Fade(cast:GetHighlightTexture(), on)   -- its cyan hover tint
    Fade(cast.stripe, on)
    Fade(BackdropChild(cast, "UI-DialogBox-Gold-Border"), on)
    Fade(cast.fishingProgressTrack, on)
    Fade(cast.fishingProgressFill, on)

    if on and not plugin.panel then
        plugin.panel = core:CreatePanel()
        plugin.box = core:CreatePanel()
        plugin.box:SetLevelOffset(1)
    end
    if plugin.panel then
        plugin.panel:Attach(cast)
        if on then plugin.panel:SetHeaderAnchor(HeaderAnchor(cast)) end
        plugin.panel:SetStyle(plugin.db.panel)
        plugin.panel:SetTitleInsets(TITLE_LEFT, TITLE_RIGHT)   -- clear of the close button
        plugin.panel:SetActive(on)
        plugin.box:Attach(cast)
        plugin.box:SetStyle(BoxStyle())
        plugin.box:SetActive(on)
    end

    if on then
        cast.xuiLabelFont = cast.xuiLabelFont or cast.label:GetFontObject()
        cast.xuiHintFont = cast.xuiHintFont or cast.hint:GetFontObject()
        cast.label:SetFontObject("GameFontNormal")
        cast.hint:SetFontObject("GameFontHighlightSmall")
        if cast.fishingSeconds then cast.fishingSeconds:SetFontObject("GameFontHighlightSmall") end
        if bar.GetScale and bar:GetScale() ~= 1 then
            bar.xuiScale = bar.xuiScale or bar:GetScale()
            bar:SetScale(1)   -- Size governs (Forever Fishing's Ctrl + drag scale set aside)
        end
        Layout()
        PlaceBar()
        -- our drag and tooltip instead of Forever Fishing's
        for _, handle in ipairs({ cast, ff.bindButton, ff.closeButton }) do
            SetScript(handle, "OnDragStart", DragStart)
            SetScript(handle, "OnDragStop", DragStop)
        end
        SetScript(cast, "OnEnter", CastTooltip)
    else
        if cast.xuiLabelFont then cast.label:SetFontObject(cast.xuiLabelFont); cast.label:SetTextColor(1, 0.84, 0.52) end
        if cast.xuiHintFont then cast.hint:SetFontObject(cast.xuiHintFont) end
        cast.hint:SetWordWrap(true)
        cast.xuiLines = nil
        if cast.xuiTimer then cast.xuiTimer:Hide() end
        ShowRows(cast, false)
        if cast.fishingGold and cast.fishingGold.text then cast.fishingGold.text:SetJustifyH("RIGHT") end
        if cast.fishingSeconds and cast.xuiTimer then cast.fishingSeconds:SetParent(cast) end
        for _, region in ipairs({ cast.label, cast.hint, cast.statusIcon, cast.fishingGold, cast.fishingSeconds,
                                  ff.bindButton, ff.closeButton, cast.xuiFish }) do
            RestorePoints(region, true)
        end
        RestorePoints(cast, true)
        RestorePoints(bar, true)
        if bar.xuiScale then bar:SetScale(bar.xuiScale); bar.xuiScale = nil end
        for _, handle in ipairs({ cast, ff.bindButton, ff.closeButton }) do RestoreScripts(handle) end
        if ff.closeButton and ff.closeButton.xuiArt then CloseArt(ff.closeButton, false) end
    end
end

-- Forever Fishing re-anchors the status text on each state change.
local function HookStatus(cast)
    if cast.xuiStatusHooked then return end
    cast.xuiStatusHooked = true
    local function Again() if styled and not guard then LayoutStatus(cast) end end
    hooksecurefunc(cast.hint, "SetPoint", Again)
    hooksecurefunc(cast.hint, "SetWidth", Again)
    hooksecurefunc(cast.hint, "SetText", Again)   -- a longer or shorter note: one line or two
    if cast.statusIcon then
        hooksecurefunc(cast.statusIcon, "SetPoint", Again)
        hooksecurefunc(cast.statusIcon, "Show", Again)
        hooksecurefunc(cast.statusIcon, "Hide", Again)
        hooksecurefunc(cast.statusIcon, "SetShown", Again)
    end
    hooksecurefunc(cast.label, "SetWidth", function(self)
        if styled and not guard then guard = true; self:SetWidth(TextWidth()); guard = false end
    end)
    local gold = cast.fishingGold
    if gold then
        local function Again() if styled and not guard then PlaceGold(cast) end end
        gold:HookScript("OnShow", Again)
        gold:HookScript("OnHide", Again)
        hooksecurefunc(gold, "SetPoint", Again)
        hooksecurefunc(gold, "SetWidth", Again)
    end
end

-- ---------------------------------------------------------------------------
-- The Fishing Key: Blizzard's red panel button under Forever Fishing's own
-- (which keeps the click and its text), pressed and lit with it.
-- ---------------------------------------------------------------------------
local function KeyText(bind)
    local font = bind:GetFontString()
    if font and styled then
        if bind.xuiUnbound then font:SetTextColor(1, 1, 1) else font:SetTextColor(1, 0.82, 0) end
    end
end

local function StyleKey(on)
    local bind = FF().bindButton
    if not bind then return end
    Fade(bind.surface, on)
    Fade(bind:GetHighlightTexture(), on)
    Fade(BackdropChild(bind, "UI-Tooltip-Border"), on)
    local red = bind.xuiRed
    if on and not red then
        red = CreateFrame("Button", nil, bind:GetParent(), "UIPanelButtonTemplate")
        red:EnableMouse(false)
        red:SetAllPoints(bind)
        red:SetText("")
        bind.xuiRed = red
        bind:HookScript("OnMouseDown", function() if styled then red:SetButtonState("PUSHED") end end)
        bind:HookScript("OnMouseUp", function() red:SetButtonState("NORMAL") end)
        bind:HookScript("OnEnter", function() if styled then red:LockHighlight() end end)
        bind:HookScript("OnLeave", function() red:UnlockHighlight() end)
        if bind.SetFishingKeyUnbound then
            hooksecurefunc(bind, "SetFishingKeyUnbound", function(self, unbound)
                self.xuiUnbound = unbound
                KeyText(self)
            end)
        end
    end
    if red then
        red:SetFrameStrata(bind:GetFrameStrata())
        red:SetFrameLevel(math.max(0, bind:GetFrameLevel() - 1))
        red:SetShown(on)
    end
    if on then
        KeyText(bind)
    elseif bind.SetFishingKeyUnbound then
        bind:SetFishingKeyUnbound(bind.xuiUnbound)   -- Forever Fishing's colours
    end
end

-- ---------------------------------------------------------------------------
-- The tool bar as a Blizzard action bar: each icon an action button (slot,
-- icon frame, pushed / lit / checked art), a flyout arrow on the button's
-- edge pointing the way its flyout opens (Blizzard's spell flyout method),
-- action bar 1's border and dividers round the row, and each flyout tray a
-- spell flyout strip: one column of buttons running away from the bar.
-- All the art is read off the game's own ActionButton1 and SpellFlyout, so
-- it is whatever this client draws. Forever Fishing's Shift / Alt / Ctrl
-- drags on the icons are replaced by ours (Lock Tool Bar, Button Size).
-- ---------------------------------------------------------------------------
local BUTTON_PX = 45            -- Blizzard's action button, px (Forever Fishing's icons are 48 units)
local FLYOUT_SHARE = 0.8        -- a flyout's buttons against the bar's (Blizzard's are smaller)
local BAR_GAP = 2               -- Edit Mode's default padding between action buttons
local ARROWS = { gearButton = "gearArrow", lureButton = "lureArrow", journalButton = "journalArrow",
                 utilityButton = "utilityArrow", settingsButton = "settingsArrow" }
local TRAYS = { gearButton = "gearPicker", lureButton = "lurePicker", masterChefButton = "masterChefTray",
                journalButton = "journalPicker", settingsButton = "settingsPicker", utilityButton = "utilityPicker" }
local SIDE_WAY = { below = "DOWN", above = "UP", left = "LEFT", right = "RIGHT" }
local TURN = { UP = 0, DOWN = math.pi, LEFT = math.pi / 2, RIGHT = -math.pi / 2 }
-- Forever Fishing's own drop arrow (to put back)
local FF_ARROW = { normal = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up",
                   pushed = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down",
                   lit = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight" }
-- The older client's flyout art, if this one has no atlases for it
local CLASSIC_FLYOUT = "Interface\\Buttons\\ActionBarFlyoutButton"
local CLASSIC_ARROW = { 0.625, 0.984375, 0.7421875, 0.828125, 23, 11 }

local ART
local function ActionArt()
    if ART then return ART end
    local function A(tex) return tex and tex.GetAtlas and tex:GetAtlas() or nil end
    local b = _G.ActionButton1
    local box = b and b.FlyoutArrowContainer
    local a = {
        normal = A(b and b:GetNormalTexture()), pushed = A(b and b:GetPushedTexture()),
        lit = A(b and b:GetHighlightTexture()), checked = A(b and b.GetCheckedTexture and b:GetCheckedTexture()),
        slot = A(b and b.SlotBackground), mask = A(b and b.IconMask),
        arrow = A(box and box.FlyoutArrowNormal), arrowDown = A(box and box.FlyoutArrowPushed),
        arrowLit = A(box and box.FlyoutArrowHighlight),
    }
    local NAMES = { normal = ICON_FRAME, pushed = ICON_FRAME .. "-Down", lit = ICON_FRAME .. "-Mouseover",
        checked = ICON_FRAME .. "-Mouseover", slot = ICON_FRAME .. "-Background", mask = ICON_FRAME .. "-Mask",
        arrow = "UI-HUD-ActionBar-Flyout", arrowDown = "UI-HUD-ActionBar-Flyout-Down",
        arrowLit = "UI-HUD-ActionBar-Flyout-Mouseover" }
    for key, name in pairs(NAMES) do
        if not (a[key] and core.Kit.HasAtlas(a[key])) then a[key] = core.Kit.HasAtlas(name) and name or nil end
    end
    a.arrowLit = a.arrowLit or a.arrow
    a.arrowDown = a.arrowDown or a.arrow
    ART = a
    return a
end

local function SetAtlasOr(tex, atlas)
    if atlas then tex:SetAtlas(atlas); return true end
end

-- Button Size: Forever Fishing's 48-unit icons drawn at Blizzard's 45px (at 100%).
local function ToolScale() return BUTTON_PX / 48 * math.max(50, math.min(150, plugin.db.toolSize or 100)) / 100 end
local function FlyoutSize() return math.max(20, math.floor(48 * ToolScale() * FLYOUT_SHARE + 0.5)) end

-- Action button art on one of Forever Fishing's buttons (the bar's or a flyout's).
local function ButtonArt(button, on)
    local art = ActionArt()
    local x = button.xuiArt
    if on and not x then
        x = {}
        x.slot = button:CreateTexture(nil, "BACKGROUND", nil, -2)
        x.slot:SetAllPoints(button)
        if not SetAtlasOr(x.slot, art.slot) then x.slot:SetColorTexture(0, 0, 0, 0.6) end
        local function Frame(layer, sub, atlas)
            if not atlas then return end
            local t = button:CreateTexture(nil, layer, nil, sub)
            t:SetAtlas(atlas)
            t:SetPoint("TOPLEFT", button, "TOPLEFT")
            t:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, 0)   -- Blizzard's 46x45 on a 45 button
            return t
        end
        x.border = Frame("OVERLAY", 2, art.normal)
        x.pushed = Frame("OVERLAY", 3, art.pushed)
        x.checked = Frame("OVERLAY", 4, art.checked)
        x.lit = Frame("HIGHLIGHT", 0, art.lit)
        if x.pushed then x.pushed:Hide() end
        if x.checked then x.checked:SetBlendMode("ADD"); x.checked:Hide() end
        if art.mask and button.CreateMaskTexture then
            x.mask = button:CreateMaskTexture()
            x.mask:SetAtlas(art.mask)
            x.mask:SetAllPoints(button)
        end
        button:HookScript("OnMouseDown", function() if styled and x.pushed then x.pushed:Show() end end)
        button:HookScript("OnMouseUp", function() if x.pushed then x.pushed:Hide() end end)
        button.xuiArt = x
    end
    if not x then return end
    for _, t in ipairs({ x.slot, x.border, x.lit }) do t:SetShown(on) end
    if not on then
        if x.pushed then x.pushed:Hide() end
        if x.checked then x.checked:Hide() end
    end
    Fade(button:GetHighlightTexture(), on)
    local icon, ffMask = button.icon, button.flyoutIconMask
    if icon then
        if ffMask then
            if on then icon:RemoveMaskTexture(ffMask) else icon:AddMaskTexture(ffMask) end
        end
        if x.mask then
            if on and not x.masked then icon:AddMaskTexture(x.mask); x.masked = true
            elseif not on and x.masked then icon:RemoveMaskTexture(x.mask); x.masked = false end
        end
        if on then
            if not x.iconPoints then
                x.iconPoints = {}
                for i = 1, icon:GetNumPoints() do x.iconPoints[i] = { icon:GetPoint(i) } end
            end
            icon:ClearAllPoints()
            icon:SetAllPoints(button)
        elseif x.iconPoints then
            icon:ClearAllPoints()
            for _, p in ipairs(x.iconPoints) do icon:SetPoint(unpack(p)) end
            x.iconPoints = nil
        end
    end
end

local function SetChecked(button, checked)
    local x = button and button.xuiArt
    if x and x.checked then x.checked:SetShown(styled and checked and true or false) end
end

-- The way a button's flyout opens: where its tray last opened, else the way
-- Forever Fishing would put it (away from the nearer screen edge).
local function FlyoutWay(ff, field)
    local tray = ff[TRAYS[field]]
    if tray and SIDE_WAY[tray.flyoutSide or ""] then return SIDE_WAY[tray.flyoutSide], tray:IsShown() end
    local button = ff[field]
    local x, y = button:GetCenter()
    local s = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local ux, uy = UIParent:GetCenter()
    if ff:GetFishingBarOrientation() == "vertical" then
        return (x and x * s < ux) and "RIGHT" or "LEFT", false
    end
    return (y and y * s < uy) and "UP" or "DOWN", false
end

local function ArrowSize(atlas)
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if info and info.width and info.width > 0 then return info.width, info.height end
    return CLASSIC_ARROW[5], CLASSIC_ARROW[6]
end

local function ArrowArt(tex, atlas, way)
    local w, h = ArrowSize(atlas)
    if not SetAtlasOr(tex, atlas) then
        tex:SetTexture(CLASSIC_FLYOUT)
        tex:SetTexCoord(unpack(CLASSIC_ARROW, 1, 4))
    end
    tex:ClearAllPoints()
    tex:SetPoint("CENTER")
    tex:SetSize(w, h)
    tex:SetRotation(TURN[way] or 0)
end

-- One arrow on the edge of `owner` pointing `way`; out a little further while open.
local function PlaceArrow(frame, owner, way, open)
    local art = ActionArt()
    local w, h = ArrowSize(art.arrow)
    local q = math.max(w, h)
    local d = (open and 5 or 2) + (q - h) / 2   -- the art's tip this far past the button's edge
    frame:ClearAllPoints()
    if way == "UP" then frame:SetPoint("TOP", owner, "TOP", 0, d)
    elseif way == "DOWN" then frame:SetPoint("BOTTOM", owner, "BOTTOM", 0, -d)
    elseif way == "LEFT" then frame:SetPoint("LEFT", owner, "LEFT", -d, 0)
    else frame:SetPoint("RIGHT", owner, "RIGHT", d, 0) end
    return q
end

local function StyleArrow(ff, field, on)
    local owner = ff[field]
    if not owner then return end
    local arrow = ARROWS[field] and ff[ARROWS[field]]
    local art = ActionArt()
    local way, open = FlyoutWay(ff, field)
    if arrow then
        local normal, pushed, lit = arrow:GetNormalTexture(), arrow:GetPushedTexture(), arrow:GetHighlightTexture()
        if on then
            local q = PlaceArrow(arrow, owner, way, open)
            arrow:SetSize(q, q)
            arrow:SetHitRectInsets(-4, -4, -4, -4)
            if normal then ArrowArt(normal, art.arrow, way) end
            if pushed then ArrowArt(pushed, art.arrowDown, way) end
            if lit then ArrowArt(lit, art.arrowLit, way); lit:SetBlendMode("ADD") end
            arrow.xuiStyled = true
        elseif arrow.xuiStyled then
            arrow.xuiStyled = nil
            arrow:SetSize(30, 30)
            arrow:SetHitRectInsets(0, 7, 0, 7)
            arrow:ClearAllPoints()
            arrow:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 7, -7)
            for tex, file in pairs({ [normal or false] = FF_ARROW.normal, [pushed or false] = FF_ARROW.pushed,
                                     [lit or false] = FF_ARROW.lit }) do
                if tex then
                    tex:SetTexture(file)
                    tex:SetTexCoord(0, 1, 0, 1)
                    tex:SetRotation(0)
                    tex:ClearAllPoints()
                    tex:SetAllPoints(arrow)
                end
            end
        end
    elseif field == "masterChefButton" then
        -- Master Chef opens its tray on a click: the arrow is only shown
        local t = owner.xuiArrow
        if on and not t then
            t = CreateFrame("Frame", nil, owner)
            t:SetFrameLevel(owner:GetFrameLevel() + 2)
            t.tex = t:CreateTexture(nil, "OVERLAY")
            owner.xuiArrow = t
        end
        if t then
            if on then
                local q = PlaceArrow(t, owner, way, open)
                t:SetSize(q, q)
                ArrowArt(t.tex, art.arrow, way)
            end
            t:SetShown(on)
        end
    end
    SetChecked(owner, on and open)
end

-- Bar 1's border and dividers round the row, when the icons are one row
-- side by side (not while the bar slides open, wraps or stands upright).
local function LayoutBarArt(ff)
    local tools = ff.toolBar
    if not tools then return end
    if not styled or ff.compactBarMotion or ff:GetFishingBarOrientation() == "vertical" then
        if tools.xuiBarArt then tools.xuiBarArt:Hide() end
        return
    end
    local row = {}
    for _, field in ipairs(ICON_FIELDS) do
        local b = ff[field]
        if b and b:IsShown() and b:GetAlpha() > 0.5 and b:GetCenter() then row[#row + 1] = b end
    end
    table.sort(row, function(p, q) return (p:GetCenter()) < (q:GetCenter()) end)
    for i = 2, #row do
        local _, y1 = row[i - 1]:GetCenter()
        local _, y2 = row[i]:GetCenter()
        if math.abs(y1 - y2) > 1 then   -- wrapped onto two rows
            if tools.xuiBarArt then tools.xuiBarArt:Hide() end
            return
        end
    end
    tools.xuiBarArt = tools.xuiBarArt or core:CreateBarArt(tools)
    tools.xuiBarArt:Layout(row)
end

local function UpdateTools()
    local ff = FF()
    if not (ff and ff.toolBar) or InCombatLockdown() then return end
    for _, field in ipairs(ICON_FIELDS) do StyleArrow(ff, field, styled) end
    LayoutBarArt(ff)
end

-- A flyout tray as Blizzard's spell flyout: its end cap at the far end, the
-- strip back to the bar. The art is copied off the game's SpellFlyout.
local function FlyoutSource()
    local f = _G.SpellFlyout
    local bg = f and f.Background
    return (bg and bg.End) or _G.SpellFlyoutBackgroundEnd,
           (bg and bg.HorizontalBg) or _G.SpellFlyoutHorizontalBackground,
           (bg and bg.VerticalBg) or _G.SpellFlyoutVerticalBackground
end

local function CopyArt(dst, src, fallback, coords)
    local atlas = src and src.GetAtlas and src:GetAtlas()
    local file = src and src:GetTexture()
    if atlas then
        dst:SetAtlas(atlas)
    elseif file then
        dst:SetTexture(file)
        dst:SetTexCoord(src:GetTexCoord())
    else
        dst:SetTexture(fallback)
        if coords then dst:SetTexCoord(unpack(coords)) else dst:SetTexCoord(0, 1, 0, 1) end
    end
end

local function TrayArt(tray, on)
    if not tray then return end
    local bg = tray.xuiFlyout
    if on and not bg then
        bg = { cap = tray:CreateTexture(nil, "BACKGROUND", nil, -1), strip = tray:CreateTexture(nil, "BACKGROUND", nil, -2) }
        tray.xuiFlyout = bg
    end
    if not bg then return end
    bg.cap:SetShown(on)
    bg.strip:SetShown(on)
    if not on then return end
    local way = SIDE_WAY[tray.flyoutSide or ""] or "DOWN"
    local capSrc, hSrc, vSrc = FlyoutSource()
    local upright = way == "UP" or way == "DOWN"
    CopyArt(bg.cap, capSrc, CLASSIC_FLYOUT, { 0.015625, 0.59375, 0.7421875, 0.9140625 })
    if upright then
        CopyArt(bg.strip, vSrc, CLASSIC_FLYOUT .. "-FlyoutMid", { 0, 0.578125, 0, 1 })
    else
        CopyArt(bg.strip, hSrc, CLASSIC_FLYOUT .. "-FlyoutMidLeft", { 0, 1, 0, 0.578125 })
    end
    local thick = upright and tray:GetWidth() or tray:GetHeight()
    local sw, sh = 47, 29
    if capSrc and capSrc.GetSize then
        local w, h = capSrc:GetSize()
        if w and w > 0 and h and h > 0 then sw, sh = w, h end
    end
    local cap = math.floor(thick * sh / sw + 0.5)
    bg.cap:SetSize(thick, cap)
    bg.cap:SetRotation(TURN[way])
    bg.cap:ClearAllPoints()
    bg.strip:ClearAllPoints()
    bg.strip:SetPoint("TOPLEFT", tray, "TOPLEFT")
    bg.strip:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT")
    if way == "UP" then
        bg.cap:SetPoint("CENTER", tray, "TOP", 0, -cap / 2)
        bg.strip:SetPoint("TOPLEFT", tray, "TOPLEFT", 0, -cap)
    elseif way == "DOWN" then
        bg.cap:SetPoint("CENTER", tray, "BOTTOM", 0, cap / 2)
        bg.strip:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", 0, cap)
    elseif way == "LEFT" then
        bg.cap:SetPoint("CENTER", tray, "LEFT", cap / 2, 0)
        bg.strip:SetPoint("TOPLEFT", tray, "TOPLEFT", cap, 0)
    else
        bg.cap:SetPoint("CENTER", tray, "RIGHT", -cap / 2, 0)
        bg.strip:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", -cap, 0)
    end
end

local flyoutButtons = {}   -- every flyout button Forever Fishing has made

local function StyleFlyoutButton(button, on)
    ButtonArt(button, on)
    Fade(button.flyoutSurface, on)
    Fade(button.flyoutEdge, on)
    Fade(button.flyoutSelectionGlow, on)
    if button.flyoutSelectionGlow then SetChecked(button, on and button.flyoutSelectionGlow:IsShown()) end
end

-- Position: the tool bar's centre as an offset from the screen's centre, in
-- UIParent's units, like the fishing bar's.
local function PlaceTools()
    local tools, pos = FF().toolBar, plugin.db.toolsPos
    if not (tools and type(pos) == "table" and pos.x and pos.y) then return end
    local rel = tools:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tools:ClearAllPoints()
    tools:SetPoint("CENTER", UIParent, "CENTER", pos.x / rel, pos.y / rel)
end

local function SaveTools()
    local tools = FF().toolBar
    local x, y = tools:GetCenter()
    if not x then return end
    local ux, uy = UIParent:GetCenter()
    local rel = tools:GetEffectiveScale() / UIParent:GetEffectiveScale()
    plugin.db.toolsPos = { x = x * rel - ux, y = y * rel - uy }
end

local function ToolDragStart()
    local ff = FF()
    local tools = ff.toolBar
    if plugin.db.toolsLocked or InCombatLockdown() or not tools then return end
    if ff.CloseFishingFlyouts then ff:CloseFishingFlyouts() end
    tools.xuiMoving = true
    GameTooltip:Hide()
    tools:StartMoving()
end

local function ToolDragStop()
    local ff = FF()
    local tools = ff.toolBar
    if not (tools and tools.xuiMoving) then return end
    tools.xuiMoving = nil
    tools:StopMovingOrSizing()
    SaveTools()
    PlaceTools()
    if ff.ApplyFishingBarPresentation then ff:ApplyFishingBarPresentation() end
    UpdateTools()
end

local function StyleTools(on)
    local ff = FF()
    local tools = ff.toolBar
    if not tools then return end
    for _, field in ipairs(ICON_FIELDS) do
        local button = ff[field]
        if button then
            ButtonArt(button, on)
            Fade(button.quickslotBorder, on)
            Fade(button.activeFlyoutGlow, on)
            Fade(button.activeFlyoutEdge, on)
            if on then
                SetScript(button, "OnDragStart", ToolDragStart)
                SetScript(button, "OnDragStop", ToolDragStop)
            else
                RestoreScripts(button)
            end
        end
    end
    for _, button in ipairs(flyoutButtons) do StyleFlyoutButton(button, on) end
    for _, name in pairs(TRAYS) do TrayArt(ff[name], on) end
    if on then
        if not plugin.db.toolsPos then
            SavePoints(tools)
            SaveTools()   -- where Forever Fishing has it, kept there through the rescale
        end
        tools.xuiScale = tools.xuiScale or tools:GetScale()
        if math.abs(tools:GetScale() - ToolScale()) > 0.001 then tools:SetScale(ToolScale()) end
        PlaceTools()
    else
        if tools.xuiScale then tools:SetScale(tools.xuiScale); tools.xuiScale = nil end
        RestorePoints(tools)
    end
    -- the icons' spacing and the flyouts' size follow (see Hook)
    if ff.ApplyIconBarSpacing then ff:ApplyIconBarSpacing() end
    UpdateTools()
end

-- Hooks into Forever Fishing's tool bar (once): its spacing and flyout grid
-- answered by us while styled, its flyout buttons and trays restyled as
-- they are made and placed, the arrows kept pointing the right way.
local function HookTools(ff)
    local layout = ff.GetFishingFlyoutLayout
    if layout then
        ff.GetFishingFlyoutLayout = function(self, kind)
            local v = layout(self, kind)
            if styled and type(v) == "table" then
                v.size, v.spacing, v.columns, v.scale = FlyoutSize(), BAR_GAP, 1, 1   -- one strip, as Blizzard's
            end
            return v
        end
    end
    local spacing = ff.GetIconBarSpacing
    if spacing then
        ff.GetIconBarSpacing = function(self)
            if styled then return BAR_GAP end
            return spacing(self)
        end
    end
    if ff.StyleFishingFlyoutIcon then
        hooksecurefunc(ff, "StyleFishingFlyoutIcon", function(_, button)
            flyoutButtons[#flyoutButtons + 1] = button
            if styled then StyleFlyoutButton(button, true) end
        end)
    end
    if ff.SetFishingFlyoutSelectionGlow then
        hooksecurefunc(ff, "SetFishingFlyoutSelectionGlow", function(_, button, selected)
            if not styled then return end
            Fade(button.flyoutSelectionGlow, true)
            SetChecked(button, selected)
        end)
    end
    if ff.PositionFishingFlyout then
        hooksecurefunc(ff, "PositionFishingFlyout", function(_, panel)
            if styled then TrayArt(panel, true) end
            UpdateTools()
        end)
    end
    for _, name in ipairs({ "ApplyFishingBarPresentation", "SyncFishingFlyoutState", "FinishFishingBarTransition" }) do
        if ff[name] then hooksecurefunc(ff, name, function() if styled then UpdateTools() end end) end
    end
end

-- ---------------------------------------------------------------------------
-- Go Fishing (Core/Fishing.lua): fishing mode is the shell's one switch, the
-- Go Fishing macro. Forever Fishing is the part that casts. Its minimap
-- button only opens its settings and it no longer opens itself when a pole
-- goes on, so nothing else turns fishing on. When another module's window
-- shows the fishing rows (a host), Forever Fishing's own window is faded out
-- (never hidden: its bar being shown IS fishing mode) and its rows are
-- published to the shell instead: gold per hour, the casting note, the
-- Fishing Key and the cast timer.
-- ---------------------------------------------------------------------------
local fishing = core.Fishing
local barHooked = false
local windowHidden = false
local savedMouse = {}           -- [frame] = mouse enabled before we turned it off

local function PublishRows()
    local ff = FF()
    local cast = ff and ff.castButton
    if not (cast and ff.bar and ff.bar:IsShown()) then
        for _, key in ipairs({ "gold", "status", "statusIcon", "key", "keyUnbound", "timer", "timerText" }) do
            fishing:SetInfo(key, nil)
        end
        return
    end
    local gold = cast.fishingGold
    fishing:SetInfo("gold", gold and gold:IsShown() and gold.text and gold.text:GetText() or nil)
    fishing:SetInfo("status", cast.hint and cast.hint:GetText() or nil)
    local icon = cast.statusIcon
    local iconShown = icon and icon:IsShown()
    fishing:SetInfo("statusIcon", iconShown and (icon:GetAtlas() or icon:GetTexture()) or nil)
    local bind = ff.bindButton
    fishing:SetInfo("key", bind and bind:GetText() or nil)
    fishing:SetInfo("keyUnbound", bind and bind.xuiUnbound and true or nil)
    local fill = cast.fishingProgressFill
    local timing = fill and fill:IsShown()
    fishing:SetInfo("timer", timing and math.max(0, math.min(1, (fill:GetWidth() or 0) / FF_TRACK_W)) or nil)
    local seconds = cast.fishingSeconds
    fishing:SetInfo("timerText", timing and seconds and seconds:IsShown() and seconds.GetText and seconds:GetText() or nil)
end

-- Published every frame while fishing and a host is listening; nothing otherwise
local publisher = CreateFrame("Frame")
publisher:Hide()
publisher:SetScript("OnUpdate", PublishRows)

local function SyncPublisher()
    local ff = FF()
    local on = fishing:HasHost() and ff and ff.bar and ff.bar:IsShown() or false
    publisher:SetShown(on)
    PublishRows()
end

local function MouseOff(frame, off)
    if not (frame and frame.EnableMouse) then return end
    if off then
        if savedMouse[frame] == nil then savedMouse[frame] = frame:IsMouseEnabled() end
        frame:EnableMouse(false)
    elseif savedMouse[frame] ~= nil then
        frame:EnableMouse(savedMouse[frame])
        savedMouse[frame] = nil
    end
end

-- Forever Fishing's window faded and click-through while a host shows its rows
local function HideWindow()
    local ff = FF()
    if not (ff and ff.bar) or InCombatLockdown() then return end
    local hide = fishing:HasHost()
    if hide == windowHidden then return end
    windowHidden = hide
    Fade(ff.bar, hide)
    local panel = plugin.panel
    for _, frame in ipairs({ ff.bar, ff.castButton, ff.bindButton, ff.closeButton,
                             panel and panel.frame, panel and panel.headerFrame }) do
        MouseOff(frame, hide)
    end
end

local function HookBar(ff)
    if barHooked or not ff.bar then return end
    barHooked = true
    -- Its own state, not the event: the bar also hides with the whole UI (Alt+Z)
    local function Report()
        fishing:Changed("fishing", ff:IsFishingSessionOpen())
        SyncPublisher()
    end
    ff.bar:HookScript("OnShow", Report)
    ff.bar:HookScript("OnHide", Report)
    -- Forever Fishing fades its bar in and out itself: kept out of sight while hosted
    hooksecurefunc(ff.bar, "SetAlpha", function(self, alpha)
        if windowHidden and (alpha or 0) > 0 then self:SetAlpha(0) end
    end)
    local bind = ff.bindButton
    if bind and bind.SetFishingKeyUnbound then
        hooksecurefunc(bind, "SetFishingKeyUnbound", function(self, unbound) self.xuiUnbound = unbound end)
    end
end

-- Alt+Z: Forever Fishing's windows (tool bar, flyouts, Journal, Settings) hang
-- from a root kept apart from UIParent so they stay up when it hides the UI
-- itself while fishing. When the player hides the UI (Alt+Z) they go with it.
local rootHooked = false
local function SyncRootWithUI()
    local ff = FF()
    local root = ff and ff.visibilityRoot
    if not root then return end
    Fade(root, not UIParent:IsShown() and not ff.fishingUIHiddenByAddon)
end

local function HookRoot()
    if rootHooked then return end
    rootHooked = true
    -- After Forever Fishing's own UIParent hooks have said whether the hide is theirs
    local function Later() C_Timer.After(0, SyncRootWithUI) end
    UIParent:HookScript("OnShow", Later)
    UIParent:HookScript("OnHide", Later)
end

local function IsFishing()
    local ff = FF()
    return ff and ff.IsFishingSessionOpen and ff:IsFishingSessionOpen() or false
end

local function SetFishing(on)
    local ff = FF()
    if not (ff and ff.ToggleMainWindow) or IsFishing() == on then return end
    ff:ToggleMainWindow()
end

local function JoinGoFishing(ff)
    fishing:Register("fishing", {
        title = "Forever Fishing", order = 10, casting = true,
        IsOn = IsFishing,
        Start = function() SetFishing(true) end,
        Stop = function() SetFishing(false) end,
    })
    fishing:SetAction("fishingKey", function()
        local f = FF()
        if f and f.BeginKeyCapture and not InCombatLockdown() then f:BeginKeyCapture() end
    end)
    fishing:OnInfo(function(key)
        if key ~= "host" then return end
        HideWindow()
        SyncPublisher()
    end)
    -- Its minimap button (and broker launchers, which call the same) opens its settings only
    if ff.HandleMinimapClick then
        ff.HandleMinimapClick = function(self) if self.ShowSettings then self:ShowSettings() end end
    end
    -- No opening itself when a pole goes on: Go Fishing is the way in
    for _, name in ipairs({ "CheckFishingRodAutoOpen", "TryFishingRodAutoOpen" }) do
        if ff[name] then
            ff[name] = function(self) self.rodAutoOpenPending, self.rodAutoOpenItemInfo = nil, nil end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Apply
-- ---------------------------------------------------------------------------
local function Style()
    local ff = FF()
    if not ff or InCombatLockdown() then return end
    local on = XpieStyle() and true or false
    ApplySize()
    if not (ff.castButton and ff.bar) then return end   -- not built yet (InitializeUI)
    HookBar(ff)
    HookRoot()
    HideWindow()
    SyncPublisher()
    if not on and not styled then return end
    styled = on
    HookStatus(ff.castButton)
    StyleBar(on)
    StyleKey(on)
    StyleTools(on)
end

local function Hook()
    local ff = FF()
    if hooked or not ff then return end
    hooked = true
    HookTools(ff)
    if ff.UpdateFishingVisibilityRoot then
        hooksecurefunc(ff, "UpdateFishingVisibilityRoot", function(self)
            local root = self.visibilityRoot
            if root then root.xuiBase = root:GetScale(); root.xuiScaled = nil end
            if XpieStyle() then ApplySize() end
        end)
    end
    for _, name in ipairs({ "InitializeUI", "ResetFishingLayouts" }) do
        if ff[name] then
            hooksecurefunc(ff, name, function() Style() end)
        end
    end
end

function plugin:OnTargetLoaded()
    if self.db.panel then core.CopyDefaults(self.db.panel, PANEL_DEFAULTS) end
    -- The first preview kept a body-only panel; the header-and-box layout
    -- wants the header on and the panel's own body clear.
    -- An earlier build measured these off the Zygor module; no module reads another's now.
    self.db.headerInset = nil
    if self.db.textSize then self.db.textSize = math.floor(self.db.textSize + 0.5) end
    if not self.db.layoutV2 then
        self.db.layoutV2 = true
        local p = self.db.panel
        p.header, p.opacity, p.padding, p.look = true, 0, 0, "tracker"
        if not p.title or p.title == "" then p.title = PANEL_DEFAULTS.title end
    end
    Hook()
    JoinGoFishing(FF())
    ApplySize()   -- before Forever Fishing places its windows, if its root exists already
end

function plugin:Apply()
    Hook()
    Style()
end

function plugin:BuildSettings(page)
    page:Tab("Look")
    page:Header("Go Fishing")
    page:Note("Fishing mode starts and stops with the " .. fishing.MACRO .. " macro: put it on an action bar. "
        .. "With The Fishing Log's module on too, its board is the fishing window and this addon's rows join it.")
    page:Button("Put " .. fishing.MACRO .. " on my cursor", function() fishing:PickupMacro() end)
    page:Header("Style")
    page:Dropdown({
        key = "style", label = "Style", icon = "INV_Shirt_GuildTabard_01",
        description = "XpieUI: the native look below. Original: the addon's own look.",
        values = function()
            return {
                { key = "xpieui",   label = "XpieUI" },
                { key = "original", label = "Original" },
            }
        end,
    })
    page:Slider({
        key = "size", label = "Size", icon = "INV_Misc_Spyglass_02", min = 50, max = 150, step = 5, format = "%d%%",
        description = "Every Forever Fishing window (bar, icons, Settings, Journal) together. After a change, windows drift toward the screen's centre until a /reload puts them back in place.",
    })
    page:Header("Fishing Bar")
    page:Slider({ key = "width", label = "Width", icon = "INV_Fishingpole_02", min = 180, max = 600, step = 1, format = "%d px",
        description = "The fishing bar's width (1px steps, to match the window above it). The casting note wraps to two lines when it doesn't fit." })
    page:Slider({ key = "textSize", label = "Text Size", icon = "INV_Misc_Book_09", min = 7, max = 17, step = 1, format = "%d",
        description = "The bar's text, in Blizzard's font. Zygor's steps use the same font: set this to the same number as Zygor's own font size and, at Size 100%, they draw the same." })
    page:Checkbox({ key = "locked", label = "Lock Bar", icon = "INV_Misc_Key_03",
        description = "Off: drag the fishing bar with the left mouse button to put it anywhere. (Forever Fishing's own Ctrl, Shift and Alt drags are off while this style is on.)" })
    page:Button("Reset Bar Position", function()
        plugin.db.barPos = nil
        local ff = FF()
        if ff and ff.ResetFishingLayouts and not InCombatLockdown() then ff:ResetFishingLayouts() end
        core:SettingsChanged()
    end)
    page:Header("Tool Bar")
    page:Slider({ key = "toolSize", label = "Button Size", icon = "INV_Misc_Gear_01", min = 50, max = 150, step = 5, format = "%d%%",
        description = "The tool bar's buttons and their flyouts. 100% is Blizzard's own action button size." })
    page:Checkbox({ key = "toolsLocked", label = "Lock Tool Bar", icon = "INV_Misc_Key_03",
        description = "Off: drag any of its buttons with the left mouse button to put the tool bar anywhere. (Forever Fishing's own Shift, Alt and Ctrl drags are off while this style is on.)" })
    page:Button("Reset Tool Bar Position", function()
        plugin.db.toolsPos = nil
        local ff = FF()
        if ff and ff.ResetFishingLayouts and not InCombatLockdown() then ff:ResetFishingLayouts() end
        core:SettingsChanged()
    end)
    page:Header("Content Box")
    page:Slider({ key = "boxOpacity", label = "Background", icon = "INV_Fabric_Linen_01", min = 0, max = 100, step = 5, format = "%d%%",
        description = "How solid the tooltip-style box under the header is." })
    page:Slider({ key = "boxBorder", label = "Border", icon = "INV_Shield_06", min = 0, max = 100, step = 5, format = "%d%%",
        description = "How visible the box's tooltip border is." })

    page:Tab("Header")
    page:PanelStyle(function() return plugin.db.panel end, PANEL_DEFAULTS)
end

-- /xui fishing: what the module sees.
core:RegisterCommand("fishing", function()
    local ff = FF()
    local root = ff and ff.visibilityRoot
    local cast = ff and ff.castButton
    core:Print(("Fishing: %s, FF %s, bar %s, root scale %s (base %s), panel %s, cast bar fill %s"):format(
        core:GetPluginStatus(plugin), tostring(ff ~= nil), tostring(cast ~= nil),
        root and ("%.3f"):format(root:GetScale()) or "-", root and root.xuiBase and ("%.3f"):format(root.xuiBase) or "-",
        tostring(plugin.panel ~= nil and plugin.panel.frame:IsShown()),
        tostring(cast and cast.xuiTimer and (cast.xuiTimer.fillAtlas or "classic texture") or "-")))
    if ff and cast then
        local inset = HeaderInsets()
        core:Print(("  text %d; header past the box %d px each side, close %d px in from its right end (the shell standard)"):format(TextSize(),
            inset.left, inset.close))
    end
end, "Check the Forever Fishing module can see Forever Fishing (testing)")
