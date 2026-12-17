-- BarStack.lua  (XpieUI)
-- The bar stack in the central cluster: Edit Mode's two status bars (XP,
-- reputation and the like) and, on top of them, a cast bar of our own, so
-- the three read as one stack of equal bars. Set on the settings' Bar Stack
-- tab.
--
-- Every bar is placed on its own from the screen's centre (X, Y), never
-- anchored to another, so each moves 1px at a time without the others.
--
-- Cast bar: our own frame. First placed where the status bars' stack would
-- put it (above the upper bar, their size), then by its own X, Y, width and
-- height. Always shown: idle it's a solid black background and the cast
-- bar's frame; casting it fills with the game's cast bar art (standard,
-- channel, can't-interrupt, interrupted), with the spell's name and the time
-- left inside the bar. Blizzard's own cast bar (an Edit Mode frame) is only
-- faded out, never hidden or moved.
--
-- Status bars: their size and place are XpieuiTweaks.lua's (Custom Size,
-- Custom Position). Here their text: kept shown (the game shows it only
-- under the mouse), its font size, colour, opacity and offset per bar.
-- Only font strings are changed on the game's bars, never their frames.
-- Layer: the stack's strata (all three bars), so they can sit over a
-- background panel; "game" leaves the game's own.

local _, addon = ...

local FONT_DEFAULT = { size = 12, color = "ffffff", opacity = 100 }

addon.defaults.barStack = {
    castBar      = true,     -- our cast bar on top of the status bars
    hideBlizzard = true,     -- fade out the game's own cast bar
    -- castX, castY, castWidth, castHeight: its centre from the screen's and
    -- its size, set the first time from where the stack would put it
    castBg       = 100,      -- background (solid black) opacity, %
    castShow     = "always",  -- always | casting (only while a cast is up)
    castStyle    = "castbar", -- its frame: castbar | swing (the swing timers') | dialog | tooltip
    swingShow    = "game",   -- swing timers and range strip: "game" (the game's setting) or "enemy"
    castTextX    = 0,        -- the name and time, nudged inside the bar
    castTextY    = 0,
    bar1TextX    = 0,        -- the status bars' text, nudged from the game's place
    bar1TextY    = 0,
    bar2TextX    = 0,
    bar2TextY    = 0,
    strata       = "game",   -- the stack's layer: "game" (the game's own) or a strata
    alwaysText1  = true,     -- status bar 1 text always shown
    alwaysText2  = true,     -- status bar 2 text always shown
    castFont     = CopyTable(FONT_DEFAULT),
    bar1Font     = CopyTable(FONT_DEFAULT),
    bar2Font     = CopyTable(FONT_DEFAULT),
    swingWidth   = 0,        -- swing timers' width; 0: the game's
    swingTimeX   = 0,        -- their time text, nudged from the game's place
    swingTimeY   = 0,
    swingTimeSize = 0,       -- its font size; 0: the game's
    swingLabelX  = 0,        -- their label ("Ranged"), the same way
    swingLabelY  = 0,
    swingLabelSize = 0,
}

local CONTAINERS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local INSET_L, INSET_B, INSET_R, INSET_T = 1, 2, 2, 1   -- a status bar inside its container (XpieuiTweaks.lua)
local DEFAULT_GAP = 2

local function DB() return XpieUIDB and XpieUIDB.barStack end

local function HasAtlas(name)
    return name and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function HexToRGB(hex)
    if addon.HexToRGB then return addon.HexToRGB(hex) end
    hex = type(hex) == "string" and hex:match("^#?(%x%x%x%x%x%x)$")
    if not hex then return 1, 1, 1 end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- A font string at a setting's size, colour and opacity.
local function StyleFont(fs, cfg)
    if not (fs and cfg) then return end
    local file, size, flags = fs:GetFont()
    if file and cfg.size and math.abs((size or 0) - cfg.size) > 0.05 then
        fs:SetFont(file, cfg.size, flags or "")
    end
    local r, g, b = HexToRGB(cfg.color)
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs.xpieAlpha = (cfg.opacity or 100) / 100
    fs.xpieStyling = true
    fs:SetAlpha(fs.xpieAlpha)
    fs.xpieStyling = nil
end

-- ---------------------------------------------------------------------------
-- Art in three pieces: an atlas's two ends at their own shape (cap: the end's
-- width in the art's pixels, drawn at the region's height) and the middle
-- stretched between them.
-- ---------------------------------------------------------------------------
local function NewPieces(parent, layer, sublevel)
    local p = {}
    for _, key in ipairs({ "left", "mid", "right" }) do p[key] = parent:CreateTexture(nil, layer, nil, sublevel) end
    return p
end

local function Cut(tex, info, from, to)
    tex:SetTexture(info.file or info.filename)
    local l, r = info.leftTexCoord or 0, info.rightTexCoord or 1
    tex:SetTexCoord(l + (r - l) * from, l + (r - l) * to, info.topTexCoord or 0, info.bottomTexCoord or 1)
end

local function LayoutPieces(p, rel, atlas, cap, height)
    local info = atlas and C_Texture.GetAtlasInfo(atlas)
    local file = info and (info.file or info.filename)
    for _, key in ipairs({ "left", "mid", "right" }) do p[key]:ClearAllPoints() end
    if not (file and (info.width or 0) > 0 and (info.height or 0) > 0) then
        p.left:Hide(); p.right:Hide()
        if atlas then p.mid:SetAtlas(atlas) end
        p.mid:SetAllPoints(rel)
        p.mid:SetShown(atlas ~= nil)
        return
    end
    local cut = math.min(0.45, cap / info.width)
    local capUI = cap * (height and height > 0 and height / info.height or 1)
    Cut(p.left, info, 0, cut)
    Cut(p.mid, info, cut, 1 - cut)
    Cut(p.right, info, 1 - cut, 1)
    p.left:SetPoint("TOPLEFT", rel, "TOPLEFT")
    p.left:SetPoint("BOTTOMLEFT", rel, "BOTTOMLEFT")
    p.left:SetWidth(capUI)
    p.right:SetPoint("TOPRIGHT", rel, "TOPRIGHT")
    p.right:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT")
    p.right:SetWidth(capUI)
    p.mid:SetPoint("TOPLEFT", p.left, "TOPRIGHT")
    p.mid:SetPoint("BOTTOMRIGHT", p.right, "BOTTOMLEFT")
    p.left:Show(); p.mid:Show(); p.right:Show()
end

-- ---------------------------------------------------------------------------
-- Cast bar art: taken from the game's own cast bar where it has it.
-- ---------------------------------------------------------------------------
local function NativeCastBar() return _G.PlayerCastingBarFrame or _G.CastingBarFrame end

local function NativeAtlas(key, fallback)
    local native = NativeCastBar()
    local region = native and native[key]
    local atlas = region and region.GetAtlas and region:GetAtlas()
    if HasAtlas(atlas) then return atlas end
    return HasAtlas(fallback) and fallback or nil
end

local FILL = {   -- cast type -> fill atlas (CastingBarTypeInfo when the game has it)
    standard = "ui-castingbar-filling-standard",
    channel = "ui-castingbar-filling-channel",
    uninterruptable = "ui-castingbar-uninterruptable",
    interrupted = "ui-castingbar-interrupted",
    full = "ui-castingbar-full-standard",
}
local FALLBACK_COLOR = {
    standard = { 1, 0.7, 0 }, channel = { 0, 1, 0 }, uninterruptable = { 0.7, 0.7, 0.7 },
    interrupted = { 1, 0, 0 }, full = { 0, 1, 0 },
}

local function FillAtlas(kind)
    local info = _G.CastingBarTypeInfo and _G.CastingBarTypeInfo[kind]
    local atlas = info and info.filling
    if kind == "full" and _G.CastingBarTypeInfo and _G.CastingBarTypeInfo.standard then
        atlas = _G.CastingBarTypeInfo.standard.full
    end
    if HasAtlas(atlas) then return atlas end
    return HasAtlas(FILL[kind]) and FILL[kind] or nil
end

-- ---------------------------------------------------------------------------
-- The cast bar
-- ---------------------------------------------------------------------------
local bar               -- our frame
local cast = { state = "idle" }   -- idle | cast | channel | done | failed
local HOLD = 0.6        -- s the finished or failed bar stays before going idle

local function SetFill(kind)
    local atlas = FillAtlas(kind)
    local ok = atlas and pcall(bar.status.SetStatusBarTexture, bar.status, atlas)
    if not ok then
        bar.status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        local c = FALLBACK_COLOR[kind] or FALLBACK_COLOR.standard
        bar.status:SetStatusBarColor(c[1], c[2], c[3])
    else
        bar.status:SetStatusBarColor(1, 1, 1)
    end
end

-- Show "casting": the bar only while a cast is up (and its finished or
-- failed hold). Faded by alpha, not hidden: hidden, its OnUpdate (the
-- fill and the hold's end) would stop.
local function ShowFor(state)
    local db = DB()
    bar:SetAlpha((db and db.castShow == "casting" and state == "idle") and 0 or 1)
end

local function Idle()
    cast.state = "idle"
    bar.status:Hide()
    bar.spark:Hide()
    bar.name:SetText("")
    bar.time:SetText("")
    ShowFor("idle")
end

local function CastInfo()
    local name, _, _, startMS, endMS, _, _, notInterruptible = UnitCastingInfo("player")
    if name then return name, startMS / 1000, endMS / 1000, false, notInterruptible end
    local cname, _, _, cstart, cend, _, cNotInterruptible = UnitChannelInfo("player")
    if cname then return cname, cstart / 1000, cend / 1000, true, cNotInterruptible end
end

local function StartCast()
    local name, startTime, endTime, channel, notInterruptible = CastInfo()
    if not name then return end
    cast.state = channel and "channel" or "cast"
    cast.start, cast.finish = startTime, endTime
    SetFill(notInterruptible and "uninterruptable" or (channel and "channel" or "standard"))
    bar.status:SetMinMaxValues(0, math.max(0.001, endTime - startTime))
    bar.name:SetText(name)
    bar.status:Show()
    bar.spark:Show()
    ShowFor(cast.state)
end

local function EndCast(failed, text)
    if cast.state == "idle" then return end
    if failed then
        SetFill("interrupted")
        bar.name:SetText(text or (failed == "failed" and FAILED or INTERRUPTED) or "Interrupted")
        cast.state = "failed"
    else
        SetFill("full")
        cast.state = "done"
    end
    local _, max = bar.status:GetMinMaxValues()
    bar.status:SetValue(max)
    bar.spark:Hide()
    bar.time:SetText("")
    cast.until_ = GetTime() + HOLD
end

local function OnUpdate()
    if cast.state == "idle" then return end
    local now = GetTime()
    if cast.state == "done" or cast.state == "failed" then
        if now >= (cast.until_ or 0) then Idle() end
        return
    end
    local total = math.max(0.001, cast.finish - cast.start)
    local left = math.max(0, cast.finish - now)
    local value = cast.state == "channel" and left or (total - left)
    bar.status:SetValue(value)
    bar.time:SetFormattedText("%.1f", left)
    local w = bar.status:GetWidth() or 0
    bar.spark:ClearAllPoints()
    bar.spark:SetPoint("CENTER", bar.status, "LEFT", w * value / total, 0)
    if left <= 0 and cast.state == "cast" then EndCast() end
end

local EVENTS = {
    UNIT_SPELLCAST_START = StartCast,
    UNIT_SPELLCAST_CHANNEL_START = StartCast,
    UNIT_SPELLCAST_DELAYED = StartCast,
    UNIT_SPELLCAST_CHANNEL_UPDATE = StartCast,
    UNIT_SPELLCAST_STOP = function() if cast.state == "cast" then EndCast() end end,
    UNIT_SPELLCAST_CHANNEL_STOP = function() if cast.state == "channel" then EndCast() end end,
    UNIT_SPELLCAST_FAILED = function() if cast.state == "cast" then EndCast("failed") end end,
    UNIT_SPELLCAST_INTERRUPTED = function() if cast.state == "cast" or cast.state == "channel" then EndCast("interrupted") end end,
}

local CAST_CAP = 12      -- the cast bar frame art's ends, kept unstretched (art pixels)

local function MakeBar()
    bar = CreateFrame("Frame", "XpieUICastBar", UIParent)
    bar:EnableMouse(false)
    bar.inner = CreateFrame("Frame", nil, bar)
    bar.inner:SetPoint("TOPLEFT", bar, "TOPLEFT", INSET_L, -INSET_T)
    bar.inner:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -INSET_R, INSET_B)
    bar.background = bar.inner:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints(bar.inner)
    bar.bgArt = NewPieces(bar.inner, "BACKGROUND", 1)     -- the swing timer style's background
    bar.bodies = {}                                       -- dialog / tooltip frames, by style
    bar.status = CreateFrame("StatusBar", nil, bar.inner)
    bar.status:SetAllPoints(bar.inner)
    bar.status:SetMinMaxValues(0, 1)
    bar.status:SetFrameLevel(bar.inner:GetFrameLevel() + 1)
    bar.over = CreateFrame("Frame", nil, bar.inner)
    bar.over:SetAllPoints(bar.inner)
    bar.over:SetFrameLevel(bar.inner:GetFrameLevel() + 2)
    bar.border = NewPieces(bar.over, "ARTWORK")
    bar.spark = bar.over:CreateTexture(nil, "OVERLAY")
    bar.name = bar.over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)
    bar.time = bar.over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.time:SetJustifyH("RIGHT")
    bar:SetScript("OnUpdate", OnUpdate)
    bar:SetScript("OnEvent", function(_, event, unit)
        if unit ~= "player" then return end
        local fn = EVENTS[event]
        if fn then fn() end
    end)
    for event in pairs(EVENTS) do pcall(bar.RegisterUnitEvent, bar, event, "player") end
    bar.inner:SetScript("OnSizeChanged", function() addon:SafeCall(addon.LayoutCastBarArt, addon) end)
    Idle()
end

-- ---------------------------------------------------------------------------
-- Frame styles. castbar: the game's cast bar frame; swing: the swing timers'
-- frame and background (the range strip's art), both in three pieces so
-- their ends keep their shape at any size; dialog, tooltip: a thin border
-- of that look around the bar, made for a bar's height (the panels' own
-- dialog border is 32 px and would overlap itself).
-- ---------------------------------------------------------------------------
local SWING_FRAME, SWING_BG, SWING_CAP = "ui-swingtimerbar-frame", "ui-swingtimerbar-background", 8

local BODY_BUILD = {}

function BODY_BUILD.dialog(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 12 })
    f.outset = 4
    return f
end

function BODY_BUILD.tooltip(parent)
    local f = addon.CreateArtBody and addon:CreateArtBody("tooltip", parent)
    if not f then return nil end
    -- the border only: the bar's own background shows through
    if f.SetCenterColor then f:SetCenterColor(0, 0, 0, 0) end
    f.outset = 3
    return f
end

local function StyleBody(style)
    for key, body in pairs(bar.bodies) do
        if body and key ~= style then body:Hide() end
    end
    if not BODY_BUILD[style] then return false end
    if bar.bodies[style] == nil then
        local ok, body = pcall(BODY_BUILD[style], bar)
        bar.bodies[style] = ok and body or false
    end
    local body = bar.bodies[style]
    if not body then return false end
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", bar.inner, "TOPLEFT", -body.outset, body.outset)
    body:SetPoint("BOTTOMRIGHT", bar.inner, "BOTTOMRIGHT", body.outset, -body.outset)
    -- over the fill (as the cast bar's own frame art), under the text
    body:SetFrameLevel(bar.inner:GetFrameLevel() + 2)
    bar.over:SetFrameLevel(bar.inner:GetFrameLevel() + 3)
    body:Show()
    return true
end

local function HidePieces(p) for _, key in ipairs({ "left", "mid", "right" }) do p[key]:Hide() end end

function addon:LayoutCastBarArt()
    if not bar then return end
    local db = DB()
    local h = math.max(1, bar.inner:GetHeight() or 1)
    local style = db.castStyle or "castbar"
    if style == "swing" and not (HasAtlas(SWING_FRAME) and HasAtlas(SWING_BG)) then style = "castbar" end
    local bgAlpha = (db.castBg or 100) / 100

    if style == "swing" then
        StyleBody(nil)
        bar.background:SetColorTexture(0, 0, 0, 0)
        LayoutPieces(bar.bgArt, bar.inner, SWING_BG, SWING_CAP, h)
        for _, key in ipairs({ "left", "mid", "right" }) do bar.bgArt[key]:SetAlpha(bgAlpha) end
        LayoutPieces(bar.border, bar.inner, SWING_FRAME, SWING_CAP, h)
    elseif style == "castbar" or not StyleBody(style) then
        StyleBody(nil)
        HidePieces(bar.bgArt)
        bar.background:SetColorTexture(0, 0, 0, bgAlpha)
        LayoutPieces(bar.border, bar.inner, NativeAtlas("Border", "ui-castingbar-frame"), CAST_CAP, h)
    else
        HidePieces(bar.bgArt)
        HidePieces(bar.border)
        bar.background:SetColorTexture(0, 0, 0, bgAlpha)
    end
    local spark = NativeAtlas("Spark", "ui-castingbar-pip")
    if spark then bar.spark:SetAtlas(spark) else bar.spark:SetColorTexture(1, 1, 1, 0.8) end
    bar.spark:SetSize(math.max(2, h * 4 / 15), h + 6)
    -- the name at the left, the time at the right, both nudged together
    local x, y = db.castTextX or 0, db.castTextY or 0
    bar.time:ClearAllPoints()
    bar.time:SetPoint("RIGHT", bar.inner, "RIGHT", -6 + x, y)
    bar.name:ClearAllPoints()
    bar.name:SetPoint("LEFT", bar.inner, "LEFT", 6 + x, y)
    bar.name:SetPoint("RIGHT", bar.time, "LEFT", -6, 0)
end

-- Where the stack would put it the first time: above the upper shown status
-- bar, its size, the gap between the two bars (or 2) above it. Stored as its
-- own centre and size from then on.
local function Containers()
    local shown = {}
    for _, name in ipairs(CONTAINERS) do
        local c = _G[name]
        if c and c:IsShown() and c:GetTop() then shown[#shown + 1] = c end
    end
    table.sort(shown, function(a, b) return a:GetTop() > b:GetTop() end)
    return shown
end

local function SeedCastPlace(db)
    local stack = Containers()
    local top = stack[1]
    local ux, uy = UIParent:GetCenter()
    if not (top and ux) then
        db.castX, db.castY, db.castWidth, db.castHeight = db.castX or 0, db.castY or -400,
            db.castWidth or 600, db.castHeight or 17
        return
    end
    local r = top:GetEffectiveScale() / UIParent:GetEffectiveScale()   -- its units in UIParent's
    local gap = DEFAULT_GAP * r
    if stack[2] then gap = math.max(0, (stack[1]:GetBottom() - stack[2]:GetTop()) * r) end
    local cx = top:GetCenter() * r
    local w, h = top:GetWidth() * r, top:GetHeight() * r
    local bottom = top:GetTop() * r + gap
    db.castX = math.floor(cx - ux + 0.5)
    db.castY = math.floor(bottom + h / 2 - uy + 0.5)
    db.castWidth = math.floor(w + 0.5)
    db.castHeight = math.floor(h + 0.5)
end

local function PlaceBar()
    local db = DB()
    if not (db.castX and db.castY and db.castWidth and db.castHeight) or db.castHeight <= 0 then
        SeedCastPlace(db)
    end
    bar:SetScale(1)
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", UIParent, "CENTER", db.castX, db.castY)
    bar:SetSize(math.max(8, db.castWidth), math.max(4, db.castHeight))
end

function addon:ResetCastBarPlace()
    local db = DB()
    db.castX, db.castY, db.castWidth, db.castHeight = nil, nil, nil, nil
end


-- ---------------------------------------------------------------------------
-- Blizzard's cast bar: faded out while ours is on (its own fades and shows
-- can't bring it back), never hidden.
-- ---------------------------------------------------------------------------
local nativeHooked = false
local function HideNative()
    local db = DB()
    return db and db.castBar and db.hideBlizzard
end

local function FadeNative()
    local native = NativeCastBar()
    if not native then return end
    if not nativeHooked then
        nativeHooked = true
        local guard = false
        local function Keep(self)
            if guard or not HideNative() or self:GetAlpha() == 0 then return end
            guard = true
            self:SetAlpha(0)
            guard = false
        end
        hooksecurefunc(native, "SetAlpha", Keep)
        native:HookScript("OnShow", Keep)
        native:HookScript("OnUpdate", Keep)
    end
    native:SetAlpha(HideNative() and 0 or 1)
end

-- ---------------------------------------------------------------------------
-- Status bar text: every bar a container can show (XP, reputation, honor...).
-- ---------------------------------------------------------------------------
local hookedText = {}

local function FindText(child)
    local t = child.OverlayFrame and child.OverlayFrame.Text or child.Text
    if t and t.GetObjectType and t:GetObjectType() == "FontString" then return t end
    local function Search(frame, depth)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "FontString" then return region end
        end
        if depth < 2 then
            for _, sub in ipairs({ frame:GetChildren() }) do
                local found = Search(sub, depth + 1)
                if found then return found end
            end
        end
    end
    return Search(child, 0)
end

local function KeepText(text, i)
    if hookedText[text] then return end
    hookedText[text] = true
    local function Show(self)
        local db = DB()
        if db and db["alwaysText" .. i] and not self:IsShown() then self:Show() end
    end
    hooksecurefunc(text, "Hide", Show)
    hooksecurefunc(text, "SetShown", function(self, shown) if not shown then Show(self) end end)
    hooksecurefunc(text, "SetAlpha", function(self)
        if self.xpieStyling or not self.xpieAlpha then return end
        if math.abs(self:GetAlpha() - self.xpieAlpha) > 0.01 then
            self.xpieStyling = true
            self:SetAlpha(self.xpieAlpha)
            self.xpieStyling = nil
        end
    end)
end

-- The text nudged from the game's own anchor (kept the first time) by x, y.
local function NudgeText(text, x, y)
    if not text.xpieAnchor then
        text.xpieAnchor = {}
        for n = 1, text:GetNumPoints() do text.xpieAnchor[n] = { text:GetPoint(n) } end
    end
    if #text.xpieAnchor == 0 then return end
    text:ClearAllPoints()
    for _, p in ipairs(text.xpieAnchor) do
        text:SetPoint(p[1], p[2], p[3], (p[4] or 0) + x, (p[5] or 0) + y)
    end
end

local function ApplyTexts()
    local db = DB()
    for i, name in ipairs(CONTAINERS) do
        local c = _G[name]
        if c then
            for _, child in ipairs({ c:GetChildren() }) do
                if child.StatusBar then
                    local text = FindText(child)
                    if text then
                        KeepText(text, i)
                        StyleFont(text, db["bar" .. i .. "Font"])
                        NudgeText(text, db["bar" .. i .. "TextX"] or 0, db["bar" .. i .. "TextY"] or 0)
                        if db["alwaysText" .. i] then text:Show() end
                    end
                end
            end
        end
    end
end

-- The stack's layer: both status bars and the cast bar at one strata (the
-- game's own kept, to put back).
local gameStrata = {}
local function ApplyStrata()
    local db = DB()
    local want = db.strata ~= "game" and db.strata or nil
    for _, name in ipairs(CONTAINERS) do
        local c = _G[name]
        if c then
            if want then
                if not gameStrata[c] then gameStrata[c] = c:GetFrameStrata() end
                if c:GetFrameStrata() ~= want then c:SetFrameStrata(want) end
            elseif gameStrata[c] then
                c:SetFrameStrata(gameStrata[c])
                gameStrata[c] = nil
            end
        end
    end
    if bar then
        local first = _G[CONTAINERS[1]]
        bar:SetFrameStrata(want or (first and first:GetFrameStrata()) or "MEDIUM")
        bar:SetFrameLevel(first and first:GetFrameLevel() + 5 or 10)
    end
end

-- ---------------------------------------------------------------------------
-- Swing timers (WoW Forever's own: SwingTimerMainHandFrame,
-- SwingTimerRangedFrame, and the off hand's for dual wielding, whatever the
-- client calls it: every global frame named SwingTimer...Frame is taken,
-- looked for once after login): their width and the time text's place. Tweaks
-- Forever's range strip docks under them and follows their width.
-- The frame is widened, and so is anything in it that spans its width but
-- holds a width of its own instead of both edges. The time text is the
-- font string holding a number ("0.0"), or keyed "time"; nudged from the
-- game's anchor, kept while the game re-anchors it.
-- ---------------------------------------------------------------------------
local TIMERS = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }
local timersFound = false

-- Adds every other global swing timer frame (the off hand's under another
-- name) to TIMERS; once, after login, when the game has made its frames.
local function FindTimers()
    if timersFound or not addon.ready then return end
    timersFound = true
    local known = {}
    for _, name in ipairs(TIMERS) do known[name] = true end
    local found = {}
    pcall(function()
        for key, value in pairs(_G) do
            if type(key) == "string" and not known[key] and key:match("^SwingTimer%w*Frame$")
                and type(value) == "table" and type(value.GetObjectType) == "function" then
                found[#found + 1] = key
            end
        end
    end)
    table.sort(found)
    for _, name in ipairs(found) do TIMERS[#TIMERS + 1] = name end
end

local swingApplying = false
local swingOrig = {}        -- [frame or region] = the game's width
local timeTexts = {}        -- [timer] = its time font string

local function SwingParts(timer, fn)
    local function Walk(frame, depth)
        for _, region in ipairs({ frame:GetRegions() }) do fn(region, frame) end
        for _, child in ipairs({ frame:GetChildren() }) do
            fn(child, frame)
            if depth < 2 then Walk(child, depth + 1) end
        end
    end
    Walk(timer, 0)
end

local function FindTimeText(timer)
    if timeTexts[timer] then return timeTexts[timer] end
    local found
    SwingParts(timer, function(obj, owner)
        if found or obj:GetObjectType() ~= "FontString" then return end
        for key, value in pairs(owner) do
            if value == obj and type(key) == "string" and key:lower():find("time", 1, true) then found = obj; return end
        end
        local text = obj:GetText()
        if text and tonumber((text:gsub("s$", ""))) then found = obj end
    end)
    timeTexts[timer] = found
    return found
end

local function SwingWidth(timer)
    local db = DB()
    local want = db.swingWidth or 0
    if want <= 0 and not timer.xpieSized then return end   -- the game's width, untouched
    if not swingOrig[timer] then swingOrig[timer] = timer:GetWidth() end
    local base = swingOrig[timer]
    if not base or base <= 0 then return end
    local width = want > 0 and want or base
    timer.xpieSized = want > 0 or nil
    swingApplying = true
    if math.abs(timer:GetWidth() - width) > 0.01 then timer:SetWidth(width) end
    -- parts holding the full width themselves (not anchored at both edges)
    SwingParts(timer, function(obj)
        if obj:GetObjectType() == "FontString" or not obj.GetNumPoints or obj:GetNumPoints() > 1 then return end
        if not swingOrig[obj] then
            local w = obj:GetWidth() or 0
            swingOrig[obj] = (w >= base - 24 and w <= base + 4) and w or false
        end
        local w = swingOrig[obj]
        if w then obj:SetWidth(math.max(1, w + width - base)) end
    end)
    swingApplying = false
    if not timer.xpieSized then         -- put back: forget the widths, the game's may change
        swingOrig[timer] = nil
        SwingParts(timer, function(obj) swingOrig[obj] = nil end)
    end
end

-- The timer's label ("Ranged", "Main Hand"): its other font string, keyed
-- "label" or "name", or the one holding words rather than a number.
local labelTexts = {}
local function FindLabelText(timer)
    if labelTexts[timer] then return labelTexts[timer] end
    local time = FindTimeText(timer)
    local keyed, worded, other
    SwingParts(timer, function(obj, owner)
        if obj == time or obj:GetObjectType() ~= "FontString" then return end
        for key, value in pairs(owner) do
            if value == obj and type(key) == "string" and not keyed then
                -- TypeLabel on Forever; its timers also hold an empty "Label"
                local k = key:lower()
                local text = obj:GetText()
                if k == "typelabel" or ((k:find("label", 1, true) or k:find("name", 1, true)) and text and text ~= "") then
                    keyed = obj
                end
            end
        end
        local text = obj:GetText()
        if not worded and text and text ~= "" and not tonumber((text:gsub("s$", ""))) then worded = obj end
        other = other or obj
    end)
    labelTexts[timer] = keyed or worded or other
    return labelTexts[timer]
end

-- One of a timer's texts nudged from the game's anchor (kept while the game
-- re-anchors it) and sized; prefix of its setting keys: "swingTime", "swingLabel".
local function SwingText(text, prefix)
    if not text then return end
    local db = DB()
    local function Nudge(self)
        swingApplying = true
        NudgeText(self, DB()[prefix .. "X"] or 0, DB()[prefix .. "Y"] or 0)
        swingApplying = false
    end
    if not text.xpieSwingHooked then
        text.xpieSwingHooked = true
        hooksecurefunc(text, "SetPoint", function(self)
            if swingApplying then return end
            self.xpieAnchor = nil          -- the game's new anchor, offset again
            C_Timer.After(0, function()
                if not self.xpieAnchor then Nudge(self) end
            end)
        end)
    end
    Nudge(text)
    local file, size, flags = text:GetFont()
    if file then
        if not text.xpieGameSize then text.xpieGameSize = size end
        local want = (db[prefix .. "Size"] or 0) > 0 and db[prefix .. "Size"] or text.xpieGameSize
        if want and math.abs((size or 0) - want) > 0.05 then text:SetFont(file, want, flags or "") end
    end
end

local swingHooked = {}
local function ApplySwingTimers()
    FindTimers()
    for _, name in ipairs(TIMERS) do
        local timer = _G[name]
        if timer then
            if not swingHooked[timer] then
                swingHooked[timer] = true
                local function Again()
                    if swingApplying then return end
                    C_Timer.After(0, function() addon:SafeCall(ApplySwingTimers) end)
                end
                hooksecurefunc(timer, "SetWidth", Again)
                hooksecurefunc(timer, "SetSize", Again)
                timer:HookScript("OnShow", Again)
            end
            SwingWidth(timer)
            SwingText(FindTimeText(timer), "swingTime")
            SwingText(FindLabelText(timer), "swingLabel")
        end
    end
end

-- ---------------------------------------------------------------------------
-- Swing timers' visibility: "enemy" shows them (and the range strip, in the
-- Forever Addons module) only with a living attackable target. Faded by
-- alpha, never hidden: they're Edit Mode frames. On top of the game's own
-- setting, which still hides them when it would.
-- ---------------------------------------------------------------------------
local function EnemyTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target")
end

function addon:SwingTimersWanted()
    local db = DB()
    return not (db and db.swingShow == "enemy") or EnemyTarget() and true or false
end

local swingListeners = {}
-- fn() runs whenever SwingTimersWanted may have changed (the range strip).
function addon:OnSwingVisibility(fn) swingListeners[#swingListeners + 1] = fn end

local fadedByUs = {}        -- [timer] = true while we hold it at alpha 0
local alphaGuard = false
local alphaHooked = {}

local function ApplySwingVisibility()
    local want = addon:SwingTimersWanted()
    for _, name in ipairs(TIMERS) do
        local timer = _G[name]
        if timer then
            if not alphaHooked[timer] then
                alphaHooked[timer] = true
                hooksecurefunc(timer, "SetAlpha", function(self)
                    if alphaGuard or not fadedByUs[self] then return end
                    alphaGuard = true
                    self:SetAlpha(0)
                    alphaGuard = false
                end)
            end
            alphaGuard = true
            if not want then
                fadedByUs[timer] = true
                timer:SetAlpha(0)
            elseif fadedByUs[timer] then
                fadedByUs[timer] = nil
                timer:SetAlpha(1)
            end
            alphaGuard = false
        end
    end
    for _, fn in ipairs(swingListeners) do addon:SafeCall(fn) end
end

local targetWatch = CreateFrame("Frame")
targetWatch:RegisterEvent("PLAYER_TARGET_CHANGED")
targetWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(targetWatch.RegisterUnitEvent, targetWatch, "UNIT_FLAGS", "target")
pcall(targetWatch.RegisterUnitEvent, targetWatch, "UNIT_FACTION", "target")
pcall(targetWatch.RegisterUnitEvent, targetWatch, "UNIT_HEALTH", "target")
local lastWanted
targetWatch:SetScript("OnEvent", function(_, event)
    if not addon.ready then return end
    local want = addon:SwingTimersWanted()
    -- health changes often: only act when the answer changes
    if event == "UNIT_HEALTH" and want == lastWanted then return end
    lastWanted = want
    addon:SafeCall(ApplySwingVisibility)
end)

-- ---------------------------------------------------------------------------
function addon:ApplyBarStack()
    local db = DB()
    if not db then return end
    if db.alwaysText ~= nil then   -- one setting for both bars before per-bar text
        db.alwaysText1, db.alwaysText2, db.alwaysText = db.alwaysText, db.alwaysText, nil
    end
    if db.castBar then
        if not bar then MakeBar() end
        PlaceBar()
        self:LayoutCastBarArt()
        StyleFont(bar.name, db.castFont)
        StyleFont(bar.time, db.castFont)
        bar:Show()
        ShowFor(cast.state)
    elseif bar then
        bar:Hide()
    end
    FadeNative()
    ApplyStrata()
    ApplyTexts()
    addon:SafeCall(ApplySwingTimers)
    addon:SafeCall(ApplySwingVisibility)
end

-- The game sized or swapped its bars: dock and style again (next frame).
local pending = false
local function Reapply()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        addon:SafeCall(addon.ApplyBarStack, addon)
    end)
end

local hooked = false
function addon:HookBarStack()
    if hooked then return end
    hooked = true
    for _, name in ipairs(CONTAINERS) do
        local c = _G[name]
        if c then
            for _, method in ipairs({ "SetShownBar", "UpdateShownBarAll", "UpdateSystem", "UpdateSystemSetting",
                    "ResizeContainerBars", "OnEditModeExit" }) do
                if type(c[method]) == "function" then hooksecurefunc(c, method, Reapply) end
            end
            c:HookScript("OnSizeChanged", Reapply)
            c:HookScript("OnShow", Reapply)
            c:HookScript("OnHide", Reapply)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Settings: the Bar Stack tab on the General page. One column, a section per
-- bar from the top of the stack down (cast bar, XP, reputation), each in the
-- same order: size, position, then the rest.
-- ---------------------------------------------------------------------------
local SWATCHES = {
    { hex = "ffffff", name = "White" },
    { hex = "ffd100", name = "Gold" },
    { hex = "f5cc80", name = "Pale Gold (section headings)" },
    { hex = "cccccc", name = "Light Grey" },
    { hex = "808080", name = "Grey" },
}

local function Changed() addon:SettingsChanged() end

local function FontControls(page, key)
    local function Cfg() return DB()[key] end
    page:Slider({ label = "Font Size", icon = "INV_Misc_Book_09", min = 6, max = 24, step = 1, format = "%d",
        description = "The text's size.",
        get = function() return Cfg().size end,
        set = function(v) Cfg().size = v; Changed() end })
    page:ColorChoice({ label = "Font Colour", icon = "INV_Fabric_Silk_02", swatches = SWATCHES,
        description = "The text's colour: a swatch, or type a hex colour (rrggbb).",
        get = function() return Cfg().color end,
        set = function(v) Cfg().color = v; Changed() end })
    page:Slider({ label = "Font Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        description = "How solid the text is.",
        get = function() return Cfg().opacity end,
        set = function(v) Cfg().opacity = v; Changed() end })
end

local function Field(key, extra)
    local o = {
        get = function() return DB()[key] end,
        set = function(v) DB()[key] = v; Changed() end,
    }
    for k, v in pairs(extra) do o[k] = v end
    return o
end

local function TextOffset(page, xKey, yKey)
    page:Slider(Field(xKey, { label = "Text X Offset", icon = "Ability_Rogue_Sprint", min = -200, max = 200, step = 1, format = "%d",
        description = "Moves the text left or right. The arrows step 1." }))
    page:Slider(Field(yKey, { label = "Text Y Offset", icon = "Spell_Magic_FeatherFall", min = -40, max = 40, step = 1, format = "%d",
        description = "Moves the text up or down. The arrows step 1." }))
end

-- The screen's half-size, for X/Y and width ranges in the screen's units.
local function HalfScreen() return math.floor(UIParent:GetWidth() / 2), math.floor(UIParent:GetHeight() / 2) end

local function CastBarSection(page)
    page:Header("Cast Bar")
    page:Checkbox(Field("castBar", { label = "Cast Bar On The Stack", icon = "Spell_Holy_MagicalSentry",
        description = "Our own cast bar (shown always or only while casting, below; idle it's its background), filling with the game's cast bar art while you cast, the spell's name and time left inside the bar. It starts where the stack would put it, above the status bars at their size." }))
    page:Dropdown(Field("castShow", { label = "Show", icon = "Ability_Hunter_EagleEye",
        description = "Only While Casting: the bar appears as a cast or channel starts and goes once it ends (after showing a finished or interrupted cast for a moment). Always: shown all the time, its background when idle.",
        values = function() return {
            { key = "always", label = "Always" },
            { key = "casting", label = "Only While Casting" },
        } end }))
    page:Dropdown(Field("castStyle", { label = "Frame Style", icon = "INV_Fabric_Silk_02",
        description = "The bar's frame. Cast Bar and Swing Timer keep their end caps' shape at any width and height; Swing Timer matches the swing timers and range strip. Dialog and Tooltip draw a thin border of that look around the bar.",
        values = function() return {
            { key = "castbar", label = "Cast Bar" },
            { key = "swing", label = "Swing Timer" },
            { key = "dialog", label = "Dialog" },
            { key = "tooltip", label = "Tooltip" },
        } end }))
    -- size
    page:Slider(Field("castWidth", { label = "Width", icon = "Ability_Warrior_Charge", min = 20, max = 2000, step = 1, format = "%d px",
        range = function() local w = HalfScreen(); return 20, w * 2 end,
        description = "The bar's width in pixels. The arrows step 1." }))
    page:Slider(Field("castHeight", { label = "Height", icon = "Spell_Nature_Earthquake", min = 4, max = 60, step = 1, format = "%d px",
        description = "The bar's height in pixels. The status bars are 17 high unless you've changed them." }))
    -- position
    page:Slider(Field("castX", { label = "X", icon = "Ability_Rogue_Sprint", min = -1000, max = 1000, step = 1, format = "%d",
        range = function() local w = HalfScreen(); return -w, w end,
        description = "The bar's centre, left or right of the screen's centre. The arrows step 1." }))
    page:Slider(Field("castY", { label = "Y", icon = "Spell_Magic_FeatherFall", min = -1000, max = 1000, step = 1, format = "%d",
        range = function() local _, h = HalfScreen(); return -h, h end,
        description = "The bar's centre, above or below the screen's centre. The arrows step 1." }))
    page:Button("Back Above The Status Bars", function()
        addon:ResetCastBarPlace()
        Changed()
    end)
    -- the rest
    page:Slider(Field("castBg", { label = "Background Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        description = "The solid black background behind the bar." }))
    page:Checkbox(Field("hideBlizzard", { label = "Hide Blizzard's Cast Bar", icon = "Ability_Hunter_EagleEye",
        description = "Fades the game's own cast bar out while ours is on. Off: both show." }))
    TextOffset(page, "castTextX", "castTextY")
    FontControls(page, "castFont")
end

-- Status bar i (Edit Mode's Status Bar 1 or 2; its size and place are kept
-- with the other tweaks, XpieuiTweaks.lua).
local function StatusBarSection(page, i, title)
    local function Bar() return XpieUIDB.tweaks.statusBars[i] end
    local function Ratio()   -- the screen's units in the bar's
        local c = _G[CONTAINERS[i]]
        local mine = c and c:GetEffectiveScale() or 0
        return mine > 0 and UIParent:GetEffectiveScale() / mine or 1
    end
    page:Header(title)
    -- size
    page:Checkbox({
        label = "Custom Size", icon = "Trade_Engineering",
        description = "This bar at the width and height below, with the game's own art. Off: Edit Mode's size.",
        get = function() return Bar().custom end,
        set = function(value)
            if value and not Bar().widthPx then Bar().widthPx = addon:GetStatusBarWidth(i) end
            Bar().custom = value and true or false
            Changed()
        end,
    })
    page:Slider({
        label = "Width", icon = "Ability_Warrior_Charge", min = 20, max = 2000, step = 1, format = "%d px",
        range = function() return 20, math.floor(UIParent:GetWidth() * Ratio()) end,
        description = "The bar's width in pixels; the arrows step 1. Under half the full bar it has 10 segments instead of 20. Used while Custom Size is on.",
        get = function() return addon:GetStatusBarWidth(i) end,
        set = function(value) Bar().widthPx = value; Changed() end,
    })
    page:Slider({
        label = "Height", icon = "Spell_Nature_Earthquake", min = 4, max = 40, step = 1, format = "%d px",
        description = "The game's bars are 17 high. Used while Custom Size is on.",
        get = function() return select(2, addon:GetStatusBarSize(i)) end,
        set = function(value) Bar().height = value; Changed() end,
    })
    -- position
    page:Checkbox({
        label = "Custom Position", icon = "Ability_Rogue_Sprint",
        description = "This bar placed by its own X and Y from the screen's centre, 1 pixel at a time, instead of by Edit Mode (which can't drag it while this is on). Starts where the bar is now. Off: back to Edit Mode's place.",
        get = function() return Bar().pos end,
        set = function(value)
            if value and not (Bar().posAnchor == "center" and Bar().x and Bar().y) then
                Bar().x, Bar().y = addon:GetStatusBarPosition(i)
                Bar().posAnchor = "center"
            end
            Bar().pos = value and true or false
            Changed()
        end,
    })
    local function SetXY(x, y)
        local cx, cy = addon:GetStatusBarPosition(i)
        Bar().x, Bar().y, Bar().posAnchor = x or cx, y or cy, "center"
        Changed()
    end
    page:Slider({
        label = "X", icon = "Ability_Rogue_Sprint", min = -1000, max = 1000, step = 1, format = "%d",
        range = function() local w = addon:GetStatusBarRange(i); return -w, w end,
        description = "The bar's centre, left or right of the screen's centre. The arrows step 1. Used while Custom Position is on.",
        get = function() return (addon:GetStatusBarPosition(i)) end,
        set = function(value) SetXY(value, nil) end,
    })
    page:Slider({
        label = "Y", icon = "Spell_Magic_FeatherFall", min = -1000, max = 1000, step = 1, format = "%d",
        range = function() local _, h = addon:GetStatusBarRange(i); return -h, h end,
        description = "The bar's centre, above or below the screen's centre. The arrows step 1. Used while Custom Position is on.",
        get = function() return select(2, addon:GetStatusBarPosition(i)) end,
        set = function(value) SetXY(nil, value) end,
    })
    -- the rest
    page:Checkbox(Field("alwaysText" .. i, { label = "Always Show Text", icon = "INV_Misc_Note_01",
        description = "This bar's text shown all the time, not only under the mouse." }))
    TextOffset(page, "bar" .. i .. "TextX", "bar" .. i .. "TextY")
    FontControls(page, "bar" .. i .. "Font")
end

-- Forever's swing timers (Main Hand, Off Hand, Ranged): all take these.
local function SwingTimerSection(page)
    page:Header("Swing Timers")
    page:Note("The game's swing timers (Main Hand, Off Hand when dual wielding, and Ranged). Tweaks Forever's range strip docks under them and follows their width. Move them in Edit Mode.")
    page:Dropdown(Field("swingShow", { label = "Show", icon = "Ability_Hunter_SniperShot",
        description = "With An Enemy Targeted: the swing timers and the range strip appear only while you target a living enemy you can attack. The game's own swing timer setting still applies on top, so set it to always show for targeting alone to bring them up.",
        values = function() return {
            { key = "game", label = "The Game's Setting" },
            { key = "enemy", label = "With An Enemy Targeted" },
        } end }))
    page:Slider(Field("swingWidth", { label = "Width", icon = "Ability_Warrior_Charge", min = 0, max = 2000, step = 1, format = "%d px",
        range = function() local w = HalfScreen(); return 0, w * 2 end,
        description = "Every swing timer's width in pixels; the arrows step 1. 0: the game's width." }))
    page:Slider(Field("swingTimeX", { label = "Time X Offset", icon = "Ability_Rogue_Sprint", min = -400, max = 400, step = 1, format = "%d",
        description = "Moves the time (\"0.0\") left or right from the game's place. The arrows step 1." }))
    page:Slider(Field("swingTimeY", { label = "Time Y Offset", icon = "Spell_Magic_FeatherFall", min = -60, max = 60, step = 1, format = "%d",
        description = "Moves the time up or down from the game's place. The arrows step 1." }))
    page:Slider(Field("swingTimeSize", { label = "Time Font Size", icon = "INV_Misc_Book_09", min = 0, max = 24, step = 1, format = "%d",
        description = "The time's size. 0: the game's." }))
    page:Slider(Field("swingLabelX", { label = "Label X Offset", icon = "Ability_Rogue_Sprint", min = -400, max = 400, step = 1, format = "%d",
        description = "Moves the label (\"Ranged\", \"Main Hand\") left or right from the game's place. The arrows step 1." }))
    page:Slider(Field("swingLabelY", { label = "Label Y Offset", icon = "Spell_Magic_FeatherFall", min = -60, max = 60, step = 1, format = "%d",
        description = "Moves the label up or down from the game's place. The arrows step 1." }))
    page:Slider(Field("swingLabelSize", { label = "Label Font Size", icon = "INV_Misc_Book_09", min = 0, max = 24, step = 1, format = "%d",
        description = "The label's size. 0: the game's." }))
end

local LAYERS = {
    { key = "game", label = "The Game's" },
    { key = "LOW", label = "Low" },
    { key = "MEDIUM", label = "Medium" },
    { key = "HIGH", label = "High" },
    { key = "DIALOG", label = "Dialog" },
}

function addon:BuildBarStackTab(page)
    page:Tab("Bar Stack", { columns = 1 })
    page:Note("The bars in the middle of the screen, top to bottom: our cast bar, the XP bar and the reputation bar. Each is placed on its own from the screen's centre. The game decides what each status bar shows (Status Bar 2 is XP and Status Bar 1 reputation now; at max level or while tracking something else they change).")
    page:Header("Layer")
    page:Dropdown(Field("strata", { label = "Stack Layer", icon = "INV_Misc_Book_09",
        description = "The layer of all three bars. Above a background panel's layer puts them in front of it (a panel on Medium: pick High). The Game's: their own layer.",
        values = function() return LAYERS end }))
    CastBarSection(page)
    StatusBarSection(page, 2, "XP Bar (Status Bar 2)")
    StatusBarSection(page, 1, "Reputation Bar (Status Bar 1)")
    FindTimers()
    local any = false
    for _, name in ipairs(TIMERS) do if _G[name] then any = true end end
    if any then SwingTimerSection(page) end
end

addon:RegisterCommand("swing", function()
    FindTimers()
    for _, name in ipairs(TIMERS) do
        local timer = _G[name]
        if not timer then
            addon:Print(name .. ": not in this game.")
        else
            local function Quote(fs) return fs and ("\"" .. (fs:GetText() or "") .. "\"") or "not found" end
            addon:Print(("%s: %s, %d x %d, time text %s, label %s"):format(name, timer:IsShown() and "shown" or "hidden",
                timer:GetWidth() or 0, timer:GetHeight() or 0, Quote(FindTimeText(timer)), Quote(FindLabelText(timer))))
            SwingParts(timer, function(obj, owner)
                if obj:GetObjectType() == "FontString" then
                    local key
                    for k, v in pairs(owner) do if v == obj then key = k end end
                    local p, rel, rp, x, y = obj:GetPoint(1)
                    addon:Print(("  font string %s \"%s\": %s %s %s %.0f %.0f"):format(tostring(key or "unkeyed"), obj:GetText() or "",
                        tostring(p), rel and (rel:GetName() or "parent") or "nil", tostring(rp), x or 0, y or 0))
                end
            end)
        end
    end
end, "List the swing timers' sizes and text (testing)")
