-- Menus.lua  (XpieUI-Forever_Zygor module)
-- Zygor's popup menus (its UIDropDownFork lists: the viewer's gear menu and
-- its submenus, the world map button's menu, ...) in the XpieUI style:
--   * Blizzard's tooltip look behind each list (the core tooltip panel), in
--     place of Zygor's dark rounded box
--   * Blizzard's font
--   * Zygor's white glyph icons (its TitleButtons set) and submenu arrows
--     tinted gold; other icons (NPCs, classes, ...) keep their colours
--   * Blizzard's dropdown check and radio marks (UI-DropDownRadioChecks)
-- Zygor re-skins every list each time one opens (UIDropDownFork_ApplySkin,
-- post-hooked here), so Original needs no clean-up: our panels just hide.

local _, ns = ...

local TOOLTIP_OPACITY = 90
local CHECKS = "Interface\\Common\\UI-DropDownRadioChecks"
local CHECK_COORDS = {
    check   = { 0, 0.5, 0, 0.5 },   on  = { 0, 0.5, 0.5, 1 },     -- check box, radio: on
    uncheck = { 0.5, 1, 0, 0.5 },   off = { 0.5, 1, 0.5, 1 },     -- check box, radio: off
}

local hooked = false
local panels = {}            -- [level] = core tooltip panel
local glyphID                -- the file id of Zygor's glyph sheet, as GetTexture reports it

local function GlyphID()
    if glyphID == nil then
        local sets = _G.ZGV and _G.ZGV.ButtonSets
        local file = sets and sets.TitleButtons and sets.TitleButtons.file
        if not file then return nil end
        local probe = UIParent:CreateTexture()
        probe:SetTexture(file)
        glyphID = probe:GetTexture() or false
        probe:Hide()
    end
    return glyphID or nil
end

local function TooltipStyle()
    return { look = "tooltip", opacity = TOOLTIP_OPACITY, border = true, padding = 0, header = false, title = "" }
end

local function Gold(region)
    if region then region:SetVertexColor(NORMAL_FONT_COLOR:GetRGB()) end
end

local function StyleButton(name)
    local text = _G[name .. "NormalText"]
    if text and text.GetFont then
        local _, size, flags = text:GetFont()
        text:SetFont(STANDARD_TEXT_FONT, size or 12, flags or "")
    end
    local icon = _G[name .. "Icon"]
    local glyph = GlyphID()
    if icon and glyph and icon:GetTexture() == glyph then Gold(icon) end
    local arrow = _G[name .. "ExpandArrow"]
    if arrow and arrow.GetNormalTexture then Gold(arrow:GetNormalTexture()) end
    local check, uncheck = _G[name .. "Check"], _G[name .. "UnCheck"]
    if check then
        check:SetTexture(CHECKS)
        check:SetTexCoord(unpack(check.isNotRadio and CHECK_COORDS.check or CHECK_COORDS.on))
    end
    if uncheck then
        uncheck:SetTexture(CHECKS)
        uncheck:SetTexCoord(unpack(uncheck.isNotRadio and CHECK_COORDS.uncheck or CHECK_COORDS.off))
    end
end

local function StyleLists()
    local on = ns.XpieStyle and ns.XpieStyle()
    -- Zygor's level count is a local of its library (and grows on demand):
    -- walk the lists until one doesn't exist.
    local level = 0
    while _G["DropDownForkList" .. (level + 1)] do
        level = level + 1
        local listName = "DropDownForkList" .. level
        local bg = _G[listName .. "MenuBackdrop"]
        local panel = panels[level]
        if bg and on then
            if not panel then
                panel = ns.core:CreatePanel()
                panels[level] = panel
                panel:Attach(bg)
            end
            panel:SetStyle(TooltipStyle())
            panel:SetActive(true)
            if bg.SetBackdropColor then
                bg:SetBackdropColor(0, 0, 0, 0)
                bg:SetBackdropBorderColor(0, 0, 0, 0)
            end
            local b = 1
            while _G[listName .. "Button" .. b] do
                StyleButton(listName .. "Button" .. b)
                b = b + 1
            end
        elseif panel then
            panel:SetActive(false)
        end
    end
end

function ns.HookMenus()
    if hooked or not _G.UIDropDownFork_ApplySkin then return end
    hooked = true
    hooksecurefunc("UIDropDownFork_ApplySkin", function() ns.core:SafeCall(StyleLists) end)
end
