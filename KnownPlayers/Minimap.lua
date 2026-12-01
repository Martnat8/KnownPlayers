local addonName, ns = ...
local button

function ns.RefreshGuildMinimapCount()
    local badge = button and button.guildCount
    if not badge then return end
    local count = KnownPlayersSettings and KnownPlayersSettings.showGuildLocationMinimap
        and ns.GetGuildmatesInLocalZone() or 0
    badge:SetText(count)
    badge:SetShown(count > 0)
end

local function CreateMinimapButton()
    -- MinimapButtonButton collects named addon buttons that are direct children
    -- of Minimap. Leave the parent and anchors alone after creating the button.
    local launcher = CreateFrame("Button", "KnownPlayersMinimapButton", Minimap)
    launcher:SetSize(31, 31)
    launcher:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    launcher:SetPoint("CENTER", Minimap, "CENTER", -0.43 * Minimap:GetWidth(), -0.27 * Minimap:GetHeight())
    launcher:RegisterForClicks("LeftButtonUp")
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
    local count = launcher:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    count:SetPoint("BOTTOMRIGHT", launcher, "BOTTOMRIGHT", 2, 0)
    count:SetShadowOffset(1, -1)
    count:Hide()
    launcher.guildCount = count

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
            GameTooltip:AddLine(("Map coordinates %.1f%%, %.1f%%"):format(location.x * 100, location.y * 100),
                0.82, 0.82, 0.82)
        end
        if KnownPlayersSettings and KnownPlayersSettings.showGuildLocationMinimap then
            local guildmates = ns.GetGuildmatesInLocalZone()
            GameTooltip:AddLine(guildmates and ("%d guildmate%s reported in your zone"):format(guildmates,
                guildmates == 1 and "" or "s") or "Guild locations unavailable")
        end
        GameTooltip:AddLine("Click to open the KnownPlayers window.", 1, 1, 1)
        GameTooltip:Show()
    end)
    launcher:SetScript("OnLeave", HideTooltip)
    launcher:SetScript("OnHide", HideTooltip)
    launcher:SetScript("OnClick", ns.OpenSettingsWindow)
    return launcher
end

function ns.RefreshMinimapButton()
    if KnownPlayersSettings and KnownPlayersSettings.showMinimapButton then
        if not button and Minimap then button = CreateMinimapButton() end
        if button and not button:IsShown() then button:Show() end
        ns.RefreshGuildMinimapCount()
    elseif button and button:IsShown() then
        button:Hide()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", ns.RefreshMinimapButton)
