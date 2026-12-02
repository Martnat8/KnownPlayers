-- Run from the repository root with Lua 5.1. Model the guild and map API shapes.
local ns, eventFrame = {}
function CreateFrame()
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
        SetTextColor = function(self, ...) self.color = {...} end,
        SetShadowColor = function() end,
        SetRotation = function() end,
        SetSize = function(self, width, height) self.width, self.height = width, height end,
        SetText = function(self, value) self.text = value end,
    }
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
    OnReleased = function() end,
}
GameTooltip = {
    SetOwner = function(self, owner)
        self.owner = owner
        self.ownerChanges = (self.ownerChanges or 0) + 1
    end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetText = function(self, title) self.title, self.lines = title, {} end,
    AddLine = function(self, line) table.insert(self.lines, line) end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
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
                SetMouseClickEnabled = function() end,
                SetScript = function() end,
                SetScale = function(self, scale) self.scale = scale end,
                GetScale = function(self) return self.scale end,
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
assert(GameTooltip.shown and GameTooltip.title == "KnownPlayers in " .. localZone)
assert(GameTooltip.lines[1] == "Guild list"
    and GameTooltip.lines[2] == "Alpha Fixture" and GameTooltip.lines[3] == "Zeta Fixture" and #GameTooltip.lines == 3)
local tooltipOwners = GameTooltip.ownerChanges
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and acquired == 1, "an unchanged roster must leave a hovered pin in place")
assert(GameTooltip.shown and GameTooltip:IsOwned(zonePin) and GameTooltip.ownerChanges == tooltipOwners)
roster[3].name = "Beta Fixture"
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and zonePin.countLabel.text == 2 and GameTooltip.lines[2] == "Beta Fixture")
assert(zonePin.level == "PIN_FRAME_LEVEL_AREA_POI", "zone pins must draw above map art")
roster[3].presence = online.Offline
Fire("GUILD_ROSTER_UPDATE", false)
assert(pins[localZone] == zonePin and zonePin.countLabel.text == 1 and acquired == 1)
assert(GameTooltip.shown and GameTooltip:IsOwned(zonePin) and GameTooltip.lines[1] == "Guild list"
    and GameTooltip.lines[2] == "Zeta Fixture")
roster[1].presence, roster[2].presence = online.Offline, online.Offline
Fire("GUILD_ROSTER_UPDATE", false)
assert(not pins[localZone] and not GameTooltip.shown, "an empty zone must release its pin and tooltip")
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
assert(GameTooltip.lines[2] == "Zeta Fixture")
worldMap.id = 4
callbacks.OpenMap_ViewChanged()
assert(GetStitchedPin(zoneA) == stitchedA and GameTooltip:IsOwned(stitchedA))
assert(stitchedA.x == 500 and stitchedA.y == -250 and GetStitchedPin(zoneB) == stitchedB)
assert(stitchedB.x == 2500 and stitchedB.y == 250, "stitched neighbors can be outside the host map")
worldMap.scale = 4
worldMap.provider:OnCanvasScaleChanged()
assert(stitchedA.scale == 0.25 and stitchedA.x == 1000 and stitchedB.y == 500)
canvas.width = 600
worldMap.provider:OnCanvasSizeChanged()
assert(stitchedA.x == 1200 and stitchedAcquired == 2 and zoneLookups == 1)

worldMap.visible = false
worldMap.provider:OnHide()
callbacks.OpenMap_ViewChanged()
assert(not next(stitchedPins) and not GameTooltip.shown)
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(not next(callbacks), "disabling with the map closed must detach the callbacks")
KnownPlayersSettings.showGuildLocationWorldMap = true
ns.RefreshGuildLocations()
assert(callbacks.OpenMap_ViewChanged and not next(stitchedPins))
worldMap.visible = true
worldMap.provider:RefreshAllData(true)
assert(GetStitchedPin(zoneA) and GetStitchedPin(zoneB) and not next(pins))
isStitched = false
callbacks.OpenMap_StitchedChanged()
assert(not next(stitchedPins) and pins[zoneA] and pins[zoneA].x == 0.5)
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
assert(GameTooltip.lines[1] == "Guild list" and GameTooltip.lines[2] == "Native Fixture")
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
assert(GameTooltip.lines[2] == "Fixture 01" and GameTooltip.lines[14] == "Fixture 13"
    and GameTooltip.lines[15] == "1 roster name unavailable" and #GameTooltip.lines == 15)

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
ns.PlayerKeyFromUnit = function(unit) return unit, unitNames[unit] end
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
assert(GameTooltip.lines[1] == "Manually remembered list"
    and GameTooltip.lines[2] == "Fixture One" .. recent and GameTooltip.lines[3] == "Local Fixture" .. recent
    and GameTooltip.lines[4] == "Guild list" and #GameTooltip.lines == 17,
    "show each named character under their highest-priority category")
KnownPlayersSettings.mapLocationCategories = {manual = false}
ns.RefreshZoneMap()
assert(pins[localZone].countLabel.text == 14 and GameTooltip.lines[1] == "Guild list"
    and GameTooltip.lines[15] == "1 roster name unavailable" and #GameTooltip.lines == 15,
    "use the next checked list and drop players with no checked list from the count")
KnownPlayersSettings.mapLocationCategories = {guild = false}
ns.RefreshZoneMap()
assert(pins[localZone].countLabel.text == 2 and GameTooltip.lines[1] == "Manually remembered list"
    and #GameTooltip.lines == 3, "exclude unchecked guild rows, including reports with no visible name")
KnownPlayersSettings.mapLocationCategories = {manual = false, guild = false}
ns.RefreshZoneMap()
assert(not pins[localZone] and not GameTooltip.shown, "remove the bubble when no checked category has players")
KnownPlayersSettings.mapLocationCategories = {}
KnownPlayersSettings.nameplateColorOrder = {"guild", "manual"}
ns.RefreshZoneMap()
pins[localZone]:OnMouseEnter()
assert(GameTooltip.lines[1] == "Guild list" and GameTooltip.lines[16] == "Manually remembered list"
    and GameTooltip.lines[17] == "Local Fixture" .. recent)
KnownPlayersSettings.mapSightingSeconds = 900
now = now + 300
sightingTick.refresh()
assert(GameTooltip.lines[17] == "Local Fixture  |cffc8c8c85 min ago|r"
    and pins[localZone].countLabel.text == 15, "update the hovered tooltip and honor the longer memory")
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
assert(pins[localZone].countLabel.text == 1 and GameTooltip.lines[1] == "Manually remembered list",
    "show players with both kinds of membership under a supported list")
visiblePlates = {}
now = now + 30
sightingTick.refresh()
assert(not pins[localZone] and not next(KnownPlayersDB), "sightings must expire without writing history")
KnownPlayersSettings.showGuildLocationWorldMap = false
ns.RefreshGuildLocations()
assert(sightingTick.cancelled)
print("Guild reports, nearby sightings, tooltip order, and map placement checks passed.")
