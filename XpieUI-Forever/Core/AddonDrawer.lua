-- AddonDrawer.lua  (XpieUI-Forever)
-- The addon button drawer (from XpieHUD's MinimapButtonButton module, built
-- in here as WoW Forever has no MinimapButtonButton): a micro menu button
-- left of the micro menu, with a chest icon in the micro menu's style, that
-- opens a drawer of the addons' minimap buttons, each one a micro menu button
-- (the micro button background, its round minimap border, background and
-- highlight faded out, neighbours overlapping 5px as in the micro menu).
-- A Tweaks-tab setting (tweaks.addonDrawer); off puts every button back.
--
-- Collected: LibDBIcon's buttons, and any other addon's button on the
-- minimap (named, not Blizzard's: issecurevariable). Each is re-parented to
-- the drawer and laid out there; LibDBIcon moving it back (its own position
-- updates) is undone the next frame. Blizzard's minimap buttons are never
-- touched. Nothing here is protected or an Edit Mode frame.

local _, addon = ...

-- Blizzard's micro button (MainMenuBarMicroButton): 32x40, packed by the
-- micro menu with -5 padding.
local MICRO_W, MICRO_H = 32, 40
local MICRO_OVERLAP = 5
local ATLAS_BG = "UI-HUD-MicroMenu-ButtonBG-Up"
local ATLAS_BG_PUSHED = "UI-HUD-MicroMenu-ButtonBG-Down"
local HOVER_ALPHA = 0.35
-- The chest (XpieHUD's Media/icon.tga): four 64x82 cells (up, mouseover,
-- down, disabled) on a 256x128 sheet, shown at 32x41.
local ICON_TEXTURE = "Interface\\AddOns\\XpieUI-Forever\\Media\\drawer"
local ICON_CELLS = { up = 0, mouseover = 1, down = 2 }
local ICON_CELL_W, ICON_CELL_H = 64 / 256, 82 / 128
local ICON_W, ICON_H = 32, 41
local ICON_PUSHED_HOVER_ALPHA = 0.5
local DRAWER_ICON = 20          -- addon icons in the drawer (LibDBIcon draws them 18)
local PER_COLUMN = 8            -- buttons up a column before the next one, to the left
local TOOLTIP_TITLE = "Addon Buttons"

-- Round minimap-button chrome faded out on drawer buttons.
local CHROME = {
    [136430] = true, ["interface\\minimap\\minimap-trackingborder"] = true,
    [136467] = true, ["interface\\minimap\\ui-minimap-background"] = true,
    [136477] = true, ["interface\\minimap\\ui-minimap-zoombutton-highlight"] = true,
}

local main, drawer
local collected = {}            -- [button] = its own state, to put back
local known = {}                -- [button] = { art, hooked }: made once per button
local order = {}                -- collected buttons in a stable order
local hover, down = false, false
local guard = false             -- our own SetPoint calls
local layoutQueued = false

local function On()
    return XpieUIForeverDB and XpieUIForeverDB.tweaks and XpieUIForeverDB.tweaks.addonDrawer
end

-- ---------------------------------------------------------------------------
-- Micro button art (XpieHUD_Core MinimapButtons.lua)
-- ---------------------------------------------------------------------------
local function MicroArt(frame)
    local art = {}
    art.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    art.bg:SetAtlas(ATLAS_BG, true)
    art.bg:SetPoint("CENTER")
    art.pushed = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    art.pushed:SetAtlas(ATLAS_BG_PUSHED, true)
    art.pushed:SetPoint("CENTER")
    art.glow = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    art.glow:SetPoint("CENTER")
    art.glow:SetBlendMode("ADD")
    art.glow:SetAlpha(HOVER_ALPHA)
    art.own = { [art.bg] = true, [art.pushed] = true, [art.glow] = true }
    return art
end

local function ShowArt(art, on, isHover, pushed)
    art.bg:SetShown(on and not pushed)
    art.pushed:SetShown(on and pushed)
    if on and isHover then art.glow:SetAtlas(pushed and ATLAS_BG_PUSHED or ATLAS_BG, true) end
    art.glow:SetShown(on and isHover)
end

-- ---------------------------------------------------------------------------
-- Main button
-- ---------------------------------------------------------------------------
local function SetCell(texture, state)
    local i = ICON_CELLS[state]
    texture:SetTexCoord(i * ICON_CELL_W, (i + 1) * ICON_CELL_W, 0, ICON_CELL_H)
end

local function UpdateMain()
    if not main then return end
    local open = drawer and drawer:IsShown()
    local pushed = down or open
    ShowArt(main.art, true, false, pushed)
    SetCell(main.icon, pushed and "down" or (hover and "mouseover" or "up"))
    main.iconHighlight:SetShown(pushed and hover)
end

local function PlaceMain()
    if not (main and MicroMenu) then return end
    main:SetScale(MicroMenu:GetEffectiveScale() / UIParent:GetEffectiveScale())
    main:ClearAllPoints()
    if MicroMenu.isHorizontal == false then
        main:SetPoint("BOTTOMLEFT", MicroMenu, "TOPLEFT", 0, -MICRO_OVERLAP)
    else
        main:SetPoint("TOPRIGHT", MicroMenu, "TOPLEFT", MICRO_OVERLAP, 0)
    end
end

local Collect, Layout

local function CreateMain()
    main = CreateFrame("Button", "XpieUIAddonDrawerButton", UIParent)
    main:SetSize(MICRO_W, MICRO_H)
    main:SetFrameStrata("MEDIUM")
    main.art = MicroArt(main)
    main.icon = main:CreateTexture(nil, "ARTWORK", nil, 1)
    main.icon:SetTexture(ICON_TEXTURE)
    main.icon:SetSize(ICON_W, ICON_H)
    main.icon:SetPoint("CENTER")
    main.iconHighlight = main:CreateTexture(nil, "ARTWORK", nil, 2)
    main.iconHighlight:SetTexture(ICON_TEXTURE)
    main.iconHighlight:SetSize(ICON_W, ICON_H)
    main.iconHighlight:SetPoint("CENTER")
    main.iconHighlight:SetBlendMode("ADD")
    main.iconHighlight:SetAlpha(ICON_PUSHED_HOVER_ALPHA)
    SetCell(main.iconHighlight, "down")

    drawer = CreateFrame("Frame", nil, main)
    drawer:SetSize(1, 1)
    drawer:SetPoint("BOTTOMRIGHT", main, "TOPRIGHT", 0, -MICRO_OVERLAP)
    drawer:Hide()
    drawer:SetScript("OnShow", UpdateMain)
    drawer:SetScript("OnHide", UpdateMain)

    main:SetScript("OnClick", function()
        if drawer:IsShown() then
            drawer:Hide()
        else
            Collect()
            Layout()
            drawer:Show()
        end
        if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
    end)
    main:SetScript("OnMouseDown", function() down = true; UpdateMain() end)
    main:SetScript("OnMouseUp", function() down = false; UpdateMain() end)
    main:SetScript("OnEnter", function(self)
        hover = true
        UpdateMain()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(TOOLTIP_TITLE)
        GameTooltip:Show()
    end)
    main:SetScript("OnLeave", function(self)
        hover, down = false, false
        UpdateMain()
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)

    if MicroMenu then
        hooksecurefunc(MicroMenu, "Layout", function() if On() then PlaceMain() end end)
        if MicroMenu.UpdateScale then
            hooksecurefunc(MicroMenu, "UpdateScale", function() if On() then PlaceMain() end end)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Drawer buttons
-- ---------------------------------------------------------------------------
local function IsChrome(region, button)
    if region == button.border or region == button.background then return true end
    local texture = region:GetTexture()
    if type(texture) == "string" then texture = texture:lower():gsub("/", "\\") end
    return texture ~= nil and CHROME[texture] == true
end

local function QueueLayout()
    if layoutQueued then return end
    layoutQueued = true
    C_Timer.After(0, function()
        layoutQueued = false
        if On() then Layout() end
    end)
end

local function Take(button)
    local k = known[button] or {}
    known[button] = k
    local s = { parent = button:GetParent(), points = {}, alphas = {}, strata = button:GetFrameStrata(),
        alpha = button:GetAlpha() }
    s.w, s.h = button:GetSize()
    for i = 1, button:GetNumPoints() do s.points[i] = { button:GetPoint(i) } end
    if button.icon and button.icon.GetSize then s.iconW, s.iconH = button.icon:GetSize() end
    s.dragStart = button:GetScript("OnDragStart")
    collected[button] = s
    order[#order + 1] = button

    -- the round chrome out (by alpha), the micro button art in
    for _, region in ipairs({ button:GetRegions() }) do
        if region:IsObjectType("Texture") and region ~= button.icon and IsChrome(region, button) then
            s.alphas[region] = region:GetAlpha()
            region:SetAlpha(0)
        end
    end
    local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
    if highlight then
        s.alphas[highlight] = highlight:GetAlpha()
        highlight:SetAlpha(0)
    end
    k.art = k.art or MicroArt(button)
    s.art = k.art
    ShowArt(s.art, true, false, false)
    button:SetAlpha(1)   -- shown in full in the drawer (some fade minimap buttons till hovered)
    if not k.hooked then
        k.hooked = true
        button:HookScript("OnEnter", function(self)
            local c = collected[self]
            if c then ShowArt(c.art, true, true, c.down) end
        end)
        button:HookScript("OnLeave", function(self)
            local c = collected[self]
            if c then c.down = false; ShowArt(c.art, true, false, false) end
        end)
        button:HookScript("OnMouseDown", function(self)
            local c = collected[self]
            if c then c.down = true; ShowArt(c.art, true, true, true) end
        end)
        button:HookScript("OnMouseUp", function(self)
            local c = collected[self]
            if c then c.down = false; ShowArt(c.art, true, true, false) end
        end)
        -- the addon (LibDBIcon) putting it back on the minimap: ours again
        hooksecurefunc(button, "SetPoint", function(self)
            if not guard and collected[self] then QueueLayout() end
        end)
        button:HookScript("OnShow", function(self) if collected[self] then QueueLayout() end end)
        button:HookScript("OnHide", function(self) if collected[self] then QueueLayout() end end)
    end
    button:SetScript("OnDragStart", nil)   -- no dragging round the minimap from the drawer
    if button.icon and s.iconW then button.icon:SetSize(DRAWER_ICON, DRAWER_ICON) end
    button:SetParent(drawer)
    button:SetFrameStrata(main:GetFrameStrata())
    button:SetFrameLevel(drawer:GetFrameLevel() + 2)
end

local function Give(button)
    local s = collected[button]
    collected[button] = nil
    for region, alpha in pairs(s.alphas) do region:SetAlpha(alpha) end
    ShowArt(s.art, false, false, false)
    button:SetScript("OnDragStart", s.dragStart)
    button:SetAlpha(s.alpha)
    if button.icon and s.iconW then button.icon:SetSize(s.iconW, s.iconH) end
    button:SetParent(s.parent)
    button:SetFrameStrata(s.strata)
    button:SetSize(s.w, s.h)
    guard = true
    button:ClearAllPoints()
    for _, p in ipairs(s.points) do button:SetPoint(unpack(p)) end
    guard = false
end

local function Wanted(button)
    if not (button and button.IsObjectType and button:IsObjectType("Button")) then return false end
    if collected[button] or button == main then return false end
    local name = button:GetName()
    if not name then return false end
    if issecurevariable(_G, name) then return false end      -- Blizzard's own
    if button:IsProtected() then return false end
    -- a launcher button: LibDBIcon's, or named as one (not map pins, not
    -- click catchers), at a minimap button's size
    local lower = name:lower()
    local looks = name:find("^LibDBIcon") or ((lower:find("minimap") or lower:find("button$")) and not lower:find("catcher"))
    if not looks then return false end
    local w, h = button:GetSize()
    return w >= 16 and w <= 40 and h >= 16 and h <= 40
end

-- Every addon button on the minimap (LibDBIcon's and any other addon's).
Collect = function()
    local candidates = {}
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and lib.GetButtonList then
        for _, name in ipairs(lib:GetButtonList()) do
            local b = lib:GetMinimapButton(name)
            if b then candidates[#candidates + 1] = b end
        end
    end
    for _, parent in ipairs({ Minimap, MinimapBackdrop, MinimapCluster }) do
        if parent then
            for _, child in ipairs({ parent:GetChildren() }) do candidates[#candidates + 1] = child end
        end
    end
    for _, b in ipairs(candidates) do
        if Wanted(b) and b:IsShown() then Take(b) end
    end
    table.sort(order, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end)
end

-- Up from the main button in columns of PER_COLUMN, the next column to the
-- left, each button a micro button less the overlap (as the micro menu).
Layout = function()
    local w, h = MICRO_W - MICRO_OVERLAP, MICRO_H - MICRO_OVERLAP
    local n = 0
    guard = true
    for _, button in ipairs(order) do
        if collected[button] and button:IsShown() then
            local col, row = math.floor(n / PER_COLUMN), n % PER_COLUMN
            button:SetSize(w, h)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -col * w - MICRO_OVERLAP / 2, row * h + MICRO_OVERLAP / 2)
            n = n + 1
        end
    end
    guard = false
end

-- ---------------------------------------------------------------------------
-- Apply
-- ---------------------------------------------------------------------------
function addon:ApplyAddonDrawer()
    if On() then
        if not main then CreateMain() end
        PlaceMain()
        main:Show()
        Collect()
        Layout()
        UpdateMain()
    elseif main then
        drawer:Hide()
        main:Hide()
        for i = #order, 1, -1 do
            local button = order[i]
            if collected[button] then Give(button) end
        end
        wipe(order)
    end
end

-- Addons make their minimap buttons late: look again a little after login.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:SetScript("OnEvent", function()
    for _, delay in ipairs({ 2, 10 }) do
        C_Timer.After(delay, function()
            if On() and main then
                Collect()
                Layout()
            end
        end)
    end
end)
