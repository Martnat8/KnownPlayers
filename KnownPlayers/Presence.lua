local _, ns = ...

local function Read(getter, ...)
    if type(getter) ~= "function" then return end
    local ok, value = pcall(getter, ...)
    if ok and ns.IsAccessibleValue(value) then return value end
end

local function Count(value)
    return type(value) == "number" and value >= 0 and value % 1 == 0 and value or 0
end

local function CharacterName(name, realm)
    local _, unqualified = ns.NormalizePlayerKey(name, realm)
    local fullName = ns.NormalizeForeverPlayerName(unqualified or name)
    return fullName and fullName:lower()
end

local function ReadUnit(unit, record)
    local name, _, realm = ns.PlayerKeyFromUnit(unit)
    record(Read(UnitIsConnected, unit), ns.SafeUnitGUID(unit), name, realm)
end

local function ReadGroup(record)
    local total = Count(Read(GetNumGroupMembers))
    if total < 2 then return end
    local raid = Read(IsInRaid) == true
    local prefix = raid and "raid" or "party"
    for index = 1, raid and total or total - 1 do
        ReadUnit(prefix .. index, record)
    end
end

local function ReadNativeGuild(record)
    if type(GetGuildRosterInfo) ~= "function" then return end
    local selfGUID = ns.SafePlayerGUID(ns.SafeUnitGUID("player"))
    local native, foundSelf = {}, false
    for index = 1, Count(Read(GetNumGuildMembers)) do
        local ok, name, _, _, _, _, _, _, _, online, _, _, _, _, mobile, _, _, guid =
            pcall(GetGuildRosterInfo, index)
        if ok then
            guid = ns.SafePlayerGUID(guid)
            if guid and guid == selfGUID then foundSelf = true end
            if type(online) == "boolean" and ns.IsAccessibleValue(online)
                and ns.IsAccessibleValue(mobile) and not mobile then
                native[#native + 1] = {online = online, guid = guid, name = ns.SafeString(name)}
            end
        end
    end
    if foundSelf then
        for _, member in ipairs(native) do record(member.online, member.guid, member.name) end
    end
end

local function ReadGuild(record)
    if Read(IsInGuild) ~= true then return end
    ReadNativeGuild(record)
    local club, states = C_Club, Enum and Enum.ClubMemberPresence
    local guild = club and Read(club.GetGuildClubId)
    local ids = guild and Read(club.GetClubMembers, guild)
    if not states or type(ids) ~= "table" then return end
    for _, id in ipairs(ids) do
        if ns.IsAccessibleValue(id) then
            local member = Read(club.GetMemberInfo, guild, id)
            if type(member) == "table" and type(member.presence) == "number" and ns.IsAccessibleValue(member.presence)
                and ns.IsAccessibleValue(member.isRemoteChat) and not member.isRemoteChat then
                local status = member.presence
                if status == states.Online or status == states.Away or status == states.Busy then
                    record(true, member.guid, member.name)
                elseif status == states.Offline then
                    record(false, member.guid, member.name)
                end
            end
        end
    end
end

local function ReadFriends(record)
    if not C_FriendList then return end
    for index = 1, Count(Read(C_FriendList.GetNumFriends)) do
        local friend = Read(C_FriendList.GetFriendInfoByIndex, index)
        if type(friend) == "table" then record(friend.connected, friend.guid, friend.name) end
    end
end

local function ReadBattleNet(record)
    if not C_BattleNet or Read(BNConnected) ~= true then return end
    local function ReadCharacter(game)
        if type(game) ~= "table" then return end
        local client = ns.SafeString(game.clientProgram)
        if (client == "WoW" or client == "WOW")
            and type(game.wowProjectID) == "number" and ns.IsAccessibleValue(game.wowProjectID)
            and game.wowProjectID == WOW_PROJECT_ID
            and ns.IsAccessibleValue(game.isInCurrentRegion) and game.isInCurrentRegion == true
            and ns.IsAccessibleValue(game.isOnline) and game.isOnline == true
            and ns.IsAccessibleValue(game.isAppearOffline) and not game.isAppearOffline then
            record(true, game.playerGuid, game.characterName, ns.SafeString(game.realmName))
        end
    end
    for index = 1, Count(Read(BNGetNumFriends)) do
        local account = Read(C_BattleNet.GetFriendAccountInfo, index)
        if type(account) == "table" and ns.IsAccessibleValue(account.gameAccountInfo) then
            ReadCharacter(account.gameAccountInfo)
        end
        for gameIndex = 1, Count(Read(C_BattleNet.GetFriendNumGameAccounts, index)) do
            ReadCharacter(Read(C_BattleNet.GetFriendGameAccountInfo, index, gameIndex))
        end
    end
end

function ns.ReadPlayerPresence()
    local byGUID, byName = {}, {}
    local function Record(online, guid, name, realm)
        if type(online) ~= "boolean" or not ns.IsAccessibleValue(online) then return end
        guid = ns.SafePlayerGUID(guid)
        if guid and byGUID[guid] == nil then byGUID[guid] = online end
        local key = CharacterName(name, realm)
        if not key then return end
        local previous = byName[key]
        if previous == nil then
            byName[key] = {guid = guid, online = online}
        elseif previous then
            if previous.guid and guid then
                if previous.guid ~= guid then byName[key] = false end
            elseif previous.online ~= online then
                byName[key] = false
            elseif guid then
                previous.guid = guid
            end
        end
    end
    -- Prefer a direct unit connection over guild, character friend, or Battle.net data.
    if Read(UnitIsPlayer, "target") == true then ReadUnit("target", Record) end
    ReadGroup(Record)
    ReadGuild(Record)
    ReadFriends(Record)
    ReadBattleNet(Record)

    local hasNames = next(byName) ~= nil
    return function(entry)
        local guid = ns.SafePlayerGUID(entry.appearance.guid) or ns.SafePlayerGUID(entry.key:match("^guid:(.+)$"))
        if guid and byGUID[guid] ~= nil then return byGUID[guid] end
        if not hasNames then return end
        local realm = ns.SafeString(entry.realm)
        local name = ns.NormalizeForeverPlayerName(entry.appearance.displayName, entry.appearance.surname)
        local key = CharacterName(name or entry.key, realm) or CharacterName(entry.name, realm)
        local match = key and byName[key]
        if match and (not guid or not match.guid or guid == match.guid) then return match.online end
    end
end
