-- Exercise list opening and Escape through the same frame scripts WoW calls.
time, date = os.time, os.date
local named, edits, labels, buttons, frames = {}, {}, {}, {}, {}
local dropdowns = {}
local function Noop() end
local frameMethods = setmetatable({}, {__index = function(_, key)
    if key:match("^Set") or key:match("^Register") or key == "EnableMouse" or key == "EnableKeyboard"
        or key == "UnregisterEvent" or key == "Raise" or key == "SetupMenu" or key == "ClearFocus" then
        return Noop
    end
end})

function frameMethods:SetScript(script, callback) self.scripts[script] = callback end
function frameMethods:RegisterEvent(event) self.events[event] = true end
function frameMethods:HookScript(script, callback)
    local previous = self.scripts[script]
    self.scripts[script] = function(frame, ...)
        if previous then previous(frame, ...) end
        callback(frame, ...)
    end
end
function frameMethods:IsShown() return self.shown end
function frameMethods:GetParent() return self.parent end
function frameMethods:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function frameMethods:IsMenuOpen() return false end
function frameMethods:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    local callback = self.scripts[shown and "OnShow" or "OnHide"]
    if callback then callback(self) end
end
function frameMethods:Show() self:SetShown(true) end
function frameMethods:Hide() self:SetShown(false) end
function frameMethods:SetText(text, userInput)
    self.text = text
    self.selectedText = nil
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, userInput) end
end
function frameMethods:GetText() return self.text or "" end
function frameMethods:SetAlpha(alpha) self.alpha = alpha end
function frameMethods:GetAlpha() return self.alpha or 1 end
function frameMethods:SetHighlightColor(...) self.highlightColor = {...} end
function frameMethods:GetHighlightColor() return unpack(self.highlightColor or {0.8, 0.7, 0.6, 0.5}) end
function frameMethods:SetFocus() self.focused = true end
function frameMethods:ClearFocus() self.focused = false end
function frameMethods:HighlightText() self.selectedText = self:GetText() end
function frameMethods:SetEnabled(enabled) self.enabled = enabled end
function frameMethods:SetSize(_, height) self.height = height end
function frameMethods:SetHeight(height) self.height = height end
function frameMethods:GetHeight() return self.height or 0 end
function frameMethods:EnableMouseWheel() end
function frameMethods:SetPoint(...) self.point = {...} end
function frameMethods:ClearAllPoints() self.point = nil end
function frameMethods:SetTexture(texture) self.texturePath, self.atlas = texture, nil end
function frameMethods:SetAtlas(atlas) self.atlas, self.texturePath = atlas, nil end
function frameMethods:SetDesaturated(desaturated) self.desaturated = desaturated end
function frameMethods:SetBlendMode(mode) self.blendMode = mode end
function frameMethods:SetVertexColor(...) self.color = {...} end
function frameMethods:SetChecked(checked) self.checked = checked end
function frameMethods:GetChecked() return self.checked end
function frameMethods:SetSelectionText(callback) self.selectionText = callback end
function frameMethods:GenerateMenu() end
function frameMethods:Update() end
function frameMethods:StopMovingOrSizing() end
function frameMethods:GetStringHeight() return 12 end
function frameMethods:GetStringWidth() return #self:GetText() * 7 end
function frameMethods:CreateFontString()
    local label = CreateFrame("FontString")
    labels[#labels + 1] = label
    return label
end
function frameMethods:CreateTexture() return CreateFrame("Texture") end

function CreateFrame(kind, name, parent, template)
    local frame = setmetatable({shown = true, scripts = {}, events = {}, parent = parent, template = template},
        {__index = frameMethods})
    frames[#frames + 1] = frame
    if name then named[name] = frame end
    if kind == "EditBox" then edits[#edits + 1] = frame end
    if kind == "DropdownButton" then dropdowns[#dropdowns + 1] = frame end
    if kind == "Button" or kind == "CheckButton" then buttons[#buttons + 1] = frame end
    if kind == "CheckButton" then frame.Text = CreateFrame("FontString") end
    if template == "BasicFrameTemplateWithInset" then
        frame.TitleText = CreateFrame("FontString")
        frame.CloseButton = CreateFrame("Button", nil, frame)
    end
    if template == "UIPanelInputScrollFrameTemplate" then frame.EditBox = CreateFrame("EditBox", nil, frame) end
    return frame
end

StaticPopupDialogs = {}
UISpecialFrames = {}
local refreshes = 0
local appearance = {categories = {}}
local ns = {
    HasRemovalUndo = function() return false end,
    PlayerHasCategory = function(record, key) return record.categories[key] == true end,
    PlayerLastSighting = function(record) return record.lastSightingAt end,
    SetPlayerAvoided = function(key, record, avoided)
        assert(key == "Sample-Player-CAMWOW1" and record == appearance)
        record.categories.avoid = avoided
    end,
    GetCategoryPlayers = function()
        refreshes = refreshes + 1
        return {{key = "Sample-Player-CAMWOW1", name = "Sample Player", realm = "CAMWOW1", appearance = appearance}}
    end,
}
for _, module in ipairs({"Safety", "Categories", "Windows", "Presence", "PlayerList"}) do
    assert(loadfile("KnownPlayers/" .. module .. ".lua"))("KnownPlayers", ns)
end

local settingsPage = {}
ns.OpenPlayerList("party", settingsPage)
local list = assert(named.KnownPlayersPartyListWindow)
assert(refreshes == 1 and list:IsShown())
local avoidAction
for _, button in ipairs(buttons) do
    if button.tooltip == "Add to Avoid" then avoidAction = button; break end
end
assert(avoidAction and avoidAction.point[2] == avoidAction.parent.favoriteButton)
assert(avoidAction.icon.texturePath == "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
assert(avoidAction.parent.removeButton.point[2] == avoidAction)
avoidAction.scripts.OnClick()
assert(appearance.categories.avoid)
ns.OpenPlayerList("party", settingsPage)
assert(refreshes == 2 and avoidAction.tooltip == "Remove from Avoid")
edits[1]:SetText(" sample-player ")
assert(labels[1]:GetText() == "1 players (1 shown)")
edits[1]:SetText("other-player")
assert(labels[1]:GetText() == "1 players (0 shown)")

local parent = CreateFrame("Frame")
parent.hideOtherWindows = true
ns.EnableWindowEscape(parent)
ns.ShowWindow(parent)
assert(parent:IsShown() and not list:IsShown())
ns.OpenPlayerList("party", settingsPage)
assert(list:IsShown() and not parent:IsShown() and refreshes == 5)
edits[1].scripts.OnEscapePressed(edits[1])
assert(parent:IsShown() and not list:IsShown())
ns.OpenPlayerList("party", settingsPage)
ns.CloseWindowsFromSettingsPage(settingsPage)
assert(parent:IsShown() and not list:IsShown())

local escapeFrame = assert(named[UISpecialFrames[1]])
assert(#UISpecialFrames == 1 and escapeFrame:IsShown())
ns.OpenPlayerList("party", settingsPage)
list.classFilter.IsMenuOpen = function() return true end
list.classFilter.CloseMenu = function(self) self.IsMenuOpen = function() return false end end
escapeFrame:Hide()
assert(list:IsShown() and not list.classFilter:IsMenuOpen())
escapeFrame:Hide()
assert(parent:IsShown() and not list:IsShown())
ns.OpenPlayerList("party", settingsPage)
list.CloseButton.scripts.OnClick(list.CloseButton)
assert(parent:IsShown() and not list:IsShown())
escapeFrame:Hide()
assert(not parent:IsShown() and not escapeFrame:IsShown())

-- Exercise the backup window's confirmation buttons and status through its frame scripts.
KnownPlayersDB = {players = {}, npcs = {["42"] = {name = "Synthetic NPC"}}, npcOverrides = {}}
KnownPlayersSettings = {trackBattleNetAssociations = false}
for _, module in ipairs({"Backups", "BackupWindow"}) do
    assert(loadfile("KnownPlayers/" .. module .. ".lua"))("KnownPlayers", ns)
end
local popup, popupAction
function StaticPopup_Show(dialog, _, _, action)
    popup, popupAction = dialog, action
end
local function Confirm()
    StaticPopupDialogs[popup].OnAccept(nil, popupAction)
end
local function Button(text)
    for _, button in ipairs(buttons) do
        if button:IsVisible() and (button:GetText() == text or (button.Text and button.Text:GetText() == text)) then
            return button
        end
    end
    error("Missing button " .. text)
end
local function Click(text)
    local button = Button(text)
    assert(button.enabled ~= false)
    button.scripts.OnClick(button)
end
local function HasLabel(text)
    for _, label in ipairs(labels) do
        if label:GetText():find(text, 1, true) then return true end
    end
    return false
end

-- All Players should explain empty results and keep History tied to the current row.
assert(loadfile("KnownPlayers/Database.lua"))("KnownPlayers", ns)
ns.OpenPlayerList("players", settingsPage)
local allPlayers = assert(named.KnownPlayersAllPlayersWindow)
local playerSearch = edits[#edits]
assert(allPlayers.classFilter.selectionText() == "All classes")
assert(HasLabel("No saved players yet"))

local name = "Synthetic Long Player Display Name"
local firstKey, secondKey = "synthetic-1", "synthetic-2"
KnownPlayersDB.players = {
    [firstKey] = {displayName = name, realm = "Synthetic Glade", categories = {trade = true, party = true},
        categoryFirstSeen = {trade = 1, party = 1}, lastSeen = 4},
    [secondKey] = {displayName = name, realm = "Synthetic Vale", categories = {party = true},
        categoryFirstSeen = {party = 2}, lastSeen = 3},
}
allPlayers.Refresh()
Click("None")
assert(HasLabel("Select at least one reason"))
Click("All")
playerSearch:SetText("Unmatched Realm")
assert(HasLabel("No matching players"))
playerSearch:SetText("")

local historyKey
local openHistory = ns.OpenPlayerHistory
ns.OpenPlayerHistory = function(key) historyKey = key end
local history = Button("History")
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetText = function(self, text) self.text = text end,
    Show = Noop,
    Hide = function(self) self.owner = nil end,
}
history.scripts.OnEnter(history)
assert(GameTooltip.text == name .. "\nSynthetic Vale")
Click("History")
assert(historyKey == secondKey, "Known for puts newer encounters first, ahead of alphabetical ties")
Click("Known for")
Click("History")
assert(historyKey == firstKey, "the Known for header reverses the default sort")

local mostRecent = Button("Most recent first")
mostRecent:SetChecked(true)
Click("Most recent first")
assert(GameTooltip.text == name .. "\nSynthetic Glade")
Click("History")
assert(historyKey == firstKey, "the activity sort uses the latest encounter")
ns.OpenPlayerList("players", settingsPage)
assert(mostRecent:GetChecked(), "raising an open list preserves its chosen sort")
playerSearch:SetText("Synthetic Glade")
assert(HasLabel("2 players (1 shown)"))
assert(GameTooltip.text == name .. "\nSynthetic Glade")
Click("History")
assert(historyKey == firstKey)
history.scripts.OnLeave(history)
assert(not GameTooltip:IsOwned(history))
playerSearch:SetText("")
allPlayers:Hide()
ns.OpenPlayerList("players", settingsPage)
Click("History")
assert(not mostRecent:GetChecked() and historyKey == secondKey, "reopening resets the sort to Known for")
KnownPlayersDB.players[firstKey].favorite = true
allPlayers.Refresh()
Click("History")
assert(historyKey == firstKey, "All Players keeps favorites at the top")
KnownPlayersDB.players[firstKey].favorite = nil
allPlayers:Hide()
ns.OpenPlayerList("party", settingsPage)
edits[1]:SetText("")
Click("History")
assert(historyKey == secondKey, "category lists also use Known for, newest first")
list:Hide()
GameTooltip = nil
ns.OpenPlayerHistory = openHistory

local historyRecord = KnownPlayersDB.players[firstKey]
historyRecord.note = "Existing personal note"
local encounterTime = time()
ns.RecordPlayerEncounter(historyRecord, "sighting", encounterTime, "Synthetic Zone")
historyRecord.encounters.oldTarget = {kind = "target", at = time()}
ns.OpenPlayerHistory(firstKey)
local editor = assert(named.KnownPlayersPlayerHistoryWindow)
assert(HasLabel("Encounter log")
    and HasLabel(date("%Y-%m-%d %H:%M", encounterTime) .. "  -  Seen nearby\n"
        .. "    As: Earlier history (character unknown)  |  Your location: Synthetic Zone"))
assert(not HasLabel("  -  Target"), "Target entries from earlier builds should stay hidden")
local logPanel
for _, frame in ipairs(frames) do
    if frame.template == "InsetFrameTemplate" and frame.parent == editor then logPanel = frame end
end
assert(logPanel and logPanel:IsVisible(), "Encounter history should have a bordered panel")
ns.RecordPlayerEncounter(historyRecord, "trade", time())
assert(HasLabel("  -  Opened trade"))
Click("Show note")
assert(not logPanel:IsShown())
local note = edits[#edits - 1]
assert(note:GetText() == "Existing personal note")
note:SetText("Synthetic draft")
KnownPlayersDB.players[firstKey] = nil
Click("Save")
assert(editor:IsShown() and note:GetText() == "Synthetic draft")
assert(HasLabel("This player record is no longer available"))
KnownPlayersDB.players[firstKey] = historyRecord
Click("Save")
assert(not editor:IsShown() and historyRecord.note == "Synthetic draft")
KnownPlayersDB.players = {}

-- Contact actions use the selected character and cancel if a row is reused.
assert(loadfile("KnownPlayers/Identity.lua"))("KnownPlayers", ns)
local contactMenu, whispered, invited
MenuUtil = {CreateContextMenu = function(_, build)
    contactMenu = {}
    build(nil, {
        CreateTitle = Noop,
        CreateButton = function(_, label, action)
            local button = {action = action, enabled = true, SetEnabled = frameMethods.SetEnabled}
            contactMenu[label] = button
            return button
        end,
    })
end}
ChatFrameUtil = {SendTell = function(name) whispered = name end}
C_PartyInfo = {InviteUnit = function(name) invited = name end}
local function ContactMenu(row)
    row.scripts.OnMouseUp(row, "RightButton")
    return contactMenu
end
local directKey, aliasKey = "Fixture-Contact-CAMWOW1", "guid:Player-1-00000001"
KnownPlayersDB.players = {
    [directKey] = {displayName = "Fixture Contact", realm = "CAMWOW1", categories = {party = true}},
    [aliasKey] = {displayName = "Fixture Other", surname = "Other", categories = {party = true}},
}
ns.OpenPlayerList("players", settingsPage)
playerSearch:SetText("Fixture Contact")
local contactRow = Button("History").parent
contactRow.scripts.OnMouseUp(contactRow, "LeftButton")
assert(not contactMenu)
local contact = ContactMenu(contactRow)
assert(contact.Whisper.enabled and contact["Invite to Party"].enabled and not whispered and not invited)
contact.Whisper.action()
assert(whispered == directKey and not invited)
playerSearch:SetText("Fixture Other")
contact["Invite to Party"].action()
assert(not invited, "An open menu must not act on a reused row")
ContactMenu(contactRow)["Invite to Party"].action()
assert(invited == "Fixture-Other", "GUID-based records should use their character name for contact")
ns.OpenPlayerList("party", settingsPage)
edits[1]:SetText("Fixture Contact")
ContactMenu(Button("History").parent)["Invite to Party"].action()
assert(invited == directKey)
KnownPlayersDB.players["Fixture-Other"] = {
    displayName = "Fixture Other", surname = "Other", categories = {party = true},
}
ns.InvalidateIdentityIndex()
edits[1]:SetText("Fixture Other")
contact = ContactMenu(Button("History").parent)
assert(contact.Whisper.enabled and contact["Invite to Party"].enabled)
contact.Whisper.action()
contact["Invite to Party"].action()
assert(whispered == "Fixture-Other" and invited == "Fixture-Other",
    "Try the displayed character name even when multiple saved records share it")

ns.ScanBattleNetFriends = Noop
ns.GetAssociatedCharacters = function()
    return {
        {key = "Fixture-Alpha-CAMWOW1", name = "Fixture Alpha", realm = "CAMWOW1",
            firstSeen = 1, linkedPlayerKey = directKey, appearance = {}},
        {key = "Fixture-Alt-CAMWOW1", name = "Fixture Alt", realm = "CAMWOW1",
            firstSeen = 2, linkedPlayerKey = directKey, appearance = {}},
    }
end
ns.OpenPlayerList("associated", settingsPage)
ContactMenu(Button("Linked History").parent).Whisper.action()
assert(whispered == "Fixture-Alt-CAMWOW1", "the newest alt should appear first and use its displayed name for contact")
named.KnownPlayersAssociatedListWindow:Hide()
allPlayers:Hide()
list:Hide()
KnownPlayersDB.players = {}
ns.InvalidateIdentityIndex()
MenuUtil, ChatFrameUtil, C_PartyInfo = nil, nil, nil

-- Presence updates leave row order and saved encounter history alone.
local presenceEvents
for _, frame in ipairs(frames) do
    if frame.events.FRIENDLIST_UPDATE and frame.events.UNIT_CONNECTION then presenceEvents = frame; break end
end
assert(presenceEvents)
local targetGUID = "Player-1-00000003"
local targetKey = "Fixture-Presence"
local encounter = time() - 180
local tracked = {displayName = "Fixture Presence", surname = "Presence", guid = targetGUID,
    categories = {party = true}, categoryLastSeen = {party = encounter}, lastSeen = time()}
KnownPlayersDB.players[targetKey] = tracked
ns.InvalidateIdentityIndex()
local friends = {{name = "Fixture Presence", guid = targetGUID, connected = true}}
C_FriendList = {
    GetNumFriends = function() return #friends end,
    GetFriendInfoByIndex = function(index) return friends[index] end,
}
ns.OpenPlayerList("players", settingsPage)
playerSearch:SetText("Fixture Presence")
local dot = Button("History").parent.presenceDot
assert(dot.online == true and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Green")
friends[1].connected = false
presenceEvents.scripts.OnEvent(presenceEvents, "FRIENDLIST_UPDATE")
assert(dot.online == false and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Red")
friends[1].guid = "Player-1-00000004"
presenceEvents.scripts.OnEvent(presenceEvents, "FRIENDLIST_UPDATE")
assert(dot.online == nil and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Gray")
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetText = function(self, text) self.text = text end,
    Show = Noop,
    Hide = function(self) self.owner = nil end,
}
dot.scripts.OnEnter(dot)
assert(GameTooltip.text == "Online status unknown\nLast seen 3m ago\n" .. date("%x %X", encounter)
    and tracked.categoryLastSeen.party == encounter)

local savedTime = time
local presenceTime = time()
time = function() return presenceTime end
local expiryHandler
C_Timer = {After = function(delay, callback)
    assert(delay == 1800 - 180 or delay == 1800)
    expiryHandler = callback
end}
ns.RecordPlayerEncounter(tracked, "whisper", presenceTime)
assert(dot.color == "Gray", "a recent whisper supplies no local sighting")
local seenAt = presenceTime - 180
ns.RecordPlayerEncounter(tracked, "sighting", seenAt, "Synthetic Zone")
assert(dot.color == "Blue" and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Red"
    and dot.texture.desaturated and dot.texture.color[1] == 0.14 and dot.texture.color[2] == 0.74
    and dot.texture.color[3] == 1)
assert(dot.blueLight:IsShown() and dot.blueLight.texturePath == dot.texture.texturePath
    and dot.blueLight.desaturated and dot.blueLight.blendMode == "ADD")
assert(GameTooltip.text == "Seen within the last 30 minutes\nLast seen 3m ago\n" .. date("%x %X", seenAt))
seenAt = presenceTime
ns.RecordPlayerEncounter(tracked, "sighting", seenAt, "Synthetic Zone")
assert(dot.lastSighting == seenAt and GameTooltip.text == "Seen within the last 30 minutes\nLast seen 0m ago\n" .. date("%x %X", seenAt))
friends[1].guid = targetGUID
presenceEvents.scripts.OnEvent(presenceEvents, "FRIENDLIST_UPDATE")
assert(dot.color == "Red" and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Red" and dot.texture.color[1] == 1,
    "explicit offline status restores the red indicator after a sighting")
assert(not dot.blueLight:IsShown() and not dot.texture.desaturated)
friends[1].connected = true
presenceEvents.scripts.OnEvent(presenceEvents, "FRIENDLIST_UPDATE")
assert(dot.color == "Green")
friends[1].guid = "Player-1-00000004"
presenceEvents.scripts.OnEvent(presenceEvents, "FRIENDLIST_UPDATE")
assert(dot.color == "Blue")
presenceTime = seenAt + 1800
expiryHandler()
assert(dot.color == "Gray" and dot.texture.texturePath == "Interface\\COMMON\\Indicator-Gray"
    and GameTooltip.text == "Online status unknown\nLast seen 30m ago\n" .. date("%x %X", seenAt))
assert(not dot.blueLight:IsShown() and not dot.texture.desaturated)
C_Timer = nil

UnitFullName = function() return "Fixture", "Presence" end
UnitGUID = function() return targetGUID end
local groupOnline = true
UnitIsConnected = function() return groupOnline end
UnitIsPlayer = function(unit) return unit == "target" end
presenceEvents.scripts.OnEvent(presenceEvents, "PLAYER_TARGET_CHANGED")
assert(dot.online == true and GameTooltip.text == "Online")
UnitIsPlayer = nil
presenceEvents.scripts.OnEvent(presenceEvents, "PLAYER_TARGET_CHANGED")
assert(dot.online == nil, "Clearing the target removes its connection evidence")
GetNumGroupMembers = function() return 2 end
presenceEvents.scripts.OnEvent(presenceEvents, "GROUP_ROSTER_UPDATE")
assert(dot.online == true and GameTooltip.text == "Online")
groupOnline = false
presenceEvents.scripts.OnEvent(presenceEvents, "UNIT_CONNECTION", "party1")
assert(dot.online == false and GameTooltip.text == "Offline")
UnitFullName, UnitGUID, GetNumGroupMembers, UnitIsConnected = nil, nil, nil, nil

IsInGuild = function() return true end
Enum = {ClubMemberPresence = {Online = 1, Away = 2, Busy = 3, Offline = 4, OnlineMobile = 5}}
local guildMember = {guid = targetGUID, name = "Fixture Presence", presence = 4}
C_Club = {
    GetGuildClubId = function() return 17 end,
    GetClubMembers = function() return {21} end,
    GetMemberInfo = function() return guildMember end,
}
presenceEvents.scripts.OnEvent(presenceEvents, "GUILD_ROSTER_UPDATE")
assert(dot.online == false)
guildMember.presence = 2
presenceEvents.scripts.OnEvent(presenceEvents, "CLUB_MEMBER_PRESENCE_UPDATED")
assert(dot.online == true)
guildMember.presence = 5
presenceEvents.scripts.OnEvent(presenceEvents, "CLUB_MEMBER_PRESENCE_UPDATED")
assert(dot.online == nil)

local selfGUID = "Player-1-00000006"
local roster = {
    {[1] = "Fixture Self", [9] = true, [14] = false, [17] = selfGUID},
    {[1] = "Fixture Presence", [9] = false, [14] = false, [17] = targetGUID},
}
UnitGUID = function(unit) if unit == "player" then return selfGUID end end
GetNumGuildMembers = function() return #roster end
GetGuildRosterInfo = function(index) return unpack(roster[index], 1, 17) end
presenceEvents.scripts.OnEvent(presenceEvents, "GUILD_ROSTER_UPDATE")
assert(dot.online == false)
roster[2][9] = true
presenceEvents.scripts.OnEvent(presenceEvents, "GUILD_ROSTER_UPDATE")
assert(dot.online == true)
UnitGUID, GetNumGuildMembers, GetGuildRosterInfo = nil, nil, nil
IsInGuild, Enum, C_Club, C_FriendList = nil, nil, nil, nil

WOW_PROJECT_ID = 99
BNConnected = function() return true end
BNGetNumFriends = function() return 1 end
local gameAccount = {clientProgram = "WoW", wowProjectID = 99, isInCurrentRegion = true,
    isOnline = true, playerGuid = targetGUID, characterName = "Fixture Presence"}
C_BattleNet = {GetFriendAccountInfo = function() return {gameAccountInfo = gameAccount} end}
presenceEvents.scripts.OnEvent(presenceEvents, "BN_FRIEND_ACCOUNT_ONLINE")
assert(dot.online == true)
gameAccount.characterName, gameAccount.playerGuid = "Fixture Another", "Player-1-00000005"
presenceEvents.scripts.OnEvent(presenceEvents, "BN_FRIEND_INFO_CHANGED")
assert(dot.online == nil, "A friend switching characters should leave the saved character's status unknown")
gameAccount.characterName, gameAccount.playerGuid, gameAccount.isInCurrentRegion = "Fixture Presence", targetGUID, false
presenceEvents.scripts.OnEvent(presenceEvents, "BN_FRIEND_INFO_CHANGED")
assert(dot.online == nil)
WOW_PROJECT_ID, BNConnected, BNGetNumFriends, C_BattleNet = nil, nil, nil, nil
time = savedTime
dot.scripts.OnLeave(dot)
GameTooltip = nil
allPlayers:Hide()
KnownPlayersDB.players = {}
ns.InvalidateIdentityIndex()

local manual = assert(ns.CreateRestorePoint("manual", "Manual backup", {npcs = true}))
local automatic = assert(ns.CreateRestorePoint("automatic", "Automatic backup", {npcs = true}))
ns.OpenBackupWindow()
Click("Delete Restore Point")
assert(ns.GetRestorePoint("manual") == manual)
Confirm()
assert(not ns.GetRestorePoint("manual") and ns.GetRestorePoint("automatic") == automatic)
Click("Restore Selected")
local clearRemovalUndo = ns.ClearRemovalUndo
ns.ClearRemovalUndo = function() end
ns.InvalidateIdentityIndex = Noop
ns.PruneUnlinkedBattleNetData = Noop
ns.RefreshKnownNameplates = function() error("Synthetic refresh failure") end
local refreshLists = ns.RefreshPlayerListWindows
ns.RefreshPlayerListWindows = function() end
KnownPlayersDB.npcs = {["43"] = {name = "Previous NPC"}}
Confirm()
assert(KnownPlayersDB.npcs["42"] and ns.GetRestorePoint("automatic").sections.npcs.records["43"])
assert(HasLabel("Backup restored. Some views could not refresh."))
Click("Delete Restore Point")
Confirm()
assert(not ns.GetRestorePoint("automatic") and Button("Delete Restore Point").enabled == false)

-- After a partial automatic restore, the UI selects the original point for the next section.
KnownPlayersDB.players[firstKey] = historyRecord
local source = assert(ns.CreateRestorePoint("automatic", "Before replacing", {players = true, npcs = true}))
KnownPlayersDB.players = {}
Click("Export")
Click("Restore Points")
local historyCheck = Button("Player history")
historyCheck:SetChecked(false)
historyCheck.scripts.OnClick(historyCheck)
Click("Restore Selected")
Confirm()
assert(ns.GetRestorePoint("restoreSource") == source and not KnownPlayersDB.players[firstKey])
local restoreDropdown = dropdowns[#dropdowns]
assert(restoreDropdown.selectionText():find("Original restore point", 1, true))
local npcCheck = Button("Saved NPCs")
npcCheck:SetChecked(false)
npcCheck.scripts.OnClick(npcCheck)
Click("Restore Selected")
Confirm()
assert(KnownPlayersDB.players[firstKey].note == "Synthetic draft")
KnownPlayersDB.players = {}

local conversionCalls = 0
ns.RefreshKnownNameplates = function() end
ns.ConvertPlayerNames = function()
    conversionCalls = conversionCalls + 1
    assert(ns.CreateRestorePoint("automatic", "Before converting player names", {players = true}))
    return 2, 1
end
Click("Convert Player Names")
assert(popup == "KNOWNPLAYERS_CONVERT_PLAYER_NAMES" and conversionCalls == 0)
Confirm()
assert(conversionCalls == 1 and HasLabel("Converted 2 saved player names. Skipped 1"))
assert(Button("Restore Selected").enabled and ns.GetRestorePoint("automatic").sections.players)

-- Run both transfer pages with the same payload, including the reveal fallback.
local serialized
local payload = string.rep("A", 4 * 1024 * 1024 - 256)
C_EncodingUtil = {
    SerializeCBOR = function(snapshot) serialized = snapshot; return payload end,
    DeserializeCBOR = function(text) if text == payload then return serialized end end,
    EncodeBase64 = function(text) return text end,
    DecodeBase64 = function(text) return text end,
}
local exportEdit, importEdit = edits[#edits - 1], edits[#edits]
KnownPlayersSettings.trackBattleNetAssociations = true
KnownPlayersDB.players["Synthetic-CAMWOW1"] = {note = "Synthetic note", categories = {manual = true}}
Click("Export")
assert(exportEdit.parent:GetAlpha() == 0 and Button("Show Backup Text").enabled == false)
assert(Button("Settings"):GetChecked() and Button("Player history"):GetChecked() and Button("Saved NPCs"):GetChecked())
Click("Prepare to Copy")
assert(serialized.sections.players.records["Synthetic-CAMWOW1"].note == "Synthetic note")
local copied = "KnownPlayers:1:" .. payload
assert(exportEdit.focused and exportEdit:GetText() == copied and exportEdit.selectedText == copied)
assert(exportEdit.parent:GetAlpha() == 0)
assert(select(4, exportEdit:GetHighlightColor()) == 0, "Masked export still renders a text selection")
assert(HasLabel("Backup ready. Press Ctrl+C") and HasLabel("Settings, 1 player record, 1 saved NPC"))
Click("Show Backup Text")
assert(exportEdit.parent:GetAlpha() == 1 and exportEdit:GetText() == copied)
assert(table.concat({exportEdit:GetHighlightColor()}, ",") == "0.8,0.7,0.6,0.5")
Click("Hide Backup Text")
assert(exportEdit.parent:GetAlpha() == 0 and select(4, exportEdit:GetHighlightColor()) == 0)

KnownPlayersSettings.trackBattleNetAssociations = false
Click("Import")
assert(exportEdit:GetText() == "" and not exportEdit.focused)
Click("Paste Backup")
assert(importEdit.focused and importEdit.parent:GetAlpha() == 0)
importEdit:SetText(copied, true)
assert(not importEdit.focused and importEdit.parent:GetAlpha() == 0)
assert(HasLabel("Settings, 1 player record, 1 saved NPC") and HasLabel("Enable: Known Battle.net Alts"))
assert(not KnownPlayersSettings.trackBattleNetAssociations and Button("Merge").enabled)
Click("Show Backup Text")
assert(importEdit.parent:GetAlpha() == 1 and importEdit:GetText() == copied)
Click("Hide Backup Text")
local importSettings = Button("Settings")
importSettings:SetChecked(false)
importSettings.scripts.OnClick(importSettings)
assert(not HasLabel("Enable: Known Battle.net Alts") and Button("Merge").enabled)
Click("Paste Backup")
assert(importEdit.selectedText == copied)
assert(select(4, importEdit:GetHighlightColor()) == 0)
importEdit:SetText(copied:sub(1, 50), true)
assert(HasLabel("Could not read this backup") and Button("Replace Selected").enabled == false)
assert(Button("Import Settings").enabled == false and KnownPlayersDB.npcs["42"])
Click("Paste Backup")
importEdit:SetText(copied, true)
for _, label in ipairs({"Settings", "Player history"}) do
    local checkbox = Button(label)
    checkbox:SetChecked(false)
    checkbox.scripts.OnClick(checkbox)
end
Click("Merge")
assert(HasLabel("Import complete.") and importEdit:GetText() == "" and not importEdit.focused)
assert(Button("Import Settings").enabled == false and not KnownPlayersSettings.trackBattleNetAssociations)

Click("Export")
for _, label in ipairs({"Player history", "Saved NPCs"}) do
    local checkbox = Button(label)
    checkbox:SetChecked(false)
    checkbox.scripts.OnClick(checkbox)
end
Click("Prepare to Copy")
assert(serialized.sections.settings and not serialized.sections.players and not serialized.sections.npcs)

local now = 10
GetTime = function() return now end
assert(loadfile("KnownPlayers/NameplateCVars.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Settings.lua"))("KnownPlayers", ns)
ns.GetCategoryRetention = function() return nil end
ns.RefreshKnownNameplates = nil
ns.RefreshPlayerListWindows = refreshLists
KnownPlayersSettings.nameplateColorOrder = {"avoid"}
KnownPlayersSettings.trackAvoid = true

-- Build the actual Player Lists page without constructing the other tabs.
local function Upvalue(callback, name)
    local index = 1
    while true do
        local key, value = debug.getupvalue(callback, index)
        assert(key, "Could not find " .. name)
        if key == name then return value end
        index = index + 1
    end
end
local tabs = Upvalue(ns.CreateSettingsPanel, "CreateSettingsTabs")
local pages = Upvalue(tabs, "SETTINGS_PAGES")
local buildPlayerPage
for _, page in ipairs(pages) do
    if page.title == "Player Lists" then buildPlayerPage = page.build; break end
end
assert(buildPlayerPage)(CreateFrame("Frame"))
local avoidCheckbox = Button("Avoid")
local labelButton
for _, button in ipairs(buttons) do
    if button.point and button.point[2] == avoidCheckbox.Text then labelButton = button; break end
end
assert(labelButton and avoidCheckbox:GetChecked())
for _ = 1, 6 do
    labelButton.scripts.OnClick(labelButton)
    now = now + 3
end
assert(avoidCheckbox.Text:GetText() == "Avoid")
for _ = 1, 5 do
    labelButton.scripts.OnClick(labelButton)
    now = now + 0.25
end
assert(avoidCheckbox.Text:GetText() == "Avoid")
labelButton.scripts.OnClick(labelButton)
assert(avoidCheckbox.Text:GetText() == "Shitbags" and labelButton:IsShown())
assert(KnownPlayersSettings.trackAvoid and KnownPlayersSettings.useAlternateAvoidName)
avoidCheckbox:SetChecked(false)
avoidCheckbox.scripts.OnClick(avoidCheckbox)
assert(not KnownPlayersSettings.trackAvoid)
ns.OpenPlayerList("avoid")
local avoidList = named.KnownPlayersAvoidListWindow
assert(avoidList.TitleText:GetText() == "KnownPlayers - Shitbags")
for _ = 1, 6 do
    labelButton.scripts.OnClick(labelButton)
    now = now + 0.25
end
assert(avoidCheckbox.Text:GetText() == "Avoid" and avoidList.TitleText:GetText() == "KnownPlayers - Avoid")
assert(not KnownPlayersSettings.trackAvoid and not KnownPlayersSettings.useAlternateAvoidName)

do
    local firstNPCFrame = #frames + 1
    assert(loadfile("KnownPlayers/NPC.lua"))("KnownPlayers", ns)
    ns.ClearRemovalUndo = clearRemovalUndo
    KnownPlayersDB.npcs = {
        ["1201"] = {name = "Fixture Keeper", favorite = true, firstSeen = time() - 600},
        ["1202"] = {name = "Fixture Smith", firstSeen = time() - 300,
            title = "Master Armorer", location = {zone = "Fixture Zone", subzone = "Fixture Subzone"}},
    }
    KnownPlayersDB.npcOverrides = {
        ["1202"] = {name = "Fixture Smith", mode = "hide"},
        ["1203"] = {name = "Fixture Override", mode = "show"},
    }
    ns.OpenPlayerList("npc", settingsPage)
    local npcList = assert(named.KnownPlayersRememberedNPCsListWindow)
    assert(npcList:IsShown() and not named.KnownPlayersNPCManagerWindow)
    assert(HasLabel("2 remembered NPCs (2 shown)") and not HasLabel("Fixture Override"))
    local originalUnitExists, originalUnitIsPlayer, originalUnitName, originalUnitGUID =
        UnitExists, UnitIsPlayer, UnitName, UnitGUID
    function UnitExists(unit) return unit == "target" end
    function UnitIsPlayer() return false end
    function UnitName() return "Fixture Keeper" end
    function UnitGUID() return "Creature-0-0-0-0-1201-0000000001" end
    ns.GetLocalZone = function() return "Fixture Backfilled Zone" end
    frames[firstNPCFrame].scripts.OnEvent()
    UnitExists, UnitIsPlayer, UnitName, UnitGUID = originalUnitExists, originalUnitIsPlayer, originalUnitName, originalUnitGUID
    assert(KnownPlayersDB.npcs["1201"].location.zone == "Fixture Backfilled Zone")
    assert(HasLabel("Fixture Backfilled Zone"))
    local search = edits[#edits]
    assert(search.parent == npcList)
    search:SetText(" keeper ")
    assert(HasLabel("2 remembered NPCs (1 shown)"))
    search:SetText("Armorer")
    assert(HasLabel("2 remembered NPCs (1 shown)"))
    search:SetText("Fixture Subzone")
    assert(HasLabel("2 remembered NPCs (1 shown)"))
    search:SetText("1202")
    local row
    for _, frame in ipairs(frames) do
        if frame.nameText and frame.idText and frame:IsVisible() and frame.idText:GetText() == "1202" then row = frame end
    end
    assert(row and row.nameText:GetText() == "Fixture Smith")
    assert(row.titleText:GetText() == "Master Armorer")
    assert(row.locationText:GetText() == "Fixture Zone\nFixture Subzone")
    row.favoriteButton.scripts.OnClick()
    assert(KnownPlayersDB.npcs["1202"].favorite)
    row.favoriteButton.scripts.OnClick()
    row.removeButton.scripts.OnClick()
    assert(not KnownPlayersDB.npcs["1202"] and KnownPlayersDB.npcOverrides["1202"].mode == "hide")
    assert(npcList.undoButton.enabled)
    npcList.undoButton.scripts.OnClick()
    assert(KnownPlayersDB.npcs["1202"].title == "Master Armorer"
        and KnownPlayersDB.npcs["1202"].location.zone == "Fixture Zone")

    for _, button in ipairs(buttons) do
        if button.parent == npcList and button:GetText() == "Clear List" then button.scripts.OnClick() end
    end
    assert(popup == "KNOWNPLAYERS_CLEAR_REMEMBERED_NPCS")
    Confirm()
    assert(KnownPlayersDB.npcs["1201"].favorite and not KnownPlayersDB.npcs["1202"])
    assert(KnownPlayersDB.npcOverrides["1202"].mode == "hide" and KnownPlayersDB.npcOverrides["1203"].mode == "show")
    assert(ns.GetRestorePoint("automatic").sections.npcs.records["1202"].name == "Fixture Smith")
    ns.CloseWindowsFromSettingsPage(settingsPage)
    assert(not npcList:IsShown())
end

print("Player list and backup window behavior checks passed.")
