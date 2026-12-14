-- Chat.lua  (XpieUI)
-- The Chat tab on the General page: the game's own chat windows, the bits
-- people used Prat for, without Prat (whose changes tainted the party
-- frames):
--   Unclamp       the chat windows can go right to the screen's edges (and
--                 past them); the game keeps them a margin in.
--   Hide Buttons  the buttons around the chat: the menu, channels, voice,
--                 social (quick join), text to speech, and each window's
--                 button strip. The mouse wheel still scrolls.
--   Edit Box      a frame of your choice (bronze: Quest Tracker or Dialog)
--                 in place of the edit box's silver one, and its opacity.
--   Width         the main chat window narrower (or wider) than Edit Mode
--                 lets it go; the windows docked with it follow.
-- Only methods are called on the game's frames (nothing written into them
-- or into the game's tables), so nothing of ours spreads to its code.

local _, addon = ...

addon.defaults.chat = {
    unclamp = false,
    hideButtons = false,
    editBox = false,
    editLook = "tracker",     -- an ART_PANEL_LOOKS key
    editOpacity = 100,
    customWidth = false,
    width = 300,
}

local MIN_WIDTH, MAX_WIDTH = 100, 1200

local function DB() return XpieUIDB and XpieUIDB.chat end

-- Every chat window there is (the 10 numbered ones and whisper windows).
local function ChatFrames()
    local list, seen = {}, {}
    local function Add(f) if f and not seen[f] then seen[f] = true; list[#list + 1] = f end end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do Add(_G["ChatFrame" .. i]) end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do Add(_G[name]) end
    end
    return list
end

local function EditBoxOf(frame)
    return frame.editBox or _G[frame:GetName() .. "EditBox"]
end

-- ---------------------------------------------------------------------------
-- Unclamp
-- ---------------------------------------------------------------------------
local clamp = {}        -- [frame] = { insets } while we have it unclamped
local clampHooked = {}
local clamping = false

local function Unclamp(frame, on)
    if not clampHooked[frame] then
        clampHooked[frame] = true
        -- the game (or Edit Mode) clamping it again
        hooksecurefunc(frame, "SetClampedToScreen", function(f, value)
            local db = DB()
            if clamping or not value or not (db and db.unclamp) then return end
            clamping = true
            f:SetClampedToScreen(false)
            clamping = false
        end)
    end
    clamping = true
    if on then
        if not clamp[frame] then clamp[frame] = { frame:GetClampRectInsets() } end
        frame:SetClampedToScreen(false)
        frame:SetClampRectInsets(0, 0, 0, 0)
    elseif clamp[frame] then
        frame:SetClampRectInsets(unpack(clamp[frame]))
        frame:SetClampedToScreen(true)
        clamp[frame] = nil
    end
    clamping = false
end

-- ---------------------------------------------------------------------------
-- Hide Buttons
-- ---------------------------------------------------------------------------
local BUTTONS = {
    "ChatFrameMenuButton", "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton",
    "QuickJoinToastButton", "TextToSpeechButton",
}

-- Hidden by moving them under a frame that's never shown: the game can show
-- them as it likes (chat fading, voice turning on) and they stay out of
-- sight, with nothing of ours running when it does (no OnShow hook hiding
-- them again, which can bounce back and forth with the game's own code).
local hider = CreateFrame("Frame")
hider:Hide()
local hidden = {}       -- [button] = its own parent

local function HideButton(button, on)
    if not button then return end
    if on then
        if not hidden[button] then
            hidden[button] = button:GetParent() or UIParent
            button:SetParent(hider)
        end
    elseif hidden[button] then
        button:SetParent(hidden[button])
        hidden[button] = nil
    end
end

local function ButtonsOf(frame)
    local name = frame:GetName()
    return { frame.buttonFrame or (name and _G[name .. "ButtonFrame"]) }
end

-- ---------------------------------------------------------------------------
-- Edit Box frame
-- ---------------------------------------------------------------------------
local boxes = {}        -- [editBox] = { faded = { {texture, alpha} }, bodies = { [look] = body or false } }

local function StyleEditBox(eb, on, look, opacity)
    if not eb then return end
    local s = boxes[eb]
    if on and not s then
        s = { faded = {}, bodies = {} }
        for _, region in ipairs({ eb:GetRegions() }) do
            if region:GetObjectType() == "Texture" then
                s.faded[#s.faded + 1] = { region, region:GetAlpha() }
            end
        end
        boxes[eb] = s
    end
    if not s then return end

    for _, f in ipairs(s.faded) do f[1]:SetAlpha(on and 0 or f[2]) end
    for key, body in pairs(s.bodies) do
        if body and (key ~= look or not on) then body:Hide() end
    end
    if on then
        if s.bodies[look] == nil then
            local body = addon.CreateArtBody and addon:CreateArtBody(look, eb) or false
            if body then body:SetFrameLevel(math.max(0, eb:GetFrameLevel() - 1)) end
            s.bodies[look] = body
        end
        local body = s.bodies[look]
        if body then
            body:SetAlpha((opacity or 100) / 100)
            body:Show()
        end
    else
        boxes[eb] = nil
    end
end

-- ---------------------------------------------------------------------------
-- Width (the main window; docked windows sit on it)
-- ---------------------------------------------------------------------------
local bounds            -- the game's resize bounds, while ours are on
local sizing = false
local widthHooked = false

local function ApplyWidth(on, width)
    local f = _G.ChatFrame1
    if not f then return end
    if not widthHooked then
        widthHooked = true
        local function Again(frame)
            local db = DB()
            if sizing or not (db and db.customWidth) then return end
            if math.abs(frame:GetWidth() - db.width) < 0.5 then return end
            sizing = true
            frame:SetWidth(db.width)
            sizing = false
        end
        hooksecurefunc(f, "SetWidth", Again)
        hooksecurefunc(f, "SetSize", Again)
    end
    sizing = true
    if on then
        if f.GetResizeBounds and f.SetResizeBounds then
            if not bounds then bounds = { f:GetResizeBounds() } end
            f:SetResizeBounds(MIN_WIDTH, bounds[2] or 0, math.max(bounds[3] or 0, MAX_WIDTH), bounds[4] or 0)
        end
        f:SetWidth(width)
    elseif bounds then
        f:SetResizeBounds(unpack(bounds))
        bounds = nil
        -- Edit Mode puts its own width back at the next layout (or /reload)
    end
    sizing = false
end

-- ---------------------------------------------------------------------------
function addon:ApplyChat()
    local db = DB()
    if not db then return end
    for _, frame in ipairs(ChatFrames()) do
        addon:SafeCall(Unclamp, frame, db.unclamp)
        for _, b in ipairs(ButtonsOf(frame)) do addon:SafeCall(HideButton, b, db.hideButtons) end
        addon:SafeCall(StyleEditBox, EditBoxOf(frame), db.editBox, db.editLook, db.editOpacity)
    end
    for _, name in ipairs(BUTTONS) do addon:SafeCall(HideButton, _G[name], db.hideButtons) end
    addon:SafeCall(ApplyWidth, db.customWidth, db.width)
end

-- Whisper windows opened later get the same.
if type(FCF_OpenTemporaryWindow) == "function" then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        C_Timer.After(0, function() addon:SafeCall(addon.ApplyChat, addon) end)
    end)
end

-- What the chat has: clamping, width and bounds, buttons, edit box textures.
addon:RegisterCommand("chat", function()
    local f = _G.ChatFrame1
    if not f then addon:Print("No ChatFrame1.") return end
    addon:Print(("ChatFrame1 clamped %s, insets %s, width %d, bounds %s"):format(
        tostring(f:IsClampedToScreen()), table.concat({ f:GetClampRectInsets() }, ","), f:GetWidth(),
        f.GetResizeBounds and table.concat({ f:GetResizeBounds() }, ",") or "?"))
    for _, name in ipairs(BUTTONS) do
        local b = _G[name]
        addon:Print(("  %s: %s"):format(name, b and (b:IsShown() and "shown" or "hidden") or "none"))
    end
    for _, b in ipairs(ButtonsOf(f)) do addon:Print("  button strip: " .. (b:IsShown() and "shown" or "hidden")) end
    local eb = EditBoxOf(f)
    if eb then
        addon:Print(("  edit box %dx%d, level %d"):format(eb:GetWidth(), eb:GetHeight(), eb:GetFrameLevel()))
        for _, region in ipairs({ eb:GetRegions() }) do
            if region:GetObjectType() == "Texture" then
                addon:Print(("    tex %s: %s a%.2f"):format(region:GetName() or "-",
                    tostring(region:GetAtlas() or region:GetTexture() or "?"), region:GetAlpha()))
            end
        end
    end
end, "List the chat window's clamping, width, buttons and edit box art (testing)")

-- ---------------------------------------------------------------------------
-- Settings: the Chat tab
-- ---------------------------------------------------------------------------
local function Changed() addon:SettingsChanged() end

local function Option(key)
    return function() return DB()[key] end,
           function(value)
               if type(value) == "boolean" or value == nil then value = value and true or false end
               DB()[key] = value
               Changed()
           end
end

function addon:BuildChatTab(page)
    page:Tab("Chat", { columns = 1 })
    page:Note("The game's own chat windows: what Prat was used for, without Prat.")
    local get, set

    page:Header("Windows")
    get, set = Option("unclamp")
    page:Checkbox({ label = "Unclamp From Screen", icon = "Ability_Rogue_Sprint", get = get, set = set,
        description = "The chat windows can be moved right to the screen's edges (and past them). The game keeps them a margin in." })
    get, set = Option("hideButtons")
    page:Checkbox({ label = "Hide Chat Buttons", icon = "Ability_Hunter_EagleEye", get = get, set = set,
        description = "Hides the buttons around the chat: the chat menu, channels, voice, social (quick join), text to speech, and each window's button strip. The mouse wheel still scrolls; type /join, /leave and the like for channels." })

    page:Header("Width")
    get, set = Option("customWidth")
    page:Checkbox({ label = "Custom Width", icon = "Trade_Engineering", get = get, set = set,
        description = "The main chat window at the width below, narrower than Edit Mode lets it go. The windows docked with it follow. Off: Edit Mode's width comes back at its next layout (or a /reload)." })
    get, set = Option("width")
    page:Slider({ label = "Width", icon = "INV_Misc_Spyglass_02", min = MIN_WIDTH, max = MAX_WIDTH, step = 1, format = "%d px",
        get = get, set = set,
        description = "The main chat window's width in pixels. The arrows step 1." })

    page:Header("Edit Box")
    get, set = Option("editBox")
    page:Checkbox({ label = "Edit Box Frame", icon = "INV_Misc_Note_01", get = get, set = set,
        description = "The box you type in, framed in the look below in place of its silver frame." })
    get, set = Option("editLook")
    page:Dropdown({ label = "Frame Look", icon = "INV_Fabric_Silk_02", get = get, set = set,
        description = "Quest Tracker and Dialog are bronze.",
        values = function() return addon.ART_PANEL_LOOKS end })
    get, set = Option("editOpacity")
    page:Slider({ label = "Frame Opacity", icon = "Spell_Shadow_Twilight", min = 0, max = 100, step = 1, format = "%d%%",
        get = get, set = set, description = "How solid the edit box's frame is." })
end
