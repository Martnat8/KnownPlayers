local addonName, ns = ...

-- Add manual player recognition to Blizzard's unit-portrait context menus.
-- This uses the same Menu.ModifyMenu mechanism as KnownPlayers' NPC menu.
-- Manual additions have their own category, separate from automatic targeting.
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

local function FindSavedKey(name, guid)
    local key = ns.FindDirectKeyByGUID(guid) or ns.FindDirectKeyByName(name, guid)
    local record = key and ns.GetPlayer(key)
    if ns.HasPlayerCategory(record) then return key, record end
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
    if not unit then
        -- Friends and chat menus can omit a unit and refer to someone else.
        if menuTag ~= "MENU_UNIT_TARGET" then return end
        unit = "target"
    end
    local key, guid, _, realm = ns.GetPlayerFromUnit(unit)
    if not key then return end

    local function CurrentUnit()
        local currentKey, currentGUID = ns.GetPlayerFromUnit(unit)
        if currentKey == key and (not guid or guid == currentGUID) then return unit end
    end

    local savedKey, savedRecord = FindSavedKey(key, guid)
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
            if ns.GetPlayer(savedKey) == savedRecord then ns.OpenPlayerHistory(savedKey, CurrentUnit()) end
        end)
    end
    if not ns.PlayerHasCategory(savedRecord, "manual") then
        AddButton("Remember Player", function()
            if savedKey and ns.GetPlayer(savedKey) ~= savedRecord then return end
            local currentUnit = CurrentUnit()
            if not (guid or currentUnit) or not ns.RememberPlayer(key, "manual", nil, guid, realm, currentUnit) then return end
            Refresh()
            if not KnownPlayersSettings.trackManual then
                print("|cff33ff99KnownPlayers:|r Player saved. Enable " .. ns.GetPlayerCategoryLabel("manual")
                    .. " tracking to display its nameplate.")
            end
        end)
    end

    local rival = ns.PlayerHasCategory(savedRecord, "rival")
    if rival or (guid and ns.IsHostileUnit(unit)) then
        AddButton(rival and "Remove from Rivals" or "Add to Rivals", function()
            if rival then
                if ns.GetPlayer(savedKey) == savedRecord and ns.RemovePlayerCategory(savedKey, "rival", true) then Refresh() end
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
            ns.SetPlayerAvoided(savedKey, savedRecord, not avoided)
        else
            local currentUnit = CurrentUnit()
            if (guid or currentUnit) and ns.RememberPlayer(key, "avoid", nil, guid, realm, currentUnit) then
                Refresh()
            end
        end
    end)
    if savedKey then
        AddButton("Forget Player", function()
            if ns.GetPlayer(savedKey) == savedRecord and ns.ForgetPlayer(savedKey, true) then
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
