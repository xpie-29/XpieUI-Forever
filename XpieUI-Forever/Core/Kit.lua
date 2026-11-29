-- Kit.lua  (XpieUI-Forever)
-- The settings kit's pieces: Blizzard art put together the way OpenMap's
-- settings panel does (docs/settings-kit.md). The settings window and page
-- controls (Settings.lua, Widgets.lua) are built from these, and a module's
-- own window can use them directly (XpieUI.Kit).
--
--   Kit.Frame(f)                 the world map's metal frame + rock background; returns the title bar's height
--   Kit.Rule(parent[, vertical]) a thin bronze line
--   Kit.SectionHead(parent)      gold heading + bronze rule to the column's edge (:Place(x, y, width))
--   Kit.CheckBox(parent)         Forever's options check box (checkbox-minimal)
--   Kit.FramedIcon(owner, size)  an icon texture in the action-button frame
--   Kit.SetIcon(tex, name)       an Interface\Icons name (misses fall back to the question mark, listed by /xui icons)
--   Kit.Tab(parent, text)        Forever's options tab (MinimalTabTemplate)
--   Kit.ScrollBar(scroll, parent) a slim scroll bar for a plain ScrollFrame
--   Kit.Tip(owner, anchor, title, text) / Kit.HideTip(owner)
-- Every piece falls back to older Blizzard art if this client lacks the new.

local _, addon = ...

local Kit = {}
addon.Kit = Kit

Kit.BRONZE = { 0.66, 0.49, 0.28 }
Kit.LIT    = { 1, 0.82, 0.30 }
Kit.HEAD   = { 0.96, 0.80, 0.50 }
Kit.FACE   = { 0.08, 0.06, 0.04, 0.92 }
Kit.MUTED  = "|cff998866"            -- the version after a title

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end
Kit.HasAtlas = HasAtlas

-- ---------------------------------------------------------------------------
-- Frame: the world map's border kit (ButtonFrameTemplateNoPortrait nine-slice,
-- its own 21px title bar) over Blizzard's rock background, darkened so small
-- text reads. Fallback: the classic dialog's gold border (no title bar).
-- ---------------------------------------------------------------------------
function Kit.Frame(f)
    local util = _G.NineSliceUtil
    local layout = util and util.GetLayout and util.GetLayout("ButtonFrameTemplateNoPortrait") and "ButtonFrameTemplateNoPortrait"
    if layout then
        local ok, nine = pcall(CreateFrame, "Frame", nil, f, "NineSlicePanelTemplate")
        if ok and nine and pcall(util.ApplyLayoutByName, nine, layout) then
            nine:SetAllPoints()
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetPoint("TOPLEFT", 6, -21)
            bg:SetPoint("BOTTOMRIGHT", -2, 3)
            if bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT") == false then
                bg:SetColorTexture(0.1, 0.09, 0.08, 1)
            end
            bg:SetHorizTile(true)
            bg:SetVertTile(true)
            local shade = f:CreateTexture(nil, "BACKGROUND", nil, 1)
            shade:SetAllPoints(bg)
            shade:SetColorTexture(0, 0, 0, 0.45)
            f.kitFrame = nine
            return 21
        end
    end
    local backdrop = CreateFrame("Frame", nil, f, "BackdropTemplate")
    backdrop:SetAllPoints()
    backdrop:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    backdrop:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    f.kitFrame = backdrop
    return 0
end

-- ---------------------------------------------------------------------------
-- Rules and section headings
-- ---------------------------------------------------------------------------
function Kit.Rule(parent, vertical)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(Kit.BRONZE[1], Kit.BRONZE[2], Kit.BRONZE[3], 0.5)
    if vertical then t:SetWidth(1) else t:SetHeight(1) end
    return t
end

local SectionHeadMixin = {}
function SectionHeadMixin:Place(x, y, width)
    self.text:ClearAllPoints()
    self.text:SetPoint("TOPLEFT", self.parent, "TOPLEFT", x + 2, y)
    self.rule:SetWidth(math.max(1, width - 10 - (self.text:GetStringWidth() or 60)))
    self.text:Show()
    self.rule:Show()
end
function SectionHeadMixin:Hide() self.text:Hide(); self.rule:Hide() end

function Kit.SectionHead(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetTextColor(Kit.HEAD[1], Kit.HEAD[2], Kit.HEAD[3])
    fs:SetText(text or "")
    local rule = Kit.Rule(parent)
    rule:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    return Mixin({ parent = parent, text = fs, rule = rule }, SectionHeadMixin)
end

-- ---------------------------------------------------------------------------
-- Check box: Forever's options box (checkbox-minimal / checkmark-minimal),
-- else the classic one.
-- ---------------------------------------------------------------------------
function Kit.CheckBox(parent)
    if not HasAtlas("checkbox-minimal") then
        local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        return cb
    end
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(20, 20)
    local function Tex(atlas, layer, blend, alpha)
        local t = cb:CreateTexture(nil, layer)
        t:SetAtlas(atlas)
        t:SetAllPoints()
        if blend then t:SetBlendMode(blend) end
        if alpha then t:SetAlpha(alpha) end
        return t
    end
    cb:SetNormalTexture(Tex("checkbox-minimal", "BACKGROUND"))
    cb:SetPushedTexture(Tex("checkbox-minimal", "BACKGROUND"))
    cb:SetHighlightTexture(Tex("checkbox-minimal", "HIGHLIGHT", "ADD", 0.25))
    cb:SetCheckedTexture(Tex("checkmark-minimal", "ARTWORK"))
    if HasAtlas("checkmark-minimal-disabled") then
        cb:SetDisabledCheckedTexture(Tex("checkmark-minimal-disabled", "ARTWORK"))
    end
    return cb
end

-- ---------------------------------------------------------------------------
-- Icons: Blizzard's spell and item icons in the action-button frame.
-- ---------------------------------------------------------------------------
local FRAME_ATLAS = "UI-HUD-ActionBar-IconFrame"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
Kit.missingIcons = {}           -- [name] = true: names this client hasn't got

function Kit.SetIcon(tex, name)
    local path = name and (name:find("\\", 1, true) and name or ("Interface\\Icons\\" .. name)) or QUESTION
    if tex:SetTexture(path) == false then
        if name then Kit.missingIcons[name] = true end
        tex:SetTexture(QUESTION)
    end
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)   -- the icons' own edge trimmed, as on action buttons
end

function Kit.FramedIcon(owner, size)
    size = size or 16
    local icon = owner:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    local border = owner:CreateTexture(nil, "OVERLAY")
    if HasAtlas(FRAME_ATLAS) then
        border:SetAtlas(FRAME_ATLAS)
        border:SetAllPoints(icon)
        if HasAtlas(FRAME_ATLAS .. "-Mask") and owner.CreateMaskTexture then
            local mask = owner:CreateMaskTexture()
            mask:SetAtlas(FRAME_ATLAS .. "-Mask")
            mask:SetAllPoints(icon)
            icon:AddMaskTexture(mask)
        end
    else
        border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        local o = size * 14 / 36          -- the slot art: 64px round a 36px button
        border:SetPoint("TOPLEFT", icon, "TOPLEFT", -o, o)
        border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", o, -o)
    end
    icon.border = border
    return icon
end

-- ---------------------------------------------------------------------------
-- Tabs: Forever's options tabs, else red buttons.
-- ---------------------------------------------------------------------------
function Kit.Tab(parent, text)
    local ok, b = pcall(CreateFrame, "Button", nil, parent, "MinimalTabTemplate")
    if ok and b and b.Text then
        b.Text:SetText(text)
        b:SetWidth(math.max(84, (b.Text:GetStringWidth() or 40) + 40))
    else
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(math.max(100, 0), 22)
        b:SetText(text)
        b:SetWidth(math.max(100, (b:GetTextWidth() or 60) + 30))
    end
    function b:SetKitSelected(on)
        if self.SetSelected then self:SetSelected(on)
        elseif on then self:LockHighlight() else self:UnlockHighlight() end
    end
    return b
end

-- ---------------------------------------------------------------------------
-- Scroll bar: a slim track in the tile colour with Blizzard's knob, for a
-- plain ScrollFrame. bar:Update(contentHeight) after the content changes;
-- bar:ScrollTo(offset) scrolls both.
-- ---------------------------------------------------------------------------
function Kit.ScrollBar(scroll, parent)
    local bar = CreateFrame("Slider", nil, parent or scroll:GetParent(), "BackdropTemplate")
    bar:SetWidth(10)
    bar:SetOrientation("VERTICAL")
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    bar:SetBackdropColor(Kit.FACE[1], Kit.FACE[2], Kit.FACE[3], 0.9)
    bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    bar:GetThumbTexture():SetSize(16, 24)
    bar:SetMinMaxValues(0, 1)
    bar:SetValueStep(1)
    bar:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        if bar:IsShown() then bar:SetValue(bar:GetValue() - delta * 45) end
    end)
    function bar:Update(contentHeight)
        local view = scroll:GetHeight() or 0
        local overflow = math.max(0, (contentHeight or 0) - view)
        self:SetMinMaxValues(0, math.max(1, overflow))
        self:SetShown(overflow > 1)
        if self:GetValue() > overflow then self:SetValue(overflow) end
        if overflow <= 1 then scroll:SetVerticalScroll(0) end
    end
    function bar:ScrollTo(offset)
        local _, hi = self:GetMinMaxValues()
        offset = math.max(0, math.min(hi or 0, offset or 0))
        self:SetValue(offset)
        scroll:SetVerticalScroll(offset)
    end
    return bar
end

-- ---------------------------------------------------------------------------
-- Tooltips: the title in gold, the text wrapped in white.
-- ---------------------------------------------------------------------------
function Kit.Tip(owner, anchor, title, text)
    if not (title or text) then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    if title then GameTooltip:AddLine(title, Kit.LIT[1], Kit.LIT[2], 0) end
    if text and text ~= "" then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end

function Kit.HideTip(owner)
    if not owner or GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

-- /xui icons: which option icons this client hasn't got (shown as "?").
addon:RegisterCommand("icons", function()
    local names = {}
    for name in pairs(Kit.missingIcons) do names[#names + 1] = name end
    table.sort(names)
    if #names == 0 then
        addon:Print("Every settings icon was found.")
    else
        addon:Print("Missing settings icons: " .. table.concat(names, ", "))
    end
end, "List settings icons this client hasn't got")
