local addonName, ns = ...

-- Share player actions between Blizzard's portrait and chat-name menus.
local menuRegistered = {}

function ns.GetPlayerFromUnit(unit)
    if not ns.SafeString(unit) or not UnitExists(unit) or not UnitIsPlayer(unit) then
        return nil, "Target another player first."
    end
    local unidentified = "Could not identify the targeted player."
    local isSelf = ns.CompareUnits(unit, "player")
    if isSelf == nil then
        return nil, unidentified
    end
    if isSelf then return nil, "Target another player first." end

    local key, name, legacyRealm = ns.PlayerKeyFromUnit(unit)
    if not key then return nil, unidentified end
    return key, ns.SafePlayerGUID(ns.SafeUnitGUID(unit)), name, legacyRealm
end

local function GetChatPlayer(contextData)
    local selfKey, _, selfRealm = ns.PlayerKeyFromUnit("player")
    local guid = ns.SafePlayerGUID(contextData.guid)
    local key, realm = ns.NormalizeChatPlayerName(contextData.name, guid, selfRealm)
    if not key or (selfKey and key:lower() == selfKey:lower()) then return end

    local lineID = contextData.lineID
    if not guid and C_ChatInfo and ns.IsAccessibleValue(lineID) then
        lineID = tonumber(lineID)
        if lineID and lineID > 0 then
            -- An outgoing whisper can link the recipient instead of the line's sender.
            local sender = ns.ReadAccessibleFirstResult(C_ChatInfo.GetChatLineSenderName, lineID)
            local senderKey = ns.NormalizeChatPlayerName(sender, nil, selfRealm)
            if senderKey and senderKey:lower() == key:lower() then
                guid = ns.SafePlayerGUID(ns.ReadAccessibleFirstResult(C_ChatInfo.GetChatLineSenderGUID, lineID))
            end
        end
    end
    if guid and guid == ns.SafeUnitGUID("player") then return end
    return key, guid, realm
end

local function FindSavedKey(name, guid, realm)
    local key = ns.FindDirectKeyByGUID(guid)
    local ambiguous
    if not key then key, ambiguous = ns.FindDirectKeyByName(name, guid, realm) end
    local record = key and ns.GetPlayer(key)
    if ns.CanAccessPlayerDetails(record) then return key, record end
    return nil, nil, ambiguous
end

local function Refresh()
    if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows() end
end

local function FindInteractInsertionIndex(rootDescription)
    local interactTitle = UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_INTERACT
    local otherTitle = UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_OTHER
    if interactTitle and otherTitle and MenuUtil and MenuUtil.GetElementText and MenuUtil.CreateButton
        and MenuUtil.CreateDivider and MenuUtil.CreateTitle
        and rootDescription.EnumerateElementDescriptions and rootDescription.Insert then
        local inInteract, previousText
        for index, description in rootDescription:EnumerateElementDescriptions() do
            local label = ns.SafeString(MenuUtil.GetElementText(description))
            if label == interactTitle then
                inInteract = true
            elseif inInteract and label == otherTitle then
                -- Blizzard inserts a divider immediately before Other Options.
                return previousText and index or index - 1
            end
            previousText = label
        end
    end
end

local function AddPlayerMenu(menuTag, rootDescription, contextData)
    if not KnownPlayersDB or not KnownPlayersSettings then return end
    -- Blizzard uses MENU_UNIT_PLAYER for player portraits on some builds,
    -- rather than MENU_UNIT_TARGET (which works for NPCs). Menu context can
    -- also omit the unit token on the target portrait.
    local unit = ns.SafeString(contextData and contextData.unit)
    if not unit and menuTag == "MENU_UNIT_TARGET" then unit = "target" end
    local key, guid, _, realm
    if unit then
        key, guid, _, realm = ns.GetPlayerFromUnit(unit)
    elseif menuTag == "MENU_UNIT_FRIEND" and contextData and ns.IsAccessibleValue(contextData.chatFrame)
        and contextData.chatFrame then
        key, guid, realm = GetChatPlayer(contextData)
    end
    if not key then return end

    local function CurrentUnit()
        if not unit then return end
        local currentKey, currentGUID = ns.GetPlayerFromUnit(unit)
        if currentKey == key and (not guid or guid == currentGUID) then return unit end
    end

    local savedKey, savedRecord, ambiguous = FindSavedKey(key, guid, realm)
    if not unit and not guid and ambiguous then return end

    local function SavedPlayerIsCurrent()
        return ns.GetPlayer(savedKey) == savedRecord
            and (unit ~= nil or guid ~= nil or ns.FindDirectKeyByName(key, nil, realm) == savedKey)
    end

    local function Remember(category)
        if savedKey and not SavedPlayerIsCurrent() then return end
        local currentUnit = CurrentUnit()
        if unit and not (guid or currentUnit) then return end
        if ns.RememberPlayer(key, category, nil, guid, realm, currentUnit) then
            Refresh()
            return true
        end
    end

    local insertAt = FindInteractInsertionIndex(rootDescription)
    if insertAt then
        rootDescription:Insert(MenuUtil.CreateDivider(), insertAt)
        rootDescription:Insert(MenuUtil.CreateTitle("KnownPlayers"), insertAt + 1)
        insertAt = insertAt + 2
    else
        rootDescription:CreateDivider()
        rootDescription:CreateTitle("KnownPlayers")
    end

    local function AddButton(label, callback)
        if insertAt then
            rootDescription:Insert(MenuUtil.CreateButton(label, callback), insertAt)
            insertAt = insertAt + 1
        else
            rootDescription:CreateButton(label, callback)
        end
    end

    if savedKey then
        AddButton("View Player History", function()
            if SavedPlayerIsCurrent() then ns.OpenPlayerHistory(savedKey, CurrentUnit()) end
        end)
    end
    if not ns.PlayerHasCategory(savedRecord, "manual") then
        AddButton("Remember Player", function()
            if Remember("manual") and not KnownPlayersSettings.trackManual then
                print("|cff33ff99KnownPlayers:|r Player saved. Enable " .. ns.GetPlayerCategoryLabel("manual")
                    .. " tracking to display its nameplate.")
            end
        end)
    end

    local rival = ns.PlayerHasCategory(savedRecord, "rival")
    if rival or (unit and guid and ns.IsHostileUnit(unit)) then
        AddButton(rival and "Remove from Rivals" or "Add to Rivals", function()
            if rival then
                if SavedPlayerIsCurrent() and ns.RemovePlayerCategory(savedKey, "rival", true) then Refresh() end
            else
                local currentUnit = CurrentUnit()
                if currentUnit and ns.IsHostileUnit(currentUnit)
                    and ns.RememberPlayer(key, "rival", nil, guid, realm, currentUnit) then Refresh() end
            end
        end)
    end

    local avoided = ns.PlayerHasCategory(savedRecord, "avoid")
    local avoidLabel = ns.GetPlayerCategoryLabel("avoid")
    AddButton((avoided and "Remove from " or "Add to ") .. avoidLabel, function()
        if savedKey then
            if SavedPlayerIsCurrent() then ns.SetPlayerAvoided(savedKey, savedRecord, not avoided) end
        else
            Remember("avoid")
        end
    end)
    if savedKey then
        AddButton("Forget Player", function()
            if SavedPlayerIsCurrent() and ns.ForgetPlayer(savedKey, true) then
                Refresh()
            end
        end)
    end
end

function ns.InitializePlayerMenu()
    if type(Menu) ~= "table" or type(Menu.ModifyMenu) ~= "function" then return end
    -- NPC portraits use MENU_UNIT_TARGET, but player portraits commonly use
    -- MENU_UNIT_PLAYER. Group and raid portraits have their own menu tags.
    for _, tag in ipairs({
        "MENU_UNIT_TARGET", "MENU_UNIT_PLAYER", "MENU_UNIT_FRIEND",
        "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER",
    }) do
        if not menuRegistered[tag] then
            local ok = pcall(Menu.ModifyMenu, tag, function(_, root, context)
                AddPlayerMenu(tag, root, context)
            end)
            if ok then menuRegistered[tag] = true end
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, loadedAddon)
    if event == "PLAYER_LOGIN" or loadedAddon == "Blizzard_Menu" then
        ns.InitializePlayerMenu()
    end
end)
