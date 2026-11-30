-- GuideMenu.lua  (XpieUI-Forever_Zygor module)
-- Zygor's Guide Menu (Home / Featured / Current / Recent) in the native style,
-- the XpieUI style only:
--   * the settings kit's look (XpieUI.Kit, as the XpieUI settings window):
--     the world map's metal frame over Blizzard's rock background, "Guide
--     Menu" in its title bar, the red close button in its corner
--   * the Home / Featured / Current / Recent tabs as Forever's options tabs
--     on a bronze rule over the columns
--   * each section (left column, guide list, wide and full columns, details)
--     and each Home widget on a dark face with a thin bronze edge, 6px clear
--     of its content, columns spaced apart; Zygor's backdrops and grey lines
--     cleared, section and widget titles gold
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
-- Layout: the kit frame round the menu, each column on a face CLEAR px
-- outside it; columns sit GAP apart; the tabs on a rule just above the faces.
local OUTER_SIDE = 18        -- kit frame edge to the menu, sides and bottom
local OUTER_TOP = 36         -- the title bar and the tab row above the menu
local CLEAR = 6
local GAP = 22
local RULE_UP = 4            -- the tab row's rule, above the faces' top edge
local TAB_ORDER = { "Home", "Featured", "Current", "Recent", "Suggested", "Options" }
local SECTIONS = { "MenuColumn", "CenterColumn", "WideColumn", "FullColumn", "RightColumn" }
local OPTION_FONTS = { "ZygorFontDialog", "ZygorFontDialogGray", "ZygorFontDialogLarge", "ZygorFontDialogSmall" }

local styled = false        -- our look is on
local hooked = false
local outer                 -- the kit frame around the menu
local boxes = {}            -- [section key] = face behind a column
local savedLayout = {}      -- [frame] = { points, width, height }: Zygor's layout
local widgetBoxes = {}      -- [Home widget frame] = face behind it
local kitTabs = {}          -- [Zygor tab button] = our tab
local fontSaved = {}        -- [font string or font object] = { path, size, flags }

local function GuideMenu() return _G.ZGV and _G.ZGV.GuideMenu end
local function MainFrame() local gm = GuideMenu() return gm and gm.MainFrame end
local function Xpie() return ns.XpieStyle and ns.XpieStyle() end
local function Kit() return ns.core.Kit end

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

-- Shared with GearFinder.lua.
ns.NativeFontsIn, ns.RestoreFonts = NativeFontsIn, RestoreFonts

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
    local head = ns.core.Kit.HEAD   -- the kit's section-heading gold
    fs:SetTextColor(head[1], head[2], head[3])
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
end

-- ---------------------------------------------------------------------------
-- Close button: the kit frame has its own (CreateOuter); Zygor's stays in
-- place, invisible and click-through.
-- ---------------------------------------------------------------------------
local function StyleClose(button, on)
    if not button then return end
    button:SetAlpha(on and 0 or 1)
    button:EnableMouse(not on)
end

-- ---------------------------------------------------------------------------
-- Top tabs: Forever's options tabs (Kit.Tab, MinimalTabTemplate), one per
-- Zygor tab, side by side from the left column's face, on a bronze rule
-- across the menu. A click goes to Zygor's own tab; the open one (Zygor marks
-- it with LeftDecor) is selected. Zygor's tabs stay in place, invisible and
-- click-through, while ours show.
-- ---------------------------------------------------------------------------
local tabRule

local function TabActive(button)
    return button.LeftDecor and button.LeftDecor:IsShown()
end

local function MakeKitTab(ztab, key)
    local b = Kit().Tab(ztab:GetParent(), ztab:GetText() or key)
    b:SetScript("OnClick", function()
        if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
        ztab:Click()
    end)
    return b
end

local function StyleTabs(on)
    local MF = MainFrame()
    local tabs, menu, right = MF and MF.Header and MF.Header.Tabs, MF and MF.MenuColumn, MF and MF.RightColumn
    if not (tabs and menu and right) then return end
    if on and outer then
        tabRule = tabRule or Kit().Rule(outer)
        tabRule:ClearAllPoints()
        tabRule:SetPoint("TOPLEFT", menu, "TOPLEFT", -CLEAR, CLEAR + RULE_UP)
        tabRule:SetPoint("TOPRIGHT", right, "TOPRIGHT", CLEAR, CLEAR + RULE_UP)
    end
    if tabRule then tabRule:SetShown(on) end
    local prev
    for _, key in ipairs(TAB_ORDER) do
        local z = tabs[key]
        local b = z and kitTabs[z]
        if z and on and not b then
            b = MakeKitTab(z, key)
            kitTabs[z] = b
        end
        if b then
            if on then
                z:SetAlpha(0)
                z:EnableMouse(false)
                b:ClearAllPoints()
                if prev then
                    b:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", 2, 0)
                else
                    b:SetPoint("BOTTOMLEFT", menu, "TOPLEFT", -CLEAR, CLEAR + RULE_UP)
                end
                b:SetShown(z:IsShown())
                if z:IsShown() then prev = b end
                b:SetKitSelected(TabActive(z) and true or false)
            else
                b:Hide()
                z:SetAlpha(1)
                z:EnableMouse(true)
            end
        end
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
-- The kit frame round the menu (the world map's metal frame, rock
-- background), the title in its bar and its close button on a layer of their
-- own above the frame art. It sits behind the menu (two levels below) and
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

    local titleH = Kit().Frame(f)
    f.chrome = CreateFrame("Frame", nil, f)
    f.chrome:SetAllPoints()
    f.title = f.chrome:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetText(MENU_TITLE)
    local close = CreateFrame("Button", nil, f.chrome, "UIPanelCloseButtonNoScripts")
    close:SetHitRectInsets(-4, -4, -4, -4)
    close:SetScript("OnClick", function()
        local gm = GuideMenu()
        if gm and gm.Hide then gm:Hide() else MF:Hide() end
    end)
    if titleH > 0 then
        f.title:SetPoint("TOP", 0, -4)
        close:SetPoint("TOPRIGHT", 1, 0)
    else
        f.title:SetPoint("TOP", 0, -16)
        close:SetPoint("TOPRIGHT", -4, -4)
    end

    MF:HookScript("OnShow", function() f:SetShown(styled) end)
    MF:HookScript("OnHide", function() f:Hide() end)
    return f
end

local function LayerOuter(MF)
    local level = math.max(0, MF:GetFrameLevel() - 2)
    outer:SetFrameStrata(MF:GetFrameStrata())
    outer:SetFrameLevel(level)
    if outer.kitFrame then outer.kitFrame:SetFrameLevel(level) end
    -- (title and close: outside the menu's area, so above it is fine)
    outer.chrome:SetFrameLevel(MF:GetFrameLevel() + 10)
end

-- A face behind a column or widget (the kit's tile look: dark face, thin
-- bronze edge), CLEAR px outside it, one level below it.
local function MakeBox(column)
    local K = Kit()
    local box = CreateFrame("Frame", nil, column, "BackdropTemplate")
    box:SetPoint("TOPLEFT", -CLEAR, CLEAR)
    box:SetPoint("BOTTOMRIGHT", CLEAR, -CLEAR)
    box:EnableMouse(false)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    box:SetBackdropColor(K.FACE[1], K.FACE[2], K.FACE[3], 0.55)
    box:SetBackdropBorderColor(K.BRONZE[1], K.BRONZE[2], K.BRONZE[3], 0.8)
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

-- Home widgets: Zygor's grey backdrop removed (SetBackdrop(nil); its hover
-- recolouring then has nothing to colour), a face behind each instead (as
-- on the columns), and the widget's title gold. Zygor's own skin pass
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
            box = MakeBox(frame)
            widgetBoxes[frame] = box
        end
        if box then
            box:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
            box:SetShown(on)
        end
    end
end

local function StyleFrame(MF, on)
    outer = outer or CreateOuter(MF)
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

-- ---------------------------------------------------------------------------
-- Options pages (Zygor's AceGUI-3.0-Z widgets): the XpieUI settings
-- window's controls.
--   check boxes  Forever's options check box (checkbox-minimal, the kit's),
--                on the Blizzard check box Zygor's widgets draw when its
--                skin's StyleAceGUI is off: ZGV.UI.SkinData answers false
--                for that one key while our style is on (the widgets read it
--                each time they skin); the box stays under the tick
--   sliders      Blizzard's minimal slider with steppers, laid over Zygor's
--   dropdowns    Blizzard's dropdown (common-dropdown-textholder, gold
--                common-dropdown-a-button arrow with hover / pressed art)
-- Widgets are pooled; each is styled when it's handed out (OnAcquire) and
-- when it re-skins. A widget handed out before a style switch catches up the
-- next time Zygor opens the page.
-- ---------------------------------------------------------------------------
local DROPDOWN_BG = "common-dropdown-textholder"
local DROPDOWN_ARROW = "common-dropdown-a-button"
local dropdownArt = {}      -- [dropdown widget] = { bg, arrow, textPoints, Update }

local function AtlasExists(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Sliders: a real Blizzard minimal slider with steppers
-- (MinimalSliderWithSteppersTemplate, as in the settings window) laid over
-- Zygor's slider, which stays underneath, invisible and click-through, and
-- keeps doing the work: ours moves it (and tells Zygor's options, as a mouse
-- release would), and it moves ours when Zygor sets a value or range.
local overlays = {}         -- [Zygor slider frame] = our slider

local function SyncOverlay(s)
    local o = overlays[s]
    if not o then return end
    local lo, hi = s:GetMinMaxValues()
    local step = s:GetValueStep()
    if not (lo and hi) or hi <= lo then return end
    if not step or step <= 0 then step = (hi - lo) / 100 end
    o.syncing = true
    o:Init(s:GetValue(), lo, hi, math.max(1, math.floor((hi - lo) / step + 0.5)))
    o:SetEnabled(s:IsEnabled())
    o.syncing = false
end

local function MakeOverlay(widget, s)
    local ok, o = pcall(CreateFrame, "Frame", nil, widget.frame, "MinimalSliderWithSteppersTemplate")
    if not ok then return end
    o:SetPoint("LEFT", s, "LEFT")
    o:SetPoint("RIGHT", s, "RIGHT")
    o:SetHeight(32)
    o:SetFrameLevel(s:GetFrameLevel() + 2)
    o:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if o.syncing then return end
        local lo = s:GetMinMaxValues()
        local step = s:GetValueStep()
        if step and step > 0 then value = lo + math.floor((value - lo) / step + 0.5) * step end
        if s:GetValue() ~= value then
            o.syncing = true                        -- (no re-Init mid-drag)
            s:SetValue(value)                       -- Zygor's OnValueChanged
            o.syncing = false
            if widget.Fire then widget:Fire("OnMouseUp", widget.value) end
        end
    end, o)
    for _, method in ipairs({ "SetMinMaxValues", "SetValueStep", "SetValue", "Enable", "Disable" }) do
        hooksecurefunc(s, method, function() if not o.syncing then SyncOverlay(s) end end)
    end
    overlays[s] = o
    return o
end

local function StyleSlider(widget)
    local s = widget.slider
    if not s then return end
    local o = overlays[s]
    if styled and _G.MinimalSliderWithSteppersMixin then
        o = o or MakeOverlay(widget, s)
        if not o then return end
        s:SetAlpha(0)
        s:EnableMouse(false)
        s:EnableMouseWheel(false)
        o:Show()
        SyncOverlay(s)
    elseif o then
        o:Hide()
        s:SetAlpha(1)
        s:EnableMouse(true)
        s:EnableMouseWheel(true)
    end
end

-- Check boxes: Zygor hides the box when the tick shows (its own art has
-- both in one); Blizzard's tick goes on top of the box.
-- With the kit: Forever's options check box (checkbox-minimal, as in the
-- settings window), the tick on the box. Radio buttons keep Blizzard's.
local function StyleCheckBox(widget)
    local bg, check, hl = widget.checkbg, widget.check, widget.highlight
    if not (bg and check) then return end
    local tex = bg:GetTexture()
    local isText = type(tex) == "string" and tex:lower() or ""
    if tex == 130843 or isText:find("radiobutton", 1, true) then   -- a radio button
        widget.kitBox = nil
        return
    end
    local blizBox = tex == 130755 or isText:find("ui%-checkbox%-up") ~= nil
    if styled and (blizBox or widget.kitBox) and Kit().HasAtlas("checkbox-minimal") then
        widget.kitBox = true
        bg:SetAtlas("checkbox-minimal")
        bg:SetSize(20, 20)
        check:SetAtlas("checkmark-minimal")
        check:SetBlendMode("BLEND")
        if hl then
            hl:SetAtlas("checkbox-minimal")
            hl:SetBlendMode("ADD")
            hl:SetAlpha(0.25)
        end
        bg:Show()
    elseif not styled and widget.kitBox then
        widget.kitBox = nil
        if hl then hl:SetAlpha(1) end
    end
end

local function DropdownParts(widget)
    local name = widget.dropdown and widget.dropdown:GetName()
    if not name then return {} end
    return { _G[name .. "Left"], _G[name .. "Middle"], _G[name .. "Right"] }
end

local function StyleDropdown(widget)
    local cover, text, frame = widget.button_cover, widget.text, widget.frame
    if not (cover and text and frame) then return end
    local art = dropdownArt[widget]
    if styled and AtlasExists(DROPDOWN_BG) and AtlasExists(DROPDOWN_ARROW) then
        if not art then
            art = { textPoints = {} }
            for i = 1, text:GetNumPoints() do art.textPoints[i] = { text:GetPoint(i) } end
            -- On the widget's frame, below the dropdown's own text.
            art.bg = frame:CreateTexture(nil, "BACKGROUND")
            art.bg:SetAtlas(DROPDOWN_BG)
            art.bg:SetPoint("TOPLEFT", cover, "TOPLEFT", -8, 7)
            art.bg:SetPoint("BOTTOMRIGHT", cover, "BOTTOMRIGHT", 8, -9)
            art.arrow = frame:CreateTexture(nil, "OVERLAY")
            art.arrow:SetPoint("RIGHT", cover, "RIGHT", 1, -3)
            local over, down = false, false
            local function Update()
                local atlas = DROPDOWN_ARROW
                if down and over then atlas = atlas .. "-pressedhover"
                elseif over then atlas = atlas .. "-hover"
                elseif down then atlas = atlas .. "-pressed"
                elseif widget.open then atlas = atlas .. "-open" end
                art.arrow:SetAtlas(atlas, true)
            end
            art.Update = Update
            for _, b in ipairs({ cover, widget.button }) do
                b:HookScript("OnEnter", function() over = true; Update() end)
                b:HookScript("OnLeave", function() over = false; Update() end)
                b:HookScript("OnMouseDown", function() down = true; Update() end)
                b:HookScript("OnMouseUp", function() down = false; Update() end)
            end
            dropdownArt[widget] = art
        end
        for _, part in ipairs(DropdownParts(widget)) do part:SetAlpha(0) end
        if widget.button then widget.button:SetAlpha(0) end   -- invisible, still clickable
        art.bg:Show()
        art.arrow:Show()
        art.Update()
        text:ClearAllPoints()
        text:SetPoint("LEFT", cover, "LEFT", 8, 0)
        text:SetPoint("RIGHT", art.arrow, "LEFT", -2, 0)
    elseif art then
        art.bg:Hide()
        art.arrow:Hide()
        for _, part in ipairs(DropdownParts(widget)) do part:SetAlpha(1) end
        if widget.button then widget.button:SetAlpha(1) end
        text:ClearAllPoints()
        for _, p in ipairs(art.textPoints) do text:SetPoint(unpack(p)) end
    end
end

local function StyleAceWidget(widget)
    local kind = widget and widget.type
    if kind == "SliderLabeled-Z" or kind == "Slider-Z" then
        StyleSlider(widget)
    elseif kind == "Dropdown-Z" then
        StyleDropdown(widget)
    elseif kind == "CheckBox-Z" then
        StyleCheckBox(widget)
    end
end

local aceHooked = false
local function HookAceGUI()
    if aceHooked then return end
    local UI = _G.ZGV and _G.ZGV.UI
    local AceGUI = _G.LibStub and _G.LibStub("AceGUI-3.0-Z", true)
    if not (UI and UI.SkinData and AceGUI and AceGUI.RegisterAsWidget) then return end
    aceHooked = true
    local SkinData = UI.SkinData
    UI.SkinData = function(property, ...)
        if property == "StyleAceGUI" and styled then return false end
        return SkinData(property, ...)
    end
    -- Every new widget: styled each time it's handed out or re-skins.
    hooksecurefunc(AceGUI, "RegisterAsWidget", function(_, widget)
        if type(widget) ~= "table" then return end
        for _, method in ipairs({ "OnAcquire", "ApplySkin", "SetValue", "SetType" }) do
            if type(widget[method]) == "function" then
                hooksecurefunc(widget, method, StyleAceWidget)
            end
        end
    end)
end

-- Options sidebar icons (and the menu's Options gear): Zygor's white glyphs
-- tinted Blizzard's gold; the text stays white.
local function TintOptionIcons(on)
    local MF = MainFrame()
    if not MF then return end
    local buttons = {}
    for _, b in pairs(MF.MenuOptions and MF.MenuOptions.buttons or {}) do buttons[#buttons + 1] = b end
    if MF.MenuGuides and MF.MenuGuides.Options then buttons[#buttons + 1] = MF.MenuGuides.Options end
    for _, b in ipairs(buttons) do
        if b.texture then
            if on then b.texture:SetVertexColor(NORMAL_FONT_COLOR:GetRGB())
            else b.texture:SetVertexColor(1, 1, 1) end
        end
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
        TintOptionIcons(true)
        NativeFontsIn(MF)
        ApplyOptionFonts()
    elseif styled then
        styled = false
        StyleFrame(MF, false)
        StyleTabs(false)
        StyleImages(false)
        TintOptionIcons(false)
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
    if gm.ShowOptionButtons then
        hooksecurefunc(gm, "ShowOptionButtons", function() if styled then TintOptionIcons(true) end end)
    end
    HookAceGUI()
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
