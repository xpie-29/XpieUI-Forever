-- FishingLog.lua  (XpieUI-Forever_FishingLog module)
-- The Fishing Log as part of XpieUI's one fishing system (Core/Fishing.lua).
-- Made to run beside Forever Fishing's module, and complete without it.
--
--   * Go Fishing: The Fishing Log's board is a part of the one switch (the
--     Go Fishing macro shows it; stopping fishing hides it and ends the log).
--     It no longer opens itself on the first cast, and its minimap button,
--     broker launcher and AddOns-menu entry only open its settings.
--   * The fishing window: when another module publishes fishing rows (Forever
--     Fishing's gold per hour, casting note, Fishing Key and cast timer), the
--     board shows them in place of its own button row, and the other module's
--     window steps aside. With Forever Fishing casting, The Fishing Log's cast
--     key, double right-click and soft-interact help stand down through its
--     own published contract (TheFishingLog.Compat: runtime only, never its
--     saved settings).
--
-- The Fishing Log internals used (checked against 1.1.7):
--   _G.TheFishingLog (MF)  :ShowBoard(bool), :BoardOpen(), :StartSession()
--     (opens the board when settings.autoBoard), :StopSession(), :IsSessionRunning(),
--     :OpenOptions(), .Compat (Suppress / Release by owner and feature)
--   MF.Rework.Board (B)    :Update() lays the rebuilt board out top down each time
--   AnglersLodgeBoard (f)  the rebuilt board: .actRule (the rule over the button
--     row), .cast / .lure (The Fishing Log's secure buttons, adopted), .pole,
--     .journal, .volume, .stop, .share
--   TheFishingLogBoard     the original board underneath (state-driven: hidden in
--     combat), kept the height of ours
--   TheFishingLogMinimapButton, the "TheFishingLog" broker launcher,
--   TheFishingLog_OnAddonCompartmentClick
-- The board is only laid out out of combat (B:Update returns in combat).

local addonName = ...
local core = XpieUI
local fishing = core.Fishing

local TARGET = "TheFishingLog"
local OWNER = "XpieUI"
local WIDTH = 300                -- the rebuilt board's width (its WIDTH)
local X = 12                     -- its rows' left inset
local ROW = 17                   -- its note rows' step
local ICON = 14
local KEY_W, KEY_H = 84, 22      -- the Fishing Key (UIPanelButtonTemplate's height), as on Forever Fishing's module
local TIMER_H = 9
local GOLD_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local CAST_FEATURES = { "casting.doubleRightClick", "fishing.oneButton", "fishing.softInteractAssist" }
local CAST_FILL = { "UI-CastingBar-Filling-Channel", "ui-castingbar-filling-channel" }
local CAST_BG = { "UI-CastingBar-Background", "ui-castingbar-background" }
local CAST_FRAME = { "UI-CastingBar-Frame", "ui-castingbar-frame" }

local plugin = core:RegisterPlugin("fishinglog", {
    module      = addonName,
    title       = "The Fishing Log",
    description = "The Fishing Log as part of one fishing system with Forever Fishing: its board is the fishing window, started and stopped by the Go Fishing macro.",
    addon       = TARGET,
    defaults    = {},
})

local function MF() return _G.TheFishingLog end
local function Board() return _G.AnglersLodgeBoard end

local rows                       -- our rows on the board (built once)
local rowsTop                    -- y of the rows' top on the board, from its last layout
local hidden = {}                -- [frame] = { alpha, mouse } of the board's own buttons we hid
local suppressed = false

-- Rows to show: something publishes them (Forever Fishing's module)
local function Providing() return fishing:HasAction("fishingKey") end

local function FirstAtlas(list)
    for _, name in ipairs(list) do
        if core.Kit.HasAtlas(name) then return name end
    end
end

-- ---------------------------------------------------------------------------
-- The rows: gold per hour, the casting note, the Fishing Key, the cast timer
-- ---------------------------------------------------------------------------
local function Line(parent, iconTexture)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(WIDTH - 2 * X, ROW - 1)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("TOPLEFT", 0, 0)
    if iconTexture then
        r.icon:SetTexture(iconTexture)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 5, -1)
    r.text:SetJustifyH("LEFT")
    return r
end

local function BuildRows(f)
    if rows then return rows end
    rows = {}
    -- Gold per hour: label left, value right (as the board's notes show a value)
    rows.gold = Line(f, GOLD_ICON)
    rows.gold.text:SetText("Gold per hour")
    rows.gold.value = rows.gold:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rows.gold.value:SetPoint("TOPRIGHT", 0, -1)
    rows.gold.value:SetJustifyH("RIGHT")
    -- The casting note: Forever Fishing's status icon and text, wrapping
    rows.status = Line(f)
    rows.status.text:SetWidth(WIDTH - 2 * X - ICON - 5)
    rows.status.text:SetWordWrap(true)
    -- The Fishing Key: Blizzard's red panel button, as on the fishing bar
    rows.key = CreateFrame("Frame", nil, f)
    rows.key:SetSize(WIDTH - 2 * X, KEY_H)
    rows.key.label = rows.key:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rows.key.label:SetPoint("LEFT", 0, 0)
    rows.key.label:SetText("Fishing Key")
    rows.key.button = CreateFrame("Button", nil, rows.key, "UIPanelButtonTemplate")
    rows.key.button:SetSize(KEY_W, KEY_H)
    rows.key.button:SetPoint("RIGHT", 0, 0)
    rows.key.button:SetScript("OnClick", function() fishing:Run("fishingKey") end)
    rows.key.button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Fishing Key")
        GameTooltip:AddLine("Click, then press the key (or mouse button) that casts and reels in while fishing.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    rows.key.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- The cast timer: the game's channel cast bar
    local t = CreateFrame("StatusBar", nil, f)
    t:SetSize(WIDTH - 2 * X - 4, TIMER_H)
    t:SetMinMaxValues(0, 1)
    t:SetValue(0)
    local fill = FirstAtlas(CAST_FILL)
    if fill then
        t:SetStatusBarTexture(fill)
    else
        t:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        t:SetStatusBarColor(0, 1, 0)
    end
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    local bg = FirstAtlas(CAST_BG)
    if bg then t.bg:SetAtlas(bg) else t.bg:SetColorTexture(0, 0, 0, 0.5) end
    local frame = FirstAtlas(CAST_FRAME)
    if frame then
        t.border = t:CreateTexture(nil, "OVERLAY")
        t.border:SetAtlas(frame)
        t.border:SetPoint("TOPLEFT", -2, 2)
        t.border:SetPoint("BOTTOMRIGHT", 2, -2)
    end
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.text:SetPoint("CENTER", 0, 0)
    rows.timer = t
    return rows
end

-- Values only (every frame for the timer): no layout
local function FillRows()
    if not rows then return end
    local gold = fishing:GetInfo("gold")
    rows.gold.value:SetText(gold or "-")
    rows.status.text:SetText(fishing:GetInfo("status") or "")
    local icon = fishing:GetInfo("statusIcon")
    if type(icon) == "string" and core.Kit.HasAtlas(icon) then
        rows.status.icon:SetAtlas(icon)
    else
        rows.status.icon:SetTexture(icon)
    end
    rows.status.icon:SetShown(icon ~= nil)
    rows.key.button:SetText(fishing:GetInfo("key") or "")
    local font = rows.key.button:GetFontString()
    if font then
        if fishing:GetInfo("keyUnbound") then font:SetTextColor(1, 1, 1) else font:SetTextColor(1, 0.82, 0) end
    end
    local timer = fishing:GetInfo("timer")
    rows.timer:SetValue(timer or 0)
    rows.timer.text:SetText(timer and fishing:GetInfo("timerText") or "")
end

local function ShowRows(on)
    if not rows then return end
    for _, r in pairs(rows) do r:SetShown(on) end
end

-- The board's own button row out of sight (Forever Fishing's tool bar does
-- those jobs): faded and click-through, never hidden (two are secure)
local function OwnButtons(f, hide)
    for _, field in ipairs({ "cast", "lure", "pole", "journal", "volume", "stop", "share" }) do
        local b = f[field]
        if not b then
            -- (not adopted yet)
        elseif hide then
            if not hidden[b] then hidden[b] = { b:GetAlpha(), b:IsMouseEnabled() } end
            b:SetAlpha(0)
            b:EnableMouse(false)
        elseif hidden[b] then
            b:SetAlpha(hidden[b][1])
            b:EnableMouse(hidden[b][2])
            hidden[b] = nil
        end
    end
end

-- Lay the rows out under the notes, where the button row was, and size the
-- board (and The Fishing Log's own, underneath) to them. Out of combat only.
local function Layout()
    local f, mf = Board(), MF()
    if not (f and mf and rowsTop and rows) or InCombatLockdown() or not mf:BoardOpen() then return end
    local y = rowsTop
    rows.gold:ClearAllPoints()
    rows.gold:SetPoint("TOPLEFT", f, "TOPLEFT", X, y)
    y = y - ROW
    local text = rows.status.text
    local lines = math.max(1, math.ceil((text:GetStringHeight() or 0) / ROW - 0.2))
    if (fishing:GetInfo("status") or "") == "" then lines = 0 end
    rows.status:SetHeight(math.max(1, lines * ROW - 1))
    rows.status:ClearAllPoints()
    rows.status:SetPoint("TOPLEFT", f, "TOPLEFT", X, y)
    rows.status:SetShown(lines > 0)
    y = y - lines * ROW - 2
    rows.key:ClearAllPoints()
    rows.key:SetPoint("TOPLEFT", f, "TOPLEFT", X, y)
    y = y - KEY_H - 6
    rows.timer:ClearAllPoints()
    rows.timer:SetPoint("TOPLEFT", f, "TOPLEFT", X + 2, y - 2)
    y = y - TIMER_H - 12
    f:SetHeight(-y + 4)
    local old = mf.boardFrame or _G.TheFishingLogBoard
    if old and math.abs((old:GetHeight() or 0) - f:GetHeight()) > 0.5 then old:SetHeight(f:GetHeight()) end
end

local function AfterUpdate()
    local f = Board()
    if not f or InCombatLockdown() then return end
    local on = Providing()
    OwnButtons(f, on)
    if not on then
        ShowRows(false)
        rowsTop = nil
        return
    end
    BuildRows(f)
    -- The rule over the button row stays as the rule over ours
    local _, _, _, _, ruleY = f.actRule:GetPoint(1)
    rowsTop = (ruleY or -200) - 8
    ShowRows(true)
    FillRows()
    Layout()
end

-- ---------------------------------------------------------------------------
-- Go Fishing
-- ---------------------------------------------------------------------------
local function JoinGoFishing(mf)
    fishing:Register("fishinglog", {
        -- leads = false: it opens its board by itself too (a match starting, /tfl show),
        -- and that isn't the player asking to fish; only closing it ends fishing
        title = "The Fishing Log", order = 20, leads = false,
        IsOn = function() return mf:BoardOpen() end,
        Start = function() if not mf:BoardOpen() then mf:ShowBoard(true) end end,
        Stop = function()
            if mf:IsSessionRunning() then mf:StopSession() end
            if mf:BoardOpen() then mf:ShowBoard(false) end
        end,
    })
    -- Its board's own opening and closing (its close button, /tfl show) moves the rest
    -- The board hosts the rows while it's open (Forever Fishing's window shows otherwise)
    hooksecurefunc(mf, "ShowBoard", function(self)
        local open = self:BoardOpen()
        if Board() then fishing:SetHost("fishinglog", open) end
        fishing:Changed("fishinglog", open)
    end)
    -- No board on the first cast: Go Fishing is the way in. The setting is
    -- put back straight after, so nothing of the player's is changed.
    local start = mf.StartSession
    mf.StartSession = function(self, ...)
        local settings = self.db and self.db.settings
        local was = settings and settings.autoBoard
        if settings then settings.autoBoard = false end
        local ok, err = pcall(start, self, ...)
        if settings then settings.autoBoard = was end
        if not ok then geterrorhandler()(err) end
    end
    -- Rows from another module, as they change
    fishing:OnInfo(function(key)
        if not (rows and rowsTop) then return end
        FillRows()
        if key == "status" then Layout() end
    end)
end

-- Clicking The Fishing Log (minimap, broker, AddOns menu) opens its settings only
local function SettingsOnly(mf)
    local function Open() mf:OpenOptions() end
    _G.TheFishingLog_OnAddonCompartmentClick = Open
    local button = _G.TheFishingLogMinimapButton
    if button then button:SetScript("OnClick", Open) end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    local launcher = ldb and ldb:GetDataObjectByName(TARGET)
    if launcher then launcher.OnClick = Open end
    local compartment = _G.AddonCompartmentFrame
    for _, entry in ipairs(compartment and compartment.registeredAddons or {}) do
        if entry.text == "The Fishing Log" or entry.addonName == TARGET then entry.func = Open end
    end
end

-- With another module casting, The Fishing Log's casting stands down for the
-- session (its contract re-binds as it's told, so it's told once, at login)
local function StandDownCasting(mf)
    local api = mf.Compat
    if suppressed or not (api and api.Suppress) or not fishing:OtherCaster("fishinglog") then return end
    suppressed = true
    for _, feature in ipairs(CAST_FEATURES) do api:Suppress(OWNER, feature) end
end

function plugin:OnTargetLoaded()
    local mf = MF()
    if not mf then return end
    JoinGoFishing(mf)
    local board = mf.Rework and mf.Rework.Board
    if board and board.Update then hooksecurefunc(board, "Update", AfterUpdate) end
end

function plugin:OnLogin()
    local mf = MF()
    if not mf then return end
    -- The board, buttons and launchers are made at The Fishing Log's own login
    -- (its rebuilt board waits for combat to end, so it's looked for a few times)
    local tries = 0
    local function Find()
        tries = tries + 1
        if tries == 1 then
            SettingsOnly(mf)
            StandDownCasting(mf)
        end
        if Board() then
            fishing:SetHost("fishinglog", mf:BoardOpen())
            if mf:BoardOpen() then AfterUpdate() end
        elseif tries < 10 then
            C_Timer.After(2, Find)
        end
    end
    C_Timer.After(0, Find)
end

function plugin:Apply()
    if Board() and MF() and MF():BoardOpen() then AfterUpdate() end
end

function plugin:BuildSettings(page)
    page:Tab("Fishing")
    page:Header("Go Fishing")
    page:Note("The board opens and closes with the " .. fishing.MACRO .. " macro: put it on an action bar. "
        .. "With Forever Fishing's module on too, it casts, its rows join the board and its tool bar takes the board's buttons.")
    page:Button("Put " .. fishing.MACRO .. " on my cursor", function() fishing:PickupMacro() end)
end

-- /xui fishinglog: what the module sees.
core:RegisterCommand("fishinglog", function()
    local mf = MF()
    local api = mf and mf.Compat
    core:Print(("Fishing Log: %s, TFL %s, board %s (open %s), rows %s, host %s, fishing on %s"):format(
        core:GetPluginStatus(plugin), tostring(mf ~= nil), tostring(Board() ~= nil),
        tostring(mf and mf:BoardOpen()), tostring(Providing()), tostring(fishing:HasHost()), tostring(fishing:IsOn())))
    for _, feature in ipairs(CAST_FEATURES) do
        local state = api and api.GetFeatureState and api:GetFeatureState(feature)
        core:Print(("  %s: stood down %s, still working %s"):format(feature,
            tostring(state and state.suppressed), tostring(state and state.effective)))
    end
end, "Check the Fishing Log module can see The Fishing Log (testing)")
