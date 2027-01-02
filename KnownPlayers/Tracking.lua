local addonName, ns = ...

local function GetPlayerKey(unit)
    if not UnitExists(unit) or not UnitIsPlayer(unit) or ns.CompareUnits(unit, "player") ~= false then
        return nil
    end

    local key = ns.PlayerKeyFromUnit(unit)
    if key then return key, ns.SafePlayerGUID(ns.SafeUnitGUID(unit)) end
end

local currentGroup, currentGroupType = {}, nil
local groupReady = false

local function SaveGroupSession()
    local character = ns.CurrentMemoryCharacter()
    if not character then return end
    KnownPlayersDB.activeGroupEncounters = KnownPlayersDB.activeGroupEncounters or {}
    KnownPlayersDB.activeGroupEncounters[character] = currentGroupType and {
        category = currentGroupType, members = currentGroup,
    } or nil
end

local function GroupLocation()
    local zone, subzone = ns.GetLocalZone()
    local instance
    local inside = ns.ReadAccessibleFirstResult(IsInInstance)
    if inside == true then
        instance = ns.SafeString(ns.ReadAccessibleFirstResult(GetInstanceInfo))
        if instance and subzone and subzone ~= zone and subzone ~= instance then
            instance = instance .. " - " .. subzone
        end
    end
    return zone, instance
end

function ns.ScanGroupRoster(logEncounters)
    -- Before entering the world the roster is not reliable, especially on reload.
    if not groupReady then return 0 end
    if logEncounters == nil then logEncounters = true end
    local total = GetNumGroupMembers()
    if not total or total <= 1 then
        if logEncounters then currentGroup, currentGroupType = {}, nil; SaveGroupSession() end
        return 0
    end

    local raid = IsInRaid()
    local category = raid and "raid" or "party"
    if not KnownPlayersSettings.trackGroup[category] then
        if logEncounters then currentGroup, currentGroupType = {}, nil; SaveGroupSession() end
        return 0
    end

    local prefix = raid and "raid" or "party"
    local finalIndex = raid and total or (total - 1)
    local updated = 0
    local now = time()
    local members = logEncounters and {}
    local zone, instance = GroupLocation()

    for i = 1, finalIndex do
        local unit = prefix .. i
        local key, guid = GetPlayerKey(unit)
        if key then
            local record = ns.RememberPlayer(key, category, now, guid, nil, unit)
            if members and record then
                local identity = record.guid or key
                local id = members[identity] or (currentGroupType == category and currentGroup[identity])
                if type(id) ~= "string" or not (record.encounters and record.encounters[id]) then
                    id = ns.RecordPlayerEncounter(record, category, now, zone)
                end
                if id then
                    members[identity] = id
                    ns.UpdateGroupEncounterLocation(record, id, zone, instance)
                end
            end
            updated = updated + 1
        end
    end
    if members then currentGroup, currentGroupType = members, category; SaveGroupSession() end

    return updated
end

local rosterFrame = CreateFrame("Frame")
rosterFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
rosterFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
rosterFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
rosterFrame:RegisterEvent("ZONE_CHANGED")
rosterFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
rosterFrame:SetScript("OnEvent", function(_, event, isInitialLogin, isReloadingUi)
    if not KnownPlayersDB or not KnownPlayersSettings or not KnownPlayersSettings.trackGroup then return end
    if event == "PLAYER_ENTERING_WORLD" and not groupReady then
        groupReady = true
        local character = ns.CurrentMemoryCharacter()
        local saved = character and KnownPlayersDB.activeGroupEncounters and KnownPlayersDB.activeGroupEncounters[character]
        if isReloadingUi == true and type(saved) == "table" and type(saved.members) == "table" then
            currentGroup, currentGroupType = saved.members, saved.category
        end
    end
    if groupReady then ns.ScanGroupRoster(true) end
end)

local visiblePlayers = {}
local sightingFrame = CreateFrame("Frame")
sightingFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
sightingFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
sightingFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
sightingFrame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then visiblePlayers = {}; return end
    unit = ns.SafeString(unit)
    if not unit or not KnownPlayersDB then return end
    if event == "NAME_PLATE_UNIT_REMOVED" then visiblePlayers[unit] = nil; return end
    local key, guid = GetPlayerKey(unit)
    if not guid then return end
    for _, activeGUID in pairs(visiblePlayers) do
        if activeGUID == guid then visiblePlayers[unit] = guid; return end
    end
    visiblePlayers[unit] = guid
    local record = ns.FindDirectRecord(key, guid)
    if ns.HasPlayerCategory(record) then
        ns.RecordPlayerEncounter(record, "sighting", time(), ns.GetLocalZone and ns.GetLocalZone())
    end
end)

local recentChat = {} -- Session-only, keyed by character GUID and public chat category.
local recentChatSequence = 0

local function MessageExpiry(message, category)
    local duration = ns.GetCategoryRetentionSeconds(category)
    return duration and message.received + duration or math.huge
end

function ns.PruneRecentChatMessages(now)
    for guid, messages in pairs(recentChat) do
        for category, message in pairs(messages) do
            if MessageExpiry(message, category) <= now then messages[category] = nil end
        end
        if not next(messages) then recentChat[guid] = nil end
    end
end

function ns.ClearRecentChatMessages(guid, category)
    guid = ns.SafePlayerGUID(guid)
    local messages = guid and recentChat[guid]
    if not messages then return end
    if category then messages[category] = nil end
    if not category or not next(messages) then recentChat[guid] = nil end
end

function ns.GetRecentChatMessage(guid, category)
    local messages = recentChat[guid]
    local message = messages and messages[category]
    if message then
        local expires = MessageExpiry(message, category)
        if expires > time() and ns.CategoryTrackingEnabled(category) then return message.text, expires, message.sequence end
    end
end

local CHAT_CATEGORIES = {
    CHAT_MSG_WHISPER = "whisper",
    CHAT_MSG_WHISPER_INFORM = "whisper",
    CHAT_MSG_YELL = "yell",
}
local TRADE_ZONE_CHANNEL_ID = 2 -- Built-in ChatChannels record, independent of the display number.
local chatFrame = CreateFrame("Frame")
chatFrame:RegisterEvent("CHAT_MSG_CHANNEL")
for event in pairs(CHAT_CATEGORIES) do chatFrame:RegisterEvent(event) end
chatFrame:SetScript("OnEvent", function(_, event, ...)
    if not KnownPlayersDB or not KnownPlayersSettings then return end
    local category = CHAT_CATEGORIES[event]
    if event == "CHAT_MSG_CHANNEL" then
        if not KnownPlayersSettings.trackGeneralChat and not KnownPlayersSettings.trackTradeChat then return end
        local zoneChannelID = select(7, ...)
        if not ns.IsAccessibleValue(zoneChannelID) or type(zoneChannelID) ~= "number" or zoneChannelID <= 0 then return end
        if zoneChannelID == TRADE_ZONE_CHANNEL_ID then
            category = "tradeChat"
        elseif C_ChatInfo and type(C_ChatInfo.GetGeneralChannelID) == "function"
            and zoneChannelID == C_ChatInfo.GetGeneralChannelID() then
            category = "generalChat"
        end
    end
    if not ns.CategoryTrackingEnabled(category) then return end
    local guid = ns.SafePlayerGUID(select(12, ...))
    -- Public chat requires a confirmed character, rather than a name alone.
    if category ~= "whisper" and not guid then return end

    local selfKey, _, selfRealm = ns.PlayerKeyFromUnit("player")
    local key, realm = ns.NormalizeChatPlayerName(select(2, ...), guid, selfRealm)
    if not key then
        return
    end

    -- Public messages and self-whispers can report our own character.
    if (selfKey and key:lower() == selfKey:lower())
        or (guid and guid == ns.SafeUnitGUID("player")) then
        return
    end

    local record = ns.RememberPlayer(key, category, nil, guid, realm)
    if category ~= "whisper" and record then
        local text = ns.SafeString((...))
        if text then
            local messages = recentChat[guid] or {}
            recentChat[guid] = messages
            recentChatSequence = recentChatSequence + 1
            messages[category] = {text = text, received = time(), sequence = recentChatSequence}
        end
    end
end)

-- Opening a trade window constitutes an encounter, even if the trade
-- is later cancelled. The "npc" unit identifies the other trading party
-- while the trade window is open (it is not necessarily a literal NPC).
local tradeFrame = CreateFrame("Frame")
tradeFrame:RegisterEvent("TRADE_SHOW")
tradeFrame:SetScript("OnEvent", function()
    if not KnownPlayersDB or not KnownPlayersSettings
        or not KnownPlayersSettings.trackTrades then
        return
    end

    -- Use the trade partner, not the player's current target, which could
    -- be a different character. Skip the event if the name is unavailable.
    local key, guid = GetPlayerKey("npc")
    if key then
        ns.RememberPlayer(key, "trade", nil, guid, nil, "npc")
    end
end)

-- Guild mode: remember everyone listed on the roster, including offline
-- members. A future option may restrict this to directly met guildmates.
local function NormalizeGuildName(name, selfRealm)
    name = ns.SafeString(name)
    if not name or name == UNKNOWNOBJECT then
        return nil
    end

    if selfRealm then
        return ns.NormalizePlayerKey(name) or ns.NormalizePlayerKey(name .. "-" .. selfRealm, selfRealm)
    end
    return ns.NormalizeForeverPlayerName(name)
end

local function GuildClubID()
    if not C_Club or type(C_Club.GetGuildClubId) ~= "function" then return nil end
    local ok, id = pcall(C_Club.GetGuildClubId)
    if not ok or not ns.IsAccessibleValue(id) then return nil end
    if type(id) == "number" and id > 0 then return id end
    return ns.SafeString(id)
end

local function TrackGuildRoster()
    return KnownPlayersDB and KnownPlayersSettings and KnownPlayersSettings.trackGuild
        and IsInGuild()
end

local currentClub, confirmedRoster, pendingRoster

local function ReadGuildSnapshot()
    if not TrackGuildRoster() then return nil end
    local total = GetNumGuildMembers()
    local selfKey, _, selfRealm = ns.PlayerKeyFromUnit("player")
    if not selfKey or not ns.IsAccessibleValue(total) or type(total) ~= "number"
        or total < 1 then return nil end
    local members = {}
    for i = 1, total do
        local name, _, _, _, class = GetGuildRosterInfo(i)
        local key = NormalizeGuildName(name, selfRealm)
        if not key or members[key] then return nil end
        members[key] = {class = ns.SafeString(class)}
    end
    if members[selfKey] then return {members = members, count = total, selfKey = selfKey, selfRealm = selfRealm} end
end

local function SameSnapshot(a, b)
    if not a or not b or a.count ~= b.count or a.selfKey ~= b.selfKey then return false end
    for key in pairs(a.members) do if not b.members[key] then return false end end
    return true
end

local function RefreshGuildViews()
    if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows() end
end

local function ClubRosterMatches(clubID, snapshot)
    if type(C_Club.GetClubMembers) ~= "function" or type(C_Club.GetMemberInfo) ~= "function" then
        return false
    end
    local ok, ids = pcall(C_Club.GetClubMembers, clubID)
    if not ok or not ns.IsAccessibleValue(ids) or type(ids) ~= "table" or #ids ~= snapshot.count then return false end
    local seen = {}
    for _, id in ipairs(ids) do
        local read, info = pcall(C_Club.GetMemberInfo, clubID, id)
        if not read or not ns.IsAccessibleValue(info) or type(info) ~= "table" then return false end
        local key = NormalizeGuildName(info.name, snapshot.selfRealm)
        if not key or not snapshot.members[key] or seen[key] then return false end
        seen[key] = true
    end
    return true
end

local function ReconcileGuildMembership(clubID, snapshot)
    local missing, savedGuildCount, keep = 0, 0, {}
    local rosterKeys = {}
    for key in pairs(snapshot.members) do rosterKeys[key:lower()] = true end
    for key, record in pairs(KnownPlayersDB.players) do
        if ns.PlayerHasCategory(record, "guild") then
            savedGuildCount = savedGuildCount + 1
            local alias, preferred = ns.PlayerIdentityAliases(key, record)
            local legacyName = not snapshot.selfRealm and ns.IsLegacyPlayerRealm(record.realm)
                and ns.NormalizeForeverPlayerName(record.displayName)
            if rosterKeys[alias or key:lower()] or rosterKeys[preferred] or rosterKeys[legacyName and legacyName:lower()] then
                keep[key] = true
            else
                missing = missing + 1
            end
        end
    end
    -- A truncated roster must not erase a guild's history. For a large
    -- removal, require the current club's member list to corroborate the roster.
    if missing > math.max(2, math.floor(savedGuildCount * 0.1))
        and not ClubRosterMatches(clubID, snapshot) then return false end
    if missing > 0 then ns.ClearPlayerCategory("guild", keep, true) end
    return true
end

local function SelectCurrentGuild()
    local clubID = IsInGuild() and GuildClubID() or nil
    if currentClub ~= clubID then
        currentClub, confirmedRoster, pendingRoster = clubID, nil, nil
        if ns.SetActiveGuild(clubID) then RefreshGuildViews() end
    end
    return clubID
end

local function ImportGuildRoster(snapshot)
    local updated, now = 0, time()
    for key, member in pairs(snapshot.members) do
        if key ~= snapshot.selfKey then
            local record = ns.RememberPlayer(key, "guild", now)
            if record then
                ns.SetPlayerClass(record, member.class)
                updated = updated + 1
            end
        end
    end
    return updated
end

function ns.ScanGuildRoster()
    if not TrackGuildRoster() or not confirmedRoster or GuildClubID() ~= currentClub then return 0 end
    return ImportGuildRoster(confirmedRoster)
end

function ns.RequestGuildRoster()
    if not KnownPlayersSettings or not KnownPlayersSettings.trackGuild or not IsInGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

function ns.RefreshGuildList()
    if not TrackGuildRoster() then return false end
    ns.RequestGuildRoster()
    ns.ScanGuildRoster()
    return true
end

local guildFrame = CreateFrame("Frame")
guildFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
guildFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
guildFrame:RegisterEvent("PLAYER_GUILD_UPDATE")
guildFrame:RegisterEvent("INITIAL_CLUBS_LOADED")
guildFrame:SetScript("OnEvent", function(_, event, unit)
    if not KnownPlayersDB or not KnownPlayersSettings then return end
    if event == "PLAYER_GUILD_UPDATE" and ns.SafeString(unit) ~= "player" then return end
    local clubID = SelectCurrentGuild()
    if not clubID or not TrackGuildRoster() then return end
    if event ~= "GUILD_ROSTER_UPDATE" then
        ns.RequestGuildRoster()
        return
    end
    local snapshot = ReadGuildSnapshot()
    if not snapshot or SameSnapshot(snapshot, pendingRoster) then return end
    if SameSnapshot(snapshot, confirmedRoster) then
        pendingRoster = nil
        return
    end
    pendingRoster = snapshot
    C_Timer.After(2, function()
        if pendingRoster ~= snapshot then return end
        pendingRoster = nil
        if GuildClubID() ~= clubID then return end
        local confirmed = ReadGuildSnapshot()
        if not SameSnapshot(snapshot, confirmed) then return end
        local reconciled = ReconcileGuildMembership(clubID, confirmed)
        ImportGuildRoster(confirmed)
        if reconciled then confirmedRoster = confirmed end
        RefreshGuildViews()
    end)
end)


local targetFrame = CreateFrame("Frame")
targetFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
targetFrame:SetScript("OnEvent", function()
    local settings = KnownPlayersSettings
    if KnownPlayersDB and settings and (settings.trackTargets or settings.trackEnemyPlayers) then
        local key, guid = GetPlayerKey("target")
        if key and settings.trackTargets then ns.RememberPlayer(key, "target", nil, guid, nil, "target") end
        if key and guid and settings.trackEnemyPlayers and ns.IsHostileUnit("target") then
            ns.RememberPlayer(key, "enemy", nil, guid, nil, "target")
        end
    end
    -- Recognize the new encounter before the filter decides which plates to hide.
    if ns.OnNameplateTargetChanged then ns.OnNameplateTargetChanged() end
end)
