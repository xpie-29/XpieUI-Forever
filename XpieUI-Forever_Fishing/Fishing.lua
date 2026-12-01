-- Fishing.lua  (XpieUI-Forever_Fishing module)
-- Forever Fishing in the native WoW Forever style. Style "xpieui" (default):
--   * Size: every Forever Fishing window (bar, icons, Settings, Journal)
--     scaled together, by scaling the parent they all hang from; Forever
--     Fishing's own bar scale (Ctrl + drag) is set back to 1 so this governs
--   * the fishing bar as Blizzard might have drawn it, like the Zygor module:
--     a tracker header bar with an editable title (Core/Panels.lua), the
--     content in a tooltip-style box under it (background and border
--     opacity), compact: a 32px fish icon, the skill line in GameFontNormal,
--     the status line small, the Fishing Key as Blizzard's red panel button,
--     the close button on the header, a width setting
--   * the fishing timer on the game's own channel cast bar fill
--   * moving: Forever Fishing's Ctrl / Shift / Alt drags on the bar are
--     replaced by ours (Lock Bar off: drag it anywhere), and its hover
--     tooltip loses the drag lines
--   * the bar's icons in the action button frame (step 2 makes them a
--     micro-menu style drawer)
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
local TEXT_DEFAULT = 12       -- text size until it's measured off Zygor
local TextSize               -- below: the Zygor module's step text size, in our units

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
-- The header's close button and title, as the Zygor module's.
local CLOSE_SIZE = 20
-- How far the header reaches past the box on each side, and the close
-- button's gap from the header's right end: measured off the Zygor module's
-- window when it shows (so the two overlay exactly), saved, else these
-- (Zygor's defaults: panel padding 6 plus its list's skin inset).
local INSET_DEFAULT = { left = 9, right = 7, close = 13 }
local TITLE_LEFT, TITLE_RIGHT = 7, 7 + 20 + 6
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

-- The header's reach past the box, as on the Zygor module's window: its
-- header bar's ends against its step-list box's, and its close button's gap
-- from the header's right end, in our units.
function HeaderInsets()
    local z = core:GetPlugin("zygor")
    local hf = z and z.panel and z.panel.headerFrame
    local box = z and z.listBox and z.listBox.frame
    local zf = _G.ZGV and _G.ZGV.Frame
    local zclose = zf and zf.Controls and zf.Controls.CloseButton
    local cast = FF().castButton
    if hf and box and hf:IsVisible() and box:IsVisible() and hf:GetLeft() and box:GetLeft() and cast then
        local function X(f, edge) return (edge == "left" and f:GetLeft() or f:GetRight()) * f:GetEffectiveScale() end
        local unit = cast:GetEffectiveScale()
        local m = {
            left = (X(box, "left") - X(hf, "left")) / unit,
            right = (X(hf, "right") - X(box, "right")) / unit,
            close = (zclose and zclose:IsVisible() and zclose:GetRight())
                and (X(hf, "right") - X(zclose, "right")) / unit or INSET_DEFAULT.close,
        }
        for k, v in pairs(m) do m[k] = math.floor(v * 10 + 0.5) / 10 end
        if m.left >= 0 and m.right >= 0 and m.left < 60 and m.right < 60 then plugin.db.headerInset = m end
    end
    local saved = plugin.db.headerInset
    return type(saved) == "table" and saved.left and saved or INSET_DEFAULT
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

-- Zygor's step text size (its fontsize option, drawn at its window's
-- scale), in the cast button's units, so both render the same on screen.
-- Saved, for when Zygor isn't showing.
TextSize = function()
    local ZGV, cast = _G.ZGV, FF().castButton
    local zf = ZGV and ZGV.Frame
    local fs = ZGV and ZGV.db and ZGV.db.profile and tonumber(ZGV.db.profile.fontsize)
    if fs and zf and cast and zf:GetEffectiveScale() > 0 and cast:GetEffectiveScale() > 0 then
        local size = math.floor(fs * zf:GetEffectiveScale() / cast:GetEffectiveScale() * 10 + 0.5) / 10
        if size >= 6 and size <= 40 then plugin.db.textSize = size end
    end
    return tonumber(plugin.db.textSize) or TEXT_DEFAULT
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
-- Icons: the action button's frame (and its rounded mask) instead of the
-- Quickslot ring. (Step 2: a micro-menu style drawer.)
-- ---------------------------------------------------------------------------
local function StyleIcons(on)
    local ff = FF()
    local hasFrame = core.Kit.HasAtlas(ICON_FRAME)
    for _, field in ipairs(ICON_FIELDS) do
        local button = ff[field]
        if button and button.icon then
            Fade(button.quickslotBorder, on and hasFrame)
            local art = button.xuiFrame
            if on and hasFrame and not art then
                art = { border = button:CreateTexture(nil, "OVERLAY", nil, 1) }
                art.border:SetAtlas(ICON_FRAME)
                art.border:SetAllPoints(button)
                if core.Kit.HasAtlas(ICON_FRAME .. "-Mask") then
                    art.mask = button:CreateMaskTexture()
                    art.mask:SetAtlas(ICON_FRAME .. "-Mask")
                    art.mask:SetAllPoints(button)
                end
                button.xuiFrame = art
            end
            if art then
                local show = on and hasFrame
                art.border:SetShown(show)
                if art.mask then
                    if show and not art.masked then button.icon:AddMaskTexture(art.mask); art.masked = true
                    elseif not show and art.masked then button.icon:RemoveMaskTexture(art.mask); art.masked = false end
                end
                if show then
                    button.xuiIconPoints = true
                    button.icon:ClearAllPoints()
                    button.icon:SetAllPoints(button)
                elseif button.xuiIconPoints then
                    -- Forever Fishing's inset (it bleeds under the Quickslot ring)
                    button.icon:ClearAllPoints()
                    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -3)
                    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 2)
                    button.xuiIconPoints = nil
                end
            end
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
    if not on and not styled then return end
    styled = on
    HookStatus(ff.castButton)
    StyleBar(on)
    StyleKey(on)
    StyleIcons(on)
end

local function Hook()
    local ff = FF()
    if hooked or not ff then return end
    hooked = true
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
    if not self.db.layoutV2 then
        self.db.layoutV2 = true
        local p = self.db.panel
        p.header, p.opacity, p.padding, p.look = true, 0, 0, "tracker"
        if not p.title or p.title == "" then p.title = PANEL_DEFAULTS.title end
    end
    Hook()
    ApplySize()   -- before Forever Fishing places its windows, if its root exists already
end

function plugin:Apply()
    Hook()
    Style()
end

function plugin:BuildSettings(page)
    page:Tab("Look")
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
    page:Checkbox({ key = "locked", label = "Lock Bar", icon = "INV_Misc_Key_03",
        description = "Off: drag the fishing bar with the left mouse button to put it anywhere. (Forever Fishing's own Ctrl, Shift and Alt drags are off while this style is on.)" })
    page:Button("Reset Bar Position", function()
        plugin.db.barPos = nil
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
        core:Print(("  text %.1f (%s); header past the box: left %.1f, right %.1f, close %.1f from the right end (%s)"):format(TextSize(), plugin.db.textSize and "Zygor's step size" or "default",
            inset.left, inset.right, inset.close, plugin.db.headerInset and "measured off Zygor" or "defaults"))
    end
end, "Check the Forever Fishing module can see Forever Fishing (testing)")

-- /xui microprobe: the micro menu's art (for the icon bar), saved to
-- XpieUIForeverDB.microProbe; /reload, then it can be read from the
-- SavedVariables file.
core:RegisterCommand("microprobe", function()
    local out = {}
    local function Dump(label, frame, depth)
        if not frame or depth > 2 then return end
        local w, h = frame:GetSize()
        out[#out + 1] = ("%s%s [%s] %dx%d scale %.2f"):format(("  "):rep(depth), label, frame:GetObjectType(), w, h, frame:GetScale())
        for _, r in ipairs({ frame:GetRegions() }) do
            if r:IsObjectType("Texture") then
                local rw, rh = r:GetSize()
                local layer, sub = r:GetDrawLayer()
                out[#out + 1] = ("%s  tex atlas=%s file=%s %dx%d %s/%s shown=%s alpha=%.2f"):format(("  "):rep(depth),
                    tostring(r:GetAtlas()), tostring(r:GetTexture()), rw, rh, tostring(layer), tostring(sub),
                    tostring(r:IsShown()), r:GetAlpha())
            end
        end
        for i, child in ipairs({ frame:GetChildren() }) do
            if i <= 3 or depth == 0 then Dump(child:GetName() or ("child" .. i), child, depth + 1) end
        end
    end
    Dump("MicroMenuContainer", _G.MicroMenuContainer, 0)
    Dump("MicroMenu", _G.MicroMenu, 0)
    Dump("CharacterMicroButton", _G.CharacterMicroButton, 0)
    XpieUIForeverDB.microProbe = out
    core:Print(("Micro menu probe: %d lines saved. /reload, then tell Claude."):format(#out))
end, "Save the micro menu's art for the Fishing icon bar (testing)")
