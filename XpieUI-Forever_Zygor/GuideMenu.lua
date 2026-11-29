-- GuideMenu.lua  (XpieUI-Forever_Zygor module)
-- Zygor's Guide Menu (Home / Featured / Current / Recent) in the native style,
-- the XpieUI style only:
--   * the XpieUI settings window's look: an outer Dialog frame over near-black,
--     titled "Guide Menu", Blizzard's red close button in its corner
--   * the Home / Featured / Current / Recent tabs in Blizzard's chat-tab art
--     (like the guide viewer's tabs), gold text
--   * each section (left column, guide list, wide and full columns, details)
--     in the settings' inner Options frame, columns spaced apart so content
--     keeps clear of the borders; Zygor's backdrops and grey lines cleared,
--     section titles gold
--   * Blizzard's font instead of Zygor's Open Sans everywhere in the menu,
--     and in Zygor's options pages (its ZygorFontDialog* font objects)
--   * Zygor's mascot art and "no guide" / "no image" placeholders hidden
-- Original puts everything back.
--
-- Zygor internals used (GuideMenu-View.lua, GuideMenu.lua, ZygorGuidesViewerForever):
--   ZGV.GuideMenu .MainFrame (MF) .CreateFrames .Open .Update .Show .ApplySkin
--   MF.Header (.CloseButton, .Tabs[Home|Featured|Current|Recent|Options], each
--     with .LeftDecor, .SetHighlight), MF.MenuColumn, MF.CenterColumn
--     (.SectionInfo .Name/.Decor), MF.WideColumn (.Name/.Decor), MF.FullColumn
--     (.Name/.Decor), MF.RightColumn (.GuideMascot, .GuideImage),
--     MF.MenuGuides.OptionsDecor, MF.GuideListScrollFrame.rows[n].title
--   ZGV:SetSkin (re-applies Zygor's skin, its SKIN_UPDATED handler runs the
--     menu's ApplySkin; post-hooked so ours comes last)
-- Zygor captures its fonts once at load and re-sets the tab fonts on every
-- tab switch (Open) and the list rows' on every refresh (Update); both are
-- post-hooked. Zygor's colour and backdrop work happens in its ApplySkin.

local _, ns = ...

local MENU_TITLE = "Guide Menu"
local TAB_FONT_SIZE = 14     -- Zygor's 16 in Open Sans; Blizzard's font reads larger
local CLOSE_SIZE, CLOSE_X = 24, -4   -- the settings window's close button
-- Layout, as in the XpieUI settings window: an outer Dialog frame, and an
-- inner Options frame BOX px outside each column, so content keeps clear of
-- the borders. The Options nine-slice draws its line ~10px inside its edge,
-- so BOX 16 puts the line 6px outside the column; columns sit GAP apart.
local OUTER_SIDE = 30        -- outer frame edge to the menu, sides and bottom
local OUTER_TOP = 36         -- room for the title above the tabs
local BOX = 16
local GAP = 22
local BG_ALPHA = 0.85        -- extra black under the Dialog frame's own 80%
local BOX_LINE = 10          -- how far inside its edge the Options frame draws its line
-- Top tabs: the chat-tab art's full height, text padded both sides.
local TAB_ORDER = { "Home", "Featured", "Current", "Recent", "Suggested", "Options" }
local TAB_HEIGHT = 32
local TAB_PAD = 16
local TAB_MIN_WIDTH = 64
local TAB_GAP = 2
local TAB_X = 4              -- first tab, in from the menu column's left edge
local TAB_BOTTOM_TRIM = 4    -- matches the guide viewer's tab art trim (Zygor.lua)
local TAB_DROP = 5           -- measured in game: the tabs' art sat this far above the line
local TAB_TEXT_DROP = 5      -- text below the button's centre, into the tab shape
                             -- (Blizzard's chat tabs: CENTER 0,-5)
local SECTIONS = { "MenuColumn", "CenterColumn", "WideColumn", "FullColumn", "RightColumn" }
local OPTION_FONTS = { "ZygorFontDialog", "ZygorFontDialogGray", "ZygorFontDialogLarge", "ZygorFontDialogSmall" }

local styled = false        -- our look is on
local hooked = false
local outer                 -- the Dialog frame around the menu
local boxes = {}            -- [section key] = inner Options frame
local savedLayout = {}      -- [frame] = { points, width, height }: Zygor's layout
local widgetBoxes = {}      -- [Home widget frame] = Options frame line
local tabArt = {}           -- [tab button] = { bg, sel, hl, highlight = Zygor's SetHighlight }
local closeArt              -- { art, glow, saved = { points, level, size } }
local fontSaved = {}        -- [font string or font object] = { path, size, flags }

local function GuideMenu() return _G.ZGV and _G.ZGV.GuideMenu end
local function MainFrame() local gm = GuideMenu() return gm and gm.MainFrame end
local function Xpie() return ns.XpieStyle and ns.XpieStyle() end

-- ---------------------------------------------------------------------------
-- Fonts: anything drawn in Zygor's Open Sans switches to Blizzard's font at
-- the same size; the original is remembered for Original.
-- ---------------------------------------------------------------------------
local function IsZygorFont(path)
    return type(path) == "string" and path:lower():find("opensans", 1, true) ~= nil
end

local function NativeFont(obj)
    if not (obj and obj.GetFont) then return end
    local path, size, flags = obj:GetFont()
    if not IsZygorFont(path) then return end
    fontSaved[obj] = { path, size, flags }
    obj:SetFont(STANDARD_TEXT_FONT, size or 12, flags or "")
end

-- Every font string (and edit box) under a frame.
local function NativeFontsIn(frame)
    if not frame then return end
    if frame.GetFont then NativeFont(frame) end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then NativeFont(region) end
    end
    for _, child in ipairs({ frame:GetChildren() }) do NativeFontsIn(child) end
end

local function RestoreFonts()
    for obj, f in pairs(fontSaved) do
        if obj.GetFont then
            local path = obj:GetFont()
            if path == STANDARD_TEXT_FONT then obj:SetFont(f[1], f[2] or 12, f[3] or "") end
        end
    end
    wipe(fontSaved)
end

local function ApplyOptionFonts()
    for _, name in ipairs(OPTION_FONTS) do NativeFont(_G[name]) end
end

-- ---------------------------------------------------------------------------
-- Backdrops: Zygor's colours kept, at zero alpha.
-- ---------------------------------------------------------------------------
local function ClearBackdrop(f)
    if not (f and f.GetBackdropColor) then return end
    local r, g, b = f:GetBackdropColor()
    if r then f:SetBackdropColor(r, g, b, 0) end
    local br, bg, bb = f:GetBackdropBorderColor()
    if br then f:SetBackdropBorderColor(br, bg, bb, 0) end
end

local function SetGold(fs)
    if not fs then return end
    fs:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
end

-- ---------------------------------------------------------------------------
-- Close button: Blizzard's red X on our header bar (the guide viewer's too).
-- ---------------------------------------------------------------------------
local CLOSE = { normal = "RedButton-Exit", pushed = "RedButton-exit-pressed", hover = "RedButton-Highlight" }

local function SetButtonArtAlpha(button, alpha)
    for _, tx in ipairs({ button:GetNormalTexture(), button:GetPushedTexture(),
                          button:GetHighlightTexture(), button:GetDisabledTexture() }) do
        if tx then tx:SetAlpha(alpha) end
    end
end

local StyleClose_anchor   -- the outer frame (set before StyleClose runs)

local function StyleClose(button, on)
    if not button then return end
    if on and not closeArt then
        if not C_Texture.GetAtlasInfo(CLOSE.normal) then return end   -- art missing: keep Zygor's X
        closeArt = {}
        closeArt.art = button:CreateTexture(nil, "ARTWORK")
        closeArt.art:SetAllPoints()
        closeArt.glow = button:CreateTexture(nil, "HIGHLIGHT")
        closeArt.glow:SetAllPoints()
        closeArt.glow:SetAtlas(CLOSE.hover)
        closeArt.glow:SetBlendMode("ADD")
        button:HookScript("OnMouseDown", function()
            if styled then closeArt.art:SetAtlas(CLOSE.pushed) end
        end)
        local function Release() closeArt.art:SetAtlas(CLOSE.normal) end
        button:HookScript("OnMouseUp", Release)
        button:HookScript("OnHide", Release)
    end
    if not closeArt then return end
    if on then
        if not closeArt.saved then
            local points = {}
            for i = 1, button:GetNumPoints() do points[i] = { button:GetPoint(i) } end
            closeArt.saved = { points = points, level = button:GetFrameLevel(), size = { button:GetSize() } }
        end
        SetButtonArtAlpha(button, 0)
        closeArt.art:SetAtlas(CLOSE.normal)
        closeArt.art:Show()
        closeArt.glow:Show()
        button:SetSize(CLOSE_SIZE, CLOSE_SIZE)
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", StyleClose_anchor, "TOPRIGHT", CLOSE_X, CLOSE_X)
    elseif closeArt.saved then
        closeArt.art:Hide()
        closeArt.glow:Hide()
        SetButtonArtAlpha(button, 1)
        local saved = closeArt.saved
        button:ClearAllPoints()
        for _, p in ipairs(saved.points) do button:SetPoint(unpack(p)) end
        button:SetFrameLevel(saved.level)
        button:SetSize(saved.size[1], saved.size[2])
        closeArt.saved = nil
    end
end

-- ---------------------------------------------------------------------------
-- Top tabs: Blizzard's chat-tab art, as on the guide viewer's tabs. The
-- active tab (Zygor shows its underline, LeftDecor, on it) gets the gold
-- selected glow and full-strength text; the others 40% art, 60% text.
-- Zygor's hover recolours the text (SetHighlight, per tab); ours keeps gold.
-- ---------------------------------------------------------------------------
local function TabActive(button)
    return button.LeftDecor and button.LeftDecor:IsShown()
end

local function ColourTab(button, hover)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    button:SetTextColor(r, g, b, (TabActive(button) or hover) and 1 or 0.6)
end

local function StyleTab(button)
    local skin = tabArt[button]
    if not skin then
        skin = {
            bg  = ns.MakeTabTriple(button, "BG", "BACKGROUND", 6),
            sel = ns.MakeTabTriple(button, "Selected", "BACKGROUND", 7, "ADD", true),
            hl  = ns.MakeTabTriple(button, "Highlight", "HIGHLIGHT", 7, "ADD", true),
            highlight = button.SetHighlight,
        }
        tabArt[button] = skin
    end
    skin.on = true
    button.SetHighlight = function(self, tf, force)
        if not force and self.isHighlightLocked then return end
        ColourTab(self, tf)
    end
    if button.LeftDecor then button.LeftDecor:SetAlpha(0) end
    for _, triple in ipairs({ skin.bg, skin.sel, skin.hl }) do ns.LayoutTabTriple(triple, button) end
    local active = TabActive(button) and true or false
    local glow = (ns.plugin.db.tabGlow or 25) / 100
    ns.SetTripleShown(skin.bg, true, active and 1 or ns.TAB_INACTIVE_ALPHA)
    ns.SetTripleShown(skin.sel, active, glow)
    ns.SetTripleShown(skin.hl, true, glow)
    if button.GetFontString and button:GetFontString() then
        local fs = button:GetFontString()
        local path, _, flags = fs:GetFont()
        if IsZygorFont(path) and not fontSaved[fs] then fontSaved[fs] = { fs:GetFont() } end
        fs:SetFont(STANDARD_TEXT_FONT, TAB_FONT_SIZE, flags or "")
    end
    ColourTab(button, false)
end

local function RestoreTab(button)
    local skin = tabArt[button]
    if not (skin and skin.on) then return end
    skin.on = false
    button.SetHighlight = skin.highlight
    for _, triple in ipairs({ skin.bg, skin.sel, skin.hl }) do ns.SetTripleShown(triple, false) end
    if button.LeftDecor then button.LeftDecor:SetAlpha(1) end
end

local function StyleTabs(on)
    local MF = MainFrame()
    local tabs = MF and MF.Header and MF.Header.Tabs
    if not tabs then return end
    for _, button in pairs(tabs) do
        if on then StyleTab(button) else RestoreTab(button) end
    end
end

-- ---------------------------------------------------------------------------
-- Details pane images: the mascot hidden; Zygor's "no guide" / "no image"
-- placeholders hidden whenever Zygor puts them up (a guide's own picture
-- still shows).
-- ---------------------------------------------------------------------------
local imageHooked = false

local function PlaceholderShown(image)
    local tex = image:GetTexture()
    return type(tex) == "string" and tex:lower():find("menu_no", 1, true) ~= nil
end

local function StyleImages(on)
    local MF = MainFrame()
    local right = MF and MF.RightColumn
    if not right then return end
    if right.GuideMascot then right.GuideMascot:SetAlpha(on and 0 or 1) end
    local image = right.GuideImage
    if not image then return end
    if not imageHooked then
        imageHooked = true
        hooksecurefunc(image, "SetTexture", function(self)
            self:SetAlpha((styled and PlaceholderShown(self)) and 0 or 1)
        end)
    end
    image:SetAlpha((on and PlaceholderShown(image)) and 0 or 1)
end

-- ---------------------------------------------------------------------------
-- Frame, sections, titles
-- ---------------------------------------------------------------------------
-- The outer frame: the settings window's Dialog border over near-black,
-- the title above the tabs. It sits behind the menu (two levels below) and
-- drags the menu like Zygor's own frame does.
local function CreateOuter(MF)
    local f = CreateFrame("Frame", nil, MF:GetParent() or UIParent)
    f:SetPoint("TOPLEFT", MF, "TOPLEFT", -OUTER_SIDE, OUTER_TOP)
    f:SetPoint("BOTTOMRIGHT", MF, "BOTTOMRIGHT", OUTER_SIDE, -OUTER_SIDE)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function()
        local fn = MF:GetScript("OnDragStart")
        if fn then fn(MF) elseif MF:IsMovable() then MF:StartMoving() end
    end)
    f:SetScript("OnDragStop", function()
        local fn = MF:GetScript("OnDragStop")
        if fn then fn(MF) else MF:StopMovingOrSizing() end
    end)

    local ok, border = pcall(CreateFrame, "Frame", nil, f, "DialogBorderTranslucentTemplate")
    if not ok then
        border = CreateFrame("Frame", nil, f, "BackdropTemplate")
        border:SetAllPoints()
        border:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
    end
    f.border = border
    local dark = border:CreateTexture(nil, "BACKGROUND", nil, -8)
    dark:SetPoint("TOPLEFT", 6, -6)
    dark:SetPoint("BOTTOMRIGHT", -6, 6)
    dark:SetColorTexture(0, 0, 0, BG_ALPHA)

    f.title = border:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    f.title:SetPoint("TOP", 0, -15)
    f.title:SetText(MENU_TITLE)

    MF:HookScript("OnShow", function() f:SetShown(styled) end)
    MF:HookScript("OnHide", function() f:Hide() end)
    return f
end

local function LayerOuter(MF)
    local level = math.max(0, MF:GetFrameLevel() - 2)
    outer:SetFrameStrata(MF:GetFrameStrata())
    outer:SetFrameLevel(level)
    outer.border:SetFrameLevel(level)
end

-- The settings window's inner frame (Edit Mode's OptionsFrame nine-slice),
-- BOX px outside a column, one level below it.
local function MakeBox(column, out)
    out = out or BOX
    local box = CreateFrame("Frame", nil, column)
    box:SetPoint("TOPLEFT", -out, out)
    box:SetPoint("BOTTOMRIGHT", out, -out)
    box:EnableMouse(false)
    if NineSliceUtil and NineSliceUtil.GetLayout and NineSliceUtil.GetLayout("UniqueCornersLayout") then
        pcall(NineSliceUtil.ApplyLayoutByName, box, "UniqueCornersLayout", "OptionsFrame")
    end
    return box
end

-- Columns GAP apart (Zygor overlaps them by a pixel), the menu widened to
-- fit. Zygor's anchors and widths are kept for Original.
local function SaveLayout(f, pointsOnly)
    if not f or savedLayout[f] then return end
    local points = {}
    for i = 1, f:GetNumPoints() do points[i] = { f:GetPoint(i) } end
    savedLayout[f] = { points = points, width = f:GetWidth(), height = f:GetHeight(), pointsOnly = pointsOnly }
end

local function RestoreLayout(MF)
    for f, saved in pairs(savedLayout) do
        if f == MF then
            f:SetWidth(saved.width)
        else
            f:ClearAllPoints()
            for _, p in ipairs(saved.points) do f:SetPoint(unpack(p)) end
            if not saved.pointsOnly then f:SetSize(saved.width, saved.height) end
        end
    end
    wipe(savedLayout)
end

local function LayOutColumns(MF)
    local H, menu, center, wide, right, full =
        MF.Header, MF.MenuColumn, MF.CenterColumn, MF.WideColumn, MF.RightColumn, MF.FullColumn
    if not (H and menu and center and wide and right and full) then return end
    for _, f in ipairs({ MF, H, menu, center, wide, right, full }) do SaveLayout(f) end
    local menuW = savedLayout[menu].width
    local centerW = savedLayout[center].width
    local rightW = savedLayout[right].width

    H:ClearAllPoints()
    H:SetPoint("TOPLEFT")
    H:SetPoint("TOPRIGHT")
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", H, "BOTTOMLEFT")
    menu:SetPoint("BOTTOMLEFT", MF, "BOTTOMLEFT")
    menu:SetWidth(menuW)
    for _, col in ipairs({ center, wide }) do
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", menu, "TOPRIGHT", GAP, 0)
        col:SetPoint("BOTTOMLEFT", menu, "BOTTOMRIGHT", GAP, 0)
    end
    center:SetWidth(centerW)
    wide:SetWidth(centerW + GAP + rightW)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", H, "BOTTOMRIGHT")
    right:SetPoint("BOTTOMRIGHT", MF, "BOTTOMRIGHT")
    right:SetWidth(rightW)
    full:ClearAllPoints()
    full:SetPoint("TOPLEFT", H, "BOTTOMLEFT")
    full:SetPoint("BOTTOMRIGHT", MF, "BOTTOMRIGHT")
    MF:SetWidth(menuW + GAP + centerW + GAP + rightW)
end

-- Top tabs at the full chat-tab art height, as wide as their text plus
-- padding, side by side, sitting on the menu column frame's top line (the
-- line is BOX - BOX_LINE above the column; the art's bottom is
-- TAB_BOTTOM_TRIM above the button's).
local function LayOutTabs(MF)
    local tabs, menu = MF.Header and MF.Header.Tabs, MF.MenuColumn
    if not (tabs and menu) then return end
    local prev
    for _, key in ipairs(TAB_ORDER) do
        local b = tabs[key]
        if b then
            SaveLayout(b)
            local fs = b.GetFontString and b:GetFontString()
            local textW = fs and fs:GetStringWidth() or 0
            b:SetSize(math.max(textW + 2 * TAB_PAD, TAB_MIN_WIDTH), TAB_HEIGHT)
            if fs then
                SaveLayout(fs, true)
                fs:ClearAllPoints()
                fs:SetPoint("CENTER", b, "CENTER", 0, -TAB_TEXT_DROP)
            end
            b:ClearAllPoints()
            if prev then
                b:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", TAB_GAP, 0)
            else
                b:SetPoint("BOTTOMLEFT", menu, "TOPLEFT", TAB_X, BOX - BOX_LINE - TAB_BOTTOM_TRIM - TAB_DROP)
            end
            if b:IsShown() then prev = b end
            local skin = tabArt[b]
            if skin then
                for _, triple in ipairs({ skin.bg, skin.sel, skin.hl }) do ns.LayoutTabTriple(triple, b) end
            end
        end
    end
end

-- Home widgets: Zygor's grey backdrop removed (SetBackdrop(nil); its hover
-- recolouring then has nothing to colour), an Options frame line on each
-- widget's edge instead, and the widget's title gold. Zygor's own skin pass
-- (Widgets:ApplySkin) puts the backdrop back for Original.
local function WidgetFrames()
    local W = _G.ZGV and _G.ZGV.Widgets
    local parent = W and W.Parent
    local list = {}
    if not parent then return list end
    for _, child in ipairs({ parent:GetChildren() }) do
        if child.resizer and child.GetBackdrop then list[#list + 1] = child end
    end
    return list
end

local function StyleWidgets(on)
    for _, frame in ipairs(WidgetFrames()) do
        if on then frame:SetBackdrop(nil) end
        -- Most widgets call their title "header"; Guides History calls it "text".
        local title = frame.header or frame.text
        if title then
            if on then SetGold(title) else title:SetTextColor(1, 1, 1, 1) end
        end
        local box = widgetBoxes[frame]
        if on and not box then
            box = MakeBox(frame, BOX_LINE)
            widgetBoxes[frame] = box
        end
        if box then
            box:SetFrameLevel(frame:GetFrameLevel())
            box:SetShown(on)
        end
    end
end

local function StyleFrame(MF, on)
    outer = outer or CreateOuter(MF)
    StyleClose_anchor = outer
    LayerOuter(MF)
    outer:SetShown(on and MF:IsShown())

    for _, key in ipairs(SECTIONS) do
        local section = MF[key]
        if section then
            local box = boxes[key] or MakeBox(section)
            boxes[key] = box
            box:SetFrameLevel(math.max(0, section:GetFrameLevel() - 1))
            box:SetShown(on)
        end
    end
    if on then LayOutColumns(MF) else RestoreLayout(MF) end
    StyleWidgets(on)
    local W = _G.ZGV and _G.ZGV.Widgets
    if not on and W and W.ApplySkin then W:ApplySkin() end   -- Zygor's widget backdrops
    StyleClose(MF.Header and MF.Header.CloseButton, on)
end

-- Zygor's backdrops and grey lines, cleared (they come back with its skin).
local function ClearZygorChrome(MF)
    ClearBackdrop(MF)
    ClearBackdrop(MF.Header)
    for _, key in ipairs(SECTIONS) do ClearBackdrop(MF[key]) end
    local info = MF.CenterColumn and MF.CenterColumn.SectionInfo
    for _, decor in ipairs({ info and info.Decor, MF.WideColumn and MF.WideColumn.Decor,
                             MF.FullColumn and MF.FullColumn.Decor,
                             MF.MenuGuides and MF.MenuGuides.OptionsDecor }) do
        if decor then decor:SetAlpha(0) end
    end
    SetGold(info and info.Name)
    SetGold(MF.WideColumn and MF.WideColumn.Name)
    SetGold(MF.FullColumn and MF.FullColumn.Name)
end

local function ShowZygorChrome(MF)
    local info = MF.CenterColumn and MF.CenterColumn.SectionInfo
    for _, decor in ipairs({ info and info.Decor, MF.WideColumn and MF.WideColumn.Decor,
                             MF.FullColumn and MF.FullColumn.Decor,
                             MF.MenuGuides and MF.MenuGuides.OptionsDecor }) do
        if decor then decor:SetAlpha(1) end
    end
    for _, fs in ipairs({ info and info.Name, MF.WideColumn and MF.WideColumn.Name,
                          MF.FullColumn and MF.FullColumn.Name }) do
        if fs then fs:SetTextColor(1, 1, 1, 1) end
    end
end

-- The whole menu, ours or Zygor's.
local function StyleMenu()
    local MF = MainFrame()
    if not MF then return end
    local on = Xpie()
    if on then
        styled = true
        StyleFrame(MF, true)
        ClearZygorChrome(MF)
        StyleTabs(true)
        LayOutTabs(MF)
        StyleImages(true)
        NativeFontsIn(MF)
        ApplyOptionFonts()
    elseif styled then
        styled = false
        StyleFrame(MF, false)
        StyleTabs(false)
        StyleImages(false)
        ShowZygorChrome(MF)
        RestoreFonts()
        local gm = GuideMenu()
        if gm and gm.ApplySkin then gm:ApplySkin() end   -- Zygor's backdrops and colours
        if MF:IsShown() and gm.Open and gm.CurrentSection then gm:Open(gm.CurrentSection) end
    end
end

-- List rows: Zygor re-sets their font on every refresh.
local function StyleRows()
    if not styled then return end
    local MF = MainFrame()
    local list = MF and MF.GuideListScrollFrame
    for _, row in ipairs(list and list.rows or {}) do
        NativeFont(row.title)
    end
end

-- ---------------------------------------------------------------------------
-- Hooks: after the menu is built, after each tab switch and list refresh,
-- and after Zygor re-applies its skin.
-- ---------------------------------------------------------------------------
function ns.HookGuideMenu()
    local gm, ZGV = GuideMenu(), _G.ZGV
    if hooked or not (gm and ZGV) then return end
    hooked = true
    if gm.CreateFrames then hooksecurefunc(gm, "CreateFrames", StyleMenu) end
    if gm.Show then hooksecurefunc(gm, "Show", StyleMenu) end
    if gm.Open then
        hooksecurefunc(gm, "Open", function()
            if styled then
                StyleTabs(true)
                LayOutTabs(MainFrame())
                NativeFontsIn(MainFrame())
            end
        end)
    end
    if gm.Update then hooksecurefunc(gm, "Update", StyleRows) end
    if ZGV.SetSkin then hooksecurefunc(ZGV, "SetSkin", StyleMenu) end
    -- Home widgets: added, laid out or re-skinned (direct calls; the skin
    -- message is caught by the SetSkin hook).
    local W = ZGV.Widgets
    if W then
        for _, name in ipairs({ "ApplyLayout", "AddWidget", "ApplySkin" }) do
            if W[name] then
                hooksecurefunc(W, name, function() if styled then StyleWidgets(true) end end)
            end
        end
    end
    -- Direct calls (e.g. its menu opacity option) reset the column anchors.
    if gm.ApplySkin then
        hooksecurefunc(gm, "ApplySkin", function() if styled then StyleMenu() end end)
    end
end

function ns.ApplyGuideMenu()
    ns.HookGuideMenu()
    StyleMenu()
end
