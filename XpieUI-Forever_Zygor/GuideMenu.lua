-- GuideMenu.lua  (XpieUI-Forever_Zygor module)
-- Zygor's Guide Menu (Home / Featured / Current / Recent) in the native style,
-- the XpieUI style only:
--   * the native tracker panel around it, its gold header bar titled
--     "Guide Menu", Blizzard's red close button on the bar
--   * the Home / Featured / Current / Recent tabs in Blizzard's chat-tab art
--     (like the guide viewer's tabs), gold text
--   * each section (left column, guide list, wide and full columns, details)
--     a #202020 tooltip box (the Step List settings), Zygor's backdrops and
--     grey divider lines cleared, section titles gold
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
local SECTION_GAP = 3        -- each section box sits this far inside its column
local TAB_FONT_SIZE = 14     -- Zygor's 16 in Open Sans; Blizzard's font reads larger
local CLOSE_SIZE, CLOSE_X = 20, -7
local SECTIONS = { "MenuColumn", "CenterColumn", "WideColumn", "FullColumn", "RightColumn" }
local OPTION_FONTS = { "ZygorFontDialog", "ZygorFontDialogGray", "ZygorFontDialogLarge", "ZygorFontDialogSmall" }

local styled = false        -- our look is on
local hooked = false
local panel                 -- the tracker panel around the menu
local boxes = {}            -- [section key] = tooltip panel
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
        button:SetPoint("RIGHT", panel.headerFrame, "RIGHT", CLOSE_X, 0)
        local level = panel.headerFrame:GetFrameLevel()
        if button:GetFrameLevel() <= level then button:SetFrameLevel(level + 2) end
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
local function PanelStyle()
    local style = CopyTable(ns.plugin.db.panel or {})
    style.title = MENU_TITLE
    return style
end

local function SectionStyle()
    local style = ns.ListStyle()
    style.padding = -SECTION_GAP
    return style
end

local function StyleFrame(MF, on)
    panel = panel or ns.core:CreatePanel()
    panel:Attach(MF)
    panel:SetStyle(PanelStyle())
    panel:SetTitleInsets(nil, -CLOSE_X + CLOSE_SIZE + 6)
    panel:SetActive(on)

    for _, key in ipairs(SECTIONS) do
        local section = MF[key]
        if section then
            local box = boxes[key] or ns.core:CreatePanel()
            boxes[key] = box
            box:Attach(section)
            box:SetLevelOffset(1)
            box:SetStyle(SectionStyle())
            box:SetActive(on)
        end
    end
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
                NativeFontsIn(MainFrame())
            end
        end)
    end
    if gm.Update then hooksecurefunc(gm, "Update", StyleRows) end
    if ZGV.SetSkin then hooksecurefunc(ZGV, "SetSkin", StyleMenu) end
end

function ns.ApplyGuideMenu()
    ns.HookGuideMenu()
    StyleMenu()
end
