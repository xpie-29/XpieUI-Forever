-- GearFinder.lua  (XpieUI-Forever_Zygor module)
-- Zygor's Gear Finder (the window it lays over the Character frame from the
-- paper doll's Zygor tab) in the XpieUI style, as the Guide Menu:
--   * the settings kit's look (XpieUI.Kit): the world map's metal frame over
--     Blizzard's rock background, "Gear Finder" in its title bar, the red
--     close button in its corner; Zygor's backdrop, logo, title and close
--     hidden
--   * the results (slot rows, dungeon info) on a dark face with a thin
--     bronze edge, clear of the frame's title bar and edges
--   * each slot's item icon in the action-button frame
--   * Blizzard's font instead of Zygor's Open Sans; the dungeon name gold
--   * Zygor's logo placeholder (no dungeon image) hidden
-- Original puts everything back (Zygor's ApplySkin redoes its own look).
--
-- Zygor internals used (Item-GearFinder.lua, Code-Forever/Item-GearFinder.lua):
--   ZGV.ItemScore.GearFinder :CreateMainFrame :ApplySkin :ShowFinder
--   .MainFrame (ZygorGearFinder) .Logo .Title .close .CenterColumn
--     .FooterSettingsButton .Progress .DungeonImage .DungeonName
--     .Buttons[slot] .itemicon .tooltiphandler
-- Zygor registers ApplySkin for SKIN_UPDATED when it builds the window; our
-- hooks go in first (OnTargetLoaded), so that's the hooked one.

local _, ns = ...

local TITLE = "Gear Finder"
local TITLE_BAR = 21         -- Kit.Frame's title bar
local SIDE = 16              -- frame edge to the results face, sides
local TOP = TITLE_BAR + 14   -- and top
local BOTTOM = 28            -- room under the face for the progress bar and settings button
local CLEAR = 6              -- face round the results
local ICON_FRAME = "UI-HUD-ActionBar-IconFrame"

local styled, hooked = false, false
local skin                   -- the kit frame (under the window's content)
local chrome                 -- its title and close (above it)
local face                   -- behind the results
local icons = {}             -- [slot button] = { border, mask }
local imageHooked = false

local function GearFinder()
    local ZGV = _G.ZGV
    return ZGV and ZGV.ItemScore and ZGV.ItemScore.GearFinder
end
local function MainFrame() local gf = GearFinder() return gf and gf.MainFrame end
local function Xpie() return ns.XpieStyle and ns.XpieStyle() end
local function Kit() return ns.core.Kit end

local function ClearBackdrop(f)
    if not (f and f.GetBackdropColor) then return end
    local r, g, b = f:GetBackdropColor()
    if r then f:SetBackdropColor(r, g, b, 0) end
    local br, bg, bb = f:GetBackdropBorderColor()
    if br then f:SetBackdropBorderColor(br, bg, bb, 0) end
end

local function Hidden(region, on)
    if not region then return end
    region:SetAlpha(on and 0 or 1)
    if region.IsObjectType and region:IsObjectType("Button") then region:EnableMouse(not on) end   -- the close button only
end

-- ---------------------------------------------------------------------------
-- The kit frame: a layer just under the window (its art is all edges and
-- background; the content sits higher), title and close well above it.
-- ---------------------------------------------------------------------------
local function CreateSkin(MF)
    skin = CreateFrame("Frame", nil, MF)
    skin:SetAllPoints()
    skin:EnableMouse(false)
    local titleH = Kit().Frame(skin)

    chrome = CreateFrame("Frame", nil, MF)
    chrome:SetAllPoints()
    chrome:EnableMouse(false)
    chrome.title = chrome:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    chrome.title:SetText(TITLE)
    local close = CreateFrame("Button", nil, chrome, "UIPanelCloseButtonNoScripts")
    close:SetHitRectInsets(-4, -4, -4, -4)
    close:SetScript("OnClick", function()   -- as Zygor's close
        MF:Hide()
        HideUIPanel(CharacterFrame)
    end)
    if titleH > 0 then
        chrome.title:SetPoint("TOP", 0, -4)
        close:SetPoint("TOPRIGHT", 1, 0)
    else
        chrome.title:SetPoint("TOP", 0, -16)
        close:SetPoint("TOPRIGHT", -4, -4)
    end

    local K = Kit()
    face = CreateFrame("Frame", nil, MF, "BackdropTemplate")
    face:EnableMouse(false)
    face:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    face:SetBackdropColor(K.FACE[1], K.FACE[2], K.FACE[3], 0.55)
    face:SetBackdropBorderColor(K.BRONZE[1], K.BRONZE[2], K.BRONZE[3], 0.8)
end

local function Layer(MF)
    local level = MF:GetFrameLevel()
    local under = math.max(0, level - 1)   -- below the window (it has no art of its own then), so no ties with the face
    skin:SetFrameLevel(under)
    if skin.kitFrame then skin.kitFrame:SetFrameLevel(under) end
    chrome:SetFrameLevel(level + 10)
    local center = MF.CenterColumn
    if center then
        face:ClearAllPoints()
        face:SetPoint("TOPLEFT", center, "TOPLEFT", -CLEAR, CLEAR)
        face:SetPoint("BOTTOMRIGHT", center, "BOTTOMRIGHT", CLEAR, -CLEAR)
        face:SetFrameLevel(level)
    end
end

-- ---------------------------------------------------------------------------
-- Layout: the results clear of the title bar and the frame's edges, the
-- progress bar and settings button inside the bottom edge.
-- ---------------------------------------------------------------------------
local function Place(MF, on)
    local center, footer, progress = MF.CenterColumn, MF.FooterSettingsButton, MF.Progress
    if on then
        if center then
            center:ClearAllPoints()
            center:SetPoint("TOPLEFT", MF, "TOPLEFT", SIDE, -TOP)
            center:SetPoint("BOTTOMRIGHT", MF, "BOTTOMRIGHT", -SIDE, BOTTOM)
        end
        if footer then
            footer:ClearAllPoints()
            footer:SetPoint("BOTTOMRIGHT", MF, "BOTTOMRIGHT", -SIDE + 2, 6)
        end
        if progress then
            progress:ClearAllPoints()
            progress:SetPoint("BOTTOMLEFT", MF, "BOTTOMLEFT", SIDE - 2, 9)
        end
    else
        -- Zygor's own anchors (CreateMainFrame; ApplySkin redoes the sides)
        if center and MF.Logo and footer then
            center:ClearAllPoints()
            center:SetPoint("TOP", MF.Logo, "BOTTOM")
            center:SetPoint("BOTTOM", footer, "TOP")
        end
        if progress then
            progress:ClearAllPoints()
            progress:SetPoint("BOTTOMLEFT", MF, "BOTTOMLEFT", 5, 5)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Slot icons in the action-button frame (its mask rounds the corners).
-- ---------------------------------------------------------------------------
local function StyleIcons(MF, on)
    local K = Kit()
    if not K.HasAtlas(ICON_FRAME) then return end
    for _, button in pairs(MF.Buttons or {}) do
        local icon = button.itemicon
        if icon then
            local art = icons[button]
            if on and not art then
                local owner = button.tooltiphandler or button
                art = { border = owner:CreateTexture(nil, "OVERLAY") }
                art.border:SetAtlas(ICON_FRAME)
                art.border:SetAllPoints(icon)
                if K.HasAtlas(ICON_FRAME .. "-Mask") and owner.CreateMaskTexture then
                    art.mask = owner:CreateMaskTexture()
                    art.mask:SetAtlas(ICON_FRAME .. "-Mask")
                    art.mask:SetAllPoints(icon)
                end
                icons[button] = art
            end
            if art then
                art.border:SetShown(on)
                if art.mask then
                    if on and not art.masked then icon:AddMaskTexture(art.mask); art.masked = true
                    elseif not on and art.masked then icon:RemoveMaskTexture(art.mask); art.masked = false end
                end
            end
        end
    end
end

-- Zygor's logo stands in when a dungeon has no image: hidden in our style.
local function PlaceholderShown(image)
    local tex = image:GetTexture()
    return type(tex) == "string" and tex:lower():find("menu_no", 1, true) ~= nil
end

local function StyleImage(MF, on)
    local image = MF.DungeonImage
    if not image then return end
    if not imageHooked then
        imageHooked = true
        hooksecurefunc(image, "SetTexture", function(self)
            self:SetAlpha((styled and PlaceholderShown(self)) and 0 or 1)
        end)
    end
    image:SetAlpha((on and PlaceholderShown(image)) and 0 or 1)
end

local function SetGold(fs, on)
    if not fs then return end
    if on then
        local head = Kit().HEAD
        fs:SetTextColor(head[1], head[2], head[3])
    else
        fs:SetTextColor(1, 1, 1, 1)
    end
end

-- ---------------------------------------------------------------------------
-- The whole window, ours or Zygor's.
-- ---------------------------------------------------------------------------
local function Style()
    local MF = MainFrame()
    if not MF then return end
    local on = Xpie() and true or false
    if not on and not styled then return end
    styled = on
    if not skin then CreateSkin(MF) end
    Layer(MF)
    skin:SetShown(on)
    chrome:SetShown(on)
    face:SetShown(on)
    Hidden(MF.Logo, on)
    Hidden(MF.Title, on)
    Hidden(MF.close, on)
    Place(MF, on)
    StyleIcons(MF, on)
    StyleImage(MF, on)
    SetGold(MF.DungeonName, on)
    if on then
        ClearBackdrop(MF)
        ClearBackdrop(MF.CenterColumn)
        if ns.NativeFontsIn then ns.NativeFontsIn(MF) end
    else
        if ns.RestoreFonts then ns.RestoreFonts() end
        local gf = GearFinder()
        if gf and gf.ApplySkin then gf:ApplySkin() end   -- Zygor's backdrop, logo, sides
    end
end

-- After the window is built, each time Zygor re-skins it, and on open.
function ns.HookGearFinder()
    local gf = GearFinder()
    if hooked or not gf then return end
    hooked = true
    for _, name in ipairs({ "CreateMainFrame", "ApplySkin", "ShowFinder" }) do
        if gf[name] then
            hooksecurefunc(gf, name, function()
                if styled or Xpie() then Style() end
            end)
        end
    end
end

function ns.ApplyGearFinder()
    ns.HookGearFinder()
    Style()
end
