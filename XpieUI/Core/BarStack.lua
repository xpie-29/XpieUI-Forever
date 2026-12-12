-- BarStack.lua  (XpieUI)
-- The bar stack in the central cluster: Edit Mode's two status bars (XP,
-- reputation and the like) and, on top of them, a cast bar of our own, so
-- the three read as one stack of equal bars. Set on the settings' Bar Stack
-- tab.
--
-- Cast bar: our own frame, the size of the status bars and docked above the
-- upper one with the same gap as between them (plus an offset). Always
-- shown: idle it's the cast bar's own background and frame; casting it
-- fills with the game's cast bar art (standard, channel, can't-interrupt,
-- interrupted), with the spell's name and the time left inside the bar.
-- The cast bar art is drawn in three pieces (ends at their own shape, the
-- middle stretched), as the bar is far longer than the art.
-- Blizzard's own cast bar (an Edit Mode frame) is only faded out, never
-- hidden or moved.
--
-- Status bar text: kept shown (the game shows it only under the mouse), and
-- its font size, colour and opacity set per bar, like the cast bar's.
-- Only font strings are changed on the game's bars, never their frames.

local _, addon = ...

local FONT_DEFAULT = { size = 12, color = "ffffff", opacity = 100 }

addon.defaults.barStack = {
    castBar      = true,     -- our cast bar on top of the status bars
    hideBlizzard = true,     -- fade out the game's own cast bar
    castX        = 0,        -- offsets from the docked place
    castY        = 0,
    castHeight   = 0,        -- 0: the status bars' height
    castCap      = 12,       -- cast bar art end width, in the art's pixels
    alwaysText1  = true,     -- status bar 1 text always shown
    alwaysText2  = true,     -- status bar 2 text always shown
    castFont     = CopyTable(FONT_DEFAULT),
    bar1Font     = CopyTable(FONT_DEFAULT),
    bar2Font     = CopyTable(FONT_DEFAULT),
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

local function Idle()
    cast.state = "idle"
    bar.status:Hide()
    bar.spark:Hide()
    bar.name:SetText("")
    bar.time:SetText("")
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

local function MakeBar()
    bar = CreateFrame("Frame", "XpieUICastBar", UIParent)
    bar:EnableMouse(false)
    bar.inner = CreateFrame("Frame", nil, bar)
    bar.inner:SetPoint("TOPLEFT", bar, "TOPLEFT", INSET_L, -INSET_T)
    bar.inner:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -INSET_R, INSET_B)
    bar.background = NewPieces(bar.inner, "BACKGROUND")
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
    bar.name:SetPoint("LEFT", bar.inner, "LEFT", 6, 0)
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)
    bar.time = bar.over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.time:SetPoint("RIGHT", bar.inner, "RIGHT", -6, 0)
    bar.time:SetJustifyH("RIGHT")
    bar.name:SetPoint("RIGHT", bar.time, "LEFT", -6, 0)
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

function addon:LayoutCastBarArt()
    if not bar then return end
    local db = DB()
    local h = bar.inner:GetHeight()
    LayoutPieces(bar.background, bar.inner, NativeAtlas("Background", "ui-castingbar-background"), db.castCap, h)
    LayoutPieces(bar.border, bar.inner, NativeAtlas("Border", "ui-castingbar-frame"), db.castCap, h)
    local spark = NativeAtlas("Spark", "ui-castingbar-pip")
    if spark then bar.spark:SetAtlas(spark) else bar.spark:SetColorTexture(1, 1, 1, 0.8) end
    bar.spark:SetSize(math.max(2, h * 4 / 15), h + 6)
end

-- Docked above the upper shown status bar, the same size, the gap between
-- the two bars (or 2) above it.
local function Containers()
    local shown = {}
    for _, name in ipairs(CONTAINERS) do
        local c = _G[name]
        if c and c:IsShown() and c:GetTop() then shown[#shown + 1] = c end
    end
    table.sort(shown, function(a, b) return a:GetTop() > b:GetTop() end)
    return shown
end

local function PlaceBar()
    local db = DB()
    local stack = Containers()
    local top = stack[1] or _G[CONTAINERS[1]]
    if not top then return end
    local gap = DEFAULT_GAP
    if stack[2] then gap = math.max(0, (stack[2 - 1]:GetBottom() or 0) - (stack[2]:GetTop() or 0)) end
    local w, h = top:GetWidth(), top:GetHeight()
    if (db.castHeight or 0) > 0 then h = db.castHeight end
    bar:SetScale(top:GetEffectiveScale() / UIParent:GetEffectiveScale())
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOM", top, "TOP", db.castX or 0, gap + (db.castY or 0))
    bar:SetSize(w, h)
    bar:SetFrameStrata(top:GetFrameStrata())
    bar:SetFrameLevel(top:GetFrameLevel() + 5)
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
                        if db["alwaysText" .. i] then text:Show() end
                    end
                end
            end
        end
    end
end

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
    elseif bar then
        bar:Hide()
    end
    FadeNative()
    ApplyTexts()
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

local function CastBarSection(page)
    page:Header("Cast Bar")
    page:Checkbox(Field("castBar", { label = "Cast Bar On The Stack", icon = "Spell_Holy_MagicalSentry",
        description = "Our own cast bar on top of the two status bars, their width: always shown with its background, filling with the game's cast bar art while you cast, the spell's name and time left inside the bar." }))
    -- size
    page:Slider(Field("castHeight", { label = "Height", icon = "Spell_Nature_Earthquake", min = 0, max = 40, step = 1, format = "%d",
        description = "0: the status bars' height, so the three match. Its width is always theirs." }))
    -- position
    page:Slider(Field("castX", { label = "X Offset", icon = "Ability_Rogue_Sprint", min = -400, max = 400, step = 1, format = "%d",
        description = "Left or right of its docked place over the status bars. The arrows step 1." }))
    page:Slider(Field("castY", { label = "Y Offset", icon = "Spell_Magic_FeatherFall", min = -200, max = 200, step = 1, format = "%d",
        description = "Up or down from its docked place (the gap between the status bars, above the upper one). The arrows step 1." }))
    -- the rest
    page:Checkbox(Field("hideBlizzard", { label = "Hide Blizzard's Cast Bar", icon = "Ability_Hunter_EagleEye",
        description = "Fades the game's own cast bar out while ours is on. Off: both show." }))
    page:Slider(Field("castCap", { label = "End Cap Width", icon = "INV_Misc_Gear_01", min = 2, max = 60, step = 1, format = "%d",
        description = "How much of the cast bar art's ends is kept unstretched, in the art's pixels. Raise it until the ends look like the game's cast bar." }))
    FontControls(page, "castFont")
end

-- Status bar i (Edit Mode's Status Bar 1 or 2; its size and place live with
-- the other tweaks, XpieuiTweaks.lua).
local function StatusBarSection(page, i, title)
    local function Bar() return XpieUIDB.tweaks.statusBars[i] end
    page:Header(title)
    -- size
    page:Checkbox({
        label = "Custom Size", icon = "Trade_Engineering",
        description = "This bar at the width and height below, with the game's own art. Off: Edit Mode's size.",
        get = function() return Bar().custom end,
        set = function(value) Bar().custom = value and true or false; Changed() end,
    })
    page:Slider({
        label = "Width", icon = "Ability_Warrior_Charge", min = 10, max = 130, step = 1, format = "%d%%",
        description = "Of the full-width bar, as Edit Mode counts it (Edit Mode: 50 to 130% in 5% steps). Under 50% the bar has 10 segments instead of 20. Used while Custom Size is on.",
        get = function() return (addon:GetStatusBarSize(i)) end,
        set = function(value) Bar().width = value; Changed() end,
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
        description = "This bar placed by the X and Y below, 1 pixel at a time, instead of by Edit Mode (which can't drag it while this is on). Starts where the bar is now. Off: back to Edit Mode's place. The cast bar follows the bars.",
        get = function() return Bar().pos end,
        set = function(value)
            if value and not (Bar().x and Bar().y) then Bar().x, Bar().y = addon:GetStatusBarPosition(i) end
            Bar().pos = value and true or false
            Changed()
        end,
    })
    page:Slider({
        label = "X", icon = "Ability_Rogue_Sprint", min = -1000, max = 1000, step = 1, format = "%d",
        range = function() local half = addon:GetStatusBarRange(i); return -half, half end,
        description = "The bar's centre, left or right of the screen's centre. The arrows step 1. Used while Custom Position is on.",
        get = function() return (addon:GetStatusBarPosition(i)) end,
        set = function(value)
            if not Bar().y then Bar().y = select(2, addon:GetStatusBarPosition(i)) end
            Bar().x = value
            Changed()
        end,
    })
    page:Slider({
        label = "Y", icon = "Spell_Magic_FeatherFall", min = 0, max = 1000, step = 1, format = "%d",
        range = function() local _, tall = addon:GetStatusBarRange(i); return 0, tall end,
        description = "The bar's bottom, up from the screen's bottom. The arrows step 1. Used while Custom Position is on.",
        get = function() return select(2, addon:GetStatusBarPosition(i)) end,
        set = function(value)
            if not Bar().x then Bar().x = (addon:GetStatusBarPosition(i)) end
            Bar().y = value
            Changed()
        end,
    })
    -- the rest
    page:Checkbox(Field("alwaysText" .. i, { label = "Always Show Text", icon = "INV_Misc_Note_01",
        description = "This bar's text (\"XP: 4,929 / 6,500\") shown all the time, not only under the mouse." }))
    FontControls(page, "bar" .. i .. "Font")
end

function addon:BuildBarStackTab(page)
    page:Tab("Bar Stack", { columns = 1 })
    page:Note("The bars in the middle of the screen, top to bottom: our cast bar, then Edit Mode's Status Bar 1 and 2. The game decides what each status bar shows (XP and reputation now; another bar at max level or while tracking something else).")
    CastBarSection(page)
    StatusBarSection(page, 1, "XP Bar (Status Bar 1)")
    StatusBarSection(page, 2, "Reputation Bar (Status Bar 2)")
end
