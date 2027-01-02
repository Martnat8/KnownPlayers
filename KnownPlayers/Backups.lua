local _, ns = ...

local FORMAT = 1
local PREFIX = "KnownPlayers:"
local MAX_EXPORT_BYTES = 4 * 1024 * 1024
local MAX_PLAYERS = 25000
local MAX_NPCS = 10000
local ALL_SECTIONS = {settings = true, players = true, npcs = true}
local TRACKING_CATEGORIES = {ns.AssociatedCategory}
for _, category in ipairs(ns.PlayerCategories) do
    TRACKING_CATEGORIES[#TRACKING_CATEGORIES + 1] = category
end

local function Invalid()
    error("The backup contains invalid KnownPlayers data.", 0)
end

local function Object(value)
    if type(value) ~= "table" then Invalid() end
    return value
end

local function Text(value, limit)
    if type(value) ~= "string" or #value > limit or value:find("\0", 1, true) then Invalid() end
    return value
end

local function Name(value)
    if Text(value, 256) == "" then Invalid() end
    return value
end

local function Note(value) return Text(value, 65536) end

local function Boolean(value)
    if type(value) ~= "boolean" then Invalid() end
    return value
end

local function Number(value, maximum)
    if type(value) ~= "number" or value ~= value or value < 0 or value > maximum then Invalid() end
    return value
end

local function Stamp(value) return Number(value, 9007199254740991) end

local function Guid(value)
    if not ns.SafePlayerGUID(Name(value)) then Invalid() end
    return value
end

local function NPCID(value)
    if not Name(value):match("^%d+$") or #value > 12 or tonumber(value) < 1 then Invalid() end
    return value
end

local function Fields(value, fields)
    Object(value)
    local copy = {}
    for key, check in pairs(fields) do
        if value[key] ~= nil then copy[key] = check(value[key]) end
    end
    return copy
end

local function Map(value, keyCheck, valueCheck, limit)
    Object(value)
    local count, copy = 0, {}
    for key, entry in pairs(value) do
        count = count + 1
        if limit and count > limit then Invalid() end
        copy[keyCheck(key)] = valueCheck(entry)
    end
    return copy
end

local function Flags(value) return Map(value, Name, Boolean, 64) end
local function Duration(value)
    return Fields(value, {enabled = Boolean, days = Stamp, hours = Stamp, minutes = Stamp, seconds = Stamp})
end

local function Color(value)
    Object(value)
    return {Number(value[1], 1), Number(value[2], 1), Number(value[3], 1)}
end

local function Colors(value) return Map(value, Name, Color, 64) end

local function Order(value)
    Object(value)
    local length = #value
    if length > 64 then Invalid() end
    local copy = {}
    for index = 1, length do copy[index] = Name(value[index]) end
    return copy
end

local function NameMode(value)
    if value ~= "full" and value ~= "first" then Invalid() end
    return value
end

local function HealthMode(value)
    if not ns.IsHealthBarMode(value) then Invalid() end
    return value
end

local function SummonHealthMode(value)
    if value == "default" then return value end
    return HealthMode(value)
end

local function LocationMemory(value)
    if not ns.IsLocationMemoryDuration(value) then Invalid() end
    return value
end

local function Settings(value)
    local fields = {
        categoryRetention = function(durations) return Map(durations, Name, Duration, 64) end,
        trackGroup = Flags, showMinimapButton = Boolean,
        memoryScope = function(value)
            if value ~= "account" and value ~= "character" then Invalid() end
            return value
        end,
        minimapButtonAngle = function(angle) return Number(angle, 360) end,
        showGuildLocationWorldMap = Boolean, mapLocationCategories = Flags,
        mapSightingSeconds = LocationMemory,
        knownOnlyNameplates = Boolean, filterNPCNameplates = Boolean,
        nameplatesClickable = Boolean, chatBadgesClickable = Boolean,
        friendlyNameplatesClickable = Boolean, enemyNameplatesClickable = Boolean,
        friendlyPlayerClicksOutOfCombat = Boolean, friendlyPlayerClicksInCombat = Boolean,
        friendlyNPCClicksOutOfCombat = Boolean, friendlyNPCClicksInCombat = Boolean,
        enemyClicksOutOfCombat = Boolean, enemyClicksInCombat = Boolean,
        showChatBadges = Boolean,
        chatBadgeMessageMode = function(mode)
            if not ns.IsChatBadgeMessageMode(mode) then Invalid() end
            return mode
        end,
        chatBubbleSeconds = function(seconds)
            if not ns.IsChatBubbleDuration(seconds) then Invalid() end
            return seconds
        end,
        chatBadgeSize = function(percent)
            if not ns.IsChatBadgeSize(percent) then Invalid() end
            return percent
        end,
        nameDisplayMode = NameMode, npcNameDisplayMode = NameMode,
        playerHealthBarMode = HealthMode, npcHealthBarMode = HealthMode,
        minionHealthBarMode = SummonHealthMode, totemHealthBarMode = SummonHealthMode,
        showMinionName = Boolean, showTotemName = Boolean,
        hostileCreatureNameMode = function(mode)
            if not ns.IsHostileCreatureNameMode(mode) then Invalid() end
            return mode
        end,
        hostileCreatureHealthBarMode = SummonHealthMode,
        hostileCreatureColorMode = function(mode)
            if mode ~= "default" and mode ~= "custom" then Invalid() end
            return mode
        end,
        hostileCreatureNameColor = Color,
        showGuildInNamesOnly = Boolean, showNPCTitle = Boolean, useAlternateAvoidName = Boolean,
        nameplateCategoryColors = Colors, npcNameplateCategoryColors = Colors,
        nameplateColorOrder = Order, npcNameplateColorOrder = Order, nameplatePriorityVersion = Stamp,
        npcServiceCategories = Flags, npcNameplatePaletteVersion = Stamp,
    }
    for _, category in ipairs(TRACKING_CATEGORIES) do
        if category.tracking then fields[category.tracking] = Boolean end
    end
    return Fields(value, fields)
end

local function Membership(value) return Fields(value, {firstSeen = Stamp, lastSeen = Stamp}) end

local function LocalNote(value)
    if type(value) ~= "string" then Invalid() end
    return value
end

local function Player(value, localBackup)
    local mapLimit = not localBackup and 64 or nil
    local membershipLimit = not localBackup and 200 or nil
    local note = localBackup and LocalNote or Note
    local function TimeMap(value) return Map(value, Name, Stamp, mapLimit) end
    local function Encounters(value)
        return Map(value, Name, function(entry)
            local copy = Fields(entry, {kind = Name, at = Stamp, zone = Name,
                character = Guid, characterName = Name, instance = Name,
                locations = function(locations)
                    local copy = Order(locations)
                    if #copy > 8 then Invalid() end
                    return copy
                end})
            if not copy.at or not ns.IsPlayerEncounterKind(copy.kind) then Invalid() end
            return copy
        end, ns.MaxPlayerEncounters)
    end
    local function EncounterTimes(value)
        return Map(value, function(kind)
            -- Older builds used a cooldown for raid history.
            if not ns.PlayerEncounterHasCooldown(Name(kind)) and kind ~= "raid" then Invalid() end
            return kind
        end, Stamp, 64)
    end
    local function CharacterMemory(value)
        return Map(value, Guid, function(memory)
            local copy = Fields(memory, {name = Name, firstSeen = TimeMap, lastSeen = TimeMap,
                lastSightingAt = Stamp, encounterLastLogged = EncounterTimes})
            copy.firstSeen = copy.firstSeen or {}
            copy.lastSeen = copy.lastSeen or {}
            return copy
        end, not localBackup and 128 or nil)
    end
    local player = Fields(value, {
        displayName = Name, surname = Name, realm = Name, guid = Guid, class = Name, classToken = Name,
        race = Name, raceAtlas = Name, note = note, tags = note, favorite = Boolean,
        categories = function(categories) return Map(categories, Name, Boolean, mapLimit) end,
        lastSeen = Stamp, categoryFirstSeen = TimeMap, categoryLastSeen = TimeMap,
        encounters = Encounters, encounterLastLogged = EncounterTimes, lastSightingAt = Stamp,
        characterMemory = CharacterMemory,
        guildMemberships = function(memberships) return Map(memberships, Name, Membership, membershipLimit) end,
        preservedGuildDetails = Boolean,
    })
    player.categories = player.categories or {}
    if player.categories.guild then Invalid() end
    return player
end

local function NPCLocation(value)
    local copy = Fields(value, {zone = Name, subzone = Name})
    if copy.zone or copy.subzone then return copy end
end

local function NPC(value)
    return Fields(value, {
        name = Name, firstSeen = Stamp, lastSeen = Stamp, favorite = Boolean,
        title = Name, location = NPCLocation,
    })
end

local function Override(value)
    local copy = Fields(value, {name = Name, firstSeen = Stamp, mode = Name})
    if copy.mode ~= "show" and copy.mode ~= "hide" then Invalid() end
    return copy
end

local function BattleNet(value)
    return Map(value, Name, function(group)
        return Map(group, Name, function(entry)
            return Fields(entry, {
                name = Name, realm = Name, guid = Guid, class = Name, classToken = Name,
                race = Name, raceAtlas = Name, firstObserved = Stamp, lastObserved = Stamp,
            })
        end)
    end)
end

local function Validate(snapshot, localBackup, selection)
    Object(snapshot)
    if snapshot.version ~= FORMAT then error("This backup format is unsupported.", 0) end
    local sections = Object(snapshot.sections)
    local copy = {version = FORMAT, created = Stamp(snapshot.created), sections = {}}
    if sections.settings ~= nil and (not selection or selection.settings) then
        copy.sections.settings = Settings(sections.settings)
    end
    if sections.players ~= nil and (not selection or selection.players) then
        local data = Object(sections.players)
        local limit = not localBackup and MAX_PLAYERS or nil
        copy.sections.players = {records = Map(data.records, Name, function(record)
            return Player(record, localBackup)
        end, limit)}
        if localBackup and data.bnet ~= nil then copy.sections.players.bnet = BattleNet(data.bnet) end
    end
    if sections.npcs ~= nil and (not selection or selection.npcs) then
        local data = Object(sections.npcs)
        local limit = not localBackup and MAX_NPCS or nil
        copy.sections.npcs = {
            records = Map(data.records, NPCID, NPC, limit),
            overrides = Map(data.overrides, NPCID, Override, limit),
        }
    end
    if not selection and not next(copy.sections) then error("Select at least one section to back up.", 0) end
    return copy
end

local function Capture(selection, localBackup)
    local sections = {}
    if selection.settings then sections.settings = KnownPlayersSettings end
    if selection.players then
        sections.players = {records = KnownPlayersDB.players, bnet = localBackup and KnownPlayersDB.bnetCharacters or nil}
    end
    if selection.npcs then
        sections.npcs = {records = KnownPlayersDB.npcs, overrides = KnownPlayersDB.npcOverrides}
    end
    return Validate({version = FORMAT, created = time(), sections = sections}, localBackup)
end

function ns.CreateRestorePoint(kind, reason, selection)
    local ok, snapshot = pcall(Capture, selection or ALL_SECTIONS, true)
    if not ok then return nil, snapshot end
    local points = KnownPlayersDB.restorePoints
    if type(points) ~= "table" then points = {}; KnownPlayersDB.restorePoints = points end
    snapshot.reason = reason
    points[kind] = snapshot
    return snapshot
end

function ns.GetRestorePoint(kind)
    local points = KnownPlayersDB.restorePoints
    local snapshot = type(points) == "table" and points[kind]
    if type(snapshot) ~= "table" or snapshot.version ~= FORMAT or type(snapshot.sections) ~= "table" then return nil end
    return snapshot
end

function ns.DeleteRestorePoint(kind, expected)
    local point = ns.GetRestorePoint(kind)
    if not point or point ~= expected then return false end
    KnownPlayersDB.restorePoints[kind] = nil
    return true
end

function ns.BackupBeforeChange(reason, selection)
    local point, message = ns.CreateRestorePoint("automatic", reason, selection)
    if not point then print("|cff33ff99KnownPlayers:|r Could not create a restore point. " .. message) end
    return point ~= nil
end

local function ConvertedPlayerName(key, record)
    local name, oldRealm = record.displayName, ns.SafeString(record.realm)
    if not oldRealm or ns.IsLegacyPlayerRealm(oldRealm) then
        local canonical, displayName, surname = ns.NormalizeForeverPlayerName(name, record.surname)
        if canonical then return displayName, surname end
        local storageKey, storedName, storedSurname = ns.NormalizeForeverPlayerName(key, record.surname)
        local first = storageKey and storageKey:match("^([^%-]+)%-")
        name = ns.SafeString(name)
        if first and (not name or first:lower() == name:lower()) then return storedName, storedSurname end
        return
    end

    -- An old realm value is usable as a surname if the saved full name
    -- or the storage key independently supplies the same two parts.
    local candidate, displayName, surname = ns.NormalizeForeverPlayerName(name, record.surname or oldRealm)
    if not candidate or surname:lower() ~= oldRealm:lower() then return end
    local nameKey = ns.NormalizeForeverPlayerName(name)
    local storageKey = ns.NormalizeForeverPlayerName(key)
    candidate = candidate:lower()
    if (nameKey and nameKey:lower() == candidate) or (storageKey and storageKey:lower() == candidate) then
        return displayName, surname
    end
end

function ns.ConvertPlayerNames()
    local changes, skipped = {}, 0
    for key, record in pairs(KnownPlayersDB.players) do
        if type(record) == "table" and (not record.surname or record.realm) then
            local name, surname = ConvertedPlayerName(key, record)
            if name then
                changes[#changes + 1] = {record = record, name = name, surname = surname}
            else
                skipped = skipped + 1
            end
        end
    end
    if #changes == 0 then return 0, skipped end

    local point, message = ns.CreateRestorePoint("automatic", "Before converting player names", {players = true})
    if not point then return nil, "Could not create a restore point. " .. message end
    for _, change in ipairs(changes) do
        local record = change.record
        record.displayName, record.surname, record.realm = change.name, change.surname, nil
    end
    ns.InvalidateIdentityIndex()
    return #changes, skipped
end

function ns.CanTransferBackups()
    local codec = C_EncodingUtil
    return codec and type(codec.SerializeCBOR) == "function" and type(codec.DeserializeCBOR) == "function"
        and type(codec.EncodeBase64) == "function" and type(codec.DecodeBase64) == "function"
end

function ns.ExportBackup(selection)
    if not ns.CanTransferBackups() then return nil, "Export is unavailable on this WoW client." end
    local captured, snapshot = pcall(Capture, selection, false)
    if not captured then return nil, snapshot end
    local ok, encoded = pcall(function()
        return C_EncodingUtil.EncodeBase64(C_EncodingUtil.SerializeCBOR(snapshot))
    end)
    if not ok or type(encoded) ~= "string" then return nil, "Could not encode this backup." end
    local result = PREFIX .. FORMAT .. ":" .. encoded
    if #result > MAX_EXPORT_BYTES then return nil, "This export is too large. Export fewer sections at a time." end
    return result, nil, snapshot
end

function ns.ReadBackup(text)
    if not ns.CanTransferBackups() then return nil, "Import is unavailable on this WoW client." end
    if type(text) ~= "string" or #text > MAX_EXPORT_BYTES then return nil, "This import is too large." end
    local version, payload = text:gsub("%s+", ""):match("^KnownPlayers:(%d+):([A-Za-z0-9+/=]+)$")
    if not version then return nil, "Paste a complete KnownPlayers export." end
    if tonumber(version) ~= FORMAT then return nil, "This backup format is unsupported." end
    local ok, snapshot = pcall(function()
        return C_EncodingUtil.DeserializeCBOR(C_EncodingUtil.DecodeBase64(payload))
    end)
    if not ok or type(snapshot) ~= "table" then return nil, "Could not read this backup. Check that you copied all the text." end
    local valid, copy = pcall(Validate, snapshot, false)
    if not valid then return nil, copy end
    return copy
end

local function CountLabel(records, singular, plural)
    local count = 0
    for _ in pairs(records) do count = count + 1 end
    return count .. " " .. (count == 1 and singular or plural)
end

local function VisitTrackingOptions(settings, visit)
    for _, category in ipairs(TRACKING_CATEGORIES) do
        local fields = settings
        if category.group then
            fields = type(settings.trackGroup) == "table" and settings.trackGroup or nil
        end
        visit(category, fields, category.group or category.tracking)
    end
end

local function PreserveOmittedTracking(settings)
    settings.trackGroup = settings.trackGroup or {}
    VisitTrackingOptions(settings, function(category, fields, key)
        if fields[key] == nil then fields[key] = ns.CategoryTrackingEnabled(category.key) end
    end)
end

local OPTIONAL_BACKUP_PREFERENCES = {
    "useAlternateAvoidName", "showChatBadges", "chatBubbleSeconds", "chatBadgeSize", "minimapButtonAngle",
    "minionHealthBarMode", "totemHealthBarMode", "showMinionName", "showTotemName",
    "hostileCreatureNameMode", "hostileCreatureHealthBarMode", "hostileCreatureColorMode", "hostileCreatureNameColor",
    "showGuildLocationWorldMap", "mapLocationCategories", "mapSightingSeconds",
}

local function PreserveOmittedPreferences(settings)
    for _, key in ipairs(OPTIONAL_BACKUP_PREFERENCES) do
        if settings[key] == nil then settings[key] = KnownPlayersSettings[key] end
    end
    if settings.chatBadgeMessageMode == nil and settings.chatBadgesClickable == nil then
        settings.chatBadgeMessageMode = KnownPlayersSettings.chatBadgeMessageMode
    end
    if settings.nameplatesClickable == nil then
        if settings.friendlyNameplatesClickable == nil then
            for _, key in ipairs({"friendlyPlayerClicksOutOfCombat", "friendlyPlayerClicksInCombat",
                "friendlyNPCClicksOutOfCombat", "friendlyNPCClicksInCombat"}) do
                if settings[key] == nil then settings[key] = KnownPlayersSettings[key] end
            end
        end
        if settings.enemyNameplatesClickable == nil then
            for _, key in ipairs({"enemyClicksOutOfCombat", "enemyClicksInCombat"}) do
                if settings[key] == nil then settings[key] = KnownPlayersSettings[key] end
            end
        end
    end
    settings.categoryRetention = settings.categoryRetention or {}
    if settings.categoryRetention.enemy == nil then settings.categoryRetention.enemy = KnownPlayersSettings.categoryRetention.enemy end
end

local function DescribeTrackingChanges(settings)
    local enabled, disabled = {}, {}
    VisitTrackingOptions(settings, function(category, fields, key)
        local value = fields and fields[key]
        if type(value) == "boolean" and value ~= ns.CategoryTrackingEnabled(category.key) then
            local changes = value and enabled or disabled
            changes[#changes + 1] = ns.GetPlayerCategoryLabel(category.key)
        end
    end)
    local lines = {}
    if #enabled > 0 then lines[#lines + 1] = "Enable: " .. table.concat(enabled, ", ") end
    if #disabled > 0 then lines[#lines + 1] = "Disable: " .. table.concat(disabled, ", ") end
    return lines
end

function ns.DescribeBackup(snapshot, selection)
    local sections, items = snapshot.sections, {}
    if selection.settings and sections.settings then items[#items + 1] = "Settings" end
    if selection.players and type(sections.players) == "table" and type(sections.players.records) == "table" then
        items[#items + 1] = CountLabel(sections.players.records, "player record", "player records")
    end
    if selection.npcs and type(sections.npcs) == "table" and type(sections.npcs.records) == "table"
        and type(sections.npcs.overrides) == "table" then
        items[#items + 1] = CountLabel(sections.npcs.records, "saved NPC", "saved NPCs")
        items[#items + 1] = CountLabel(sections.npcs.overrides, "NPC override", "NPC overrides")
    end
    local summary = table.concat(items, ", ")
    if selection.settings and type(sections.settings) == "table" then
        for _, change in ipairs(DescribeTrackingChanges(sections.settings)) do
            summary = summary .. "\n" .. change
        end
    end
    return summary
end

local function MergeNPCs(staged, incoming)
    for id, entry in pairs(incoming.records) do
        local existing = staged.records[id]
        if existing then
            existing.name = existing.name or entry.name
            existing.title = existing.title or entry.title
            existing.location = existing.location or entry.location
            if entry.firstSeen then existing.firstSeen = math.min(existing.firstSeen or entry.firstSeen, entry.firstSeen) end
            if entry.lastSeen then existing.lastSeen = math.max(existing.lastSeen or entry.lastSeen, entry.lastSeen) end
            existing.favorite = (existing.favorite or entry.favorite) and true or nil
        else
            staged.records[id] = entry
        end
    end
    for id, entry in pairs(incoming.overrides) do
        if not staged.overrides[id] then staged.overrides[id] = entry end
    end
end

local function CheckMergedCount(records, limit, label)
    local count = 0
    for _ in pairs(records) do
        count = count + 1
        if count > limit then
            error("Merging would exceed the backup limit of " .. limit .. " " .. label .. ".", 0)
        end
    end
end

local function PlanRestore(snapshot, selection, mode, localBackup)
    local sections = Validate(snapshot, localBackup, localBackup and selection or nil).sections
    local plan = {}
    for key in pairs(ALL_SECTIONS) do
        if selection[key] then
            if not sections[key] then Invalid() end
            plan[key] = sections[key]
        end
    end
    if not next(plan) then error("Select at least one section to restore.", 0) end

    local skipped = 0
    if mode == "merge" then
        local current = Capture(selection, true).sections
        if plan.players then
            skipped = ns.MergeBackupPlayers(current.players.records, plan.players.records)
            if not localBackup then
                CheckMergedCount(current.players.records, MAX_PLAYERS, "player records")
                -- A merge can also combine maps within one player record.
                current.players.records = Map(current.players.records, Name, Player, MAX_PLAYERS)
            end
            plan.players = current.players
        end
        if plan.npcs then
            MergeNPCs(current.npcs, plan.npcs)
            if not localBackup then
                CheckMergedCount(current.npcs.records, MAX_NPCS, "saved NPCs")
                CheckMergedCount(current.npcs.overrides, MAX_NPCS, "NPC overrides")
            end
            plan.npcs = current.npcs
        end
    end
    if plan.players then
        for _, record in pairs(plan.players.records) do
            ns.PreserveLegacyInspectDetails(record)
        end
    end
    return plan, skipped
end

function ns.ApplyBackup(snapshot, selection, mode, localBackup)
    if mode ~= "merge" and mode ~= "replace" then return nil, "Choose how to restore this backup." end
    local ok, plan, skipped = pcall(PlanRestore, snapshot, selection, mode, localBackup)
    if not ok then return nil, plan end
    if plan.settings then
        PreserveOmittedTracking(plan.settings)
        PreserveOmittedPreferences(plan.settings)
    end
    local scans = plan.settings and ns.GetInitialTrackingScans(plan.settings) or {}
    local checkpoint = {settings = plan.settings ~= nil, players = plan.players ~= nil or #scans > 0,
        npcs = plan.npcs ~= nil}
    local retainSource = false
    if localBackup and snapshot == ns.GetRestorePoint("automatic") then
        for key in pairs(ALL_SECTIONS) do
            if snapshot.sections[key] ~= nil and not plan[key] then
                retainSource = true
                break
            end
        end
    end
    local reason = localBackup and "Before restoring a backup" or "Before importing"
    local point, message = ns.CreateRestorePoint("automatic", reason, checkpoint)
    if not point then return nil, "Could not create a restore point. " .. message end
    if retainSource then KnownPlayersDB.restorePoints.restoreSource = snapshot end

    if plan.players then
        KnownPlayersDB.players = plan.players.records
        if plan.players.bnet then KnownPlayersDB.bnetCharacters = plan.players.bnet end
        ns.InvalidateIdentityIndex()
        ns.PruneUnlinkedBattleNetData()
    end
    if plan.npcs then
        KnownPlayersDB.npcs = plan.npcs.records
        KnownPlayersDB.npcOverrides = plan.npcs.overrides
    end
    local refreshFailed = false
    local function Refresh(callback)
        if callback then
            local refreshed, err = pcall(callback)
            if not refreshed then
                refreshFailed = true
                if geterrorhandler then pcall(function() geterrorhandler()(err) end) end
            end
        end
    end

    if plan.players or plan.npcs then Refresh(ns.ClearRemovalUndo) end
    if plan.settings then
        ns.ApplyKnownPlayersSettings(plan.settings, scans, Refresh)
    else
        Refresh(ns.RefreshKnownNameplates)
        Refresh(ns.RefreshPlayerListWindows)
    end
    return true, skipped, refreshFailed
end
