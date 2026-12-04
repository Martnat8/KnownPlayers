-- Run from the repository root with Lua 5.1. Model the guild and map API shapes.
local ns, eventFrame, CreateMapWidget = {}
function CreateFrame(_, _, parent, template)
    if parent then return CreateMapWidget(parent, template) end
    eventFrame = {
        events = {},
        RegisterEvent = function(self, event) self.events[event] = true end,
        SetScript = function(self, key, callback) self[key] = callback end,
    }
    return eventFrame
end
local function Fire(event, ...)
    assert(eventFrame.events[event])
    eventFrame:OnEvent(event, ...)
end
function Mixin(target, ...)
    for index = 1, select("#", ...) do
        for key, value in pairs(select(index, ...)) do target[key] = value end
    end
    return target
end
function CreateFromMixins(source) return Mixin({}, source) end
local inaccessible = {}
function canaccessvalue(value) return value ~= inaccessible end
local localZone = "Synthetic Zone A"
function GetRealZoneText() return localZone end
local guildID = 10
function IsInGuild() return guildID ~= nil end
local groupSize, raid = 0, false
function GetNumGroupMembers() return groupSize end
function IsInRaid() return raid end
function UnitGUID() return "Player-Test-Self" end
local now, rosterRequests = 0, 0
function GetTime() return now end
C_GuildInfo = {GuildRoster = function() rosterRequests = rosterRequests + 1 end}
local online = {Online = 1, Away = 2, Busy = 3, Offline = 4, OnlineMobile = 5}
Enum = {ClubMemberPresence = online, UIMapType = {Zone = 3}}
local function Member(zone, status, guid, name)
    return {zone = zone, presence = status or online.Online, guid = guid, name = name, isSelf = false}
end
local roster = {
    Member(localZone, online.Online, "Player-Test-1", "Zeta Fixture"),
    Member(localZone, online.Away, "Player-Test-1", "Zeta Fixture"),
    Member(localZone, online.Busy, nil, "Alpha Fixture"),
    Member(localZone, online.Offline),
    Member(localZone, online.OnlineMobile),
    Member(localZone),
    Member(localZone, online.Online, "Player-Test-Self"),
    Member(inaccessible),
    Member("Synthetic Zone B"),
    Member("Synthetic Ambiguous"),
    Member("Synthetic Broken"),
    Member(localZone),
    Member(localZone, online.Online, "Player-Test-Conflict"),
    Member("Synthetic Zone B", online.Online, "Player-Test-Conflict"),
}
roster[6].isRemoteChat, roster[12].isSelf = true, true
local ids = {1, 2, 3, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, inaccessible}
local rosterReads = 0
C_Club = {
    GetGuildClubId = function() return guildID end,
    GetClubMembers = function(id)
        assert(id == guildID)
        rosterReads = rosterReads + 1
        return ids
    end,
    GetMemberInfo = function(id, member)
        assert(id == guildID)
        return roster[member]
    end,
}

local function Map(id, parent, name)
    return {mapID = id, parentMapID = parent, name = name}
end
local maps = {
    [1] = Map(1, 0, "Root"),
    [2] = Map(2, 1, "Land"),
    [3] = Map(3, 1, "Other Land"),
    [4] = Map(4, 2, localZone),
    [5] = Map(5, 3, "Synthetic Zone B"),
    [6] = Map(6, 2, "Synthetic Ambiguous"),
    [7] = Map(7, 3, "Synthetic Ambiguous"),
    [8] = Map(8, 2, "Synthetic Broken"),
}
local zoneLookups = 0
C_Map = {
    GetMapInfo = function(id) return maps[id] end,
    GetMapChildrenInfo = function(root, mapType, recursive)
        assert(root == 1 and mapType == Enum.UIMapType.Zone and recursive)
        zoneLookups = zoneLookups + 1
        return {maps[4], maps[5], maps[6], maps[7], maps[8]}
    end,
    GetMapRectOnMap = function(zone, parent)
        if zone == 8 then return 0, 0, 0, 0 end
        assert(zone == 4 and parent == 2)
        return 0.125, 0.375, 0.25, 0.75
    end,
}

local added, acquired, pins = 0, 0, {}
local function Region()
    return {
        SetAllPoints = function() end,
        SetAtlas = function(self, atlas) self.atlas = atlas end,
        SetColorTexture = function(self, ...) self.color = {...} end,
        SetVertexColor = function(self, ...) self.color = {...} end,
        SetPoint = function(self, point, anchor, _, x, y)
            self.point, self.anchor, self.x, self.y = point, anchor, x, y
        end,
        GetFont = function() return "Synthetic Font" end,
        SetFont = function(self, _, _, outline) self.outline = outline end,
        SetJustifyH = function() end,
        SetWordWrap = function() end,
        SetTextColor = function(self, ...) self.color = {...} end,
        SetShadowColor = function() end,
        SetRotation = function() end,
        SetSize = function(self, width, height) self.width, self.height = width, height end,
        SetText = function(self, value) self.text = value end,
        GetUnboundedStringWidth = function(self) return #self.text * 5.5 end,
    }
end
local pinnedRoster
local function Noop() end
local widget = {
    SetFrameStrata = Noop, SetClampedToScreen = Noop,
    SetPoint = function(self, point, ...)
        self.points[point] = {...}
    end,
    ClearAllPoints = function(self) self.points = {} end,
    SetBackdrop = Noop, SetBackdropColor = Noop, SetBackdropBorderColor = Noop,
    SetWidth = function(self, width) self.width = width end,
    SetHeight = function(self, height) self.height = height end,
    SetSize = Noop, RegisterForClicks = Noop, SetHighlightTexture = Noop,
    CreateFontString = function(self, _, _, font)
        local region = Region()
        region.font = font
        table.insert(self.labels, region)
        return region
    end,
    GetEffectiveScale = function() return 1 end,
    UpdateScrollChildRect = Noop, SetVerticalScroll = Noop, SetScrollChild = Noop,
    IsMouseOver = function(self) return self.over end,
    SetScript = function(self, script, callback) self[script] = callback end,
    HookScript = function(self, script, callback) self[script] = callback end,
    EnableMouse = function(self, enabled) self.mouseEnabled = enabled end,
    EnableMouseWheel = function(self, enabled) self.mouseWheel = enabled end,
    RegisterEvent = function(self, event) self.event = event end,
    UnregisterEvent = function(self) self.event = nil end,
    Show = function(self) self.shown = true end,
    Hide = function(self)
        self.shown = false
        if self.OnHide then self:OnHide() end
    end,
    IsVisible = function(self) return self.shown and (not self.parent.IsVisible or self.parent:IsVisible()) end,
}
CreateMapWidget = function(parent, template)
    local frame = setmetatable({parent = parent, children = {}, labels = {}, points = {}, shown = true},
        {__index = widget})
    if parent.children then table.insert(parent.children, frame) end
    if template == "BackdropTemplate" then pinnedRoster = frame end
    if template == "UIPanelScrollFrameTemplate" then
        frame.ScrollBar = {SetShown = function(self, shown) self.shown = shown end,
            Hide = function(self) self.shown = false end}
    end
    return frame
end
local cursorX, cursorY = 300, 200
function GetCursorPosition() return cursorX, cursorY end
UIParent = {}
local function RosterRowWidget(index)
    return pinnedRoster.children[1].children[1].children[index]
end
local function RosterLine(index)
    local row = RosterRowWidget(index)
    return row and row.shown and row.label.text or nil
end

MapCanvasPinMixin = {
    CreateTexture = function(self)
        self.regions = self.regions or {}
        local texture = Region()
        self.regions[#self.regions + 1] = texture
        return texture
    end,
    CreateFontString = Region,
    SetSize = function() end,
    UseFrameLevelType = function(self, level) self.level = level end,
    SetIgnoreGlobalPinScale = function() end,
    SetScalingLimits = function() end,
    ApplyCurrentScale = function() end,
    GetPosition = function(self) return self.x, self.y end,
    SetPosition = function(self, x, y) self.x, self.y = x, y end,
    GetRight = function() return 158 end,
    GetTop = function() return 209 end,
    GetEffectiveScale = function() return 2 end,
    IsVisible = function(self) return self.zone ~= nil end,
    IsMouseOver = widget.IsMouseOver,
    OnReleased = function() end,
}
MapCanvasDataProviderMixin = {
    OnAdded = function(self, map) self.map = map end,
    GetMap = function(self) return self.map end,
    OnMapChanged = function(self) self:RefreshAllData() end,
}
local worldMap = {
    id = 2, visible = true,
    AddDataProvider = function(self, provider)
        added = added + 1
        self.provider = provider
        provider:OnAdded(self)
    end,
    RemoveAllPinsByTemplate = function(_, template)
        assert(template == "KnownPlayersGuildZonePinTemplate")
        for _, pin in pairs(pins) do pin:OnReleased() end
        pins = {}
    end,
    RemovePin = function(_, pin)
        pins[pin.zone] = nil
        pin:OnReleased()
    end,
    AcquirePin = function(_, template, zone, group, x, y)
        assert(template == "KnownPlayersGuildZonePinTemplate")
        acquired = acquired + 1
        local pin = CreateFromMixins(KnownPlayersGuildZonePinMixin)
        pin:OnLoad()
        pin:OnAcquired(zone, group, x, y)
        pins[zone] = pin
        return pin
    end,
    IsShown = function(self) return self.visible end,
    GetMapID = function(self) return self.id end,
}
local canvas = {width = 500, height = 250}
function canvas:GetWidth() return self.width end
function canvas:GetHeight() return self.height end
function worldMap:GetCanvas() return canvas end
function worldMap:GetCanvasScale() return self.scale end

local stitchedPins, stitchedAcquired = {}, 0
local mapWiseView = {visible = false, level = 4200}
function mapWiseView:IsVisible() return self.visible end
function mapWiseView:GetFrameLevel() return self.level end
function CreateFramePool(frameType, parent)
    assert(frameType == "FRAME" and (parent == canvas or parent == mapWiseView))
    local pooledPins = {}
    return {
        Acquire = function()
            stitchedAcquired = stitchedAcquired + 1
            local pin = table.remove(pooledPins)
            if pin then
                stitchedPins[pin] = true
                return pin, false
            end
            pin = {
                CreateTexture = Region,
                CreateFontString = Region,
                SetSize = function() end,
                SetMouseMotionEnabled = function() end,
                SetMouseClickEnabled = function(self, enabled) self.mouseClicks = enabled end,
                SetPassThroughButtons = function(self, button) self.passThrough = button end,
                SetScript = function(self, script, callback) self[script] = callback end,
                SetScale = function(self, scale) self.scale = scale end,
                GetScale = function(self) return self.scale end,
                IsVisible = function(self) return self.shown end,
                IsMouseOver = widget.IsMouseOver,
                SetFrameLevel = function(self, level) self.level = level end,
                GetFrameLevel = function(self) return self.level end,
                ClearAllPoints = function(self) self.x, self.y = nil, nil end,
                SetPoint = function(self, point, anchor, relativePoint, x, y)
                    assert(point == "CENTER" and anchor == parent and relativePoint == "TOPLEFT")
                    self.x, self.y, self.anchor = x, y, anchor
                end,
                Show = function(self) self.shown = true end,
            }
            stitchedPins[pin] = true
            return pin, true
        end,
        Release = function(_, pin)
            assert(stitchedPins[pin])
            pin.shown = false
            pin:ClearAllPoints()
            stitchedPins[pin] = nil
            table.insert(pooledPins, pin)
        end,
    }
end
local function GetStitchedPin(zone)
    for pin in pairs(stitchedPins) do
        if pin.zone == zone and pin.shown then return pin end
    end
end
assert(loadfile("KnownPlayers/Safety.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Categories.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Database.lua"))("KnownPlayers", ns)
StaticPopupDialogs = {}
assert(loadfile("KnownPlayers/PlayerList.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/ZoneRoster.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Locations.lua"))("KnownPlayers", ns)

KnownPlayersSettings, KnownPlayersDB = {}, {}
Fire("PLAYER_LOGIN")
assert(rosterReads == 0 and not next(KnownPlayersDB))
KnownPlayersSettings.showGuildLocationWorldMap = true
ns.RefreshGuildLocations()
assert(added == 0, "world map must be ready before registering the provider")
assert(rosterReads == 1 and rosterRequests == 1)
Fire("GUILD_ROSTER_UPDATE", true)
assert(rosterRequests == 1, "a response must not immediately request an additional roster")
now = 11
Fire("GUILD_ROSTER_UPDATE", true)
assert(rosterRequests == 2, "an eligible update refreshes the independent roster")
now, KnownPlayersSettings.trackGuild = 22, true
Fire("GUILD_ROSTER_UPDATE", true)
assert(rosterRequests == 2, "locations must not duplicate the history roster request")
WorldMapFrame = worldMap
Fire("ADDON_LOADED", "Blizzard_WorldMap")
local zonePin = pins[localZone]
assert(added == 1 and zonePin.countLabel.text == 2)
assert(#zonePin.regions == 13, "the marker should have one backing and a dashed ring")
local backing = zonePin.regions[1]
assert(backing.atlas == "WhiteCircle-RaidBlips" and backing.color[4] > 0.9)
assert(backing.width == 31 and backing.height == 31 and backing.point == "CENTER" and backing.anchor == zonePin)
for index = 2, #zonePin.regions do
    local dash = zonePin.regions[index]
    assert(dash.color[2] > dash.color[1] and dash.color[2] > dash.color[3])
end
local label = zonePin.countLabel
assert(label.outline == "OUTLINE" and label.color[1] == 1 and label.color[2] == 1 and label.color[3] == 1)
assert(label.point == "CENTER" and label.anchor == zonePin and label.x == 1 and label.y == 1)
assert(zonePin.x == 0.25 and zonePin.y == 0.5)
assert(not pins["Synthetic Zone B"] and not pins["Synthetic Ambiguous"] and not pins["Synthetic Broken"])
zonePin:OnMouseEnter()
assert(pinnedRoster.shown and pinnedRoster.pin == zonePin and not pinnedRoster.pinned
    and pinnedRoster.labels[1].text == "KnownPlayers in " .. localZone)
assert(pinnedRoster.labels[2].text == "Click to lock open." and pinnedRoster.labels[2].color[1] == 0.78)
assert(RosterLine(1) == "Guild list" and RosterLine(2) == "Alpha Fixture"
    and RosterLine(3) == "Zeta Fixture" and not RosterLine(4))
assert(not pinnedRoster.mouseEnabled and not RosterRowWidget(2).mouseEnabled and not pinnedRoster.event)
local preview, previewAnchor = pinnedRoster, pinnedRoster.points.TOPLEFT
local previewWidth, previewHeight = preview.width, preview.height
local previewRow = RosterRowWidget(2)
assert(previewAnchor[3] == 322 and previewAnchor[4] == 418, "anchor beside the marker using its scale")
zonePin:OnMouseClickAction("MiddleButton")
assert(not pinnedRoster.pinned)
assert(not zonePin:ShouldMouseButtonBePassthrough("RightButton"))
cursorX, cursorY = 310, 220
zonePin:OnMouseClickAction("RightButton")
zonePin:OnMouseLeave()
assert(pinnedRoster.zone == localZone and pinnedRoster.shown and pinnedRoster.pinned and pinnedRoster.pin == zonePin)
assert(pinnedRoster == preview and pinnedRoster.points.TOPLEFT == previewAnchor
    and pinnedRoster.width == previewWidth and pinnedRoster.height == previewHeight and RosterRowWidget(2) == previewRow,
    "pinning must reuse the preview's frame, rows, anchor, and dimensions")
assert(pinnedRoster.labels[2].text == "Right-click a player for actions." and pinnedRoster.mouseEnabled)
assert(pinnedRoster.event == "GLOBAL_MOUSE_DOWN" and not RosterRowWidget(1).mouseEnabled)
local headerWidth = math.ceil(math.max(#("KnownPlayers in " .. localZone), #"Right-click a player for actions.") * 5.5)
assert(pinnedRoster.width == headerWidth + 24, "the longest line sets the panel width plus padding")
local actionMenu, menuTitle, whispered, invited, openedHistory
ns.OpenPlayerHistory = function(key) openedHistory = key end
MenuUtil = {CreateContextMenu = function(owner, build)
    actionMenu = {actions = {}, order = {}, enabled = {}, over = true, IsMouseOver = widget.IsMouseOver,
        IsShown = function() return true end, GetOwnerRegion = function() return owner end}
    build(nil, {
        CreateTitle = function(_, title) menuTitle = title end,
        CreateButton = function(_, label, action)
            table.insert(actionMenu.order, label)
            actionMenu.actions[label] = action
            return {SetEnabled = function(_, enabled) actionMenu.enabled[label] = enabled end}
        end,
    })
    return actionMenu
end}
ChatFrameUtil = {SendTell = function(name) whispered = name end}
C_PartyInfo = {InviteUnit = function(name) invited = name end}
local alpha = RosterRowWidget(2)
assert(alpha.label.text == "Alpha Fixture" and alpha.mouseEnabled)
alpha:OnClick("RightButton")
assert(menuTitle == "Alpha Fixture")
assert(table.concat(actionMenu.order, ", ") == "Whisper, Invite to Party, View Player History")
assert(actionMenu.enabled["View Player History"] == false, "guild reports without saved history show a disabled entry")
actionMenu.actions["View Player History"]()
assert(not openedHistory)
pinnedRoster:OnEvent()
assert(pinnedRoster.shown, "a click on the contact menu must stay inside the pinned roster")
actionMenu.actions.Whisper()
actionMenu.actions["Invite to Party"]()
assert(whispered == "Alpha-Fixture" and invited == "Alpha-Fixture")
local longName = "Fixturelongfirst Fixturelongsurname"
roster[3].name = longName
Fire("GUILD_ROSTER_UPDATE", false)
assert(RosterRowWidget(2).label.text == longName)
assert(pinnedRoster.width == math.ceil(#longName * 5.5) + 24, "a longer name expands the panel")
whispered = nil
actionMenu.actions.Whisper()
assert(not whispered, "a recycled row must not contact the old recipient")
roster[3].name = "Alpha Fixture"
Fire("GUILD_ROSTER_UPDATE", false)
assert(pinnedRoster.width == headerWidth + 24, "the panel shrinks when the longer line disappears")
actionMenu.over, pinnedRoster.over = false, true
pinnedRoster:OnEvent()
assert(pinnedRoster.shown)
pinnedRoster.over = false
pinnedRoster:OnEvent()
assert(not pinnedRoster.shown and not pinnedRoster.event)
zonePin:OnMouseClickAction("LeftButton")
zonePin.over = true
pinnedRoster:OnEvent()
assert(pinnedRoster.shown, "mouse-down on the active marker leaves the toggle to its mouse-up handler")
zonePin:OnMouseClickAction("LeftButton")
assert(not pinnedRoster.shown and not pinnedRoster.event, "clicking the same bubble closes a pinned roster")
zonePin.over = false
local getUnitGUID = UnitGUID
function UnitGUID(unit)
    if unit == "party1" then return "Player-Test-Party" end
    return getUnitGUID(unit)
end
function UnitFullName(unit)
    if unit == "party1" then return "Alpha", "Fixture" end
end
groupSize = 2
Fire("GROUP_ROSTER_UPDATE")
assert(zonePin.countLabel.text == 1, "match a guild report without a GUID using the full character name")
function UnitFullName(unit)
    if unit == "party1" then return "Zeta", "Fixture" end
end
Fire("GROUP_ROSTER_UPDATE")
assert(zonePin.countLabel.text == 2, "do not match names that have different known GUIDs")
groupSize, UnitGUID = 0, getUnitGUID
zonePin:OnMouseEnter()
local hoverAnchor = pinnedRoster.points.TOPLEFT
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and acquired == 1, "an unchanged roster must leave a hovered pin in place")
assert(pinnedRoster.shown and pinnedRoster.pin == zonePin and pinnedRoster.points.TOPLEFT == hoverAnchor)
roster[3].name = "Beta Fixture"
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and zonePin.countLabel.text == 2 and RosterLine(2) == "Beta Fixture")
assert(zonePin.level == "PIN_FRAME_LEVEL_AREA_POI", "zone pins must draw above map art")
roster[3].presence = online.Offline
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and zonePin.countLabel.text == 1 and acquired == 1)
assert(pinnedRoster.shown and pinnedRoster.pin == zonePin and RosterLine(1) == "Guild list"
    and RosterLine(2) == "Zeta Fixture")
roster[1].presence, roster[2].presence = online.Offline, online.Offline
Fire("GUILD_ROSTER_UPDATE", false)
assert(not pins[localZone] and not pinnedRoster.shown, "an empty zone must release its pin and preview")
roster[1].presence = online.Online
Fire("GUILD_ROSTER_UPDATE", false)
worldMap.id = 4
worldMap.provider:OnMapChanged()
assert(pins[localZone].x == 0.5 and pins[localZone].y == 0.5)

-- Loading a compatible OpenMap after the native provider has run switches renderers.
local zoneA, zoneB = localZone, "Synthetic Zone B"
local callbacks, isStitched = {}, true
OpenMapAPI = {
    major = 1,
    version = 1,
    IsStitched = function() return isStitched end,
    ArtTopLevel = function() return 4000 end,
    WorldFromMap = function(mapID, x, y)
        assert(x == 0.5 and y == 0.5)
        if mapID == 4 then return 0.25, 0.5 end
        if mapID == 5 then return 0.75, 0.25 end
        if mapID == 8 then return math.huge, 0.5 end
        error("unexpected stitched zone")
    end,
    MapFromWorld = function(mapID, u, v)
        if mapID == 1 then return u, v end
        assert(mapID == 4)
        return (u - 0.125) * 4, (v - 0.375) * 4
    end,
    RegisterCallback = function(owner, event, method)
        assert(not callbacks[event])
        callbacks[event] = function() owner[method](owner, event) end
    end,
    UnregisterAllCallbacks = function() callbacks = {} end,
}
worldMap.scale = 2
Fire("ADDON_LOADED", "OpenMap")
assert(pins[zoneA] and not next(stitchedPins) and not next(callbacks), "old OpenMap must leave native markers available")
OpenMapAPI.version = 2
worldMap.id = 1
Fire("ADDON_LOADED", "OpenMap")
local stitchedA, stitchedB = assert(GetStitchedPin(zoneA)), assert(GetStitchedPin(zoneB))
assert(not next(pins) and stitchedAcquired == 2 and zoneLookups == 1)
assert(stitchedA.x == 250 and stitchedA.y == -250 and stitchedA.scale == 0.5 and stitchedA.level == 4001)
assert(stitchedB.x == 750 and stitchedB.y == -125 and stitchedB.countLabel.text == 1)
assert(not GetStitchedPin("Synthetic Broken") and not GetStitchedPin("Synthetic Ambiguous"))
stitchedA:OnMouseEnter()
assert(RosterLine(2) == "Zeta Fixture")
worldMap.id = 4
callbacks.OpenMap_ViewChanged()
assert(GetStitchedPin(zoneA) == stitchedA and pinnedRoster.pin == stitchedA and not pinnedRoster.pinned)
assert(stitchedA.x == 500 and stitchedA.y == -250 and GetStitchedPin(zoneB) == stitchedB)
assert(stitchedB.x == 2500 and stitchedB.y == 250, "stitched neighbors can be outside the host map")
worldMap.scale = 4
worldMap.provider:OnCanvasScaleChanged()
assert(stitchedA.scale == 0.25 and stitchedA.x == 1000 and stitchedB.y == 500)
canvas.width = 600
worldMap.provider:OnCanvasSizeChanged()
assert(stitchedA.x == 1200 and stitchedAcquired == 2 and zoneLookups == 1)
assert(stitchedA.mouseClicks and stitchedA.passThrough == nil)
stitchedA:OnMouseUp("LeftButton", false)
assert(pinnedRoster.shown and not pinnedRoster.pinned)
stitchedA:OnMouseUp("LeftButton", true)
assert(pinnedRoster.zone == zoneA)
stitchedA.over = true
pinnedRoster:OnEvent()
assert(pinnedRoster.shown)
stitchedA:OnMouseUp("RightButton", true)
assert(not pinnedRoster.shown, "right-click also closes an overlay bubble")
stitchedA.over = false
stitchedA:OnMouseUp("LeftButton", true)
pinnedRoster:OnEvent()
assert(not pinnedRoster.shown)
stitchedB:OnMouseUp("RightButton", true)
assert(pinnedRoster.zone == zoneB and not RosterRowWidget(2).mouseEnabled,
    "switch to a second zone and keep unidentified guild rows noninteractive")

worldMap.visible = false
worldMap.provider:OnHide()
callbacks.OpenMap_ViewChanged()
assert(not next(stitchedPins))
assert(not pinnedRoster.shown and not pinnedRoster.event)
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(not next(callbacks), "disabling with the map closed must detach the callbacks")
KnownPlayersSettings.showGuildLocationWorldMap = true
ns.RefreshGuildLocations()
assert(callbacks.OpenMap_ViewChanged and not next(stitchedPins))
worldMap.visible = true
worldMap.provider:RefreshAllData(true)
assert(GetStitchedPin(zoneA) and GetStitchedPin(zoneB) and not next(pins))
GetStitchedPin(zoneA):OnMouseUp("LeftButton", true)
isStitched = false
callbacks.OpenMap_StitchedChanged()
assert(not next(stitchedPins) and pins[zoneA] and pins[zoneA].x == 0.5)
assert(pinnedRoster.shown and pinnedRoster.pin == pins[zoneA], "reattach a pinned roster when the renderer replaces its marker")
isStitched = true
callbacks.OpenMap_StitchedChanged()
assert(GetStitchedPin(zoneA) and not next(pins))
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(not next(stitchedPins) and not next(pins) and not next(callbacks))
KnownPlayersSettings.showGuildLocationWorldMap = true
ns.RefreshGuildLocations()
assert(GetStitchedPin(zoneA) and not next(pins) and callbacks.OpenMap_ViewChanged)
OpenMapAPI = nil
ns.RefreshGuildLocations()
assert(pins[zoneA] and not next(stitchedPins) and not next(callbacks))

local ticker
C_Timer = {
    NewTicker = function(interval, refresh)
        assert(not ticker or ticker.cancelled)
        ticker = {refresh = refresh, Cancel = function(self) self.cancelled = true end}
        assert(interval > 0)
        return ticker
    end,
}
canvas.width, worldMap.scale = 500, 2
local paperMap = {id = "world"}
MapWiseAPI = {
    Map = {view = mapWiseView, pinLevel = 4210},
    Integration = {native = worldMap},
    db = {map = "world"},
    Data = {maps = {world = paperMap}, paperPoints = {world = {["5"] = {0.75, 0.25}}}},
    Project = function(spec, zoneID, x, y, terrain)
        assert(spec == paperMap and x == 0.5 and y == 0.5)
        if zoneID == "4" then return 0.25, 0.5 end
        if zoneID == "5" and terrain then return 1.25, -0.25 end
    end,
}
Fire("ADDON_LOADED", "MapWise")
assert(pins[zoneA] and ticker and not next(stitchedPins), "MapWise must own the visible view first")
mapWiseView.visible = true
ticker.refresh()
local wiseA, wiseB = assert(GetStitchedPin(zoneA)), assert(GetStitchedPin(zoneB))
assert(not next(pins) and wiseA.anchor == mapWiseView and wiseA.level == 4211)
assert(wiseB.x == 750 and wiseB.y == -125, "static paper can use MapWise's published map anchor")
wiseA:OnMouseUp("RightButton", true)
assert(pinnedRoster.zone == zoneA)
pinnedRoster:OnEvent()
assert(not pinnedRoster.shown)
MapWiseAPI.PaperAtlas = {
    state = {key = "world"},
    cityArt = {{id = 5, rect = {0.25, 0.25, 0.5, 0.5}}},
    CanvasPoint = function(_, x, y) return x * 2, y * 4 end,
}
ticker.refresh()
assert(GetStitchedPin(zoneB) == wiseB and wiseB.x == 750 and wiseB.y == -750,
    "project detached city artwork onto the continuous paper canvas")
MapWiseAPI.Map.active = true
ticker.refresh()
assert(GetStitchedPin(zoneB) == wiseB and wiseB.x == 1250 and wiseB.y == 125,
    "project terrain neighbors beyond the bounds of the host map")
MapWiseAPI.Integration.externalMapOwner = "OtherMap"
ticker.refresh()
assert(pins[zoneA] and not next(stitchedPins), "return to the native pins when MapWise yields")
MapWiseAPI.Integration.externalMapOwner = nil
ticker.refresh()
assert(GetStitchedPin(zoneA) and not next(pins))
worldMap.visible = false
worldMap.provider:OnHide()
assert(ticker.cancelled and not next(stitchedPins))
MapWiseAPI, C_Timer, worldMap.visible = nil, nil, true
worldMap.provider:RefreshAllData()
assert(pins[zoneA] and not next(stitchedPins))

worldMap.id = 5
worldMap.provider:OnMapChanged()
assert(pins[zoneB] and pins[zoneB].countLabel.text == 1)
roster[9].presence = online.Offline
Fire("CLUB_MEMBER_PRESENCE_UPDATED", guildID, 9)
assert(not pins[zoneB])
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(not next(pins) and added == 1)
guildID = nil
Fire("PLAYER_GUILD_UPDATE", "player")
worldMap.id = 4
assert(not next(KnownPlayersDB))

-- The native guild roster can be ready while the Communities API is unavailable.
guildID, C_Club = 10, nil
local function RosterRow(guid, area, online, mobile, name)
    return {[1] = name, [6] = area, [9] = online, [14] = mobile, [17] = guid}
end
local nativeRoster = {
    RosterRow("Player-Test-Self", localZone, true, false),
    RosterRow("Player-Test-Roster", localZone, true, false, inaccessible),
    RosterRow("Player-Test-Roster", localZone, true, false, "Native Fixture"),
    RosterRow("Player-Test-Other-Zone", "Synthetic Zone B", true, false),
    RosterRow("Player-Test-Offline", localZone, false, false),
    RosterRow("Player-Test-Mobile", localZone, true, true),
    RosterRow("Player-Test-Restricted", inaccessible, true, false),
    RosterRow("Player-Test-Conflict", localZone, true, false),
    RosterRow("Player-Test-Conflict", "Synthetic Zone B", true, false),
}
function GetNumGuildMembers() return #nativeRoster end
function GetGuildRosterInfo(index) return unpack(nativeRoster[index], 1, 17) end
KnownPlayersSettings.showGuildLocationWorldMap = true
ns.RefreshGuildLocations()
local nativePin = assert(pins[localZone], "draw the zone when only the regular guild roster has locations")
assert(nativePin.countLabel.text == 1 and nativePin.x == 0.5 and nativePin.y == 0.5)
nativePin:OnMouseEnter()
assert(RosterLine(1) == "Guild list" and RosterLine(2) == "Native Fixture")
local requestsBeforeOpen = rosterRequests
worldMap.provider:OnShow()
assert(rosterRequests == requestsBeforeOpen + 1, "opening the map requests the current roster")
worldMap.provider:OnShow()
assert(rosterRequests == requestsBeforeOpen + 1, "reopening must honor the roster request throttle")
nativeRoster[2][9], nativeRoster[3][9] = false, false
Fire("GUILD_ROSTER_UPDATE", false)
assert(not pins[localZone] and not next(KnownPlayersDB))
for index = 13, 1, -1 do
    nativeRoster[#nativeRoster + 1] = RosterRow("Player-Test-Large-" .. index,
        localZone, true, false, ("Fixture %02d"):format(index))
end
nativeRoster[#nativeRoster + 1] = RosterRow("Player-Test-Hidden-Name", localZone, true, false, inaccessible)
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone].countLabel.text == 14)
pins[localZone]:OnMouseEnter()
assert(RosterLine(2) == "Fixture 01" and RosterLine(14) == "Fixture 13"
    and RosterLine(15) == "1 roster name unavailable" and not RosterLine(16))
assert(not pinnedRoster.children[1].mouseWheel and not pinnedRoster.children[1].ScrollBar.shown)

local nearbyGUID = "Player-Test-Large-1"
local localGUID = "Player-Test-Local-Sighting"
local records = {
    [nearbyGUID] = {guid = nearbyGUID, categories = {manual = true, guild = true}},
    [localGUID] = {guid = localGUID, categories = {manual = true}},
}
local units = {player = "Player-Test-Self", nameplate1 = nearbyGUID, nameplate2 = localGUID, nameplate3 = "Player-Test-Unknown"}
local unitNames = {nameplate1 = "Fixture One", nameplate2 = "Local Fixture", nameplate3 = "Unknown Fixture"}
function UnitGUID(unit) return units[unit] end
ns.FindDirectKeyByGUID = function(guid) return records[guid] and guid end
ns.FindDirectKeyByName = function() end
ns.GetPlayer = function(key) return records[key] end
ns.HasPlayerCategory = function(record) return next(record.categories) ~= nil end
ns.PlayerHasCategory = function(record, category) return record.categories[category] == true end
ns.CategoryTrackingEnabled = function() return false end
ns.GetPlayerCategoryLabel = function(category) return category == "guild" and "Guild" end
ns.PlayerKeyFromUnit = function(unit)
    local displayName = unitNames[unit]
    return ns.NormalizeForeverPlayerName(displayName), displayName
end
local visiblePlates = {}
C_NamePlate = {GetNamePlates = function() return visiblePlates end}
local sightingTick
C_Timer = {NewTicker = function(interval, refresh)
    assert(interval == 2)
    sightingTick = {refresh = refresh, Cancel = function(self) self.cancelled = true end}
    return sightingTick
end}
KnownPlayersSettings.nameplateColorOrder = {"manual", "guild"}
ns.RefreshGuildLocations()
Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
Fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
assert(pins[localZone].countLabel.text == 15, "merge sightings and roster members by GUID")
local recent = "  |cffc8c8c8<1 min ago|r"
assert(RosterLine(1) == "Manually remembered list"
    and RosterLine(2) == "Fixture One" .. recent and RosterLine(3) == "Local Fixture" .. recent
    and RosterLine(4) == "Guild list" and not RosterLine(18),
    "show each named character under their highest-priority category")
pins[localZone]:OnMouseClickAction("LeftButton")
assert(pinnedRoster.children[1].mouseWheel)
assert(pinnedRoster.width == pinnedRoster.children[1].children[1].width + 40,
    "reserve extra width for the scrollbar only when the roster scrolls")
RosterRowWidget(2):OnClick("RightButton")
actionMenu.actions.Whisper()
assert(whispered == "Fixture-One")
assert(actionMenu.enabled["View Player History"])
actionMenu.actions["View Player History"]()
assert(openedHistory == nearbyGUID, "open the saved character history resolved by GUID")
local originalRecord = records[nearbyGUID]
records[nearbyGUID] = {guid = nearbyGUID, categories = {manual = true}}
openedHistory = nil
actionMenu.actions["View Player History"]()
assert(not openedHistory, "a menu from before a record replacement must not open the replacement")
records[nearbyGUID] = originalRecord
groupSize, units.party1, unitNames.party1 = 2, nearbyGUID, "Different Alias"
Fire("GROUP_ROSTER_UPDATE")
assert(pins[localZone].countLabel.text == 14 and RosterRowWidget(2).label.text == "Local Fixture" .. recent,
    "party GUID excludes both the roster report and sighting")
whispered = nil
actionMenu.actions.Whisper()
assert(not whispered, "a player who joined the group is no longer contactable from their old row")
actionMenu.actions["View Player History"]()
assert(not openedHistory, "an outdated map row must not open history")
raid, units.raid1, units.raid2, unitNames.raid2 = true, units.player, localGUID, "Local Fixture"
Fire("GROUP_ROSTER_UPDATE")
assert(pins[localZone].countLabel.text == 14 and RosterRowWidget(2).label.text == "Fixture One" .. recent,
    "raid roster replaces party roster without expiring an older still-valid sighting")
raid, groupSize = false, 0
Fire("GROUP_ROSTER_UPDATE")
assert(pins[localZone].countLabel.text == 15 and RosterRowWidget(3).label.text == "Local Fixture" .. recent)
actionMenu.over = false
pinnedRoster:OnEvent()
pins[localZone]:OnMouseEnter()
KnownPlayersSettings.mapLocationCategories = {manual = false}
ns.RefreshZoneMap()
assert(pins[localZone].countLabel.text == 14 and RosterLine(1) == "Guild list"
    and RosterLine(15) == "1 roster name unavailable" and not RosterLine(16),
    "use the next checked list and drop players with no checked list from the count")
KnownPlayersSettings.mapLocationCategories = {guild = false}
ns.RefreshZoneMap()
assert(pins[localZone].countLabel.text == 2 and RosterLine(1) == "Manually remembered list"
    and not RosterLine(4), "exclude unchecked guild rows, including reports with no visible name")
KnownPlayersSettings.mapLocationCategories = {manual = false, guild = false}
ns.RefreshZoneMap()
assert(not pins[localZone] and not pinnedRoster.shown, "remove the bubble when no checked category has players")
KnownPlayersSettings.mapLocationCategories = {}
KnownPlayersSettings.nameplateColorOrder = {"guild", "manual"}
ns.RefreshZoneMap()
pins[localZone]:OnMouseEnter()
assert(RosterLine(1) == "Guild list" and RosterLine(16) == "Manually remembered list"
    and RosterLine(17) == "Local Fixture" .. recent)
KnownPlayersSettings.mapSightingSeconds = 900
now = now + 300
sightingTick.refresh()
assert(RosterLine(17) == "Local Fixture  |cffc8c8c85 min ago|r"
    and pins[localZone].countLabel.text == 15, "update the hovered roster and honor the longer memory")
guildID = nil
Fire("PLAYER_GUILD_UPDATE", "player")
assert(pins[localZone].countLabel.text == 2, "draw nearby KnownPlayers without a guild")
KnownPlayersSettings.mapSightingSeconds = 30
ns.RefreshGuildLocations()
assert(not pins[localZone], "shortening map memory immediately expires sightings outside the new setting")
visiblePlates = {{unitToken = "nameplate2"}}
sightingTick.refresh()
assert(pins[localZone].countLabel.text == 1, "renew sightings of players still nearby")
records[localGUID].categories = {target = true}
KnownPlayersSettings.nameplateColorOrder = {"guild", "manual", "target"}
ns.RefreshZoneMap()
assert(not pins[localZone], "a target-only sighting is hidden by default")
KnownPlayersSettings.mapLocationCategories.target = true
ns.RefreshZoneMap()
assert(pins[localZone].countLabel.text == 1, "a player appears when their only list is checked")
KnownPlayersSettings.nameplateColorOrder = {"yell", "generalChat", "tradeChat", "guild", "manual", "target"}
for _, category in ipairs({"yell", "generalChat", "tradeChat"}) do
    KnownPlayersSettings.mapLocationCategories[category] = true
    records[localGUID].categories = {[category] = true}
    ns.RefreshZoneMap()
    assert(not pins[localZone], "public-chat-only sightings stay off the map even with a legacy setting")
end
records[localGUID].categories.manual = true
ns.RefreshZoneMap()
pins[localZone]:OnMouseEnter()
assert(pins[localZone].countLabel.text == 1 and RosterLine(1) == "Manually remembered list",
    "show players with both kinds of membership under a supported list")
pins[localZone]:OnMouseClickAction("LeftButton")
visiblePlates = {}
now = now + 30
sightingTick.refresh()
assert(not pins[localZone] and not next(KnownPlayersDB), "sightings must expire without writing history")
assert(pinnedRoster.shown and RosterRowWidget(1).label.text == "No players currently shown in this zone.")
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(sightingTick.cancelled and not pinnedRoster.shown)
print("Guild reports, nearby sightings, group exclusions, pinned rosters, and map placement checks passed.")
