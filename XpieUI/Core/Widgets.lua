-- Widgets.lua  (XpieUI)
-- Settings pages built from the settings kit (Kit.lua, docs/settings-kit.md),
-- shared by the shell and its modules:
--
--   local page = XpieUI:NewSettingsPage(bind)
--   page:Title("Zygor Guides")              -- fixed above the tabs
--   page:Status(function() return "Active" end)
--   page:Tab("Look")                         -- optional; one tab = no tab row
--                                            -- (page.showTabs = true shows it anyway)
--   page:Header("Step List")                 -- a section: gold heading + bronze rule
--   page:Checkbox({ key, label, icon, description, note })
--   page:Slider({ key, label, icon, description, min, max, step, format, range })
--                                            -- range: optional function() return min, max end, read on each refresh
--   page:Dropdown({ key, label, icon, description, values = function() return { { key, label }, ... } end })
--   page:TextInput({ key, label, icon, description, maxLetters })
--   page:ColorChoice({ key, label, icon, description, swatches })
--   page:Note(text)  page:Button(text, onClick)  page:Space(px)
--   page:PanelStyle(function() return plugin.db.panel end)
--   page:Finish()
--
-- icon: a name from Interface\Icons (e.g. "INV_Misc_Note_01").
-- description: the explanation, shown in the row's tooltip (and next to the
--   controller's arrow). note: an optional short gold line under a check
--   box's label (a string, or a function read on each refresh).
-- Sections flow into two columns, split as evenly as they go (a tab can ask
-- for one: page:Tab(name, { columns = 1 })). Layout runs again after every
-- refresh, so text set by a refresher gets its room.
--
-- bind = { get = function(key) end, set = function(key, value) end } connects
-- the controls to the shell's XpieUIDB or a plugin's plugin.db; a
-- control with opt.get / opt.set uses those instead.
--
-- Gamepad: each control registers a focus stop (AddFocus), in the order the
-- columns are read (left column, then right). The settings window moves the
-- native gold arrow between them and calls activate(button) with PAD1,
-- PADDLEFT or PADDRIGHT. With more than one tab, the tab row is the first
-- stop: left/right switch tabs. Blizzard's own gamepad navigation can't be
-- used: addon windows that join it make Blizzard's binding cleanup call
-- protected functions and get blamed for it.

local _, addon = ...
local Kit = addon.Kit

local COL_GAP = 20          -- between the two columns
local ROW_GAP = 4
local HEAD_H = 22           -- a section heading's row
local HEAD_SPACE = 10       -- above a heading that isn't a column's first
local LABEL_LINE = 20       -- icon + label line above a slider / dropdown / box
local DEFAULT_WIDTH = 600
local TAB_ROW = 32

-- ---------------------------------------------------------------------------
-- Page
-- ---------------------------------------------------------------------------
local PageMixin = {}
local pages = {}

local function NewTab(page, name, opts)
    local content = CreateFrame("Frame", nil, page.scroll)
    content:SetSize(DEFAULT_WIDTH, 1)
    content:Hide()
    local tab = { name = name, content = content, sections = {}, columns = opts and opts.columns or 2,
                  focusables = {} }
    page.tabs[#page.tabs + 1] = tab
    tab.index = #page.tabs
    page.tab, page.content, page.section = tab, content, nil
    return tab
end

function addon:NewSettingsPage(bind)
    local page = Mixin({ bind = bind, refreshers = {}, editBoxes = {}, tabs = {}, shown = 1 }, PageMixin)

    -- Hosted by the settings window; the body under the title and tabs scrolls.
    page.frame = CreateFrame("Frame")
    local sf = CreateFrame("ScrollFrame", nil, page.frame)
    page.scroll = sf
    page.bar = Kit.ScrollBar(sf, page.frame)
    page.bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, -2)
    page.bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 2)
    page.tabRule = Kit.Rule(page.frame)
    page.tabRule:Hide()
    NewTab(page, nil)
    page.focusables = page.tabs[1].focusables

    page.frame:SetScript("OnSizeChanged", function() page:LayoutFrame(); page:Layout() end)
    page.frame:SetScript("OnShow", function() page:Refresh() end)

    pages[#pages + 1] = page
    return page
end

local function Text(parent, font, width)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    return fs
end

-- Title (and an optional line under it), fixed above the tabs.
function PageMixin:Title(text, subtitle)
    self.title = self.title or Text(self.frame, "GameFontNormalLarge")
    self.title:SetText(text)
    if subtitle then
        self.subtitle = self.subtitle or Text(self.frame, "GameFontHighlightSmall")
        self.subtitle:SetText(subtitle)
    end
end

-- Grey text after the title, refreshed on show (e.g. "Status: Active").
function PageMixin:Status(getText)
    self.status = self.status or Text(self.frame, "GameFontHighlightSmall")
    self.refreshers[#self.refreshers + 1] = function() self.status:SetText(getText() or "") end
    return self.status
end

-- A tab: everything after it goes on it. The page's first Tab names the tab
-- the page started with.
function PageMixin:Tab(name, opts)
    for _, tab in ipairs(self.tabs) do      -- back to a tab the page already has
        if tab.name == name then
            self.tab, self.content, self.section, self.row = tab, tab.content, nil, nil
            return
        end
    end
    local first = self.tabs[1]
    if #self.tabs == 1 and not first.name and #first.sections == 0 then
        first.name = name
        first.columns = opts and opts.columns or 2
        self.tab, self.content, self.section = first, first.content, nil
        return
    end
    NewTab(self, name, opts)
end

-- A section in the current tab: a gold heading with a bronze rule.
function PageMixin:Header(text)
    local section = { head = Kit.SectionHead(self.content, text), rows = {} }
    local sections = self.tab.sections
    sections[#sections + 1] = section
    self.section = section
    return section.head.text
end

-- ---------------------------------------------------------------------------
-- Rows: each control is a row in the current section, laid out later at the
-- column's width. Layout(width) sizes its parts and returns its height.
-- ---------------------------------------------------------------------------
local function NewRow(page, layout, tip)
    if not page.section then
        page.section = { rows = {} }
        local sections = page.tab.sections
        sections[#sections + 1] = page.section
    end
    local row = { frame = CreateFrame("Frame", nil, page.content), Layout = layout, focus = {}, tip = tip }
    local rows = page.section.rows
    rows[#rows + 1] = row
    page.row = row
    return row
end

local function TipOf(opt)
    local text = opt.description or opt.tip
    if text == "" then text = nil end
    return { title = opt.label, text = text }
end

local function HookTip(region, row)
    if not (region and row.tip) then return end
    region:HookScript("OnEnter", function(self) Kit.Tip(self, "ANCHOR_RIGHT", row.tip.title, row.tip.text) end)
    region:HookScript("OnLeave", function(self) Kit.HideTip(self) end)
end

-- Icon and white label on a row's first line.
local function LabelLine(row, opt)
    local icon = Kit.FramedIcon(row.frame, 16)
    icon:SetPoint("TOPLEFT", 4, -2)
    Kit.SetIcon(icon, opt.icon)
    local label = Text(row.frame, "GameFontHighlight")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetWordWrap(false)
    label:SetText(opt.label or "")
    row.frame:EnableMouse(true)
    HookTip(row.frame, row)
    return icon, label
end

local function PlayCheckSound(checked)
    if SOUNDKIT then
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end
end

-- Check box, icon, label (wraps), an optional gold note under it. The whole
-- line clicks the box and lights up under the mouse.
function PageMixin:Checkbox(opt)
    local page = self
    local row
    row = NewRow(self, function(_, width)
        row.label:SetWidth(math.max(60, width - 52))
        row.note:SetWidth(math.max(60, width - 52))
        local note = type(opt.note) == "function" and opt.note() or opt.note
        row.note:SetText(note or "")
        row.note:SetShown(note ~= nil and note ~= "")
        local lineH = math.max(22, math.ceil(row.label:GetStringHeight() or 0) + 5)
        local noteH = row.note:IsShown() and math.ceil(row.note:GetStringHeight() or 0) + 2 or 0
        row.hit:SetSize(math.max(20, width - 24), lineH + noteH)
        return lineH + noteH
    end, TipOf(opt))
    local f = row.frame
    local check = Kit.CheckBox(f)
    check:SetPoint("TOPLEFT", 0, -1)
    local icon = Kit.FramedIcon(f, 16)
    icon:SetPoint("LEFT", check, "RIGHT", 4, 0)
    Kit.SetIcon(icon, opt.icon)
    row.label = Text(f, "GameFontHighlight")
    row.label:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 2)
    row.label:SetText(opt.label or "")
    row.note = Text(f, "GameFontNormalSmall")
    row.note:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -1)
    row.hit = CreateFrame("Button", nil, f)
    row.hit:SetPoint("TOPLEFT", check, "TOPRIGHT", 2, 1)
    row.hit:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.hit:SetScript("OnClick", function() check:Click() end)
    HookTip(row.hit, row)
    HookTip(check, row)
    check.Label = row.label

    check:SetScript("OnClick", function(btn)
        PlayCheckSound(btn:GetChecked())
        page:SetValue(opt, btn:GetChecked())
    end)
    self.refreshers[#self.refreshers + 1] = function() check:SetChecked(page:GetValue(opt) and true or false) end
    self:AddFocus(check, function() check:Click() end)
    return check
end

-- A list of check boxes (kept for older pages; the columns do the grid now).
function PageMixin:CheckGrid(label, opts)
    if label and label ~= "" then self:Header((label:gsub(":%s*$", ""))) end
    for _, opt in ipairs(opts) do self:Checkbox(opt) end
end

-- Icon and label, then Blizzard's minimal slider with steppers and its
-- value on the right. D-pad left/right step it.
function PageMixin:Slider(cfg)
    local page = self
    local row = NewRow(self, function() return LABEL_LINE + 30 end, TipOf(cfg))
    local _, label = LabelLine(row, cfg)

    local slider = CreateFrame("Frame", nil, row.frame, "MinimalSliderWithSteppersTemplate")
    slider:SetPoint("TOPLEFT", 0, -LABEL_LINE)
    slider:SetPoint("TOPRIGHT", -44, -LABEL_LINE)
    slider:SetHeight(28)
    if slider.Slider and slider.Slider.SetObeyStepOnDrag then slider.Slider:SetObeyStepOnDrag(true) end
    local Label = MinimalSliderWithSteppersMixin.Label
    local formatters = {
        [Label.Right] = CreateMinimalSliderFormatter(Label.Right, function(value)
            return string.format(cfg.format, value)
        end),
    }
    local steps = math.max(1, math.floor((cfg.max - cfg.min) / cfg.step + 0.5))
    slider:Init(cfg.min, cfg.min, cfg.max, steps, formatters)
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        value = math.floor((value / cfg.step) + 0.5) * cfg.step
        if not page.refreshing and page:GetValue(cfg) ~= value then
            page:SetValue(cfg, value)
        end
    end, slider)
    HookTip(slider.Slider, row)

    self:AddFocus(label, function(button)
        slider:OnStepperClicked(button ~= "PADDLEFT")
    end, true)
    self.refreshers[#self.refreshers + 1] = function()
        -- cfg.range (optional): returns min, max, read on each refresh, for a
        -- range that depends on something live (the screen's size).
        if cfg.range then
            local lo, hi = cfg.range()
            lo, hi = math.floor(lo), math.ceil(hi)
            if lo and hi and hi > lo and (lo ~= cfg.min or hi ~= cfg.max) then
                cfg.min, cfg.max = lo, hi
                steps = math.max(1, math.floor((hi - lo) / cfg.step + 0.5))
                slider:Init(page:GetValue(cfg) or lo, lo, hi, steps, formatters)
            end
        end
        slider:SetValue(page:GetValue(cfg) or cfg.min)
    end
    return slider
end

-- A red button (an action, not a setting: no icon). Returns the button.
function PageMixin:Button(text, onClick)
    local row = NewRow(self, function() return 28 end)
    local button = CreateFrame("Button", nil, row.frame, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", 2, -2)
    button:SetText(text)
    button:SetSize(math.max(120, (button:GetTextWidth() or 80) + 40), 22)
    button:SetScript("OnClick", onClick)
    self:AddFocus(button, function() if button:IsEnabled() then button:Click() end end)
    return button
end

-- A small paragraph. Returns its font string (a refresher may set its text).
function PageMixin:Note(text)
    local row
    row = NewRow(self, function(_, width)
        row.text:SetWidth(math.max(60, width - 6))
        local h = math.ceil(row.text:GetStringHeight() or 0)
        return (row.text:GetText() or "") == "" and 0 or h + 6
    end)
    row.text = Text(row.frame, "GameFontHighlightSmall")
    row.text:SetPoint("TOPLEFT", 2, 0)
    row.text:SetTextColor(0.85, 0.85, 0.85)
    row.text:SetText(text or "")
    return row.text
end

function PageMixin:Space(px)
    NewRow(self, function() return px or 10 end)
end

-- A control reads/writes through opt.get/opt.set when given (nested settings
-- such as a panel style), otherwise through the page's bind with opt.key.
function PageMixin:GetValue(opt)
    if opt.get then return opt.get() end
    return self.bind.get(opt.key)
end

function PageMixin:SetValue(opt, value)
    if opt.set then return opt.set(value) end
    self.bind.set(opt.key, value)
end

-- Blizzard's gold-arrow dropdown look (WowStyle1DropdownTemplate art:
-- common-dropdown-textholder + common-dropdown-a-button states), but a plain
-- Button that opens XpieUI's own choice list, for mouse and gamepad alike.
-- Blizzard's menu isn't used: in gamepad mode, closing a Blizzard menu opened
-- from addon code makes Blizzard's binding cleanup call protected functions
-- and XpieUI gets blamed (ADDON_ACTION_FORBIDDEN).
local ARROW = "common-dropdown-a-button"
local ARROW_STATES = { "", "-disabled", "-pressedhover", "-hover", "-pressed", "-open" }

-- If a patch renames the dropdown art, draw a plain dark box with the chat
-- frame's expand arrow instead of an invisible control.
local dropdownArtOK
local function DropdownArtExists()
    if dropdownArtOK == nil then
        dropdownArtOK = Kit.HasAtlas("common-dropdown-textholder")
        for _, state in ipairs(ARROW_STATES) do
            dropdownArtOK = dropdownArtOK and Kit.HasAtlas(ARROW .. state)
        end
    end
    return dropdownArtOK
end

local function NewDropdownButton(parent, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 25)
    local native = DropdownArtExists()
    local bg = button:CreateTexture(nil, "BACKGROUND")
    if native then
        bg:SetAtlas("common-dropdown-textholder")
        bg:SetPoint("TOPLEFT", -8, 7)
        bg:SetPoint("BOTTOMRIGHT", 8, -9)
    else
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.6)
    end
    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetPoint("RIGHT", 1, -3)
    if not native then
        arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        arrow:SetSize(16, 16)
    end
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 8, -8)
    text:SetPoint("TOPRIGHT", arrow, "LEFT")
    text:SetHeight(10)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    button.Text = text

    local over, down = false, false
    local function UpdateArrow()
        if not native then
            arrow:SetDesaturated(not button:IsEnabled())
            return
        end
        local atlas = ARROW
        if not button:IsEnabled() then atlas = ARROW .. "-disabled"
        elseif down and over then atlas = ARROW .. "-pressedhover"
        elseif over then atlas = ARROW .. "-hover"
        elseif down then atlas = ARROW .. "-pressed"
        elseif button.isOpen then atlas = ARROW .. "-open" end
        arrow:SetAtlas(atlas, true)
    end
    button.UpdateArrow = UpdateArrow
    function button:SetOpen(open) self.isOpen = open; UpdateArrow() end
    button:SetScript("OnEnter", function() over = true; UpdateArrow() end)
    button:SetScript("OnLeave", function() over = false; UpdateArrow() end)
    button:SetScript("OnMouseDown", function() down = true; UpdateArrow() end)
    button:SetScript("OnMouseUp", function() down = false; UpdateArrow() end)
    button:SetScript("OnEnable", UpdateArrow)
    button:SetScript("OnDisable", UpdateArrow)
    UpdateArrow()
    return button
end

-- Icon and label, the dropdown under them. opt.values() returns
-- { { key = ..., label = ... }, ... }.
-- Click or A opens the choice list (up/down, A picks, B cancels); D-pad
-- left/right step through the choices without opening it, unless
-- opt.confirmOnly is set (a choice with side effects, such as a reload):
-- then only click or A opens the list, and D-pad left goes back as usual.
function PageMixin:Dropdown(opt)
    local page = self
    local dropdown
    local row = NewRow(self, function(_, width)
        dropdown:SetWidth(math.max(100, math.min(width - 24, opt.width or 240)))
        return LABEL_LINE + 36
    end, TipOf(opt))
    local _, label = LabelLine(row, opt)
    dropdown = NewDropdownButton(row.frame, opt.width or 240)
    dropdown:SetPoint("TOPLEFT", 12, -LABEL_LINE - 8)
    HookTip(dropdown, row)

    local function Pick(key)
        if page:GetValue(opt) ~= key then page:SetValue(opt, key) end
        page:Refresh()
    end
    local function Open()
        local values = opt.values()
        if #values > 0 then addon:OpenChoiceList(dropdown, values, page:GetValue(opt), Pick) end
    end
    dropdown:SetScript("OnClick", function()
        if dropdown.isOpen then addon:CloseChoiceList() else Open() end
    end)

    self:AddFocus(dropdown, function(button)
        if button == "PAD1" then Open() return end
        if opt.confirmOnly then return end
        local values = opt.values()
        if #values == 0 then return end
        local current = 1
        for i, entry in ipairs(values) do
            if entry.key == page:GetValue(opt) then current = i end
        end
        local direction = button == "PADDLEFT" and -1 or 1
        Pick(values[(current - 1 + direction) % #values + 1].key)
    end, not opt.confirmOnly)

    self.refreshers[#self.refreshers + 1] = function()
        local value, text = page:GetValue(opt), ""
        for _, entry in ipairs(opt.values()) do
            if entry.key == value then text = entry.label end
        end
        dropdown.Text:SetText(text)
    end
    return dropdown
end

-- Icon and label, a one-line text box under them. Enter or clicking away
-- saves; Esc cancels.
function PageMixin:TextInput(opt)
    local page = self
    local box
    local row = NewRow(self, function(_, width)
        box:SetWidth(math.max(80, math.min(width - 24, opt.width or 220)))
        return LABEL_LINE + 30
    end, TipOf(opt))
    local _, label = LabelLine(row, opt)
    box = CreateFrame("EditBox", nil, row.frame, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", 12, -LABEL_LINE - 2)
    box:SetSize(opt.width or 220, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(opt.maxLetters or 40)
    local function Commit(eb)
        local text = strtrim(eb:GetText() or "")
        if text ~= page:GetValue(opt) then page:SetValue(opt, text) end
    end
    box:SetScript("OnEnterPressed", function(eb) Commit(eb); eb:ClearFocus() end)
    box:SetScript("OnEditFocusLost", Commit)
    box:SetScript("OnEscapePressed", function(eb)
        eb:SetText(page:GetValue(opt) or "")
        eb:ClearFocus()
    end)
    HookTip(box, row)
    self.refreshers[#self.refreshers + 1] = function()
        if not box:HasFocus() then box:SetText(page:GetValue(opt) or "") end
    end
    self.editBoxes[#self.editBoxes + 1] = box
    -- A toggles typing (a keyboard is needed to type); moving off the row,
    -- B or leaving the page saves and gives the keyboard back.
    self:AddFocus(label, function(button)
        if button ~= "PAD1" then return end
        if box:HasFocus() then box:ClearFocus() else box:SetFocus() end
    end)
    return box
end

-- Icon and label, then a row of colour swatches and a hex box ("rrggbb").
-- The value is the hex string. opt.swatches = { { hex = "9c1a1a", name =
-- "Spoken Red" }, ... }; a swatch whose value isn't a colour ("class") gives
-- rgb = function() end for its fill and boxText for the hex box.
-- Gamepad: D-pad left/right step through the swatches, A toggles the hex box.
local SWATCH, SWATCH_GAP = 20, 5

local function HexToRGB(hex)
    hex = type(hex) == "string" and hex:match("^#?(%x%x%x%x%x%x)$")
    if not hex then return nil end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
addon.HexToRGB = HexToRGB

function PageMixin:ColorChoice(opt)
    local page = self
    local row = NewRow(self, function() return LABEL_LINE + 30 end, TipOf(opt))
    local _, label = LabelLine(row, opt)

    local swatches = {}
    for index, entry in ipairs(opt.swatches) do
        local button = CreateFrame("Button", nil, row.frame)
        button:SetSize(SWATCH, SWATCH)
        button:SetPoint("TOPLEFT", 6 + (index - 1) * (SWATCH + SWATCH_GAP), -LABEL_LINE - 4)
        button.border = button:CreateTexture(nil, "BACKGROUND")
        button.border:SetAllPoints()
        button.fill = button:CreateTexture(nil, "ARTWORK")
        button.fill:SetPoint("TOPLEFT", 2, -2)
        button.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        if entry.rgb then
            local r, g, b = entry.rgb()
            button.fill:SetColorTexture(r or 1, g or 1, b or 1)
        else
            button.fill:SetColorTexture(HexToRGB(entry.hex))
        end
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        button:SetScript("OnClick", function()
            page:SetValue(opt, entry.hex)
            page:Refresh()
        end)
        button:SetScript("OnEnter", function(b) Kit.Tip(b, "ANCHOR_RIGHT", entry.name) end)
        button:SetScript("OnLeave", function(b) Kit.HideTip(b) end)
        button.hex, button.boxText = entry.hex, entry.boxText
        swatches[index] = button
    end

    local box = CreateFrame("EditBox", nil, row.frame, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", 6 + #swatches * (SWATCH + SWATCH_GAP) + 10, -LABEL_LINE - 2)
    box:SetSize(66, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(7)
    local function Commit(eb)
        local typed = strtrim(eb:GetText() or "")
        for _, swatch in ipairs(swatches) do
            if swatch.boxText and typed:lower() == swatch.boxText:lower() then
                if swatch.hex ~= page:GetValue(opt) then page:SetValue(opt, swatch.hex) end
                page:Refresh()
                return
            end
        end
        local hex = typed:match("^#?(%x%x%x%x%x%x)$")
        if hex then
            hex = hex:lower()
            if hex ~= page:GetValue(opt) then page:SetValue(opt, hex) end
        end
        page:Refresh()
    end
    box:SetScript("OnEnterPressed", function(eb) Commit(eb); eb:ClearFocus() end)
    box:SetScript("OnEditFocusLost", Commit)
    local function BoxText(value)
        for _, swatch in ipairs(swatches) do
            if swatch.hex == value and swatch.boxText then return swatch.boxText end
        end
        return value or ""
    end
    box:SetScript("OnEscapePressed", function(eb)
        eb:SetText(BoxText(page:GetValue(opt)))
        eb:ClearFocus()
    end)
    HookTip(box, row)
    self.editBoxes[#self.editBoxes + 1] = box

    self:AddFocus(label, function(button)
        if button == "PAD1" then
            if box:HasFocus() then box:ClearFocus() else box:SetFocus() end
            return
        end
        local current = 0
        for index, swatch in ipairs(swatches) do
            if swatch.hex == page:GetValue(opt) then current = index end
        end
        local step = button == "PADDLEFT" and -1 or 1
        if current == 0 then current = step > 0 and 0 or 1 end
        swatches[(current - 1 + step) % #swatches + 1]:Click()
    end, true)

    self.refreshers[#self.refreshers + 1] = function()
        local value = page:GetValue(opt)
        for _, swatch in ipairs(swatches) do
            if swatch.hex == value then
                swatch.border:SetColorTexture(Kit.LIT[1], Kit.LIT[2], Kit.LIT[3])
            else
                swatch.border:SetColorTexture(0, 0, 0, 0.8)
            end
        end
        if not box:HasFocus() then box:SetText(BoxText(value)) end
    end
end

-- Background panel controls for a style table from XpieUI.PANEL_DEFAULTS.
-- The art is always Blizzard's (Quest Tracker or Tooltip look); players get
-- the look, opacity, header/border on-off, title and padding. getStyle()
-- returns the live table (plugin.db.panel). `defaults` (optional) is what
-- Reset Panel goes back to, for a plugin whose defaults differ from the core's.
function PageMixin:PanelStyle(getStyle, defaults)
    local function field(key, extra)
        local o = {
            get = function() return getStyle()[key] end,
            set = function(value) getStyle()[key] = value; addon:SettingsChanged() end,
        }
        for k, v in pairs(extra) do o[k] = v end
        return o
    end

    self:Header("Background Panel")
    self:Dropdown(field("look", { label = "Look", icon = "INV_BannerPVP_02",
        description = "Quest Tracker: the Objective Tracker's background with its gold header bar. Tooltip: Blizzard's dark tooltip box.",
        values = function() return addon.PANEL_LOOKS end }))
    self:Slider(field("opacity", { label = "Background Opacity", icon = "Spell_Shadow_Twilight", description = "How solid the panel's background is (like Edit Mode's Background Opacity). The header bar stays solid.", min = 0, max = 100, step = 5, format = "%d%%" }))
    self:Slider(field("padding", { label = "Padding", icon = "INV_Misc_Bag_10", description = "Space between the window and the panel's edges. Negative values pull the panel inside the window.", min = -10, max = 30, step = 1, format = "%d" }))
    self:Header("Header and Border")
    self:Checkbox(field("header", { label = "Show Header Bar", icon = "INV_Letter_09", description = "Quest Tracker look: the gold objective header bar above the window." }))
    self:TextInput(field("title", { label = "Header Title", icon = "INV_Misc_Note_05", description = "Text on the header bar. Leave empty for no title.", maxLetters = 40 }))
    self:Checkbox(field("border", { label = "Show Border", icon = "INV_Shield_06", description = "Tooltip look: Blizzard's tooltip border around the panel." }))
    self:Button("Reset Panel", function()
        local style = getStyle()
        wipe(style)
        addon.CopyDefaults(style, defaults or addon.PANEL_DEFAULTS)
        addon:SettingsChanged()
    end)
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
-- The title, tab row and scrolling body inside the page's frame.
function PageMixin:LayoutFrame()
    local width = self.frame:GetWidth() or 0
    local y = 0
    if self.title then
        self.title:ClearAllPoints()
        self.title:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 4, y)
        if self.status then
            self.status:ClearAllPoints()
            self.status:SetPoint("LEFT", self.title, "RIGHT", 10, 0)
        end
        y = y - 24
        if self.subtitle then
            self.subtitle:ClearAllPoints()
            self.subtitle:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 4, y)
            self.subtitle:SetWidth(math.max(100, width - 8))
            y = y - math.ceil(self.subtitle:GetStringHeight() or 0) - 8
        end
    end
    local tabbed = #self.tabs > 1 or (self.showTabs and #self.tabs == 1 and self.tabs[1].name ~= nil)
    if tabbed then
        local x = 2
        for _, tab in ipairs(self.tabs) do
            if not tab.button then
                tab.button = Kit.Tab(self.frame, tab.name or "")
                tab.button:SetScript("OnClick", function()
                    if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
                    self:SelectTab(tab.index)
                end)
            end
            tab.button:ClearAllPoints()
            tab.button:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", x, y - TAB_ROW)
            x = x + tab.button:GetWidth() + 2
        end
        y = y - TAB_ROW
    end
    if tabbed or self.title then
        self.tabRule:ClearAllPoints()
        self.tabRule:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 2, y)
        self.tabRule:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -2, y)
        self.tabRule:Show()
        y = y - 12
    end
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, y)
    self.scroll:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -18, 0)
end

-- Split whole sections between two columns, as even as they go: the taller
-- column as short as can be, then the left one the taller. Each column keeps
-- the sections' order.
local function SplitColumns(heights)
    local n = #heights
    if n < 2 or n > 12 then return 0 end
    local pick, best = 0, math.huge
    for mask = 0, 2 ^ n - 1 do
        local a, b, m = 0, 0, mask
        for i = 1, n do
            if m % 2 == 1 then b = b + heights[i] else a = a + heights[i] end
            m = math.floor(m / 2)
        end
        local score = math.max(a, b) * 1000 + (a < b and 1 or 0)
        if score < best then pick, best = mask, score end
    end
    return pick
end

-- The tab-row focus stop (first on a tabbed page): left/right switch tabs.
local function TabStop(page)
    if #page.tabs < 2 then return nil end
    page.tabStop = page.tabStop or {
        activate = function(button)
            if button == "PAD1" then return end
            local step = button == "PADDLEFT" and -1 or 1
            page:SelectTab((page.shown - 1 + step) % #page.tabs + 1, true)
        end,
        leftRight = true,
    }
    page.tabStop.anchor = page.tabs[page.shown].button
    return page.tabStop
end

-- Lay out the shown tab's sections in columns and rebuild its focus order.
function PageMixin:Layout()
    local tab = self.tabs[self.shown]
    if not tab then return end
    local width = math.max(200, (self.scroll:GetWidth() or 0) > 0 and self.scroll:GetWidth() or DEFAULT_WIDTH)
    local columns = tab.columns == 1 and 1 or 2
    local colW = columns == 2 and math.floor((width - COL_GAP) / 2) or width
    tab.content:SetWidth(width)

    -- Rows at the column's width; each section's height.
    local heights = {}
    for i, section in ipairs(tab.sections) do
        local h = section.head and HEAD_H + HEAD_SPACE or 0
        for _, row in ipairs(section.rows) do
            row.height = row.frame:IsShown() and math.max(0, row:Layout(colW) or 0) or 0
            if row.height > 0 then h = h + row.height + ROW_GAP end
        end
        heights[i] = h
    end
    local mask = columns == 2 and SplitColumns(heights) or 0

    local stops = {}
    local stop = TabStop(self)
    if stop then stops[1] = stop end
    local tallest = 0
    for col = 1, columns do
        local x0, y = (col - 1) * (colW + COL_GAP), 0
        local m = mask
        for _, section in ipairs(tab.sections) do
            local inThis = (m % 2 == 1 and 2 or 1) == col
            m = math.floor(m / 2)
            if inThis then
                if section.head then
                    if y < 0 then y = y - HEAD_SPACE end
                    section.head:Place(x0, y, colW)
                    y = y - HEAD_H
                end
                for _, row in ipairs(section.rows) do
                    row.frame:ClearAllPoints()
                    row.frame:SetPoint("TOPLEFT", tab.content, "TOPLEFT", x0, y)
                    row.frame:SetSize(colW, math.max(1, row.height))
                    if row.height > 0 then
                        y = y - row.height - ROW_GAP
                        for _, entry in ipairs(row.focus) do stops[#stops + 1] = entry end
                    end
                end
            end
        end
        tallest = math.max(tallest, -y)
    end
    -- (stops the page added outside a row, e.g. a module's own control)
    for _, entry in ipairs(tab.looseFocus or {}) do stops[#stops + 1] = entry end
    wipe(tab.focusables)
    for i, entry in ipairs(stops) do tab.focusables[i] = entry end

    tab.content:SetHeight(math.max(1, tallest + 10))
    self.bar:Update(tallest + 10)
end

function PageMixin:SelectTab(index, keepFocus)
    if not self.tabs[index] then return end
    self.shown = index
    for i, tab in ipairs(self.tabs) do
        tab.content:SetShown(i == index)
        if tab.button then tab.button:SetKitSelected(i == index) end
        if i ~= index then self:ReleaseTextFocus() end
    end
    self.scroll:SetScrollChild(self.tabs[index].content)
    self.focusables = self.tabs[index].focusables
    self:Layout()
    self.bar:ScrollTo(0)
    if not keepFocus then self.focusIndex = nil end
    addon:HideFocusTip()
end

-- ---------------------------------------------------------------------------
-- Gamepad focus stops. anchor: the frame the arrow points at (its left edge).
-- activate(button): PAD1, PADDLEFT or PADDRIGHT. leftRight: the control uses
-- D-pad left/right itself (slider, dropdown, tab row); elsewhere left goes
-- back to the page list.
-- ---------------------------------------------------------------------------
function PageMixin:AddFocus(anchor, activate, leftRight)
    local entry = { anchor = anchor, activate = activate, leftRight = leftRight }
    if self.row then
        entry.row = self.row
        self.row.focus[#self.row.focus + 1] = entry
    else
        self.tab.looseFocus = self.tab.looseFocus or {}
        self.tab.looseFocus[#self.tab.looseFocus + 1] = entry
    end
end

function PageMixin:FocusUsesLeftRight()
    local entry = self.focusables[self.focusIndex]
    return entry and entry.leftRight or false
end

-- Point the arrow at the focused stop, scroll it into view, and show its
-- description beside the window (the controller has no mouse-over).
function PageMixin:ShowFocus()
    local entry = self.focusables[self.focusIndex]
    if not entry then
        addon:PointAt(nil)
        return
    end
    local top, rowTop, rowBottom = self.tabs[self.shown].content:GetTop(), entry.anchor:GetTop(), entry.anchor:GetBottom()
    if top and rowTop and rowBottom and entry.row then
        local offsetTop, offsetBottom = top - rowTop, top - rowBottom
        local view = self.scroll:GetHeight()
        local scroll = self.scroll:GetVerticalScroll()
        if offsetTop - 16 < scroll then
            self.bar:ScrollTo(offsetTop - 16)
        elseif offsetBottom + 16 > scroll + view then
            self.bar:ScrollTo(offsetBottom + 16 - view)
        end
    end
    addon:PointAt(entry.anchor)
    addon:ShowFocusTip(entry.row and entry.row.tip)
end

-- Next/previous stop that's visible (plugin pages can hide parts).
function PageMixin:MoveFocus(delta)
    self:ReleaseTextFocus()
    local count = #self.focusables
    if count == 0 then return false end
    local index = self.focusIndex or (delta > 0 and 0 or count + 1)
    repeat
        index = index + delta
        local entry = self.focusables[index]
        if entry and entry.anchor and entry.anchor:IsVisible() then
            self.focusIndex = index
            self:ShowFocus()
            return true
        end
    until index < 1 or index > count
    if self.focusIndex then self:ShowFocus() end
    return false
end

function PageMixin:ActivateFocus(button)
    local entry = self.focusables[self.focusIndex]
    if entry then
        addon:SafeCall(entry.activate, button)
        self:ShowFocus()
    end
end

-- Take keyboard focus away from this page's text boxes (their focus-lost
-- handler saves the text).
function PageMixin:ReleaseTextFocus()
    for _, box in ipairs(self.editBoxes) do
        if box:HasFocus() then box:ClearFocus() end
    end
end

function PageMixin:ClearFocus()
    self:ReleaseTextFocus()
    self.focusIndex = nil
    self.bar:ScrollTo(0)
    addon:HideFocusTip()
end

function PageMixin:Refresh()
    self.refreshing = true
    for _, refresh in ipairs(self.refreshers) do addon:SafeCall(refresh) end
    self.refreshing = nil
    self:Layout()
end

function PageMixin:Finish()
    self.row, self.section = nil, nil
    self:LayoutFrame()
    self:SelectTab(self.shown or 1)
end

-- Refresh every page that's on screen (after a setting changed elsewhere).
function addon:RefreshSettings()
    for _, page in ipairs(pages) do
        if page.frame:IsVisible() then page:Refresh() end
    end
end
