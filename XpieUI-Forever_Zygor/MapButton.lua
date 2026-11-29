-- MapButton.lua  (XpieUI-Forever_Zygor module)
-- Zygor's world map button (the "Z" that opens its map menu), XpieUI style
-- only: Blizzard's round tracking-button frame, the same art as the map pin
-- button in the map's top-left corner (WorldMapTrackingPinButtonTemplate:
-- minimap background, gold MiniMap-TrackingBorder ring, zoom-button hover
-- glow; Zygor's own pressed art stays), placed just below the pin button.
-- Zygor lets the button be dragged anywhere on the map's border; in our
-- style it stays put. Original puts Zygor's look, place and dragging back.
--
-- Zygor internals used (MapCoords.lua): ZGV.MapCoords .SetupMapButtons
--   .MapButtonFrame (container, CENTER on WorldMapFrame.BorderFrame
--   BOTTOMLEFT at ZGV.db.profile.mapbuttonframe_offset) .MapButton (32px,
--   TOPLEFT of the container +5,-5; ZygorSpecialButton_Template: its art is
--   inset by .forceinsetx/.forceinsety in SetTextureInsetsFromSkin).

local _, ns = ...

local ICON_INSET = 6         -- the pin template's 20px icon in a 32px button
local BUTTON_IN_FRAME = 5    -- Zygor's button sits this far inside its container
local BELOW_PIN = 2          -- gap under the pin button

local styled = false
local hooked = false
local art                    -- our textures + Zygor's settings, made once

local function MapCoords() return _G.ZGV and _G.ZGV.MapCoords end

-- The map pin button: the overlay frame with the tracking-button parts.
local function PinButton()
    local map = _G.WorldMapFrame
    for _, f in ipairs(map and map.overlayFrames or {}) do
        if f.ActiveTexture and f.Border and f.Icon then return f end
    end
end

local function MakeArt(button)
    art = { insetx = button.forceinsetx, insety = button.forceinsety }
    art.bg = button:CreateTexture(nil, "BACKGROUND")
    art.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    art.bg:SetSize(25, 25)
    art.bg:SetPoint("TOPLEFT", 2, -4)
    art.bg:SetVertexColor(1, 1, 1, 0.6)
    art.border = button:CreateTexture(nil, "OVERLAY")
    art.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    art.border:SetSize(54, 54)
    art.border:SetPoint("TOPLEFT")
    art.glow = button:CreateTexture(nil, "HIGHLIGHT")
    art.glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    art.glow:SetBlendMode("ADD")
    art.glow:SetAllPoints()
end

local function SetArtShown(shown)
    art.bg:SetShown(shown)
    art.border:SetShown(shown)
    art.glow:SetShown(shown)
end

local function Apply()
    local MC = MapCoords()
    local frame, button = MC and MC.MapButtonFrame, MC and MC.MapButton
    if not (frame and button) then return end
    local on = ns.XpieStyle and ns.XpieStyle()
    if on then
        if not art then MakeArt(button) end
        styled = true
        SetArtShown(true)
        button.forceinsetx, button.forceinsety = ICON_INSET, ICON_INSET
        if button.SetTextureInsetsFromSkin then button:SetTextureInsetsFromSkin() end
        local hl = button:GetHighlightTexture()
        if hl then hl:SetAlpha(0) end   -- our ring glow instead
        button:RegisterForDrag()        -- no dragging: it lives under the pin
        frame:ClearAllPoints()
        local pin = PinButton()
        if pin then
            frame:SetPoint("TOPLEFT", pin, "BOTTOMLEFT", -BUTTON_IN_FRAME, BUTTON_IN_FRAME - BELOW_PIN)
        else
            frame:SetPoint("TOPLEFT", _G.WorldMapFrame.ScrollContainer, "TOPLEFT", 0, -40)
        end
    elseif styled then
        styled = false
        SetArtShown(false)
        button.forceinsetx, button.forceinsety = art.insetx, art.insety
        if button.SetTextureInsetsFromSkin then button:SetTextureInsetsFromSkin() end
        local hl = button:GetHighlightTexture()
        if hl then hl:SetAlpha(1) end
        button:RegisterForDrag("LeftButton")
        local ZGV = _G.ZGV
        local offset = ZGV.db and ZGV.db.profile.mapbuttonframe_offset or { 660, 7 }
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", _G.WorldMapFrame.BorderFrame, "BOTTOMLEFT", unpack(offset))
    end
end

-- After Zygor builds the button, re-skins (its title-button art and
-- highlight alpha are re-set), and whenever the map opens.
function ns.HookMapButton()
    local MC, ZGV = MapCoords(), _G.ZGV
    if hooked or not (MC and ZGV) then return end
    hooked = true
    if MC.SetupMapButtons then hooksecurefunc(MC, "SetupMapButtons", Apply) end
    if ZGV.SetSkin then hooksecurefunc(ZGV, "SetSkin", Apply) end
    if _G.WorldMapFrame then _G.WorldMapFrame:HookScript("OnShow", Apply) end
end

function ns.ApplyMapButton()
    ns.HookMapButton()
    Apply()
end
