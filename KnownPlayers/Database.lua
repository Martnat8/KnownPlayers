local addonName, ns = ...

local SECONDS_PER_DAY = 86400
local activeGuild

local function GuildKey(clubID)
    if type(clubID) == "number" then return string.format("%.0f", clubID) end
    return ns.SafeString(clubID)
end

function ns.SetActiveGuild(clubID)
    local key = GuildKey(clubID)
    if activeGuild == key then return false end
    activeGuild = key
    if ns.InvalidateBattleNetIndex then ns.InvalidateBattleNetIndex() end
    return true
end

local function GuildMembership(record)
    local memberships = record.guildMemberships
    local membership = activeGuild and type(memberships) == "table" and memberships[activeGuild]
    return type(membership) == "table" and membership or nil
end

-- One shared identity with independently attributed automatic interaction memory.
function ns.IsCharacterMemory()
    return KnownPlayersSettings and KnownPlayersSettings.memoryScope == "character"
end

function ns.IsSharedPlayerCategory(category)
    return category == "manual" or category == "avoid" or category == "rival" or category == "guild"
end

function ns.CurrentMemoryCharacter()
    return ns.SafePlayerGUID(ns.SafeUnitGUID("player"))
end

local function CharacterMemory(record, create)
    local guid = ns.CurrentMemoryCharacter()
    if not guid or type(record) ~= "table" then return nil end
    if create then
        record.characterMemory = record.characterMemory or {}
        local memory = record.characterMemory[guid] or {firstSeen = {}, lastSeen = {}}
        record.characterMemory[guid] = memory
        local key, name = ns.PlayerKeyFromUnit("player")
        memory.name = ns.SafeString(name) or ns.SafeString(key) or memory.name
    end
    return record.characterMemory and record.characterMemory[guid]
end

function ns.IsEncounterVisible(entry)
    return not ns.IsCharacterMemory() or ns.IsSharedPlayerCategory(entry.kind)
        or (entry.character and entry.character == ns.CurrentMemoryCharacter())
end

function ns.PlayerLastSighting(record)
    if not ns.IsCharacterMemory() then return record.lastSightingAt end
    local memory = CharacterMemory(record)
    return memory and memory.lastSightingAt
end

function ns.PlayerHasCategory(record, category)
    if type(record) ~= "table" then return false end
    if category == "guild" then return GuildMembership(record) ~= nil end
    if type(record.categories) ~= "table" or not record.categories[category] then return false end
    if not ns.IsCharacterMemory() or ns.IsSharedPlayerCategory(category) then return true end
    local memory = CharacterMemory(record)
    return memory ~= nil and memory.lastSeen ~= nil and memory.lastSeen[category] ~= nil
end

function ns.PlayerCategoryTime(record, category, stamp)
    if category == "guild" then
        local membership = GuildMembership(record)
        return membership and membership[stamp]
    end
    if ns.IsCharacterMemory() and not ns.IsSharedPlayerCategory(category) then
        local memory = CharacterMemory(record)
        return memory and memory[stamp] and memory[stamp][category]
    end
    local times = record[stamp == "firstSeen" and "categoryFirstSeen" or "categoryLastSeen"]
    return type(times) == "table" and times[category] or nil
end

-- Keep older interaction history available in SavedVariables. Only currently
-- supported categories count as known players.
function ns.HasPlayerCategory(record, excludedCategory)
    if type(record) ~= "table" or type(record.categories) ~= "table" then return false end
    if GuildMembership(record) then return true end
    for category, present in pairs(record.categories) do
        if present and category ~= "guild" and category ~= excludedCategory
            and ns.IsPlayerCategory(category) and ns.PlayerHasCategory(record, category) then return true end
    end
    return false
end

function ns.HasStoredPlayerCategory(record, excludedCategory)
    if type(record) ~= "table" then return false end
    if type(record.guildMemberships) == "table" and next(record.guildMemberships) ~= nil then return true end
    for category, present in pairs(record.categories or {}) do
        if present and category ~= excludedCategory and ns.IsPlayerCategory(category) then return true end
    end
    return false
end

local function TrimmedText(value)
    return ns.SafeString((ns.SafeString(value) or ""):match("^%s*(.-)%s*$"))
end

local function HasPersonalDetails(record)
    return type(record) == "table" and (record.favorite or TrimmedText(record.note) or TrimmedText(record.tags))
end
ns.HasSharedPlayerDetails = HasPersonalDetails

function ns.CanAccessPlayerDetails(record)
    return ns.HasPlayerCategory(record) or not not HasPersonalDetails(record)
end

local function NormalizeTags(text)
    local tags, seen = {}, {}
    for value in text:gmatch("[^,]+") do
        local tag = TrimmedText(value)
        if tag and not seen[tag:lower()] then
            tags[#tags + 1] = tag
            seen[tag:lower()] = true
        end
    end
    return ns.SafeString(table.concat(tags, ", "))
end

function ns.SetPlayerFavorite(key, record, favorite)
    if KnownPlayersDB.players[key] ~= record or not ns.CanAccessPlayerDetails(record) then return false end
    record.favorite = favorite and true or nil
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows(true) end
    return true
end

function ns.SavePlayerDetails(key, record, note, tags)
    if KnownPlayersDB.players[key] ~= record or not ns.CanAccessPlayerDetails(record) then return false end
    record.note = TrimmedText(note)
    record.tags = NormalizeTags(ns.SafeString(tags) or "")
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows(true) end
    return true
end

local UNDO_SECONDS = 30
local lastRemoval

function ns.HasRemovalUndo()
    return lastRemoval ~= nil and time() < lastRemoval.expires
end

function ns.ClearRemovalUndo()
    lastRemoval = nil
    if ns.RefreshRemovalUndoButtons then ns.RefreshRemovalUndoButtons() end
end

function ns.OfferRemovalUndo(restore)
    local removal = {restore = restore, expires = time() + UNDO_SECONDS}
    lastRemoval = removal
    if ns.RefreshRemovalUndoButtons then ns.RefreshRemovalUndoButtons() end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(UNDO_SECONDS, function()
            if lastRemoval == removal then ns.ClearRemovalUndo() end
        end)
    end
    print("|cff33ff99KnownPlayers:|r Use /kp undo within " .. UNDO_SECONDS .. " seconds to restore this removal.")
end

function ns.UndoLastRemoval()
    local removal = ns.HasRemovalUndo() and lastRemoval
    ns.ClearRemovalUndo()
    if not removal then return false, "There is no recent removal to undo." end
    if not removal.restore() then return false, "Could not restore the removal because the record changed." end
    if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows() end
    return true, "Restored the last removal."
end
local function SecondsForDuration(duration)
    if type(duration) ~= "table" then return 30 * SECONDS_PER_DAY end
    local seconds = (tonumber(duration.days) or 0) * SECONDS_PER_DAY
        + (tonumber(duration.hours) or 0) * 3600
        + (tonumber(duration.minutes) or 0) * 60 + (tonumber(duration.seconds) or 0)
    return seconds > 0 and seconds or 60
end

function ns.GetCategoryRetention(category)
    return KnownPlayersSettings.categoryRetention[category]
end

function ns.GetCategoryRetentionSeconds(category)
    local duration = ns.GetCategoryRetention(category)
    if duration and duration.enabled then return SecondsForDuration(duration) end
end

local RETENTION_DEFAULTS = {
    trade = { days = 30, enabled = false },
    party = { days = 30, enabled = false },
    raid = { days = 30, enabled = false },
    whisper = { seconds = 30 },
    target = { hours = 6 },
    enemy = { days = 1 },
    manual = { days = 30, enabled = false },
    avoid = { days = 30, enabled = false },
    generalChat = { minutes = 1 },
    tradeChat = { minutes = 1 },
    yell = { minutes = 1 },
    npc = { days = 30 },
}

local DEFAULT_SETTINGS = {
    memoryScope = "account",
    categoryRetention = {},
    trackBattleNetAssociations = true,
    showMinimapButton = true,
    minimapButtonAngle = 212,
    showGuildLocationWorldMap = false,
    mapLocationCategories = {},
    mapSightingSeconds = 60,
    knownOnlyNameplates = false,
    hostileCreatureNameMode = "default",
    hostileCreatureHealthBarMode = "default",
    hostileCreatureColorMode = "default",
    hostileCreatureNameColor = {1, 0.35, 0.28},
    namesOnlyNameplates = false, -- Legacy preference, retained for upgrades.
    nameDisplayMode = "full",
    showGuildInNamesOnly = false,
    showMinionName = true,
    showTotemName = true,
    nameplateCategoryColors = {},
    nameplateColorOrder = {},
    trackGroup = { party = true, raid = true },
    trackWhispers = true,
    trackTrades = true,
    trackGuild = true,
    trackTargets = true,
    trackEnemyPlayers = false,
    trackRivals = true,
    trackManual = true,
    trackAvoid = true,
    trackGeneralChat = false,
    trackTradeChat = false,
    trackYells = false,
    useAlternateAvoidName = false,
    filterNPCNameplates = false,
    npcServiceCategories = {
        vendor = true, trainer = true, banker = true, auctioneer = true,
        flight = true, innkeeper = true, repair = true, quest = true,
        manual = true,
    },
    npcNameplateCategoryColors = {},
    npcNameplateColorOrder = {},
    npcNameDisplayMode = "full",
    showNPCTitle = false,
    npcNamesOnlyNameplates = false,
}

local function CopyDefaults(source, destination)
    for key, value in pairs(source) do
        if type(value) == "table" then
            if type(destination[key]) ~= "table" then
                destination[key] = {}
            end
            CopyDefaults(value, destination[key])
        elseif destination[key] == nil then
            destination[key] = value
        end
    end
end

function ns.IsHealthBarMode(mode)
    return mode == "always" or mode == "combat" or mode == "never"
end

function ns.IsHostileCreatureNameMode(mode)
    return mode == "default" or mode == "show" or mode == "hide"
end

function ns.FillKnownPlayersSettingsDefaults(settings)
    settings.nameplateFilterMethod = nil
    settings.playerNameplateFilterMethod = nil
    if type(settings.showChatBadges) ~= "boolean" then settings.showChatBadges = true end
    if not ns.IsChatBadgeMessageMode(settings.chatBadgeMessageMode) then
        local clickable = settings.chatBadgesClickable
        if type(clickable) ~= "boolean" then clickable = settings.nameplatesClickable end
        if type(clickable) == "boolean" then
            settings.chatBadgeMessageMode = clickable and "click" or "off"
        else
            settings.chatBadgeMessageMode = "hover"
        end
    end
    settings.chatBadgesClickable = nil
    local legacyClicks = settings.nameplatesClickable ~= false
    local legacyFriendlyClicks = settings.friendlyNameplatesClickable
    if type(legacyFriendlyClicks) ~= "boolean" then legacyFriendlyClicks = legacyClicks end
    if type(settings.friendlyPlayerClicksOutOfCombat) ~= "boolean" then
        settings.friendlyPlayerClicksOutOfCombat = legacyFriendlyClicks
    end
    if type(settings.friendlyPlayerClicksInCombat) ~= "boolean" then
        settings.friendlyPlayerClicksInCombat = legacyFriendlyClicks
    end
    if type(settings.friendlyNPCClicksOutOfCombat) ~= "boolean" then
        settings.friendlyNPCClicksOutOfCombat = legacyFriendlyClicks
    end
    if type(settings.friendlyNPCClicksInCombat) ~= "boolean" then
        settings.friendlyNPCClicksInCombat = legacyFriendlyClicks
    end
    settings.friendlyNameplatesClickable = nil
    local legacyEnemyClicks = settings.enemyNameplatesClickable
    if type(legacyEnemyClicks) ~= "boolean" then legacyEnemyClicks = legacyClicks end
    if type(settings.enemyClicksOutOfCombat) ~= "boolean" then settings.enemyClicksOutOfCombat = legacyEnemyClicks end
    if type(settings.enemyClicksInCombat) ~= "boolean" then settings.enemyClicksInCombat = legacyEnemyClicks end
    settings.enemyNameplatesClickable = nil
    settings.nameplatesClickable = nil
    local minimapAngle = settings.minimapButtonAngle
    if type(minimapAngle) ~= "number" or not (minimapAngle >= 0 and minimapAngle <= 360) then
        settings.minimapButtonAngle = DEFAULT_SETTINGS.minimapButtonAngle
    end
    if not ns.IsChatBubbleDuration(settings.chatBubbleSeconds) then settings.chatBubbleSeconds = 5 end
    if not ns.IsChatBadgeSize(settings.chatBadgeSize) then settings.chatBadgeSize = ns.ChatBadgeSizeRange.default end
    settings.chatMemorySeconds = nil -- Legacy trial setting, superseded by category retention.
    settings.showGuildLocationMinimap = nil
    settings.trackInspects = nil
    CopyDefaults(DEFAULT_SETTINGS, settings)
    if settings.memoryScope ~= "character" then settings.memoryScope = "account" end
    settings.categoryRetention.inspect = nil
    if not ns.IsHealthBarMode(settings.minionHealthBarMode) then settings.minionHealthBarMode = "default" end
    if not ns.IsHealthBarMode(settings.totemHealthBarMode) then settings.totemHealthBarMode = "default" end
    if not ns.IsHostileCreatureNameMode(settings.hostileCreatureNameMode) then settings.hostileCreatureNameMode = "default" end
    if not ns.IsHealthBarMode(settings.hostileCreatureHealthBarMode) then settings.hostileCreatureHealthBarMode = "default" end
    if settings.hostileCreatureColorMode ~= "custom" then settings.hostileCreatureColorMode = "default" end
    for channel, default in ipairs(DEFAULT_SETTINGS.hostileCreatureNameColor) do
        local value = settings.hostileCreatureNameColor[channel]
        if type(value) ~= "number" or not (value >= 0 and value <= 1) then
            settings.hostileCreatureNameColor[channel] = default
        end
    end
end

function ns.InitializeDatabase()
    if type(KnownPlayersDB) ~= "table" then
        KnownPlayersDB = {}
    end
    if type(KnownPlayersDB.players) ~= "table" then
        KnownPlayersDB.players = {}
    end
    if type(KnownPlayersDB.npcs) ~= "table" then
        KnownPlayersDB.npcs = {}
    end
    -- User-specific visibility overrides are keyed by creature template ID.
    -- Do not duplicate QuestieDB classifications in SavedVariables.
    if type(KnownPlayersDB.npcOverrides) ~= "table" then
        KnownPlayersDB.npcOverrides = {}
    end
    if type(KnownPlayersSettings) ~= "table" then
        KnownPlayersSettings = {}
    end
    ns.FillKnownPlayersSettingsDefaults(KnownPlayersSettings)
    -- Preserve the existing Show Health Bar preference on upgrade. A fresh
    -- install defaults to Always, while legacy Names Only maps to Never.
    if not ns.IsHealthBarMode(KnownPlayersSettings.playerHealthBarMode) then
        KnownPlayersSettings.playerHealthBarMode =
            KnownPlayersSettings.namesOnlyNameplates and "never" or "always"
    end
    -- Keep the legacy boolean coherent for older consumers of SavedVariables.
    KnownPlayersSettings.namesOnlyNameplates =
        KnownPlayersSettings.playerHealthBarMode == "never"
    if not ns.IsHealthBarMode(KnownPlayersSettings.npcHealthBarMode) then
        KnownPlayersSettings.npcHealthBarMode =
            KnownPlayersSettings.npcNamesOnlyNameplates and "never" or "always"
    end
    KnownPlayersSettings.npcNamesOnlyNameplates = KnownPlayersSettings.npcHealthBarMode == "never"
    if type(KnownPlayersDB.bnetCharacters) ~= "table" then KnownPlayersDB.bnetCharacters = {} end
    for category, defaults in pairs(RETENTION_DEFAULTS) do
        local saved = KnownPlayersSettings.categoryRetention[category]
        local supported = type(saved) == "table"
        if ns.IsPublicChatCategory(category) then
            local seconds = supported and saved.enabled == true and SecondsForDuration(saved)
            supported = false
            for _, choice in ipairs(ns.ChatRetentionChoices) do
                if seconds == choice[1] then supported = true; break end
            end
        end
        if not supported then
            KnownPlayersSettings.categoryRetention[category] = {
                enabled = defaults.enabled ~= false,
                days = defaults.days or 0,
                hours = defaults.hours or 0,
                minutes = defaults.minutes or 0,
                seconds = defaults.seconds or 0,
            }
        end
    end
    -- Guild and linked alts follow their underlying relationship.
    KnownPlayersSettings.categoryRetention.guild = nil
    KnownPlayersSettings.categoryRetention.associated = nil
    KnownPlayersSettings.categoryRetention.rival = nil
end

-- Preserve existing SavedVariables keys. Identify players by GUID when available,
-- then by an exact, unambiguous alias.
local function ValidGUID(guid)
    return ns.SafePlayerGUID(guid) ~= nil
end

local function SplitKnownRealm(key, realmHint)
    if type(key) ~= "string" then return nil, nil end
    -- A separately supplied realm resolves cross-realm names without treating
    -- a hyphen within the character name as a realm separator.
    if type(realmHint) == "string" and realmHint ~= "" then
        local suffix = "-" .. realmHint
        if key:sub(-#suffix):lower() == suffix:lower() then
            return key:sub(1, -#suffix - 1), realmHint
        end
    end
    -- The Forever realm token is an internal identifier. The same character
    -- can also have hyphens in their *name*, so don't split on the first '-'.
    local name, realm = key:match("^(.-)%-(CAMWOW[%w]+)$")
    if name and name ~= "" then return name, realm end
    local ok, realmValue = pcall(GetNormalizedRealmName)
    local localRealm = ok and ns.SafeString(realmValue)
    if localRealm then
        local suffix = "-" .. localRealm
        if key:sub(-#suffix) == suffix then
            return key:sub(1, -#suffix - 1), localRealm
        end
    end
    return key, nil
end

-- WoW Forever may report a character as "First Second" on guild rosters and
-- "First-Second" in unit APIs. Normalize only the CHARACTER portion of a
-- realm-qualified key; never merge characters from different known realms.
function ns.NormalizePlayerKey(key, realmHint)
    key = ns.SafeString(key)
    if not key then return nil end
    local name, realm = SplitKnownRealm(key, realmHint)
    if not name or not realm then return nil end
    name = name:match("^%s*(.-)%s*$"):gsub("%s+", "-")
    if name == "" then return nil end
    return name .. "-" .. realm, name, realm
end

local function ReadableCharacterName(name)
    -- Store normalized keys separately from their display spelling.
    return name:gsub("%-", " "):gsub("%s+", " ")
end

function ns.IsLegacyPlayerRealm(value)
    value = ns.SafeString(value)
    if not value then return false end
    if value:upper():gsub("%s+", ""):match("^CAMWOW[%w]+$") then return true end
    local ok, realm = pcall(GetNormalizedRealmName)
    return ok and ns.SafeString(realm) == value
end

function ns.NormalizeForeverPlayerName(name, surname)
    name = ns.SafeString(name)
    if not name or name == UNKNOWNOBJECT or name:match("^guid:") or not ns.IsAccessibleValue(surname) then return end
    name = SplitKnownRealm(name)
    local canonical = name:match("^%s*(.-)%s*$"):gsub("%s+", "-")
    surname = ns.SafeString(surname)
    local first, last = canonical:match("^([^%-]+)%-([^%-]+)$")
    if surname then
        if surname:find("[%s%-]") or surname == UNKNOWNOBJECT then return end
        if last then
            if last:lower() ~= surname:lower() then return end
        elseif canonical ~= "" and not canonical:find("-", 1, true) then
            first, last = canonical, surname
        end
    end
    if first and last then return first .. "-" .. last, first .. " " .. last, last end
end

function ns.PlayerKeyFromName(name, surname)
    name = ns.SafeString(name)
    if not name or name == UNKNOWNOBJECT or not ns.IsAccessibleValue(surname) then return end
    if ns.IsLegacyPlayerRealm(surname) then
        return ns.NormalizePlayerKey(name .. "-" .. surname, surname)
    end
    local key, displayName = ns.NormalizeForeverPlayerName(name, surname)
    return key, displayName
end

function ns.PlayerKeyFromUnit(unit)
    local ok, name, surname = pcall(UnitFullName, unit)
    if ok then return ns.PlayerKeyFromName(name, surname) end
end

function ns.GetDisplayName(key, record)
    if type(record) == "table" and type(record.displayName) == "string" and record.displayName ~= "" then
        return ReadableCharacterName(record.displayName)
    end
    local name = SplitKnownRealm(key, type(record) == "table" and record.realm or nil)
    return ReadableCharacterName(name or tostring(key))
end

local MergeInto

ns.MaxPlayerEncounters = 100
local encounterSession, encounterSequence
local ENCOUNTER_COOLDOWN = 24 * 60 * 60

function ns.IsPlayerEncounterKind(kind)
    return kind == "sighting" or (kind ~= "guild" and ns.IsPlayerCategory(kind))
end

function ns.PlayerEncounterHasCooldown(kind)
    return ns.IsPlayerEncounterKind(kind) and kind ~= "target" and kind ~= "party" and kind ~= "raid" and kind ~= "trade"
end

local function KeepLatest(stamps, key, stamp)
    if stamp and (not stamps[key] or stamp > stamps[key]) then stamps[key] = stamp end
end

local function EncounterTimes(record)
    if type(record.encounterLastLogged) == "table" then return record.encounterLastLogged end
    local times = {}
    for _, entry in pairs(record.encounters or {}) do
        if ns.PlayerEncounterHasCooldown(entry.kind) then KeepLatest(times, entry.kind, entry.at) end
    end
    return times
end

function ns.RecordPlayerEncounter(record, kind, timestamp, zone)
    if not record or not ns.IsPlayerEncounterKind(kind) then return end
    zone = ns.SafeString(zone)
    local isSighting = kind == "sighting" or (kind == "manual" and zone ~= nil)
    local memory = CharacterMemory(record, true)
    if isSighting then
        KeepLatest(record, "lastSightingAt", timestamp)
        if memory then KeepLatest(memory, "lastSightingAt", timestamp) end
    end
    if kind == "target" then
        if ns.RefreshPlayerEncounterLog then ns.RefreshPlayerEncounterLog(record, kind) end
        return
    end
    local accountTimes = EncounterTimes(record)
    record.encounterLastLogged = accountTimes
    local times = accountTimes
    if memory then
        memory.encounterLastLogged = memory.encounterLastLogged or {}
        times = memory.encounterLastLogged
    end
    if ns.PlayerEncounterHasCooldown(kind) then
        if times[kind] and timestamp - times[kind] < ENCOUNTER_COOLDOWN then
            if isSighting and ns.RefreshPlayerEncounterLog then ns.RefreshPlayerEncounterLog(record, kind) end
            return
        end
        times[kind] = timestamp
        KeepLatest(accountTimes, kind, timestamp)
    end
    if not encounterSession then
        encounterSession = ("%d:%09d"):format(time(), math.random(0, 999999999))
        encounterSequence = 0
    end
    encounterSequence = encounterSequence + 1
    local encounters = type(record.encounters) == "table" and record.encounters or {}
    record.encounters = encounters
    local id = ("%s:%09d"):format(encounterSession, encounterSequence)
    encounters[id] = {kind = kind, at = timestamp, zone = zone,
        character = ns.CurrentMemoryCharacter(), characterName = memory and memory.name}
    local oldestID, oldest, count = nil, nil, 0
    for eventID, entry in pairs(encounters) do
        count = count + 1
        if not oldest or entry.at < oldest.at or (entry.at == oldest.at and eventID < oldestID) then
            oldestID, oldest = eventID, entry
        end
    end
    if count > ns.MaxPlayerEncounters then encounters[oldestID] = nil end
    if ns.RefreshPlayerEncounterLog then ns.RefreshPlayerEncounterLog(record, kind) end
    return id
end

-- Store the local player's locations, without claiming distant party members
-- were physically present. Keep an instance separately from travel zones.
function ns.UpdateGroupEncounterLocation(record, id, zone, instance)
    local entry = record.encounters and record.encounters[id]
    if not entry then return end
    zone, instance = ns.SafeString(zone), ns.SafeString(instance)
    local changed
    if zone then
        entry.zone = entry.zone or zone
        entry.locations = entry.locations or {}
        local found
        for _, location in ipairs(entry.locations) do if location == zone then found = true end end
        if not found and #entry.locations < 8 then
            entry.locations[#entry.locations + 1] = zone
            changed = true
        end
    end
    if instance and entry.instance ~= instance then entry.instance, changed = instance, true end
    if changed and ns.RefreshPlayerEncounterLog then ns.RefreshPlayerEncounterLog(record, entry.kind) end
end

local function MergeCharacterMemory(destination, source)
    if type(source.characterMemory) ~= "table" then return end
    destination.characterMemory = destination.characterMemory or {}
    for guid, incoming in pairs(source.characterMemory) do
        local memory = destination.characterMemory[guid]
        if not memory then destination.characterMemory[guid] = incoming
        else
            memory.name = memory.name or incoming.name
            memory.firstSeen = memory.firstSeen or {}
            memory.lastSeen = memory.lastSeen or {}
            memory.encounterLastLogged = memory.encounterLastLogged or {}
            for category, stamp in pairs(incoming.firstSeen or {}) do
                if not memory.firstSeen[category] or stamp < memory.firstSeen[category] then memory.firstSeen[category] = stamp end
            end
            for category, stamp in pairs(incoming.lastSeen or {}) do KeepLatest(memory.lastSeen, category, stamp) end
            for kind, stamp in pairs(incoming.encounterLastLogged or {}) do KeepLatest(memory.encounterLastLogged, kind, stamp) end
            KeepLatest(memory, "lastSightingAt", incoming.lastSightingAt)
        end
    end
end

local function MergeEncounters(destination, source)
    KeepLatest(destination, "lastSightingAt", source.lastSightingAt)
    if source.encounterLastLogged or source.encounters then
        local times = EncounterTimes(destination)
        for kind, stamp in pairs(EncounterTimes(source)) do KeepLatest(times, kind, stamp) end
        destination.encounterLastLogged = times
    end
    if type(source.encounters) ~= "table" then return end
    local entries = type(destination.encounters) == "table" and destination.encounters or {}
    local ids = {}
    for id, entry in pairs(source.encounters) do
        local existing = entries[id]
        if not existing then entries[id] = entry
        elseif existing.kind == entry.kind and existing.at == entry.at then
            existing.zone = existing.zone or entry.zone
            existing.character = existing.character or entry.character
            existing.characterName = existing.characterName or entry.characterName
            existing.instance = existing.instance or entry.instance
            if entry.locations then
                existing.locations = existing.locations or {}
                local seen = {}
                for _, location in ipairs(existing.locations) do seen[location] = true end
                for _, location in ipairs(entry.locations) do
                    if not seen[location] and #existing.locations < 8 then
                        existing.locations[#existing.locations + 1] = location
                        seen[location] = true
                    end
                end
            end
        end
    end
    for id in pairs(entries) do ids[#ids + 1] = id end
    if #ids > ns.MaxPlayerEncounters then
        table.sort(ids, function(a, b)
            if entries[a].at ~= entries[b].at then return entries[a].at < entries[b].at end
            return a < b
        end)
        for index = 1, #ids - ns.MaxPlayerEncounters do entries[ids[index]] = nil end
    end
    destination.encounters = entries
end

local function ClearEncounterKind(record, kind, undo, resetCooldown)
    local times = EncounterTimes(record)
    if resetCooldown and times[kind] then
        if undo then undo.encounterLastLogged = {[kind] = times[kind]} end
        times[kind] = nil
    end
    record.encounterLastLogged = next(times) and times or nil
    for _, memory in pairs(record.characterMemory or {}) do
        if memory.firstSeen then memory.firstSeen[kind] = nil end
        if memory.lastSeen then memory.lastSeen[kind] = nil end
        if resetCooldown and memory.encounterLastLogged then memory.encounterLastLogged[kind] = nil end
    end
    if type(record.encounters) ~= "table" then return end
    for id, entry in pairs(record.encounters) do
        if entry.kind == kind then
            if undo then
                undo.encounters = undo.encounters or {}
                undo.encounters[id] = entry
            end
            record.encounters[id] = nil
        end
    end
    if not next(record.encounters) then record.encounters = nil end
end

-- False marks an alias claimed by more than one distinct GUID.
local function ClaimAlias(claims, alias, guid)
    if not alias or not guid then return end
    local existing = claims[alias]
    if existing == nil then claims[alias] = guid
    elseif existing ~= guid then claims[alias] = false end
end

local function CollectAliasClaims(claims, players)
    for key, record in pairs(players) do
        local guid = type(record) == "table" and ns.SafePlayerGUID(record.guid)
        if guid then
            local alias, preferred = ns.PlayerIdentityAliases(key, record)
            ClaimAlias(claims, alias or key, guid)
            ClaimAlias(claims, preferred, guid)
        end
    end
end

local function HasConflictingAliasClaims(claims, key, record, guid)
    local alias, preferred = ns.PlayerIdentityAliases(key, record)
    local storedClaim, preferredClaim = claims[alias or key], claims[preferred]
    local expected = guid or storedClaim or preferredClaim
    return storedClaim == false or preferredClaim == false
        or (storedClaim ~= nil and storedClaim ~= expected)
        or (preferredClaim ~= nil and preferredClaim ~= expected)
end

function ns.MigratePlayerRecords()
    local changed = 0
    local legacyGuildKey = GuildKey(KnownPlayersDB.guildRosterClubID) or "legacy"
    for key, record in pairs(KnownPlayersDB.players) do
        if type(record) == "table" then
            local name, realm = SplitKnownRealm(key)
            if not record.displayName and name then
                record.displayName = name
                changed = changed + 1
            end
            if not record.surname and not record.realm and realm then record.realm = realm end
            if type(record.categories) ~= "table" then record.categories = {} end
            if type(record.categoryLastSeen) ~= "table" then record.categoryLastSeen = {} end
            if type(record.categoryFirstSeen) ~= "table" then record.categoryFirstSeen = {} end
            -- Previous versions stored a single lastSeen value.
            for category, enabled in pairs(record.categories) do
                if enabled and type(record.categoryLastSeen[category]) ~= "number" then
                    record.categoryLastSeen[category] = record.lastSeen
                end
                if enabled and type(record.categoryFirstSeen[category]) ~= "number" then
                    -- Historical first encounter dates were not stored. Use the
                    -- oldest timestamp we still have for this category.
                    record.categoryFirstSeen[category] = record.categoryLastSeen[category] or record.lastSeen
                end
            end
            if record.categories.guild then
                local memberships = type(record.guildMemberships) == "table" and record.guildMemberships or {}
                memberships[legacyGuildKey] = memberships[legacyGuildKey] or {
                    firstSeen = record.categoryFirstSeen.guild, lastSeen = record.categoryLastSeen.guild,
                }
                record.guildMemberships = memberships
                record.categories.guild, record.categoryFirstSeen.guild, record.categoryLastSeen.guild = nil, nil, nil
                changed = changed + 1
            end
        end
    end
    KnownPlayersDB.guildRosterClubID = nil
    -- Merge legacy space/hyphen variants on the SAME realm. A GUID conflict
    -- blocks the merge, even when the displayed names look identical.
    -- Choose an already-canonical key first, so roster refreshes and direct
    -- encounters continue writing to that one SavedVariables entry.
    local entries, claims = {}, {}
    CollectAliasClaims(claims, KnownPlayersDB.players)
    for key, record in pairs(KnownPlayersDB.players) do
        if type(record) == "table" and not record.surname then
            local canonical, _, realm = ns.NormalizePlayerKey(key, record.realm)
            if canonical and realm then
                entries[#entries + 1] = {key = key, canonical = canonical,
                    group = canonical:lower(), record = record}
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        if (a.key == a.canonical) ~= (b.key == b.canonical) then
            return a.key == a.canonical
        end
        return a.key < b.key
    end)
    local leaders = {}
    for _, entry in ipairs(entries) do
        local record = KnownPlayersDB.players[entry.key]
        if record == entry.record and (ns.SafePlayerGUID(record.guid)
            or not HasConflictingAliasClaims(claims, entry.key, record)) then
            local leaderKey = leaders[entry.group]
            local leader = leaderKey and KnownPlayersDB.players[leaderKey]
            local oldGUID = ns.SafePlayerGUID(record.guid)
            local leaderGUID = leader and ns.SafePlayerGUID(leader.guid)
            if leader and (not oldGUID or not leaderGUID or oldGUID == leaderGUID) then
                if record ~= leader then
                    MergeInto(leader, record)
                    KnownPlayersDB.players[entry.key] = nil
                    changed = changed + 1
                end
            elseif not leader then
                -- Re-key to the familiar hyphenated spelling when unoccupied.
                local destination = entry.canonical
                if destination ~= entry.key and KnownPlayersDB.players[destination] == nil then
                    KnownPlayersDB.players[destination] = record
                    KnownPlayersDB.players[entry.key] = nil
                    changed = changed + 1
                    entry.key = destination
                end
                leaders[entry.group] = entry.key
            end
            -- A conflicting-GUID record remains separate and untouched.
        end
    end
    for _, record in pairs(KnownPlayersDB.players) do
        if ns.PreserveLegacyInspectDetails(record) then changed = changed + 1 end
    end
    if ns.InvalidateIdentityIndex then ns.InvalidateIdentityIndex() end
    return changed
end

function ns.MergePlayerAppearance(destination, source)
    if not destination.class or destination.class == source.class then
        destination.classToken = destination.classToken or source.classToken
    end
    if not destination.race or destination.race == source.race then
        destination.raceAtlas = destination.raceAtlas or source.raceAtlas
    end
    destination.class = ns.SafeString(destination.class) or ns.SafeString(source.class)
    destination.race = ns.SafeString(destination.race) or ns.SafeString(source.race)
end

MergeInto = function(destination, source, keepDestinationDetails)
    MergeEncounters(destination, source)
    MergeCharacterMemory(destination, source)
    destination.categories = type(destination.categories) == "table" and destination.categories or {}
    if type(source.categories) == "table" then
        for category, enabled in pairs(source.categories) do
            if enabled then destination.categories[category] = true end
        end
    end
    if type(source.lastSeen) == "number"
        and (type(destination.lastSeen) ~= "number" or source.lastSeen > destination.lastSeen) then
        destination.lastSeen = source.lastSeen
    end
    destination.categoryFirstSeen = destination.categoryFirstSeen or {}
    if type(source.categoryFirstSeen) == "table" then
        for category, stamp in pairs(source.categoryFirstSeen) do
            if type(stamp) == "number" and
                (type(destination.categoryFirstSeen[category]) ~= "number"
                    or stamp < destination.categoryFirstSeen[category]) then
                destination.categoryFirstSeen[category] = stamp
            end
        end
    end
    destination.categoryLastSeen = destination.categoryLastSeen or {}
    if type(source.categoryLastSeen) == "table" then
        for category, stamp in pairs(source.categoryLastSeen) do
            if type(stamp) == "number" and
                (type(destination.categoryLastSeen[category]) ~= "number"
                    or stamp > destination.categoryLastSeen[category]) then
                destination.categoryLastSeen[category] = stamp
            end
        end
    end
    destination.guid = destination.guid or source.guid
    if not destination.surname then
        if source.surname then
            destination.displayName, destination.surname = source.displayName, source.surname
        else
            destination.realm = destination.realm or source.realm
            destination.displayName = destination.displayName or source.displayName
        end
    end
    if type(source.guildMemberships) == "table" then
        destination.guildMemberships = destination.guildMemberships or {}
        for clubID, incoming in pairs(source.guildMemberships) do
            local existing = destination.guildMemberships[clubID]
            if not existing then
                destination.guildMemberships[clubID] = incoming
            else
                if incoming.firstSeen and (not existing.firstSeen or incoming.firstSeen < existing.firstSeen) then
                    existing.firstSeen = incoming.firstSeen
                end
                if incoming.lastSeen and (not existing.lastSeen or incoming.lastSeen > existing.lastSeen) then
                    existing.lastSeen = incoming.lastSeen
                end
            end
        end
    end
    destination.preservedGuildDetails = destination.preservedGuildDetails or source.preservedGuildDetails
    ns.MergePlayerAppearance(destination, source)
    if keepDestinationDetails then return end
    destination.favorite = (destination.favorite or source.favorite) and true or nil
    local originalNote = ns.SafeString(destination.note)
    local sourceNote = ns.SafeString(source.note)
    if sourceNote and originalNote and sourceNote ~= originalNote then
        destination.note = originalNote .. "\n\n" .. sourceNote
    else
        destination.note = originalNote or sourceNote
    end
    local tags = ns.SafeString(source.tags)
    if tags then destination.tags = NormalizeTags((ns.SafeString(destination.tags) or "") .. "," .. tags) end
end

-- Merge into a staged store with the same identity rules as live tracking.
function ns.MergeBackupPlayers(staged, incoming)
    local index = ns.CreatePlayerIdentityIndex(staged)
    local keys, claims = {}, {}
    CollectAliasClaims(claims, staged)
    CollectAliasClaims(claims, incoming)
    for key in pairs(incoming) do keys[#keys + 1] = key end
    table.sort(keys)
    local conflicts = 0
    for _, key in ipairs(keys) do
        local record = incoming[key]
        local name = record.surname and record.displayName
            or record.displayName and record.realm and (record.displayName .. "-" .. record.realm) or key
        local guid = ns.SafePlayerGUID(record.guid)
        local conflictingClaim = HasConflictingAliasClaims(claims, key, record)
        local destination = index:FindKeyByGUID(guid)
        local ambiguous
        if not destination and (guid or not conflictingClaim) then
            destination, ambiguous = index:FindKeyByName(name, guid, not record.surname and record.realm or nil)
            if guid and destination then
                local saved = staged[destination]
                if not ns.SafePlayerGUID(saved.guid)
                    and (conflictingClaim or HasConflictingAliasClaims(claims, destination, saved, guid)) then
                    destination = nil
                end
            end
        end
        if not guid and (conflictingClaim or ambiguous) then
            conflicts = conflicts + 1
        elseif destination then
            local current = staged[destination]
            local note = ns.SafeString(current.note)
            MergeInto(current, record)
            if note then current.note = note end
            index:Update(destination, current)
        else
            local newKey = staged[key] and guid and ("guid:" .. guid) or key
            if staged[newKey] then
                conflicts = conflicts + 1
            else
                staged[newKey] = record
                index:Update(newKey, record)
            end
        end
    end
    return conflicts
end

function ns.SetPlayerClass(record, class, token)
    class, token = ns.SafeString(class), ns.SafeString(token)
    if class and class ~= record.class then
        record.class = class
        record.classToken = nil
    end
    if token then record.classToken = token:lower():gsub("%s+", "") end
end

function ns.SetPlayerRace(record, race, token, sex)
    race, token = ns.SafeString(race), ns.SafeString(token)
    if race and race ~= record.race then
        record.race = race
        record.raceAtlas = nil
    end
    if not token or not ns.IsAccessibleValue(sex) then return end
    local variant = sex == 2 and "male" or sex == 3 and "female"
    if not variant then return end
    token = token:lower():gsub("%s+", "")
    if token == "scourge" then token = "undead" end
    record.raceAtlas = "raceicon128-" .. token .. "-" .. variant
end

function ns.RefreshPlayerAppearance(record, unit)
    if unit then
        local raceOK, race, raceToken = pcall(UnitRace, unit)
        local classOK, class, classToken = pcall(UnitClass, unit)
        local sexOK, sex = pcall(UnitSex, unit)
        if raceOK then ns.SetPlayerRace(record, race, raceToken, sexOK and sex) end
        if classOK then ns.SetPlayerClass(record, class, classToken) end
    end

    -- Cached GUID data can fill gaps for whispers and older saved records.
    if record.race and record.raceAtlas and record.class and record.classToken then return end
    local guid = ns.SafePlayerGUID(record.guid)
    if not guid then return end
    local ok, class, classToken, race, raceToken, sex = pcall(GetPlayerInfoByGUID, guid)
    if not ok then return end
    if not record.class or record.class == ns.SafeString(class) then
        ns.SetPlayerClass(record, class, record.classToken or classToken)
    end
    if not record.race or (not record.raceAtlas and record.race == ns.SafeString(race)) then
        ns.SetPlayerRace(record, race, raceToken, sex)
    end
end

local function CanClaimPlayer(key, record, guid)
    local existing = ns.SafePlayerGUID(record.guid)
    if existing then return existing == guid end
    return not guid or not ns.HasConflictingPlayerGUID(key, record, guid)
end

local function MarkPlayerCategory(record, category, timestamp)
    if type(record.categoryLastSeen) ~= "table" then record.categoryLastSeen = {} end
    if type(record.categoryFirstSeen) ~= "table" then record.categoryFirstSeen = {} end
    if not record.categories[category] then
        record.categoryFirstSeen[category] = timestamp
    elseif type(record.categoryFirstSeen[category]) ~= "number" then
        record.categoryFirstSeen[category] = record.categoryLastSeen[category] or timestamp
    end
    record.categories[category] = true
    record.categoryLastSeen[category] = timestamp
    if not ns.IsSharedPlayerCategory(category) then
        local memory = CharacterMemory(record, true)
        if memory then
            memory.firstSeen[category] = memory.firstSeen[category] or timestamp
            memory.lastSeen[category] = timestamp
        end
    end
end

function ns.PreserveLegacyInspectDetails(record)
    if not (record.categories and record.categories.inspect) or ns.HasStoredPlayerCategory(record)
        or not HasPersonalDetails(record) then return false end
    -- Retire the old flag once so removing or expiring Manual will not bring it back.
    -- Keep the original encounter times in the saved record.
    record.categories.inspect = nil
    MarkPlayerCategory(record, "manual", time())
    return true
end

-- Optional GUID lets another interaction recognize a character whose name
-- spelling / realm format differs. Identical names without a GUID are not
-- proof that two records belong to the same player.
function ns.RememberPlayer(name, category, seenAt, guid, realmHint, unit)
    name = ns.SafeString(name)
    if not name then return nil end
    local normalized, displayName, realm = ns.NormalizePlayerKey(name, realmHint)
    local surname
    if not normalized then normalized, displayName, surname = ns.NormalizeForeverPlayerName(name) end
    if normalized then name = normalized end
    if not displayName then displayName, realm = SplitKnownRealm(name, realmHint) end
    if not ValidGUID(guid) then guid = nil end
    local players = KnownPlayersDB.players

    if category == "guild" and not activeGuild then return nil end
    local matchedKey = guid and ns.FindDirectKeyByGUID and ns.FindDirectKeyByGUID(guid) or nil
    if not matchedKey and ns.FindDirectKeyByName then
        local ambiguous
        matchedKey, ambiguous = ns.FindDirectKeyByName(name, guid, realm)
        if ambiguous and not guid then return nil end
    end

    local record = matchedKey and players[matchedKey] or nil
    local exact = players[name]
    local canClaimExact = type(exact) == "table" and CanClaimPlayer(name, exact, guid)
    if guid and record then
        local canClaimMatch = record == exact and canClaimExact
            or record ~= exact and CanClaimPlayer(matchedKey, record, guid)
        if not canClaimMatch then record, matchedKey = nil, nil end
    end
    local merged
    if record and type(exact) == "table" and exact ~= record then
        if canClaimExact then
            MergeInto(record, exact)
            players[name] = nil
            merged = true
        end
    elseif not record and type(exact) == "table" then
        if not guid or canClaimExact then
            record = exact
            matchedKey = name
        end
    end

    local created = not record
    if created then
        -- Different GUID for an already-occupied key: never overwrite it.
        local key = name
        if players[key] ~= nil and guid then key = "guid:" .. guid end
        record = { categories = {} }
        players[key] = record
        matchedKey = key
    end
    if type(record.categories) ~= "table" then record.categories = {} end
    local timestamp = seenAt or time()
    local addedCategory = not ns.PlayerHasCategory(record, category)
    local memory = CharacterMemory(record)
    local addedCharacterCategory = not ns.IsSharedPlayerCategory(category)
        and (not memory or not (memory.lastSeen and memory.lastSeen[category]))
    if category == "guild" then
        record.guildMemberships = record.guildMemberships or {}
        local memberships = record.guildMemberships
        local membership = GuildMembership(record) or memberships.legacy or {}
        if type(membership.firstSeen) ~= "number" then membership.firstSeen = timestamp end
        membership.lastSeen = timestamp
        memberships[activeGuild], memberships.legacy = membership, nil
    elseif type(category) == "string" and category ~= "" then
        MarkPlayerCategory(record, category, timestamp)
    end
    record.lastSeen = timestamp
    local newGUID = guid or record.guid
    local newName = (surname or not record.surname) and displayName and displayName ~= ""
        and displayName or record.displayName
    local newRealm = not record.surname and realm or record.realm
    local newSurname = surname or record.surname
    local changedIdentity = created or newGUID ~= record.guid or newName ~= record.displayName
        or newRealm ~= record.realm or newSurname ~= record.surname
    record.guid, record.displayName, record.realm, record.surname = newGUID, newName, newRealm, newSurname
    ns.RefreshPlayerAppearance(record, unit)
    if merged then ns.InvalidateIdentityIndex()
    elseif changedIdentity then ns.UpdateIdentityIndex(matchedKey, record)
    elseif (addedCategory or addedCharacterCategory) and ns.InvalidateBattleNetIndex then ns.InvalidateBattleNetIndex() end
    if (merged or changedIdentity or addedCategory or addedCharacterCategory) and ns.PromotePendingBattleNetObservations then
        ns.PromotePendingBattleNetObservations()
    end
    if category ~= "guild" and category ~= "party" and category ~= "raid" then
        local zone = category ~= "target" and ns.GetLocalZone and ns.GetLocalZone()
        ns.RecordPlayerEncounter(record, category, timestamp, zone)
    end
    return record
end

function ns.GetPlayer(name)
    return KnownPlayersDB.players[name]
end

local function RestorePlayer(key, saved, originalRecord)
    local players = KnownPlayersDB.players
    local guid = ns.SafePlayerGUID(saved.guid)
    local match = originalRecord and players[key] == originalRecord and key
        or guid and ns.FindDirectKeyByGUID and ns.FindDirectKeyByGUID(guid)
    -- A manual Avoid mark must not move to another record by name alone.
    if not match and ns.FindDirectKeyByName and (guid or not ns.PlayerHasCategory(saved, "avoid")) then
        match = ns.FindDirectKeyByName(saved.surname and saved.displayName or key, guid)
    end
    if match then
        MergeInto(players[match], saved, players[match] == originalRecord)
    else
        if players[key] ~= nil then
            if not guid or players["guid:" .. guid] ~= nil then return false end
            key = "guid:" .. guid
        end
        players[key] = saved
    end
    if ns.InvalidateIdentityIndex then ns.InvalidateIdentityIndex() end
    if ns.PromotePendingBattleNetObservations then ns.PromotePendingBattleNetObservations() end
    return true
end

function ns.ForgetPlayer(name, undoable)
    local record = KnownPlayersDB.players[name]
    if record == nil then return false end
    if ns.ClearRecentChatMessages and type(record) == "table" then ns.ClearRecentChatMessages(record.guid) end
    KnownPlayersDB.players[name] = nil
    if ns.InvalidateIdentityIndex then ns.InvalidateIdentityIndex() end
    if ns.PruneUnlinkedBattleNetData then ns.PruneUnlinkedBattleNetData() end
    if undoable and type(record) == "table" and type(record.categories) == "table" then
        ns.OfferRemovalUndo(function() return RestorePlayer(name, record) end)
    end
    return true
end

local function PrunePlayerRecords(players, retentionByCategory, now)
    local cutoffs = {}
    for _, definition in ipairs(ns.PlayerCategories) do
        local category = definition.key
        local retention = retentionByCategory[category]
        if category ~= "guild" and type(retention) == "table" and retention.enabled then
            cutoffs[category] = now - SecondsForDuration(retention)
        end
    end
    if not next(cutoffs) then return 0 end

    local removed = 0
    for key, record in pairs(players) do
        if type(record) == "table" and type(record.categories) == "table" and not record.favorite then
            local previouslyRemoved = removed
            local categoryLastSeen = type(record.categoryLastSeen) == "table" and record.categoryLastSeen
            local categoryFirstSeen = type(record.categoryFirstSeen) == "table" and record.categoryFirstSeen
            -- Expire each character's automatic memory independently, even if
            -- another character has refreshed the aggregate category recently.
            for guid, memory in pairs(record.characterMemory or {}) do
                for category, stamp in pairs(memory.lastSeen or {}) do
                    if cutoffs[category] and stamp <= cutoffs[category] then
                        memory.lastSeen[category] = nil
                        if memory.firstSeen then memory.firstSeen[category] = nil end
                        for id, entry in pairs(record.encounters or {}) do
                            if entry.kind == category and entry.character == guid then record.encounters[id] = nil end
                        end
                        removed = removed + 1
                    end
                end
            end
            for category, present in pairs(record.categories) do
                local cutoff = cutoffs[category]
                if present and cutoff then
                    local stamp = (categoryLastSeen and categoryLastSeen[category]) or record.lastSeen
                    if type(stamp) == "number" and stamp <= cutoff then
                        record.categories[category] = nil
                        ClearEncounterKind(record, category)
                        if categoryLastSeen then categoryLastSeen[category] = nil end
                        if categoryFirstSeen then categoryFirstSeen[category] = nil end
                        removed = removed + 1
                    end
                end
            end
            if removed > previouslyRemoved and not next(record.categories)
                and not ns.HasStoredPlayerCategory(record) and not record.preservedGuildDetails then
                if HasPersonalDetails(record) then
                    MarkPlayerCategory(record, "manual", now)
                else
                    players[key] = nil
                end
            end
        end
    end
    return removed
end

function ns.TestPlayerExpiration()
    local now = time()
    local fixture = {sample = {
        categories = {party = true, trade = true},
        categoryLastSeen = {party = now - 2 * SECONDS_PER_DAY, trade = now},
    }}
    local retention = {party = {enabled = true, days = 1}, trade = {enabled = true, days = 1}}
    local first = PrunePlayerRecords(fixture, retention, now)
    local kept = first == 1 and fixture.sample and fixture.sample.categories.trade
    return kept and PrunePlayerRecords(fixture, retention, now + 2 * SECONDS_PER_DAY) == 1
        and fixture.sample == nil
end

function ns.PruneExpiredPlayers(now)
    local removed = PrunePlayerRecords(KnownPlayersDB.players, KnownPlayersSettings.categoryRetention, now or time())
    if removed > 0 then
        if ns.InvalidateIdentityIndex then ns.InvalidateIdentityIndex() end
        if ns.PruneUnlinkedBattleNetData then ns.PruneUnlinkedBattleNetData() end
    end
    return removed
end

function ns.PruneExpiredNPCs(now)
    if not KnownPlayersDB or type(KnownPlayersDB.npcs) ~= "table" then return 0 end
    local retention = KnownPlayersSettings and KnownPlayersSettings.categoryRetention
        and KnownPlayersSettings.categoryRetention.npc
    if type(retention) ~= "table" or not retention.enabled then return 0 end
    local cutoff = (now or time()) - SecondsForDuration(retention)
    local removed = 0
    for id, npc in pairs(KnownPlayersDB.npcs) do
        if type(npc) == "table" and not npc.favorite and type(npc.lastSeen) == "number"
            and npc.lastSeen <= cutoff then
            KnownPlayersDB.npcs[id] = nil
            removed = removed + 1
        end
    end
    return removed
end

function ns.CountPlayers()
    local count = 0
    for _, record in pairs(KnownPlayersDB.players) do
        if ns.HasPlayerCategory(record) then count = count + 1 end
    end
    return count
end

-- A player may belong to several tracking categories. Removing a category
-- never removes the others; an empty record is deleted altogether.
local function RemovePlayerCategory(key, category, preserveFavorites, undo)
    local record = KnownPlayersDB.players[key]
    if not ns.PlayerHasCategory(record, category) then return false end
    if category == "guild" then
        record.guildMemberships[activeGuild] = nil
        if preserveFavorites and (ns.SafeString(record.note) or ns.SafeString(record.tags)) then
            record.preservedGuildDetails = true
        end
    else
        record.categories[category] = nil
        ClearEncounterKind(record, category, undo, true)
        if type(record.categoryLastSeen) == "table" then record.categoryLastSeen[category] = nil end
        if type(record.categoryFirstSeen) == "table" then record.categoryFirstSeen[category] = nil end
    end
    local definition = ns.PlayerCategoryByKey[category]
    if definition and definition.publicChat and ns.ClearRecentChatMessages then
        ns.ClearRecentChatMessages(record.guid, category)
    end
    local preserveDetails = (category == "avoid" or category == "enemy" or category == "rival"
        or (definition and definition.publicChat)) and HasPersonalDetails(record)
    if (preserveDetails or (preserveFavorites and record.favorite)) and not ns.HasStoredPlayerCategory(record) then
        MarkPlayerCategory(record, "manual", preserveDetails and time() or record.lastSeen or time())
    end
    if not next(record.categories) and not ns.HasStoredPlayerCategory(record)
        and not HasPersonalDetails(record) and not (preserveFavorites and record.preservedGuildDetails) then
        if undo then MergeEncounters(undo, record) end
        KnownPlayersDB.players[key] = nil
    end
    return true
end

local function RefreshAfterCategoryRemoval()
    if ns.InvalidateIdentityIndex then ns.InvalidateIdentityIndex() end
    if ns.PruneUnlinkedBattleNetData then ns.PruneUnlinkedBattleNetData() end
end

function ns.RemovePlayerCategory(key, category, undoable)
    local record = KnownPlayersDB.players[key]
    local saved
    if undoable and ns.PlayerHasCategory(record, category) then
        saved = {
            displayName = record.displayName, surname = record.surname, realm = record.realm, guid = record.guid,
            race = record.race, raceAtlas = record.raceAtlas,
            class = record.class, classToken = record.classToken,
            note = record.note, tags = record.tags, favorite = record.favorite, lastSeen = record.lastSeen,
            preservedGuildDetails = record.preservedGuildDetails,
            categories = {},
        }
        if category == "guild" then
            saved.guildMemberships = {[activeGuild] = GuildMembership(record)}
        else
            saved.categories[category] = true
            saved.categoryFirstSeen = {[category] = record.categoryFirstSeen and record.categoryFirstSeen[category]}
            saved.categoryLastSeen = {[category] = record.categoryLastSeen and record.categoryLastSeen[category]}
            saved.characterMemory = {}
            for guid, memory in pairs(record.characterMemory or {}) do
                if memory.lastSeen and memory.lastSeen[category] then
                    saved.characterMemory[guid] = {name = memory.name,
                        firstSeen = {[category] = memory.firstSeen and memory.firstSeen[category]},
                        lastSeen = {[category] = memory.lastSeen[category]},
                        encounterLastLogged = {[category] = memory.encounterLastLogged and memory.encounterLastLogged[category]}}
                end
            end
        end
    end
    if not RemovePlayerCategory(key, category, nil, saved) then return false end
    RefreshAfterCategoryRemoval()
    if saved then
        ns.OfferRemovalUndo(function() return RestorePlayer(key, saved, record) end)
    end
    return true
end

function ns.SetPlayerAvoided(key, record, avoided)
    if KnownPlayersDB.players[key] ~= record or not ns.CanAccessPlayerDetails(record)
        or ns.PlayerHasCategory(record, "avoid") == avoided then return false end
    if avoided then
        local now = time()
        MarkPlayerCategory(record, "avoid", now)
        ns.RecordPlayerEncounter(record, "avoid", now)
    else
        ns.RemovePlayerCategory(key, "avoid", true)
    end
    if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
    if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows(true) end
    return true
end

function ns.ClearPlayerCategory(category, keep, preserveFavorites)
    local removed = 0
    for key in pairs(KnownPlayersDB.players) do
        if (not keep or not keep[key]) and RemovePlayerCategory(key, category, preserveFavorites) then
            removed = removed + 1
        end
    end
    if removed > 0 then RefreshAfterCategoryRemoval() end
    return removed
end

function ns.GetCategoryPlayers(category)
    local results = {}
    for key, record in pairs(KnownPlayersDB.players) do
        if ns.PlayerHasCategory(record, category) then
            results[#results + 1] = {
                key = key,
                name = ns.GetDisplayName(key, record),
                realm = record.realm or "",
                appearance = record,
                firstSeen = ns.PlayerCategoryTime(record, category, "firstSeen"),
            }
        end
    end
    return results
end
