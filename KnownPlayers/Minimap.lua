local addonName, ns = ...
local button

local function IsAnchoredToMinimap(launcher)
    if launcher:GetParent() ~= Minimap then return false end
    local _, anchor = launcher:GetPoint(1)
    return anchor == Minimap
end

local function PositionButton(launcher, angle)
    local radians = math.rad(angle)
    launcher:ClearAllPoints()
    launcher:SetPoint("CENTER", Minimap, "CENTER", math.cos(radians) * Minimap:GetWidth() / 2,
        math.sin(radians) * Minimap:GetHeight() / 2)
    launcher.minimapAngle = angle
end

local function StopDragging(launcher)
    if not launcher.dragging then return end
    launcher.dragging = nil
    launcher:SetScript("OnUpdate", nil)
    if IsAnchoredToMinimap(launcher) then KnownPlayersSettings.minimapButtonAngle = launcher.minimapAngle end
end

local function FollowCursor(launcher)
    if not IsAnchoredToMinimap(launcher) then
        StopDragging(launcher)
        return
    end
    local centerX, centerY = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    if not centerX or not centerY or scale <= 0 then return end
    local x, y = GetCursorPosition()
    local offsetX, offsetY = x / scale - centerX, y / scale - centerY
    if offsetX ~= 0 or offsetY ~= 0 then
        PositionButton(launcher, math.deg(math.atan2(offsetY, offsetX)) % 360)
    end
end

local function CreateMinimapButton()
    -- MinimapButtonButton collects named addon buttons that are direct children
    -- of Minimap. Only position the button while it is attached to the map.
    local launcher = CreateFrame("Button", "KnownPlayersMinimapButton", Minimap)
    launcher:SetSize(31, 31)
    launcher:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    PositionButton(launcher, KnownPlayersSettings.minimapButtonAngle)
    launcher:RegisterForClicks("LeftButtonUp")
    launcher:RegisterForDrag("LeftButton")
    launcher:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = launcher:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_GroupLooking")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", launcher, "TOPLEFT", 16, -15)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = launcher:CreateMaskTexture(nil, "ARTWORK")
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local border = launcher:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    local function HideTooltip(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    launcher:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("KnownPlayers")
        local location = ns.GetLocalLocation()
        local zone, subzone = location.zone, location.subzone
        local summary = zone or subzone
        if zone and subzone and zone ~= subzone then summary = zone .. " · " .. subzone end
        GameTooltip:AddLine(summary or "Zone unavailable", 0.82, 0.82, 0.82, true)
        if location.x then
            GameTooltip:AddLine(("Map coordinates %.1f, %.1f"):format(location.x * 100, location.y * 100),
                0.82, 0.82, 0.82)
        end
        GameTooltip:AddLine("Click to open the KnownPlayers window.", 1, 1, 1)
        if IsAnchoredToMinimap(self) then GameTooltip:AddLine("Drag to move around the minimap.", 1, 1, 1) end
        GameTooltip:Show()
    end)
    launcher:SetScript("OnLeave", HideTooltip)
    launcher:SetScript("OnHide", function(self)
        StopDragging(self)
        HideTooltip(self)
    end)
    launcher:SetScript("OnDragStart", function(self)
        if not IsAnchoredToMinimap(self) then return end
        HideTooltip(self)
        self.dragging = true
        self:SetScript("OnUpdate", FollowCursor)
        FollowCursor(self)
    end)
    launcher:SetScript("OnDragStop", function(self)
        if self.dragging then FollowCursor(self) end
        StopDragging(self)
    end)
    launcher:SetScript("OnClick", ns.OpenSettingsWindow)
    return launcher
end

function ns.RefreshMinimapButton()
    if KnownPlayersSettings and KnownPlayersSettings.showMinimapButton then
        if not button and Minimap then button = CreateMinimapButton() end
        if button and not button.dragging and button.minimapAngle ~= KnownPlayersSettings.minimapButtonAngle
            and IsAnchoredToMinimap(button) then PositionButton(button, KnownPlayersSettings.minimapButtonAngle) end
        if button and not button:IsShown() then button:Show() end
    elseif button and button:IsShown() then
        button:Hide()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", ns.RefreshMinimapButton)
