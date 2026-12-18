-- CameraRecovery.lua  (XpieUI_Quest module)
-- Crash recovery for the Speaker Camera (Camera.lua), and the camera values
-- the module's files share. Loaded first in the module: the recovery runs
-- after the shell has loaded (XpieUIDB exists) and before Quest.lua sets up
-- the module's settings.
--
-- Every clean logout saves the player's own values of the settings the
-- camera changes (the baseline), in XpieUIDB.plugins.quest. Saved
-- variables only reach disk at logout, so a crash mid-conversation leaves
-- the baseline from the last clean logout. At the next load, a setting that
-- differs from it and holds a value the camera sets is put back. Nothing is
-- saved or put back while a camera addon (CAMERA_ADDONS) is loaded or on.
-- (A crash, then this module turned off before the next login: nothing is
-- put back until the module is on again.)
--
-- Shared with the module's other files through its namespace (ns): the
-- camera addons list, the settings the camera changes, IsControllerUI and
-- blocking Blizzard's experimental-camera warning (the test_camera* settings).

local _, ns = ...

local GetCVar, SetCVar = C_CVar.GetCVar, C_CVar.SetCVar

-- Camera addons the Speaker Camera stands down for (it would fight their
-- camera settings). Folder names, also shown in the setting's text.
ns.CAMERA_ADDONS = {
    "DynamicCam",
}

ns.CAMERA_FOV_ZOOMED = 75
ns.CAMERA_STRENGTH = "test_cameraTargetFocusInteractStrengthPitch"
ns.CAMERA_SHOULDER = "test_cameraOverShoulder"

-- The controller UI lays temporary values over these (Blizzard_Gamepad).
ns.CAMERA_CONTROLLER_CVARS = {
    "CameraFollowYawSpeed", "CameraFollowPitchSpeed", "CameraFollowPitchStrength",
    "CameraFollowPitchDeadZone", "CameraReduceUnexpectedMovement", "CameraKeepCharacterCentered",
}

-- A camera addon loaded, or enabled for this character (at our own load,
-- one that loads after us isn't loaded yet).
function ns:CameraAddonPresent()
    local character = UnitName("player")
    for _, name in ipairs(self.CAMERA_ADDONS) do
        if C_AddOns.IsAddOnLoaded(name) then return true end
        local _, _, _, _, reason = C_AddOns.GetAddOnInfo(name)
        if reason ~= "MISSING" and C_AddOns.GetAddOnEnableState then
            local ok, state = pcall(C_AddOns.GetAddOnEnableState, name, character)
            if ok and (tonumber(state) or 0) > 0 then return true end
        end
    end
    return false
end

function ns:IsControllerUI()
    if InputUtil and InputUtil.IsGamepadUIEnabled then
        local ok, on = pcall(InputUtil.IsGamepadUIEnabled)
        return ok and on
    end
    return false
end

-- Blizzard's experimental-camera warning is switched off with
-- GameEvent.UnregisterInternalEvent, which removes Blizzard's own handler
-- for it. Only when the camera is about to be used, or a crash leftover is
-- being put back. cameraWarningBlocked: it worked (the camera needs it).
function ns:BlockCameraWarning()
    if self.cameraWarningBlocked then return end
    if GameEvent and GameEvent.UnregisterInternalEvent then
        self.cameraWarningBlocked = true
        GameEvent.UnregisterInternalEvent("EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED")
    end
end

-- [cvar] = the value the camera sets, or true for one it eases (any value).
local CAMERA_VALUES = {
    test_cameraTargetFocusInteractEnable = "1",
    [ns.CAMERA_STRENGTH] = true,
    test_cameraTargetFocusInteractStrengthYaw = "0",
    test_cameraHeadMovementStrength = "0",
    CameraKeepCharacterCentered = "0",
    CameraReduceUnexpectedMovement = "0",
    [ns.CAMERA_SHOULDER] = true,
    cameraFov = tostring(ns.CAMERA_FOV_ZOOMED),
}
-- At logout under the controller UI the value read isn't the player's saved
-- one: left out of the baseline.
local CONTROLLER_SET = {}
for _, cvar in ipairs(ns.CAMERA_CONTROLLER_CVARS) do CONTROLLER_SET[cvar] = true end

local function Set(cvar, value)
    pcall(SetCVar, cvar, value)
end

local function SameValue(a, b)
    local x, y = tonumber(a), tonumber(b)
    if x and y then return math.abs(x - y) < 0.001 end
    return a == b
end

-- Never created here: an existing table tells InitPluginDB it isn't the
-- module's first run.
local function QuestDB()
    local all = XpieUIDB and XpieUIDB.plugins
    local db = type(all) == "table" and all.quest
    return type(db) == "table" and db or nil
end

-- At the module's load, before Quest.lua runs.
local function RecoverCamera()
    local db = QuestDB()
    db = db and db.cameraBaseline
    if type(db) ~= "table" or ns:CameraAddonPresent() then return end
    -- The eased settings (any value) are put back only when the camera may
    -- have been running: a value the player changed themselves is kept when
    -- both modes' fixed settings show it idle. Read before the loop resets them.
    local function Idle(cvar, ours)
        local saved = db[cvar]
        return saved ~= nil and not SameValue(saved, ours) and SameValue(GetCVar(cvar), saved)
    end
    local idle = Idle("test_cameraTargetFocusInteractEnable", "1")
        and (Idle("CameraKeepCharacterCentered", "0") or Idle("CameraReduceUnexpectedMovement", "0"))
    for cvar, ours in pairs(CAMERA_VALUES) do
        local saved, now = db[cvar], GetCVar(cvar)
        if saved ~= nil and now ~= nil and not SameValue(now, saved)
            and (ours == true and not idle or SameValue(now, ours)) then
            if cvar:find("^test_camera") then ns:BlockCameraWarning() end
            Set(cvar, saved)
        end
    end
end

-- At logout, after Camera.lua's OnLogout has put the camera back.
function ns:SaveCameraBaseline()
    local db = QuestDB()
    if not db then return end
    db.cameraBackup = nil   -- older builds' key
    if self:CameraAddonPresent() then db.cameraBaseline = nil; return end
    local baseline = {}
    local controller = self:IsControllerUI()
    for cvar in pairs(CAMERA_VALUES) do
        if not (controller and CONTROLLER_SET[cvar]) then baseline[cvar] = GetCVar(cvar) end
    end
    db.cameraBaseline = baseline
end

xpcall(RecoverCamera, geterrorhandler())
