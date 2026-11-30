-- AddonDrawer.lua  (XpieUI-Forever)
-- The addon button drawer (from XpieHUD's MinimapButtonButton module, built
-- in here as WoW Forever has no MinimapButtonButton): a micro menu button
-- left of the micro menu, with a chest icon in the micro menu's style, that
-- opens a drawer of the addons' minimap buttons, each one a micro menu button
-- (the micro button background, its round minimap border, background and
-- highlight faded out, neighbours overlapping 5px as in the micro menu).
-- A Tweaks-tab setting (tweaks.addonDrawer); off puts every button back.
--
-- Collected: every LibDBIcon button (hidden ones too), and any other addon's
-- button on the minimap (named, not Blizzard's: issecurevariable). Each is
-- re-parented to the drawer and laid out there; LibDBIcon moving it back
-- (its own position updates) is undone the next frame. Blizzard's minimap
-- buttons are never touched. Nothing here is protected or an Edit Mode frame.
--
-- The game's Addon Compartment (the numbered "AddOns" button by the
-- minimap) is folded in too: each entry in its registeredAddons that isn't
-- already in the drawer as a minimap button gets a drawer button of its own,
-- calling the entry's func/funcOnEnter/funcOnLeave as the native menu does
-- (func(owner, { buttonName = mouse button }, owner), as LibDBIcon's entries
-- expect). The native button is faded out by alpha, its mouse off, while
-- the drawer is on.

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
local TOOLTIP_TITLE = "Addon Buttons"
local NO_ICON = 134400          -- the question mark, for a compartment entry without an icon

-- Round minimap-button chrome faded out on drawer buttons.
local CHROME = {
    [136430] = true, ["interface\\minimap\\minimap-trackingborder"] = true,
    [136467] = true, ["interface\\minimap\\ui-minimap-background"] = true,
    [136477] = true, ["interface\\minimap\\ui-minimap-zoombutton-highlight"] = true,
}

local main, drawer
local collected = {}            -- [button] = its own state, to put back
local known = {}                -- [button] = { art, hooked }: made once per button
local order = {}                -- collected buttons
local entryButtons = {}         -- [compartment entry] = our drawer button for it
local placed = {}               -- the last layout: { frame, key, kind } (for /xui drawer)
local skipped = {}              -- compartment entries left out: { text, why } (for /xui drawer)
local hover, down = false, false
local guard = false             -- our own SetPoint calls
local layoutQueued = false
local compartmentHooked, compartmentGuard = false, false

local function On()
    return XpieUIForeverDB and XpieUIForeverDB.tweaks and XpieUIForeverDB.tweaks.addonDrawer
end

-- Lowercase letters and digits only (colour codes and inline icons out):
-- the sort key, and what names are matched on.
local function Squash(text)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return (text:lower():gsub("[^%w]", ""))
end

-- A texture path as GetTexture gives it back, to compare: lowercase,
-- backslashes, no extension. File IDs pass through.
local function NormPath(path)
    if type(path) ~= "string" then return path end
    return (path:lower():gsub("/", "\\"):gsub("%.%w+$", ""))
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

local function Tweaks() return XpieUIForeverDB.tweaks end

-- Where the user dragged it (bottom left, in its own scale), or by the
-- micro menu: left of it, or above it on a vertical one.
local function PlaceMain()
    if not (main and MicroMenu) or main.dragging then return end
    main:SetScale(MicroMenu:GetEffectiveScale() / UIParent:GetEffectiveScale())
    main:ClearAllPoints()
    local pos = Tweaks().drawerPos
    if type(pos) == "table" and pos.x and pos.y then
        main:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    elseif MicroMenu.isHorizontal == false then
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
    drawer:SetPoint("CENTER", main, "CENTER")   -- grid cell 1x1, the chest's own
    drawer:Hide()
    drawer:SetScript("OnShow", UpdateMain)
    drawer:SetScript("OnHide", UpdateMain)

    -- unlocked: left-drag moves it; the click that ends a drag doesn't toggle
    main:SetMovable(true)
    main:SetClampedToScreen(true)
    if main.SetDontSavePosition then main:SetDontSavePosition(true) end   -- ours, not layout-local.txt
    main:RegisterForDrag("LeftButton")
    main:SetScript("OnDragStart", function(self)
        if Tweaks().drawerLocked or InCombatLockdown() then return end
        self.dragging = true
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        self:StartMoving()
    end)
    main:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self:StopMovingOrSizing()
        self.dragging = false
        self.dragged = true
        Tweaks().drawerPos = { x = self:GetLeft(), y = self:GetBottom() }
        PlaceMain()
    end)

    main:SetScript("OnClick", function(self)
        if self.dragged then self.dragged = false; return end
        if drawer:IsShown() then
            drawer:Hide()
        else
            Collect()
            Layout()
            drawer:Show()
        end
        if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
    end)
    main:SetScript("OnMouseDown", function(self) self.dragged = false; down = true; UpdateMain() end)
    main:SetScript("OnMouseUp", function() down = false; UpdateMain() end)
    main:SetScript("OnEnter", function(self)
        hover = true
        UpdateMain()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(TOOLTIP_TITLE)
        if not Tweaks().drawerLocked then GameTooltip:AddLine("Drag to move", 0.5, 0.5, 0.5) end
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
        if On() and main then Layout() end
    end)
end

local function Take(button, isLib)
    local k = known[button] or {}
    known[button] = k
    local s = { parent = button:GetParent(), points = {}, alphas = {}, strata = button:GetFrameStrata(),
        alpha = button:GetAlpha(), shown = button:IsShown(), lib = isLib,
        key = Squash((button:GetName():gsub("^LibDBIcon10_", ""))) }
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
    if s.lib and not s.shown then button:Hide() end   -- hidden on the minimap before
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

-- Every addon button on the minimap: all of LibDBIcon's (shown or hidden
-- there), and any other addon's that's showing.
Collect = function()
    local candidates, isLib = {}, {}
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and lib.GetButtonList then
        for _, name in ipairs(lib:GetButtonList()) do
            local b = lib:GetMinimapButton(name)
            if b then candidates[#candidates + 1] = b; isLib[b] = true end
        end
    end
    for _, parent in ipairs({ Minimap, MinimapBackdrop, MinimapCluster }) do
        if parent then
            for _, child in ipairs({ parent:GetChildren() }) do candidates[#candidates + 1] = child end
        end
    end
    for _, b in ipairs(candidates) do
        if Wanted(b) and (isLib[b] or b:IsShown()) then Take(b, isLib[b]) end
    end
end

-- ---------------------------------------------------------------------------
-- Addon Compartment entries
-- ---------------------------------------------------------------------------
local function SetIcon(texture, icon)
    texture:SetTexCoord(0, 1, 0, 1)
    if type(icon) == "string" and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(icon) then
        texture:SetAtlas(icon)
    else
        texture:SetTexture(icon or NO_ICON)
    end
end

local function MakeEntryButton(entry)
    local b = CreateFrame("Button", nil, drawer)
    b.entry = entry
    b.art = MicroArt(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(DRAWER_ICON, DRAWER_ICON)
    b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        ShowArt(self.art, true, true, self.down)
        local e = self.entry
        if e.funcOnEnter then
            e.funcOnEnter(self, e)
        else
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(e.text or "")
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.down = false
        ShowArt(self.art, true, false, false)
        local e = self.entry
        if e.funcOnLeave then e.funcOnLeave(self, e) end
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    b:SetScript("OnMouseDown", function(self) self.down = true; ShowArt(self.art, true, true, true) end)
    b:SetScript("OnMouseUp", function(self)
        self.down = false
        ShowArt(self.art, true, self:IsMouseOver(), false)
    end)
    b:SetScript("OnClick", function(self, mouseButton)
        local e = self.entry
        if e.func then e.func(self, { buttonName = mouseButton }, self) end
    end)
    entryButtons[entry] = b
    return b
end

-- What the minimap buttons in the drawer already stand for: their names,
-- their icons, and LibDBIcon's compartment entries for them.
local function DrawerKeys()
    local names, icons, entries = {}, {}, {}
    for button, s in pairs(collected) do
        names[s.key] = true
        for _, region in ipairs({ button:GetRegions() }) do
            if region:IsObjectType("Texture") and not s.art.own[region] then
                local t = NormPath(region:GetTexture())
                if t then icons[t] = true end
            end
        end
        if button.compartmentData then entries[button.compartmentData] = true end
    end
    return names, icons, entries
end

-- Why an entry is already in the drawer as a minimap button, or nil.
local function Duplicate(entry, names, icons, entries)
    if entries[entry] then return "LibDBIcon button" end
    local icon = NormPath(entry.icon)
    if icon and icons[icon] then return "same icon as a minimap button" end
    local text = Squash(entry.text)
    if #text >= 4 then
        for name in pairs(names) do
            if name:find(text, 1, true) then return "minimap button " .. name end
        end
    end
end

-- A drawer button for each compartment entry not already in the drawer.
local function SyncEntries(items)
    wipe(skipped)
    local seen = {}
    local list = AddonCompartmentFrame and AddonCompartmentFrame.registeredAddons
    if type(list) == "table" then
        local names, icons, entries = DrawerKeys()
        for _, entry in ipairs(list) do
            if type(entry) == "table" then
                local why = Duplicate(entry, names, icons, entries)
                if why then
                    skipped[#skipped + 1] = { text = entry.text, why = why }
                else
                    local b = entryButtons[entry] or MakeEntryButton(entry)
                    SetIcon(b.icon, entry.icon)   -- LibDBIcon changes an entry's icon in place
                    b:RegisterForClicks(entry.registerForAnyClick and "AnyUp" or "LeftButtonUp")
                    ShowArt(b.art, true, false, false)
                    b:SetFrameLevel(drawer:GetFrameLevel() + 2)
                    b:Show()
                    seen[entry] = true
                    items[#items + 1] = { frame = b, key = Squash(entry.text), kind = "compartment" }
                end
            end
        end
    end
    for entry, b in pairs(entryButtons) do
        if not seen[entry] then b:Hide() end
    end
end

-- The native compartment button: faded out by alpha with its mouse off
-- (never Hide: other addons read it, and it sits in the minimap cluster).
local function FadeCompartment(fade)
    local c = AddonCompartmentFrame
    if not c then return end
    if not compartmentHooked then
        compartmentHooked = true
        hooksecurefunc(c, "SetAlpha", function(self)
            if On() and not compartmentGuard then
                compartmentGuard = true
                self:SetAlpha(0)
                compartmentGuard = false
            end
        end)
        -- entries added or removed later (LibDBIcon, late addons)
        if c.RegisterAddon then hooksecurefunc(c, "RegisterAddon", QueueLayout) end
        if c.UpdateDisplay then hooksecurefunc(c, "UpdateDisplay", QueueLayout) end
    end
    compartmentGuard = true
    c:SetAlpha(fade and 0 or 1)
    compartmentGuard = false
    c:EnableMouse(not fade)
end

-- A grid of the Tweaks tab's rows and columns with the chest button in its
-- bottom right cell (1x1): column 1 goes up from the chest, the columns to
-- its left start level with the chest. Buttons fill a column (bottom up)
-- before the next one; more buttons than cells make every column taller.
-- Cells are a micro button less the overlap apart (as the micro menu).
-- Minimap buttons and compartment entries together, by name.
Layout = function()
    local items = {}
    for _, button in ipairs(order) do
        local s = collected[button]
        if s then
            if s.lib and not button:IsShown() then button:Show() end   -- every LibDBIcon addon, hidden or not
            if button:IsShown() then items[#items + 1] = { frame = button, key = s.key, kind = "minimap" } end
        end
    end
    SyncEntries(items)
    table.sort(items, function(a, b) return a.key < b.key end)
    placed = items

    local t = Tweaks()
    local columns = math.max(1, t.drawerColumns or 2)
    local rows = math.max(1, t.drawerRows or 9, math.ceil((#items + 1) / columns))
    local w = (MICRO_W - MICRO_OVERLAP) * (t.drawerGrowX == "RIGHT" and 1 or -1)
    local h = (MICRO_H - MICRO_OVERLAP) * (t.drawerGrowY == "DOWN" and -1 or 1)
    guard = true
    for n, item in ipairs(items) do
        local cell = n            -- cell 0 is the chest's
        local col, row = math.floor(cell / rows), cell % rows
        item.frame:SetSize(math.abs(w), math.abs(h))
        item.frame:ClearAllPoints()
        item.frame:SetPoint("CENTER", drawer, "CENTER", col * w, row * h)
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
        FadeCompartment(true)
    elseif main then
        FadeCompartment(false)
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

-- XpieUI's own button: an Addon Compartment entry (so it's in the drawer,
-- or the native list with the drawer off) that opens the settings window.
-- Registered here rather than in the TOC, so a /reload picks it up.
if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
    AddonCompartmentFrame:RegisterAddon({
        text = "XpieUI Forever",
        icon = "Interface\\Icons\\INV_Misc_Gear_01",
        notCheckable = true,
        func = function() addon:OpenSettings() end,
        funcOnEnter = function(owner)
            GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
            GameTooltip:SetText("XpieUI Forever")
            GameTooltip:AddLine("Click to open the settings (/xui)", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end,
        funcOnLeave = function() GameTooltip:Hide() end,
    })
end

-- /xui drawer: what's in the drawer, and the compartment entries left out
-- as already there.
addon:RegisterCommand("drawer", function()
    if not (On() and main) then
        addon:Print("The addon button drawer is off (General > Tweaks).")
        return
    end
    Collect()
    Layout()
    addon:Print(("Drawer: %d buttons"):format(#placed))
    for _, item in ipairs(placed) do
        addon:Print(("  %s (%s)"):format(item.key, item.kind))
    end
    for _, e in ipairs(skipped) do
        addon:Print(("  |cff888888skipped %s: %s|r"):format(tostring(e.text), e.why))
    end
end, "List the addon button drawer's buttons (testing)")
