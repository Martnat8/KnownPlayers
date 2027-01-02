-- Run from the repository root with Lua 5.1.
local NOW = 1000000
local REALM = "CAMWOW1"
local SELF = "Test-Self-" .. REALM
local MEMBER = "Test-Member-" .. REALM

local function StartSession(saved, settings)
    local state = {events = {}, timers = {}, messages = {}, roster = {}, friends = {}, connected = true}
    KnownPlayersDB, KnownPlayersSettings = saved, settings
    SlashCmdList, StaticPopupDialogs = {}, {}
    print = function(message) state.messages[#state.messages + 1] = message end
    time = function() return NOW end
    CreateFrame = function()
        local frame = {events = {}}
        state.events[#state.events + 1] = frame
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:SetScript(key, handler) self[key] = handler end
        return frame
    end
    C_Timer = {After = function(_, fn) state.timers[#state.timers + 1] = fn end, NewTicker = function() end}
    C_Club = {GetGuildClubId = function() return state.club end}
    C_GuildInfo = {GuildRoster = function() end}
    GetNormalizedRealmName = function() return REALM end
    IsInGuild = function() return state.club ~= nil end
    GetNumGuildMembers = function() return #state.roster end
    GetGuildRosterInfo = function(index) return state.roster[index], nil, nil, nil, "Mage" end
    GetNumGroupMembers = function() return 0 end
    UnitExists = function() return true end
    UnitIsPlayer = function() return true end
    UnitIsUnit = function(first, second) return first == second end
    UnitFullName = function(unit) return unit == "player" and "Test-Self" or "Other-Target", REALM end
    InspectUnit = function() end
    hooksecurefunc = function(name) if name == "InspectUnit" then state.inspectHooked = true end end
    BNConnected = function() return state.connected end
    BNGetNumFriends = function() return #state.friends end
    C_BattleNet = {
        GetFriendAccountInfo = function(index)
            if index ~= state.failedFriendIndex then return state.friends[index] end
        end,
        GetFriendNumGameAccounts = function(index) return #(state.friends[index].games or {}) end,
        GetFriendGameAccountInfo = function(index, game) return state.friends[index].games[game] end,
    }
    Menu = {ModifyMenu = function(tag, callback) state[tag] = callback end}

    function state:Fire(event, ...)
        for _, frame in ipairs(self.events) do
            if frame.events[event] then frame:OnEvent(event, ...) end
        end
    end

    function state:ConfirmRoster()
        self:Fire("GUILD_ROSTER_UPDATE")
        local pending = self.timers
        self.timers = {}
        for _, callback in ipairs(pending) do callback() end
    end

    local ns = {
        CreateSettingsPanel = function() end, RefreshMinimapButton = function() end,
        RefreshKnownNameplates = function() end, RefreshPlayerListWindows = function() end,
        CountNPCs = function() return 0 end,
    }
    for _, module in ipairs({"Safety", "Categories", "Database", "Identity", "Colors", "PlayerMenu", "Tracking", "BattleNet", "Core"}) do
        assert(loadfile("KnownPlayers/" .. module .. ".lua"))("KnownPlayers", ns)
    end
    state:Fire("ADDON_LOADED", "KnownPlayers")
    return ns, state
end

local ns, state = StartSession()
local original = ns.RememberPlayer(MEMBER, "party", NOW - 2 * 86400)
original.note = "Synthetic note"
SlashCmdList.KNOWNPLAYERS("dbtest")
assert(ns.GetPlayer(MEMBER) == original and original.note == "Synthetic note")
assert(KnownPlayersSettings.categoryRetention.party.enabled == false)
assert(state.messages[#state.messages]:find("PASS", 1, true))

-- Retiring Inspect stops new encounters and keeps annotated older players accessible.
local inspectOnly, alsoTraded = "Inspect-Only", "Also-Traded"
ns, state = StartSession({players = {
    [inspectOnly] = {categories = {inspect = true}, lastSeen = NOW - 80},
    [MEMBER] = {categories = {inspect = true}, lastSeen = NOW - 50, note = "Synthetic note",
        tags = "Synthetic tag", favorite = true},
    [alsoTraded] = {categories = {inspect = true, trade = true}, lastSeen = NOW - 30, note = "Trade note"},
}}, {trackInspects = true, categoryRetention = {inspect = {days = 30, enabled = true}},
    nameplateCategoryColors = {inspect = {1, 1, 1}}, nameplateColorOrder = {"inspect", "target"}})
assert(not state.inspectHooked and not ns.IsPlayerCategory("inspect"))
assert(KnownPlayersSettings.trackInspects == nil and not KnownPlayersSettings.categoryRetention.inspect)
assert(not KnownPlayersSettings.nameplateCategoryColors.inspect)
for _, category in ipairs(KnownPlayersSettings.nameplateColorOrder) do assert(category ~= "inspect") end
assert(not ns.HasPlayerCategory(ns.GetPlayer(inspectOnly)) and ns.GetPlayer(inspectOnly).categories.inspect)
local annotatedInspect = assert(ns.GetPlayer(MEMBER))
assert(ns.PlayerHasCategory(annotatedInspect, "manual") and annotatedInspect.favorite)
assert(annotatedInspect.note == "Synthetic note" and annotatedInspect.tags == "Synthetic tag")
assert(annotatedInspect.lastSeen == NOW - 50 and annotatedInspect.categoryLastSeen.inspect == NOW - 50)
assert(not ns.PlayerHasCategory(ns.GetPlayer(alsoTraded), "manual"))

-- Migrate and revisit a guild, then verify a later departure on that roster.
ns, state = StartSession({guildRosterClubID = 42, players = {
    [MEMBER] = {categories = {guild = true}, lastSeen = NOW - 50, note = "Migrated note", tags = "Test"},
}})
state.club, state.roster = 42, {SELF, MEMBER}
state:ConfirmRoster()
local migrated = ns.GetPlayer(MEMBER)
assert(ns.PlayerHasCategory(migrated, "guild"))
assert(ns.PlayerCategoryTime(migrated, "guild", "firstSeen") == NOW - 50)

local saved, settings = KnownPlayersDB, KnownPlayersSettings
ns, state = StartSession(saved, settings)
state:Fire("PLAYER_ENTERING_WORLD")
assert(ns.GetPlayer(MEMBER) == migrated and migrated.note == "Migrated note")
assert(#ns.GetCategoryPlayers("guild") == 0)
state.club, state.roster = 43, {SELF, "Different-Member-" .. REALM}
state:ConfirmRoster()
assert(#ns.GetCategoryPlayers("guild") == 1 and not ns.PlayerHasCategory(migrated, "guild"))
state.club, state.roster = 42, {SELF, MEMBER}
state:ConfirmRoster()
assert(ns.PlayerHasCategory(migrated, "guild"))

state.roster = {SELF}
state:ConfirmRoster()
assert(#ns.GetCategoryPlayers("guild") == 0 and ns.GetPlayer(MEMBER) == migrated)
assert(migrated.note == "Migrated note" and migrated.tags == "Test")
ns.PruneExpiredPlayers(NOW)
assert(ns.RememberPlayer(MEMBER, "target") == migrated)
assert(ns.PlayerHasCategory(migrated, "target"))

-- A partial roster must not bulk-delete memberships. Confirmed removals
-- preserve favorites and leave memberships from other guilds intact.
ns, state = StartSession()
state.club, state.roster = 44, {SELF, MEMBER, "Second-" .. REALM, "Third-" .. REALM, "Fourth-" .. REALM}
state:ConfirmRoster()
local favorite = ns.GetPlayer(MEMBER)
assert(ns.SetPlayerFavorite(MEMBER, favorite, true))
state.roster = {SELF}
state:ConfirmRoster()
assert(#ns.GetCategoryPlayers("guild") == 4)
C_Club.GetClubMembers = function() return {1} end
C_Club.GetMemberInfo = function() return {name = SELF} end
state:ConfirmRoster()
assert(#ns.GetCategoryPlayers("guild") == 0)
assert(ns.GetPlayer(MEMBER) == favorite and ns.PlayerHasCategory(favorite, "manual"))

ns, state = StartSession()
local old = ns.RememberPlayer(MEMBER, "manual", nil, "Player-Test-1")
local current = ns.RememberPlayer(MEMBER, "target", nil, "Player-Test-2")
assert(old ~= current and ns.FindDirectRecord(MEMBER, "Player-Test-2") == current)
assert(ns.FindDirectRecord(MEMBER) == nil and ns.RememberPlayer(MEMBER, "whisper") == nil)
assert(ns.ForgetPlayer(MEMBER, true) and ns.FindDirectRecord(MEMBER) == current)
assert(ns.UndoLastRemoval() and ns.FindDirectRecord(MEMBER) == nil)

local target = "Other-Target-" .. REALM
local savedTarget = ns.RememberPlayer(target, "trade")
local buttons, menuOrder = {}, {}
local function CreateMenuButton(label, callback)
    assert(type(callback) == "function")
    return {label = label, callback = callback}
end

UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_INTERACT = "Interagir"
UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_OTHER = "Autres options"
MenuUtil = {
    GetElementText = function(description) return description.label end,
    CreateButton = CreateMenuButton,
    CreateDivider = function() return {isDivider = true} end,
    CreateTitle = function(label) return {label = label, isTitle = true} end,
}

local menu = {
    EnumerateElementDescriptions = function(self) return ipairs(self.entries) end,
    Insert = function(self, description, index)
        table.insert(self.entries, index or (#self.entries + 1), description)
    end,
    CreateDivider = function(self)
        self:Insert({})
    end,
    CreateTitle = function(self, label)
        self:Insert({label = label})
    end,
    CreateButton = function(self, label, callback)
        self:Insert(CreateMenuButton(label, callback))
    end,
}

local function OpenPlayerMenu(tag, context, entries)
    buttons, menuOrder = {}, {}
    menu.entries = entries or {{label = "Autres options"}, {label = "Copier le nom"}}
    state[tag](nil, menu, context)
    for _, entry in ipairs(menu.entries) do
        if entry.callback then
            buttons[entry.label] = entry.callback
            menuOrder[#menuOrder + 1] = entry.label
        end
    end
end

local function OpenTargetMenu(entries)
    OpenPlayerMenu("MENU_UNIT_TARGET", {unit = "target"}, entries)
end

menu.entries = {}
state.MENU_UNIT_FRIEND(nil, menu, {name = MEMBER, guid = "Player-Test-2"})
assert(#menu.entries == 0 and next(buttons) == nil and ns.GetPlayer(target))
local divider = {}
OpenTargetMenu({{label = "Interagir"}, {label = "Duel"}, divider,
    {label = "Autres options"}, {label = "Copier le nom"}})
assert(#menu.entries == 11 and menu.entries[2].label == "Duel" and menu.entries[3].isDivider
    and menu.entries[4].isTitle and menu.entries[4].label == "KnownPlayers"
    and menu.entries[5].label == "View Player History" and menu.entries[8].label == "Forget Player"
    and menu.entries[9] == divider and menu.entries[10].label == "Autres options")
assert(table.concat(menuOrder, ", ") == "View Player History, Remember Player, Add to Avoid, Forget Player")
buttons["Remember Player"]()
assert(ns.GetPlayer(target) == savedTarget and ns.PlayerHasCategory(savedTarget, "manual")
    and ns.PlayerHasCategory(savedTarget, "trade"))
OpenTargetMenu()
assert(#menu.entries == 7 and menu.entries[4].label == "KnownPlayers"
    and menu.entries[5].label == "View Player History")
assert(table.concat(menuOrder, ", ") == "View Player History, Add to Avoid, Forget Player")
buttons["Forget Player"]()
assert(ns.GetPlayer(target) == nil and ns.GetPlayer(MEMBER))

-- Chat menus identify the clicked character, even when another player is targeted.
do
    local originalChatInfo = C_ChatInfo
    local sender, guid = "Chat-Visitor-" .. REALM, "Player-Chat-1"
    C_ChatInfo = {
        GetChatLineSenderName = function(lineID) if lineID == 42 then return sender end end,
        GetChatLineSenderGUID = function(lineID) if lineID == 42 then return guid end end,
    }
    local function OpenChatMenu(name)
        OpenPlayerMenu("MENU_UNIT_FRIEND", {name = name, chatFrame = {}, lineID = "42", chatType = "CHANNEL"},
            {{label = "Interagir"}, {label = "Murmurer"}, divider, {label = "Autres options"}})
    end

    OpenChatMenu("Chat Visitor")
    assert(menu.entries[4].label == "KnownPlayers" and menu.entries[8].label == "Autres options")
    assert(table.concat(menuOrder, ", ") == "Remember Player, Add to Avoid")
    buttons["Remember Player"]()
    local chatRecord = assert(ns.FindDirectRecord(nil, guid))
    assert(ns.GetPlayer(sender) == chatRecord and ns.PlayerHasCategory(chatRecord, "manual") and not ns.GetPlayer(target))
    local historyOpened
    ns.OpenPlayerHistory = function(key, unit)
        assert(key == sender and unit == nil)
        historyOpened = true
    end
    KnownPlayersSettings.useAlternateAvoidName = true
    OpenChatMenu("Chat Visitor")
    buttons["View Player History"]()
    buttons["Add to Shitbags"]()
    assert(historyOpened and ns.PlayerHasCategory(chatRecord, "avoid"))
    KnownPlayersSettings.useAlternateAvoidName = false
    ns.OpenPlayerHistory = nil
    OpenChatMenu("Chat Visitor")
    buttons["Forget Player"]()
    assert(not ns.GetPlayer(sender) and not ns.GetPlayer(target))

    -- An outgoing whisper can link a different character than the chat-line sender.
    local recipient = "Chat-Recipient-" .. REALM
    OpenChatMenu("Chat Recipient")
    buttons["Add to Avoid"]()
    local recipientRecord = assert(ns.GetPlayer(recipient))
    assert(not recipientRecord.guid and ns.PlayerHasCategory(recipientRecord, "avoid"))
    ns.ForgetPlayer(recipient)

    OpenChatMenu(MEMBER)
    assert(next(buttons) == nil, "An ambiguous name without a matching chat GUID cannot identify a saved player")
    OpenChatMenu(SELF)
    assert(next(buttons) == nil, "The player's own name should have no KnownPlayers actions")
    C_ChatInfo = originalChatInfo
end

-- A manual Avoid mark applies to one record and takes the default color priority.
assert(ns.SetPlayerAvoided("guid:Player-Test-2", current, true))
assert(ns.GetNameplateCategory(MEMBER, "Player-Test-2") == "avoid")
assert(ns.GetNameplateCategory(MEMBER, "Player-Test-1") == "manual")
local red = ns.GetNameplateCategoryColor("avoid")
assert(red[1] == 1 and red[2] < 0.3 and red[3] < 0.3)
assert(ns.SetPlayerAvoided("guid:Player-Test-2", current, false))
assert(ns.PlayerHasCategory(current, "target") and ns.GetNameplateCategory(MEMBER, "Player-Test-2") == "target")
assert(ns.UndoLastRemoval() and ns.PlayerHasCategory(current, "avoid"))
OpenTargetMenu()
assert(table.concat(menuOrder, ", ") == "Remember Player, Add to Avoid")
buttons["Add to Avoid"]()
assert(ns.GetNameplateCategory(target) == "avoid" and #ns.GetCategoryPlayers("avoid") == 2)
OpenTargetMenu()
buttons["Remove from Avoid"]()
assert(not ns.GetPlayer(target))
assert(ns.UndoLastRemoval() and ns.GetNameplateCategory(target) == "avoid")

-- Removing the last Avoid mark preserves each kind of personal detail.
for index, details in ipairs({{note = "Synthetic note"}, {tags = "Synthetic tag"}, {favorite = true}}) do
    local key = "Avoid-Details-" .. index .. "-" .. REALM
    local record = ns.RememberPlayer(key, "avoid", NOW - 10)
    assert(ns.SavePlayerDetails(key, record, details.note, details.tags))
    if details.favorite then assert(ns.SetPlayerFavorite(key, record, true)) end
    assert(ns.SetPlayerAvoided(key, record, false))
    assert(ns.GetPlayer(key) == record, "Removing Avoid discarded a personal detail")
    assert(record.categories.manual and not record.categories.avoid)
    assert(record.lastSeen == NOW - 10 and record.categoryFirstSeen.manual == NOW)
    assert(record.note == details.note and record.tags == details.tags and record.favorite == details.favorite)
    assert(ns.UndoLastRemoval() and ns.PlayerHasCategory(record, "avoid"))
end

-- Undo must not transfer a GUID-less Avoid mark to a same-name character.
local competingKey = "guid:Player-Avoid-2"
local competingTarget = {displayName = "Other-Target", realm = REALM,
    guid = "Player-Avoid-2", categories = {target = true}}
KnownPlayersDB.players[competingKey] = competingTarget
ns.InvalidateIdentityIndex()
assert(ns.ForgetPlayer(target, true) and ns.UndoLastRemoval())
assert(ns.PlayerHasCategory(ns.GetPlayer(target), "avoid") and not ns.PlayerHasCategory(competingTarget, "avoid"))

-- Preserve GUID-less history through startup and later GUID-confirmed tracking.
local sharedKey = "Shared-Player-" .. REALM
local firstAlias, secondAlias = "Shared Player-" .. REALM, "shared-player-" .. REALM
ns, state = StartSession({players = {
    [sharedKey] = {note = "Ambiguous history", categories = {trade = true}, lastSeen = NOW},
    [firstAlias] = {guid = "Player-Migrate-1", categories = {manual = true}},
    [secondAlias] = {guid = "Player-Migrate-2", categories = {manual = true}},
}})
local ambiguousHistory = ns.GetPlayer(sharedKey)
assert(ambiguousHistory and ambiguousHistory.note == "Ambiguous history")
local confirmed = ns.RememberPlayer(sharedKey, "whisper", NOW, "Player-Migrate-1")
assert(confirmed and not confirmed.note and not ns.PlayerHasCategory(confirmed, "trade"))
assert(ns.GetPlayer(sharedKey) == ambiguousHistory and ns.CountPlayers() == 3)
local newcomer = ns.RememberPlayer(sharedKey, "party", NOW, "Player-Migrate-3")
assert(newcomer and newcomer ~= ambiguousHistory and not ns.PlayerHasCategory(newcomer, "trade"))
assert(ns.GetPlayer(sharedKey) == ambiguousHistory and ns.CountPlayers() == 4)

-- A preferred alias from a GUID-keyed record also claims the name.
local guidKey = "guid:Player-Migrate-2"
ns, state = StartSession({players = {
    [sharedKey] = {note = "Unassigned note", categories = {trade = true}, lastSeen = NOW},
    [firstAlias] = {guid = "Player-Migrate-1", categories = {manual = true}},
    [guidKey] = {guid = "Player-Migrate-2", displayName = "Shared Player", realm = REALM,
        categories = {manual = true}},
}})
assert(ns.GetPlayer(sharedKey).note == "Unassigned note" and ns.CountPlayers() == 3)
assert(not ns.GetPlayer(firstAlias).note and not ns.GetPlayer(guidKey).note)
assert(not ns.PlayerHasCategory(ns.GetPlayer(firstAlias), "trade"))

-- A confirmed whisper must not absorb a GUID-less row claimed by another alias.
local disputedKey = "Disputed-Player-" .. REALM
local confirmedKey, preferredKey = "guid:Player-Disputed-1", "Preferred-Player-" .. REALM
ns, state = StartSession({players = {
    [disputedKey] = {displayName = "Preferred Player", realm = REALM, note = "Disputed note",
        categories = {trade = true}},
    [confirmedKey] = {guid = "Player-Disputed-1", displayName = "Disputed Player", realm = REALM,
        categories = {manual = true}},
    [preferredKey] = {guid = "Player-Disputed-2", categories = {manual = true}},
}})
local disputed = ns.GetPlayer(disputedKey)
assert(disputed and ns.CountPlayers() == 3)
local confirmedEvent = {"Synthetic message", disputedKey, [12] = "Player-Disputed-1"}
state:Fire("CHAT_MSG_WHISPER", unpack(confirmedEvent, 1, 12))
local whisperOwner = ns.GetPlayer(confirmedKey)
assert(ns.GetPlayer(disputedKey) == disputed and disputed.note == "Disputed note")
assert(ns.PlayerHasCategory(disputed, "trade") and not ns.PlayerHasCategory(disputed, "whisper"))
assert(ns.PlayerHasCategory(whisperOwner, "whisper") and not ns.PlayerHasCategory(whisperOwner, "trade"))
assert(not whisperOwner.note and ns.CountPlayers() == 3)

ns, state = StartSession(nil, {trackWhispers = true})
local localMember = ns.RememberPlayer(MEMBER, "manual")
state:Fire("CHAT_MSG_WHISPER", "Synthetic message", "Test-Member")
assert(ns.PlayerHasCategory(localMember, "whisper") and ns.CountPlayers() == 1)
local remote = "Test-Member-CAMWOW2"
state:Fire("CHAT_MSG_WHISPER", "Synthetic message", remote)
assert(ns.PlayerHasCategory(ns.GetPlayer(remote), "whisper"))
state:Fire("CHAT_MSG_WHISPER_INFORM", "Synthetic message", "Test-Self")
assert(ns.CountPlayers() == 2 and not ns.GetPlayer(SELF))
local remoteRealm = "LegacyRealm"
local qualified = "Test-Member-" .. remoteRealm
local remoteMember = ns.RememberPlayer(qualified, "manual", NOW, nil, remoteRealm)
state:Fire("CHAT_MSG_WHISPER", "Synthetic message", qualified)
assert(ns.PlayerHasCategory(remoteMember, "whisper") and ns.CountPlayers() == 3)
local conflict = ns.RememberPlayer(qualified, "manual", NOW, "Player-Whisper-1", remoteRealm)
local another = ns.RememberPlayer(qualified, "manual", NOW, "Player-Whisper-2", remoteRealm)
state:Fire("CHAT_MSG_WHISPER", "Synthetic message", qualified)
assert(conflict ~= another and not ns.PlayerHasCategory(another, "whisper") and ns.CountPlayers() == 4)

local sender = "Qualified-Player-" .. remoteRealm
local existing = ns.RememberPlayer(sender, "manual", NOW, "Player-Qualified-1", remoteRealm)
local event = {"Synthetic message", sender, [12] = "Player-Qualified-2"}
state:Fire("CHAT_MSG_WHISPER", unpack(event, 1, 12))
local qualifiedWhisper = ns.FindDirectRecord(nil, "Player-Qualified-2")
assert(qualifiedWhisper and qualifiedWhisper.realm == remoteRealm and qualifiedWhisper.displayName == "Qualified-Player")
assert(ns.PlayerHasCategory(qualifiedWhisper, "whisper") and not ns.PlayerHasCategory(existing, "whisper"))
assert(ns.GetPlayer("guid:Player-Qualified-2") == qualifiedWhisper and not ns.GetPlayer(sender .. "-" .. REALM))

-- General uses the built-in channel ID, and each public chat source is opt-in.
ns, state = StartSession()
C_ChatInfo = {GetGeneralChannelID = function() return 1 end}
local function FirePublicChat(event, name, guid, zoneChannelID, channelIndex, text)
    state:Fire(event, unpack({text or "Synthetic message", name, [7] = zoneChannelID,
        [8] = channelIndex, [12] = guid}, 1, 12))
end
local speakerGUID = "Player-Chat-1"
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, speakerGUID, 1, 4)
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, speakerGUID, 2, 4)
FirePublicChat("CHAT_MSG_YELL", MEMBER, speakerGUID)
assert(ns.CountPlayers() == 0)
KnownPlayersSettings.trackGeneralChat = true
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, speakerGUID, 2, 1)
FirePublicChat("CHAT_MSG_CHANNEL", SELF, "Player-Chat-2", 1, 4)
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, nil, 1, 4)
FirePublicChat("CHAT_MSG_YELL", MEMBER, speakerGUID)
assert(ns.CountPlayers() == 0)
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, speakerGUID, 1, 4)
local speaker = assert(ns.FindDirectRecord(MEMBER, speakerGUID))
assert(ns.CountPlayers() == 1 and ns.PlayerHasCategory(speaker, "generalChat"))
assert(ns.GetNameplateCategory(MEMBER, speakerGUID) == "generalChat")
KnownPlayersSettings.trackYells = true
FirePublicChat("CHAT_MSG_YELL", MEMBER, "Creature-Chat-3")
assert(not ns.PlayerHasCategory(speaker, "yell"))
FirePublicChat("CHAT_MSG_YELL", MEMBER, speakerGUID)
assert(ns.GetPlayer(MEMBER) == speaker and ns.PlayerHasCategory(speaker, "yell"))
assert(ns.GetNameplateCategory(MEMBER, speakerGUID) == "yell")
KnownPlayersSettings.trackTradeChat = true
local traderKey, traderGUID = "Example-Trader-" .. REALM, "Player-Chat-5"
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 42, 2) -- Trade Services.
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 0, 2) -- A custom channel in slot 2.
assert(not ns.GetPlayer(traderKey))
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 2, 7)
local trader = assert(ns.GetPlayer(traderKey))
assert(ns.PlayerHasCategory(trader, "tradeChat") and not ns.PlayerHasCategory(trader, "trade"))
assert(ns.GetNameplateCategory(traderKey, traderGUID) == "tradeChat")
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 2, 7, "Latest synthetic Trade line")
local tradeMessage, tradeExpiry, tradeSequence = ns.GetRecentChatMessage(traderGUID, "tradeChat")
local generalMessage, generalExpiry, generalSequence = ns.GetRecentChatMessage(speakerGUID, "generalChat")
assert(tradeMessage == "Latest synthetic Trade line" and generalMessage == "Synthetic message")
assert(tradeExpiry == generalExpiry and tradeSequence > generalSequence, "Arrivals in one second retain their order")
assert(ns.GetRecentChatMessage(traderGUID, "generalChat") == nil and trader.text == nil)
local annotatedKey = "Annotated-Yeller-" .. REALM
FirePublicChat("CHAT_MSG_YELL", annotatedKey, "Player-Chat-4")
local annotated = assert(ns.GetPlayer(annotatedKey))
assert(ns.SavePlayerDetails(annotatedKey, annotated, "Synthetic note", nil))
assert(ns.GetCategoryRetentionSeconds("whisper") == 30)
for _, category in ipairs({"generalChat", "tradeChat", "yell"}) do
    assert(ns.GetCategoryRetentionSeconds(category) == 60)
end
NOW = NOW + 59
assert(ns.PruneExpiredPlayers(NOW) == 0 and ns.GetRecentChatMessage(traderGUID, "tradeChat"))
NOW = NOW + 1
assert(not ns.GetRecentChatMessage(traderGUID, "tradeChat"))
ns.PruneRecentChatMessages(NOW)
assert(ns.PruneExpiredPlayers(NOW) == 4 and not ns.GetPlayer(MEMBER) and not ns.GetPlayer(traderKey))
assert(ns.GetPlayer(annotatedKey) == annotated and ns.PlayerHasCategory(annotated, "manual")
    and not ns.PlayerHasCategory(annotated, "yell") and annotated.note == "Synthetic note")
NOW = NOW - 60
assert(not ns.GetRecentChatMessage(traderGUID, "tradeChat"), "Expired messages must be discarded from memory")

KnownPlayersSettings.categoryRetention.generalChat = {enabled = true, minutes = 2}
KnownPlayersSettings.categoryRetention.tradeChat = {enabled = true, seconds = 30}
KnownPlayersSettings.categoryRetention.yell.enabled = false
FirePublicChat("CHAT_MSG_CHANNEL", MEMBER, speakerGUID, 1, 4)
FirePublicChat("CHAT_MSG_YELL", MEMBER, speakerGUID)
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 2, 7)
NOW = NOW + 30
assert(not ns.GetRecentChatMessage(traderGUID, "tradeChat") and ns.PruneExpiredPlayers(NOW) == 1)
assert(ns.GetRecentChatMessage(speakerGUID, "generalChat") and ns.GetRecentChatMessage(speakerGUID, "yell"))
NOW = NOW + 90
ns.PruneRecentChatMessages(NOW)
assert(not ns.GetRecentChatMessage(speakerGUID, "generalChat") and ns.PruneExpiredPlayers(NOW) == 1)
assert(ns.GetRecentChatMessage(speakerGUID, "yell") and ns.PlayerHasCategory(ns.GetPlayer(MEMBER), "yell"))
NOW = NOW - 120
FirePublicChat("CHAT_MSG_CHANNEL", traderKey, traderGUID, 2, 7)
assert(ns.GetRecentChatMessage(traderGUID, "tradeChat"))
assert(ns.ForgetPlayer(traderKey) and not ns.GetRecentChatMessage(traderGUID, "tradeChat"))
C_ChatInfo = nil

ns, state = StartSession(nil, {categoryRetention = {
    whisper = {enabled = false, days = 30},
    generalChat = {enabled = true, hours = 6},
    tradeChat = {enabled = true, minutes = 5},
    yell = {enabled = false, hours = 6},
}})
assert(ns.GetCategoryRetentionSeconds("whisper") == nil and ns.GetCategoryRetentionSeconds("generalChat") == 60)
assert(ns.GetPlayerCategoryLabel("yell") == "Yells")
assert(ns.GetCategoryRetentionSeconds("tradeChat") == 300 and ns.GetCategoryRetentionSeconds("yell") == 60)

-- Full and partial Battle.net snapshots exercise persisted and transient links.
ns, state = StartSession()
local function Game(name, guid)
    return {clientProgram = "WoW", characterName = name, realmName = REALM, playerGuid = guid}
end
ns.RememberPlayer(MEMBER, "manual", nil, "Player-Test-1")
local friend = {battleTag = "Example#0000", gameAccountInfo = Game("Test-Member", "Player-Test-1"),
    games = {Game("Test-Alt", "Player-Test-2")}}
state.friends = {friend}
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(ns.IsAssociatedCharacter("Test-Alt-" .. REALM, "Player-Test-2"))
state.failedFriendIndex = 1
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(#ns.GetAssociatedCharacters() == 1)
state.failedFriendIndex, state.connected, state.friends = nil, false, {}
state:Fire("BN_DISCONNECTED")
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(#ns.GetAssociatedCharacters() == 1)
state.connected = true
state:Fire("BN_CONNECTED")
assert(#ns.GetAssociatedCharacters() == 1)
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(#ns.GetAssociatedCharacters() == 0 and next(KnownPlayersDB.bnetCharacters) == nil)
assert(ns.GetPlayer(MEMBER))

-- An Avoid-only player still displays directly but cannot make their alts known.
ns, state = StartSession()
state.friends = {friend}
ns.RememberPlayer(MEMBER, "avoid", NOW, "Player-Test-1")
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(ns.IsKnownOrAssociated(MEMBER, "Player-Test-1"))
assert(not ns.IsAssociatedCharacter("Test-Alt-" .. REALM, "Player-Test-2"))
assert(next(KnownPlayersDB.bnetCharacters) == nil)

-- An encounter can promote a pending observation without scanning the roster again.
ns, state = StartSession()
state.friends = {friend}
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(next(KnownPlayersDB.bnetCharacters) == nil)
KnownPlayersSettings.trackBattleNetAssociations = false
ns.RememberPlayer(MEMBER, "manual", NOW, "Player-Test-1")
assert(next(KnownPlayersDB.bnetCharacters) == nil, "Encounter persisted Battle.net data after opt-out")

KnownPlayersSettings.trackBattleNetAssociations = true
ns.PromotePendingBattleNetObservations()
assert(next(KnownPlayersDB.bnetCharacters) == nil, "Opt-out left pending Battle.net data")
state:Fire("BN_FRIEND_LIST_SIZE_CHANGED")
assert(ns.IsAssociatedCharacter("Test-Alt-" .. REALM, "Player-Test-2"))

-- Two linked groups can report the same name while each GUID remains valid.
ns, state = StartSession()
local altKey = "Shared-Alt-" .. REALM
local secondAnchor = "Second-Anchor-" .. REALM
ns.RememberPlayer(MEMBER, "manual", NOW, "Player-Anchor-1")
ns.RememberPlayer(secondAnchor, "manual", NOW, "Player-Anchor-2")
KnownPlayersDB.bnetCharacters = {
    ["Example#0001"] = {
        [MEMBER] = {guid = "Player-Anchor-1"},
        [altKey] = {guid = "Player-Alt-1"},
    },
    ["Example#0002"] = {
        [secondAnchor] = {guid = "Player-Anchor-2"},
        ["shared alt-" .. REALM] = {guid = "Player-Alt-2"},
    },
}
ns.InvalidateBattleNetIndex()
assert(ns.IsAssociatedCharacter(altKey, "Player-Alt-1") and ns.IsAssociatedCharacter(altKey, "Player-Alt-2"))
assert(not ns.IsKnownOrAssociated(altKey) and not ns.IsAssociatedCharacter(altKey, "Player-Alt-3"))
KnownPlayersDB.bnetCharacters["Example#0002"] = nil
ns.InvalidateBattleNetIndex()
assert(ns.IsAssociatedCharacter(altKey) and not ns.IsAssociatedCharacter(altKey, "Player-Alt-2"))

-- New and existing roster imports must grow linearly in identity lookups.
ns, state = StartSession()
state.club, state.roster = 45, {SELF}
for index = 1, 500 do state.roster[index + 1] = "Synthetic" .. index .. "-" .. REALM end
local normalizations, normalize = 0, ns.NormalizePlayerKey
ns.NormalizePlayerKey = function(...)
    normalizations = normalizations + 1
    return normalize(...)
end
state:ConfirmRoster()
assert(ns.ScanGuildRoster() == 500)
assert(normalizations < 5000, "roster import rebuilt its identity index per member")

UnitIsUnit = function() error("unit comparison restricted") end
state:Fire("PLAYER_TARGET_CHANGED")
assert(ns.GetPlayer(target) == nil)

-- The target-change style refresh observes an encounter already saved, and
-- still runs when target tracking is disabled.
ns, state = StartSession()
local targetRefreshes = 0
ns.OnNameplateTargetChanged = function()
    targetRefreshes = targetRefreshes + 1
    local saved = ns.PlayerHasCategory(ns.GetPlayer(target), "target")
    assert(saved == KnownPlayersSettings.trackTargets, "target history must be ready before styling")
end
KnownPlayersSettings.trackTargets = false
state:Fire("PLAYER_TARGET_CHANGED")
assert(targetRefreshes == 1 and ns.GetPlayer(target) == nil)
KnownPlayersSettings.trackTargets = true
state:Fire("PLAYER_TARGET_CHANGED")
assert(targetRefreshes == 2 and ns.PlayerHasCategory(ns.GetPlayer(target), "target"))

-- Enemy Players is opt-in, and portrait Rivals outlive the automatic timer.
do
    ns, state = StartSession(nil, {trackTargets = false})
    local enemyGUID, hostile = "Player-Enemy-1", true
    local originalIsEnemy, originalGUID = UnitIsEnemy, UnitGUID
    UnitIsEnemy = function(_, unit) return unit == "target" and hostile end
    UnitGUID = function(unit) return unit == "target" and enemyGUID or "Player-Test-Self" end
    assert(not KnownPlayersSettings.trackEnemyPlayers and ns.GetCategoryRetentionSeconds("enemy") == 86400)
    state:Fire("PLAYER_TARGET_CHANGED")
    assert(not ns.FindDirectRecord(nil, enemyGUID))

    KnownPlayersSettings.trackEnemyPlayers = true
    hostile = false
    state:Fire("PLAYER_TARGET_CHANGED")
    assert(not ns.FindDirectRecord(nil, enemyGUID))
    hostile = true
    state:Fire("PLAYER_TARGET_CHANGED")
    local record = assert(ns.FindDirectRecord(nil, enemyGUID))
    assert(ns.PlayerHasCategory(record, "enemy") and not ns.PlayerHasCategory(record, "target"))
    assert(ns.GetNameplateCategory(nil, enemyGUID, true) == "enemy")

    OpenTargetMenu()
    assert(buttons["Add to Rivals"])()
    assert(ns.PlayerHasCategory(record, "rival") and ns.GetNameplateCategory(nil, enemyGUID, true) == "rival")
    assert(ns.PruneExpiredPlayers(NOW + 86400) == 2, "Expire both aggregate and character enemy memory")
    assert(not record.characterMemory["Player-Test-Self"].lastSeen.enemy)
    assert(not ns.PlayerHasCategory(record, "enemy") and ns.PlayerHasCategory(record, "rival"))
    OpenTargetMenu()
    assert(buttons["Remove from Rivals"])()
    assert(not ns.FindDirectRecord(nil, enemyGUID))
    UnitIsEnemy, UnitGUID = originalIsEnemy, originalGUID
end

-- Forever unit APIs report first name and surname separately. The roster and
-- whisper events report full names, so they should update the same records.
ns, state = StartSession(nil, {trackTargets = true, trackWhispers = true, trackGuild = true})
local surname = "Member"
UnitFullName = function(unit)
    if unit == "player" then return "Test", "Self" end
    return "Test", surname
end
UnitGUID = function(unit)
    if unit == "player" then return "Player-Forever-Self" end
    return "Player-Forever-" .. surname
end
SlashCmdList.KNOWNPLAYERS("remember")
local fullNameKey = "Test-Member"
local remembered = assert(ns.GetPlayer(fullNameKey))
assert(remembered.displayName == "Test Member" and remembered.surname == "Member" and not remembered.realm)
assert(ns.PlayerHasCategory(remembered, "manual") and ns.FindDirectRecord("Test Member") == remembered)
state:Fire("PLAYER_TARGET_CHANGED")
state:Fire("CHAT_MSG_WHISPER", "Synthetic message", "Test Member")
state:Fire("CHAT_MSG_WHISPER_INFORM", "Synthetic message", "Test-Self")
state.club, state.roster = 46, {"Test Self", "Test Member"}
state:ConfirmRoster()
assert(ns.CountPlayers() == 1 and ns.GetPlayer(fullNameKey) == remembered)
assert(ns.PlayerHasCategory(remembered, "target") and ns.PlayerHasCategory(remembered, "whisper"))
assert(ns.PlayerHasCategory(remembered, "guild") and not ns.GetPlayer("Test-Self"))
surname = "Visitor"
state:Fire("PLAYER_TARGET_CHANGED")
assert(ns.CountPlayers() == 2 and ns.GetPlayer("Test-Visitor").displayName == "Test Visitor")
assert(ns.FindDirectRecord("Test") == nil and ns.FindDirectRecord("Test Member") == remembered)

local function CountEncounters(record, kind)
    local count = 0
    for _, entry in pairs(record.encounters or {}) do
        if not kind or entry.kind == kind then count = count + 1 end
    end
    return count
end
assert(CountEncounters(remembered, "manual") == 1 and CountEncounters(remembered, "target") == 0)
assert(CountEncounters(remembered, "whisper") == 1 and CountEncounters(remembered, "guild") == 0)
surname = "Member"
ns.GetLocalZone = function() return "Synthetic Zone" end
state:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
state:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(CountEncounters(remembered, "sighting") == 1)
time = function() return NOW + 60 end
state:Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
state:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(CountEncounters(remembered, "sighting") == 1 and remembered.lastSightingAt == NOW + 60
    and not KnownPlayersSettings.showGuildLocationWorldMap)
ns.RecordPlayerEncounter(remembered, "raid", NOW)
ns.RecordPlayerEncounter(remembered, "raid", NOW + 60)
assert(CountEncounters(remembered, "raid") == 2, "Distinct raid sessions can be recorded within the same minute")
ns.RecordPlayerEncounter(remembered, "whisper", NOW + 60)
assert(CountEncounters(remembered, "whisper") == 1)
state:Fire("PLAYER_ENTERING_WORLD", true, false)
local groupSize = 2
GetNumGroupMembers = function() return groupSize end
IsInRaid = function() return false end
KnownPlayersSettings.trackGroup.party = true
state:Fire("GROUP_ROSTER_UPDATE")
state:Fire("GROUP_ROSTER_UPDATE")
assert(CountEncounters(remembered, "party") == 1)
groupSize = 0
state:Fire("GROUP_ROSTER_UPDATE")
groupSize = 2
state:Fire("GROUP_ROSTER_UPDATE")
assert(CountEncounters(remembered, "party") == 2)
KnownPlayersSettings.trackTrades = true
state:Fire("TRADE_SHOW")
state:Fire("TRADE_SHOW")
assert(CountEncounters(remembered, "trade") == 2, "distinct encounters in the same second must be retained")
for index = 1, ns.MaxPlayerEncounters do ns.RecordPlayerEncounter(remembered, "trade", NOW + 60 + index) end
assert(CountEncounters(remembered) == ns.MaxPlayerEncounters and CountEncounters(remembered, "trade") == ns.MaxPlayerEncounters)
ns.RecordPlayerEncounter(remembered, "sighting", NOW + 86400 - 1)
assert(CountEncounters(remembered, "sighting") == 0, "Evicting the log line should not end its cooldown")
ns.RecordPlayerEncounter(remembered, "sighting", NOW + 86400)
assert(CountEncounters(remembered, "sighting") == 1 and remembered.lastSightingAt == NOW + 86400)
local legacy = {encounters = {older = {kind = "sighting", at = NOW}}}
ns.RecordPlayerEncounter(legacy, "sighting", NOW + 1)
assert(CountEncounters(legacy, "sighting") == 2 and legacy.lastSightingAt == NOW + 1,
    "Unattributed history should not suppress a character's first sighting")
ns.RecordPlayerEncounter(legacy, "sighting", NOW + 2)
assert(CountEncounters(legacy, "sighting") == 2 and legacy.lastSightingAt == NOW + 2)
time = function() return NOW end
local undoKey = "Synthetic-Undo"
local undoPlayer = ns.RememberPlayer(undoKey, "manual", NOW)
ns.RecordPlayerEncounter(undoPlayer, "sighting", NOW, "Synthetic Zone")
assert(ns.RemovePlayerCategory(undoKey, "manual", true) and not ns.GetPlayer(undoKey))
assert(ns.UndoLastRemoval() and CountEncounters(ns.GetPlayer(undoKey)) == 2)
assert(ns.GetPlayer(undoKey).encounterLastLogged.sighting == NOW and ns.GetPlayer(undoKey).lastSightingAt == NOW)

io.write("Persistence, guild, identity, menu, and Battle.net checks passed.\n")
