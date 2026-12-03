local _, ns = ...

local function ReadZoneText(getter)
    if type(getter) ~= "function" then return nil end
    local ok, value = pcall(getter)
    if ok then return ns.SafeString(value) end
end

function ns.GetLocalZone()
    local zone = ReadZoneText(GetRealZoneText) or ReadZoneText(GetZoneText)
    return zone, ReadZoneText(GetSubZoneText)
end

function ns.GetLocalLocation()
    local zone, subzone = ns.GetLocalZone()
    local location = {zone = zone, subzone = subzone}
    if type(C_Map) ~= "table" or type(C_Map.GetBestMapForUnit) ~= "function" then return location end

    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not ns.IsAccessibleValue(mapID) or type(mapID) ~= "number" or not (mapID > 0)
        or mapID % 1 ~= 0 then
        return location
    end
    location.uiMapID = mapID
    if type(C_Map.GetPlayerMapPosition) ~= "function" then return location end

    local readable, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not readable or not ns.IsAccessibleValue(position) or position == nil then return location end
    local coordinates, x, y = pcall(function() return position:GetXY() end)
    if coordinates and ns.IsAccessibleValue(x) and ns.IsAccessibleValue(y)
        and type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        location.x, location.y = x, y
    end
    return location
end

local guildZones, mapZones
local function Read(getter, ...)
    if type(getter) ~= "function" then return end
    local ok, value = pcall(getter, ...)
    if ok and ns.IsAccessibleValue(value) then return value end
end

local function IsID(value)
    return type(value) == "number" and value > 0 or ns.SafeString(value) ~= nil
end

local function RecordGuildMember(members, guid, zone, name)
    local previous = members[guid]
    if previous == nil then
        members[guid] = {zone = zone, name = name}
    elseif previous and previous.zone ~= zone then
        members[guid] = false
    elseif previous and name and (not previous.name or name < previous.name) then
        previous.name = name
    end
end

local function AddGuildmate(zones, zone, name, id, guid)
    local group = zones[zone]
    if not group then
        group = {members = {}}
        zones[zone] = group
    end
    group.members[#group.members + 1] = {name = name, id = id, guid = guid}
end

local function GroupGuildMembers(zones, members)
    for guid, member in pairs(members) do
        if member then AddGuildmate(zones, member.zone, member.name, guid, guid) end
    end
    return zones
end

local function ReadRosterZones()
    local total = Read(GetNumGuildMembers)
    local selfGUID = ns.SafePlayerGUID(ns.SafeUnitGUID("player"))
    if not selfGUID or type(total) ~= "number" or not (total >= 1 and total % 1 == 0)
        or type(GetGuildRosterInfo) ~= "function" then return end
    local foundSelf, members = false, {}
    for index = 1, total do
        local ok, name, _, _, _, _, area, _, _, online, _, _, _, _, mobile, _, _, guid =
            pcall(GetGuildRosterInfo, index)
        if ok then
            guid = ns.SafePlayerGUID(guid)
            if guid == selfGUID then
                foundSelf = true
            elseif guid and ns.IsAccessibleValue(online) and online == true
                and ns.IsAccessibleValue(mobile) and not mobile then
                local zone = ns.SafeString(area)
                if zone then RecordGuildMember(members, guid, zone, ns.SafeString(name)) end
            end
        end
    end
    if foundSelf then return GroupGuildMembers({}, members) end
end

local function ReadClubZones(guild)
    local presence = Enum and Enum.ClubMemberPresence
    if not presence or not guild then return end
    local ids = Read(C_Club.GetClubMembers, guild)
    if type(ids) ~= "table" or not next(ids) then return end
    local self = Read(C_Club.GetMemberInfoForSelf, guild)
    local selfID = type(self) == "table" and self.memberId
    if not ns.IsAccessibleValue(selfID) or not IsID(selfID) then selfID = nil end
    local selfGUID = ns.SafeUnitGUID("player")
    local seenIDs, members, zones = {}, {}, {}
    for _, id in ipairs(ids) do
        if ns.IsAccessibleValue(id) and IsID(id) and id ~= selfID and not seenIDs[id] then
            seenIDs[id] = true
            local member = Read(C_Club.GetMemberInfo, guild, id)
            local guid = type(member) == "table" and ns.SafePlayerGUID(member.guid)
            if type(member) == "table" and ns.IsAccessibleValue(member.isSelf) and member.isSelf ~= true
                and (member.isSelf == false or selfID or (selfGUID and guid)) and (not guid or guid ~= selfGUID)
                and ns.IsAccessibleValue(member.isRemoteChat) and not member.isRemoteChat
                and ns.IsAccessibleValue(member.presence) and member.presence ~= nil
                and (member.presence == presence.Online or member.presence == presence.Away
                    or member.presence == presence.Busy) then
                local zone = ns.SafeString(member.zone)
                if zone then
                    local name = ns.SafeString(member.name)
                    if guid then
                        RecordGuildMember(members, guid, zone, name)
                    else
                        -- The opaque member ID identifies this row in the current guild.
                        AddGuildmate(zones, zone, name, "club:" .. id)
                    end
                end
            end
        end
    end
    return GroupGuildMembers(zones, members)
end

local sightings, sightingTicker = {}, nil

local function SightingAge(now, seenAt)
    if not (now and seenAt) then return "" end
    local minutes = math.floor(math.max(0, now - seenAt) / 60)
    local age = minutes > 0 and (minutes .. " min ago") or "<1 min ago"
    return "  |cffc8c8c8" .. age .. "|r"
end

local function ActiveSighting(now, sighting)
    return not now or now - sighting.seenAt < ns.GetLocationMemory()
end

local function SavedKey(name, guid)
    if not ns.FindDirectKeyByGUID then return end
    return ns.FindDirectKeyByGUID(guid) or ns.FindDirectKeyByName(name, guid)
end

function ns.GetMapLocationCategoryOrder()
    local order = {}
    for _, category in ipairs(KnownPlayersSettings.nameplateColorOrder or {"guild"}) do
        if not ns.IsPublicChatCategory(category) then order[#order + 1] = category end
    end
    return order
end

function ns.IsMapLocationCategoryEnabled(category)
    local categories = KnownPlayersSettings.mapLocationCategories
    local enabled = categories and categories[category]
    if enabled ~= nil then return enabled end
    return category ~= "whisper" and category ~= "trade" and category ~= "target"
end

local function GroupNameKey(name)
    local key = ns.NormalizePlayerKey(name) or ns.NormalizeForeverPlayerName(name) or ns.SafeString(name)
    return key and key:lower()
end

local function CurrentGroupMembers()
    local guids, names = {}, {}
    local total = Read(GetNumGroupMembers)
    if type(total) ~= "number" or total <= 1 then return guids, names end
    local raid = Read(IsInRaid) == true
    for index = 1, raid and total or total - 1 do
        local unit = (raid and "raid" or "party") .. index
        local guid = ns.SafePlayerGUID(ns.SafeUnitGUID(unit))
        local name = GroupNameKey(ns.PlayerKeyFromUnit(unit))
        if guid then guids[guid] = true end
        if name then names[name] = true end
    end
    return guids, names
end

local function MapLocationGroups()
    local zones = {}
    local nearby, nearbyByKey = {}, {}
    local order = {}
    for _, category in ipairs(ns.GetMapLocationCategoryOrder()) do
        if ns.IsMapLocationCategoryEnabled(category) then order[#order + 1] = category end
    end
    if #order == 0 then return zones end
    local now = Read(GetTime)
    local groupGUIDs, groupNames = CurrentGroupMembers()
    local function Add(zone, id, name, key, guild, associated, seenAt, contactKey)
        local group = zones[zone]
        if not group then
            group = {count = 0, members = {}}
            zones[zone] = group
        end
        local member = group.members[id]
        if not member then
            member = {}
            group.members[id] = member
        end
        member.name = member.name or name
        member.contactKey = member.contactKey or contactKey
        member.key = member.key or key
        member.guild = member.guild or guild
        member.associated = member.associated or associated
        member.seenAt = member.seenAt or seenAt
    end
    for guid, sighting in pairs(sightings) do
        local key = SavedKey(sighting.key, guid)
        local record = key and ns.GetPlayer(key)
        local associated = ns.CategoryTrackingEnabled("associated") and ns.IsAssociatedCharacter(sighting.key, guid)
        if not groupGUIDs[guid] and ActiveSighting(now, sighting)
            and ((record and ns.HasPlayerCategory(record)) or associated) then
            nearby[guid] = sighting
            if key then
                if nearbyByKey[key] == nil then nearbyByKey[key] = guid
                elseif nearbyByKey[key] ~= guid then nearbyByKey[key] = false end
            end
            Add(sighting.zone, guid, sighting.name, key, false, associated, sighting.seenAt, sighting.key)
        end
    end
    for zone, group in pairs(guildZones or {}) do
        for _, member in ipairs(group.members) do
            local key = SavedKey(member.name, member.guid)
            local record = key and ns.GetPlayer(key)
            local guid = member.guid or (record and ns.SafePlayerGUID(record.guid)) or (key and nearbyByKey[key])
            local inGroup = (guid and groupGUIDs[guid]) or (not guid and groupNames[GroupNameKey(member.name)])
            if not inGroup then
                local sighting = guid and nearby[guid]
                Add(sighting and sighting.zone or zone, guid or member.id, sighting and sighting.name or member.name,
                    key, true, false, nil, sighting and sighting.key or member.name)
            end
        end
    end
    for zone, group in pairs(zones) do
        local lists, lines, unnamed = {}, {}, 0
        for id, member in pairs(group.members) do
            local record = member.key and ns.GetPlayer(member.key)
            if member.name then
                for _, category in ipairs(order) do
                    if (category == "guild" and member.guild) or (category == "associated" and member.associated)
                        or (record and ns.PlayerHasCategory(record, category)) then
                        local list = lists[category] or {}
                        list[#list + 1] = {
                            id = id, name = member.name, key = member.contactKey or member.name,
                            text = member.name .. SightingAge(now, member.seenAt),
                            historyKey = member.key, historyRecord = record,
                        }
                        lists[category] = list
                        group.count = group.count + 1
                        break
                    end
                end
            else
                unnamed = unnamed + 1
            end
        end
        for _, category in ipairs(order) do
            local list = lists[category]
            if list or (category == "guild" and unnamed > 0) then
                local label = category == "manual" and "Manually remembered"
                    or (ns.GetPlayerCategoryLabel and ns.GetPlayerCategoryLabel(category)) or "Guild"
                lines[#lines + 1] = {text = label .. " list", header = true}
                if list then
                    table.sort(list, function(a, b)
                        if a.text ~= b.text then return a.text < b.text end
                        return a.id < b.id
                    end)
                    for _, line in ipairs(list) do lines[#lines + 1] = line end
                end
                if category == "guild" and unnamed > 0 then
                    group.count = group.count + unnamed
                    lines[#lines + 1] = {text = ("%d roster name%s unavailable"):format(unnamed,
                        unnamed == 1 and "" or "s")}
                end
            end
        end
        if group.count == 0 then
            zones[zone] = nil
        else
            group.lines, group.members = lines, nil
        end
    end
    return zones
end

local function ObserveUnit(unit, zone, selfGUID, now)
    unit = ns.SafeString(unit)
    local guid = unit and ns.SafePlayerGUID(ns.SafeUnitGUID(unit))
    if not guid or guid == selfGUID then return end
    local nameKey, displayName = ns.PlayerKeyFromUnit(unit)
    local key = SavedKey(nameKey, guid)
    local record = key and ns.GetPlayer(key)
    local associated = ns.CategoryTrackingEnabled("associated") and ns.IsAssociatedCharacter(nameKey, guid)
    local name = displayName or (record and ns.GetDisplayName(key, record))
    if name and ((record and ns.HasPlayerCategory(record)) or associated) then
        sightings[guid] = {zone = zone, name = name, key = nameKey, seenAt = now}
        return true
    end
end

local function ScanSightings()
    if not KnownPlayersDB then return end
    local now = Read(GetTime)
    if not now then return end
    for guid, sighting in pairs(sightings) do
        if not ActiveSighting(now, sighting) then sightings[guid] = nil end
    end
    if Read(IsInInstance) == true then return end
    local zone = ns.GetLocalZone()
    local plates = C_NamePlate and Read(C_NamePlate.GetNamePlates)
    if not zone or type(plates) ~= "table" then return end
    local selfGUID = ns.SafePlayerGUID(ns.SafeUnitGUID("player"))
    if not selfGUID then return end
    for _, plate in ipairs(plates) do
        if ns.IsAccessibleValue(plate) and type(plate) == "table" and Read(plate.IsForbidden, plate) ~= true then
            ObserveUnit(plate.unitToken, zone, selfGUID, now)
        end
    end
end

local function MapAncestors(mapID)
    local ancestors = {}
    local map, top
    while type(mapID) == "number" and mapID > 0 and not ancestors[mapID] do
        map = Read(C_Map.GetMapInfo, mapID)
        if type(map) ~= "table" or not ns.IsAccessibleValue(map.parentMapID) then return end
        ancestors[mapID], top = true, map
        mapID = map.parentMapID
    end
    if mapID == 0 then return ancestors, top end
end

local function ZoneCenter(zoneID, mapID)
    if zoneID == mapID then return 0.5, 0.5 end
    local ancestors = MapAncestors(zoneID)
    if not ancestors or not ancestors[mapID] or type(C_Map.GetMapRectOnMap) ~= "function" then return end
    local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, zoneID, mapID)
    if not ok then return end
    if ns.IsAccessibleValue(minX) and ns.IsAccessibleValue(maxX) and ns.IsAccessibleValue(minY)
        and ns.IsAccessibleValue(maxY) and type(minX) == "number" and type(maxX) == "number"
        and type(minY) == "number" and type(maxY) == "number"
        and minX >= 0 and minY >= 0 and maxX <= 1 and maxY <= 1
        and minX < maxX and minY < maxY then
        return (minX + maxX) / 2, (minY + maxY) / 2
    end
end

local zoneIDsByRoot = {}
local function ZoneIDs(mapID)
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone
    if not zoneType or type(C_Map) ~= "table" then return {} end
    local _, root = MapAncestors(mapID)
    if not root or not ns.IsAccessibleValue(root.mapID) then return {} end
    if zoneIDsByRoot[root.mapID] then return zoneIDsByRoot[root.mapID] end
    local maps = Read(C_Map.GetMapChildrenInfo, root.mapID, zoneType, true)
    if type(maps) ~= "table" then return {} end
    local ids = {}
    for _, info in ipairs(maps) do
        if ns.IsAccessibleValue(info) and type(info) == "table" then
            local name, id = ns.SafeString(info.name), info.mapID
            if name and ns.IsAccessibleValue(id) and type(id) == "number" and id > 0 then
                if ids[name] == nil then ids[name] = id
                elseif ids[name] ~= id then ids[name] = false end
            end
        end
    end
    if next(ids) then zoneIDsByRoot[root.mapID] = ids end
    return ids
end

local pinTemplate = "KnownPlayersGuildZonePinTemplate"
KnownPlayersGuildZonePinMixin = {}

local zoneRoster
local emptyZoneLines = {{text = "No players currently shown in this zone."}}

local function CreateZoneRoster()
    local padding, scrollbarGutter, rowHeight, maxRows = 12, 16, 19, 13
    local frame = CreateFrame("Frame", nil, WorldMapFrame, "BackdropTemplate")
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(0.025, 0.035, 0.035, 0.97)
    frame:SetBackdropBorderColor(0.60, 0.48, 0.27, 1)
    frame:Hide()

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", padding, -12)
    title:SetPoint("TOPRIGHT", -padding, -12)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetTextColor(0.78, 0.78, 0.78)
    local previewHint, pinnedHint = "Click to lock open.", "Right-click a player for actions."
    hint:SetText(previewHint)
    local hintWidth = hint:GetUnboundedStringWidth()
    hint:SetText(pinnedHint)
    hintWidth = math.max(hintWidth, hint:GetUnboundedStringWidth())

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    scroll:SetPoint("TOPLEFT", padding, -44)
    if scroll.ScrollBar then
        scroll:HookScript("OnScrollRangeChanged", function(self)
            if not frame.pinned then self.ScrollBar:Hide() end
        end)
    end
    local content = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(content)

    local rows = {}
    local function CreateRow(index)
        local row = CreateFrame("Button", nil, content)
        local y = -(index - 1) * rowHeight
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        row:SetHeight(rowHeight)
        row:RegisterForClicks("RightButtonUp")
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetAllPoints()
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnClick", function(self, button)
            local line, zone = self.line, frame.zone
            if not frame.pinned or button ~= "RightButton" or not line or not line.id then return end
            local entry = {name = line.name, key = line.key, appearance = {}}
            frame.contactMenu = ns.OpenPlayerContactMenu(self, entry, function()
                local current = self.line
                if frame.pinned and frame.zone == zone and current and current.id == line.id and current.key == line.key then
                    return entry
                end
            end, function()
                local current, key, record = self.line, line.historyKey, line.historyRecord
                if key and record and current and current.historyKey == key and current.historyRecord == record
                    and ns.GetPlayer(key) == record and ns.HasPlayerCategory(record) then
                    return key
                end
            end)
            frame.menuOwner = self
        end)
        return row
    end

    function frame:UpdateGroup(group, force)
        if not force and self.group == group then return end
        self.group = group
        local lines = group and group.lines or emptyZoneLines
        local textWidth = math.max(title:GetUnboundedStringWidth(), hintWidth)
        for i, line in ipairs(lines) do
            local row = rows[i] or CreateRow(i)
            rows[i] = row
            row.line = line
            row.label:SetText(line.text)
            textWidth = math.max(textWidth, row.label:GetUnboundedStringWidth())
            if line.header then row.label:SetTextColor(1, 0.82, 0)
            else row.label:SetTextColor(1, 1, 1) end
            row:EnableMouse(self.pinned and line.id ~= nil)
            row:Show()
        end
        for i = #lines + 1, #rows do
            rows[i].line = nil
            rows[i]:Hide()
        end
        local scrollable = #lines > maxRows
        local rightInset = padding + (scrollable and scrollbarGutter or 0)
        textWidth = math.ceil(textWidth)
        self:SetWidth(textWidth + padding + rightInset)
        scroll:SetPoint("BOTTOMRIGHT", -rightInset, 10)
        content:SetWidth(textWidth)
        content:SetHeight(#lines * rowHeight)
        self:SetHeight(54 + math.min(#lines, maxRows) * rowHeight)
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
        scroll:EnableMouse(self.pinned)
        scroll:EnableMouseWheel(self.pinned and scrollable)
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(self.pinned and scrollable) end
        if not scrollable then scroll:SetVerticalScroll(0) end
    end

    function frame:Open(pin, pinned)
        -- Keep the existing screen anchor when the user pins the preview.
        if self.pin ~= pin then
            local x, y = Read(pin.GetRight, pin), Read(pin.GetTop, pin)
            local pinScale = Read(pin.GetEffectiveScale, pin)
            if x and y and pinScale then x, y = x * pinScale, y * pinScale
            else x, y = GetCursorPosition() end
            local scale = self:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 6, y / scale)
        end
        self.zone, self.pinned, self.pin = pin.zone, pinned, pin
        title:SetText("KnownPlayers in " .. pin.zone)
        hint:SetText(pinned and pinnedHint or previewHint)
        self:EnableMouse(pinned)
        self:UpdateGroup(pin.members, true)
        scroll:SetVerticalScroll(0)
        self:Show()
        if pinned then self:RegisterEvent("GLOBAL_MOUSE_DOWN") end
    end

    frame:SetScript("OnEvent", function(self)
        local menu = self.contactMenu
        if self:IsMouseOver() or (menu and menu:IsShown() and menu:GetOwnerRegion() == self.menuOwner
            and menu:IsMouseOver()) then return end
        -- Let the marker handle its click on mouse-up before dismissing the roster.
        local pin = self.pin
        if pin and pin:IsVisible() and pin:IsMouseOver() then return end
        self:Hide()
    end)
    frame:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        self.zone, self.group, self.contactMenu, self.menuOwner = nil, nil, nil, nil
        self.pinned, self.pin = nil, nil
    end)
    return frame
end

local GuildZoneMarkerMixin = {}
function GuildZoneMarkerMixin:CreateArtwork()
    self:SetSize(36, 36)
    local backing = self:CreateTexture(nil, "ARTWORK")
    backing:SetAtlas("WhiteCircle-RaidBlips")
    backing:SetSize(31, 31)
    backing:SetPoint("CENTER", self, "CENTER")
    backing:SetVertexColor(0.055, 0.12, 0.11, 0.98)
    for i = 0, 11 do
        local angle = i * math.pi / 6
        local dash = self:CreateTexture(nil, "OVERLAY")
        dash:SetColorTexture(0.46, 1, 0.69)
        dash:SetSize(5, 3)
        dash:SetPoint("CENTER", self, "CENTER", math.cos(angle) * 14, math.sin(angle) * 14)
        dash:SetRotation(angle + math.pi / 2)
    end
    self.countLabel = self:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font = self.countLabel:GetFont()
    if font then self.countLabel:SetFont(font, 15, "OUTLINE") end
    self.countLabel:SetTextColor(1, 1, 1)
    self.countLabel:SetPoint("CENTER", self, "CENTER", 1, 1)
    self.countLabel:SetShadowColor(0, 0, 0, 0)
end

function GuildZoneMarkerMixin:SetZoneMembers(group)
    local previous = self.members
    if previous == group then return end
    self.members = group
    if not previous or previous.count ~= group.count then self.countLabel:SetText(group.count) end
    if zoneRoster and zoneRoster.zone == self.zone then
        if zoneRoster.pinned then zoneRoster.pin = self
        elseif zoneRoster.pin == self then zoneRoster:UpdateGroup(group) end
    end
end

function GuildZoneMarkerMixin:OnMouseEnter()
    if not self.zone or not self.members or (zoneRoster and zoneRoster.pinned) then return end
    zoneRoster = zoneRoster or CreateZoneRoster()
    zoneRoster:Open(self, false)
end

function GuildZoneMarkerMixin:OnMouseLeave()
    if zoneRoster and zoneRoster.pin == self and not zoneRoster.pinned then zoneRoster:Hide() end
end

function GuildZoneMarkerMixin:OnMouseClickAction(button)
    if (button ~= "LeftButton" and button ~= "RightButton") or not self.zone or not self.members then return end
    if zoneRoster and zoneRoster.pinned and zoneRoster.zone == self.zone then
        zoneRoster:Hide()
        return
    end
    zoneRoster = zoneRoster or CreateZoneRoster()
    zoneRoster:Open(self, true)
end

function GuildZoneMarkerMixin:ShouldMouseButtonBePassthrough()
    return false
end

function GuildZoneMarkerMixin:ClearZone()
    self:OnMouseLeave()
    if zoneRoster and zoneRoster.pin == self then zoneRoster.pin = nil end
    self.zone, self.members = nil, nil
end

local function InitializeMapPin()
    local pin = KnownPlayersGuildZonePinMixin
    Mixin(pin, MapCanvasPinMixin, GuildZoneMarkerMixin)
    function pin:OnLoad()
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
        self:SetIgnoreGlobalPinScale(true)
        self:SetScalingLimits(1, 1, 1)
        self:CreateArtwork()
    end
    function pin:OnAcquired(zone, group, x, y)
        self.zone = zone
        self:SetZoneMembers(group)
        self:ApplyCurrentScale()
        self:SetPosition(x, y)
    end
    function pin:OnReleased()
        self:ClearZone()
        MapCanvasPinMixin.OnReleased(self)
    end
end

local function CompatibleOpenMap()
    local api = OpenMapAPI
    if type(api) == "table" and api.major == 1 and type(api.version) == "number" and api.version >= 2
        and type(api.IsStitched) == "function" and type(api.WorldFromMap) == "function"
        and type(api.MapFromWorld) == "function" and type(api.ArtTopLevel) == "function"
        and type(api.RegisterCallback) == "function" and type(api.UnregisterAllCallbacks) == "function" then
        return api
    end
end

local function Finite(value)
    return ns.IsAccessibleValue(value) and type(value) == "number" and value > -math.huge and value < math.huge
end

local function ReadPoint(getter, ...)
    local ok, x, y = pcall(getter, ...)
    if ok and Finite(x) and Finite(y) then return x, y end
end

local function OpenMapZoneCenter(layout, zoneID, mapID)
    local api = layout.api
    local u, v = ReadPoint(api.WorldFromMap, zoneID, 0.5, 0.5)
    -- The stitched view shows beyond the host map. Keep valid off-map offsets.
    if u then return ReadPoint(api.MapFromWorld, mapID, u, v) end
end

local function OverlayLayout(map, frame, artLevel)
    local canvas = Read(map.GetCanvas, map)
    local scale = Read(map.GetCanvasScale, map)
    if not canvas or not Finite(scale) or scale <= 0 or not Finite(artLevel) or artLevel < 0 then return end
    local width, height = Read(canvas.GetWidth, canvas), Read(canvas.GetHeight, canvas)
    if Finite(width) and width > 0 and Finite(height) and height > 0 then
        return {frame = frame or canvas, scale = scale, level = artLevel + 1, width = width, height = height}
    end
end

local function OpenMapLayout(api, map)
    if not api or Read(api.IsStitched) ~= true then return end
    local layout = OverlayLayout(map, nil, Read(api.ArtTopLevel))
    if layout then
        layout.api, layout.project = api, OpenMapZoneCenter
        return layout
    end
end

local function MapWiseZoneCenter(layout, zoneID)
    -- Continuous paper maps draw capital cities separately from the clickable zones.
    local paper = layout.paperAtlas
    if paper and type(paper.cityArt) == "table" and type(paper.CanvasPoint) == "function" then
        for _, city in ipairs(paper.cityArt) do
            if type(city) == "table" and city.id == zoneID and type(city.rect) == "table" then
                local left, top, right, bottom = unpack(city.rect, 1, 4)
                if Finite(left) and Finite(top) and Finite(right) and Finite(bottom)
                    and left < right and top < bottom then
                    local x, y = ReadPoint(paper.CanvasPoint, paper, (left + right) / 2, (top + bottom) / 2)
                    if x then return x, y end
                end
            end
        end
    end
    local key = tostring(zoneID)
    local x, y = ReadPoint(layout.api.Project, layout.map, key, 0.5, 0.5, layout.terrain)
    if x then return x, y end
    local point = layout.paperPoints and layout.paperPoints[key]
    if type(point) == "table" and Finite(point[1]) and Finite(point[2]) then return point[1], point[2] end
end

local function MapWiseLayout(api, map)
    if not api then return end
    local view = api.Map.view
    local integration, settings, data = api.Integration, api.db, api.Data
    if type(integration) ~= "table" or integration.native ~= map or integration.externalMapOwner
        or Read(view and view.IsVisible, view) ~= true
        or type(settings) ~= "table" or type(data) ~= "table" or type(data.maps) ~= "table"
        or (type(api.Instances) == "table" and api.Instances.active) then return end
    local spec = data.maps[settings.map]
    if type(spec) ~= "table" then return end
    local level, pinLevel = Read(view.GetFrameLevel, view), api.Map.pinLevel
    if Finite(level) and Finite(pinLevel) then level = math.max(level, pinLevel) end
    local layout = OverlayLayout(map, view, level)
    if not layout then return end
    layout.api, layout.project, layout.map = api, MapWiseZoneCenter, spec
    layout.terrain = api.Map.active == true
    if not layout.terrain then
        local paper = api.PaperAtlas
        if type(paper) == "table" and type(paper.state) == "table" and paper.state.key == spec.id then
            layout.paperAtlas = paper
        elseif type(data.paperPoints) == "table" then
            local points = data.paperPoints[spec.id]
            if type(points) == "table" then layout.paperPoints = points end
        end
    end
    return layout
end

local function UpdateOverlayPin(pin, layout, x, y)
    -- Anchor offsets are in the pin's scaled units, while dimensions are in canvas units.
    local offsetX, offsetY = layout.width * x * layout.scale, -layout.height * y * layout.scale
    if pin:GetScale() ~= 1 / layout.scale then pin:SetScale(1 / layout.scale) end
    if pin:GetFrameLevel() ~= layout.level then pin:SetFrameLevel(layout.level) end
    if pin.offsetX ~= offsetX or pin.offsetY ~= offsetY then
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", layout.frame, "TOPLEFT", offsetX, offsetY)
        pin.offsetX, pin.offsetY = offsetX, offsetY
    end
end

local guildMapProvider
local function GetGuildMapProvider()
    if guildMapProvider then return guildMapProvider end
    local map = WorldMapFrame
    if not map or type(map.AddDataProvider) ~= "function" or not MapCanvasDataProviderMixin or not MapCanvasPinMixin then
        return
    end
    InitializeMapPin()
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)
    local pinsByZone, displayedMap = {}, nil
    local observedAPI, activeCanvas, mapWiseUpdates
    local overlayPools = {}
    local function ReleasePin(currentMap, pin)
        if activeCanvas then
            pin:ClearZone()
            pin.offsetX, pin.offsetY = nil, nil
            overlayPools[activeCanvas]:Release(pin)
        else
            currentMap:RemovePin(pin)
        end
    end

    local function AcquireOverlayPin(layout, zone)
        local pool = overlayPools[layout.frame]
        if not pool then
            pool = CreateFramePool("FRAME", layout.frame)
            overlayPools[layout.frame] = pool
        end
        local pin, isNew = pool:Acquire()
        if isNew then
            Mixin(pin, GuildZoneMarkerMixin)
            pin:CreateArtwork()
            pin:SetMouseMotionEnabled(true)
            pin:SetMouseClickEnabled(true)
            pin:SetScript("OnEnter", pin.OnMouseEnter)
            pin:SetScript("OnLeave", pin.OnMouseLeave)
            pin:SetScript("OnMouseUp", function(self, button, upInside)
                if upInside then self:OnMouseClickAction(button) end
            end)
        end
        pin.zone = zone
        return pin
    end

    local function UpdateMapWiseWatcher(wanted)
        if wanted and not mapWiseUpdates and C_Timer and type(C_Timer.NewTicker) == "function" then
            -- MapWise publishes its new view after Blizzard's map callbacks finish.
            mapWiseUpdates = C_Timer.NewTicker(0.2, function() provider:RefreshAllData() end)
        elseif not wanted and mapWiseUpdates then
            mapWiseUpdates:Cancel()
            mapWiseUpdates = nil
        end
    end

    function provider:RemoveAllData()
        if activeCanvas then
            for _, pin in pairs(pinsByZone) do ReleasePin(self:GetMap(), pin) end
        elseif next(pinsByZone) then
            self:GetMap():RemoveAllPinsByTemplate(pinTemplate)
        end
        pinsByZone, displayedMap, activeCanvas = {}, nil, nil
    end
    function provider:RefreshAllData()
        local currentMap = self:GetMap()
        local enabled = KnownPlayersSettings and KnownPlayersSettings.showGuildLocationWorldMap
        local api = enabled and CompatibleOpenMap() or nil
        if api ~= observedAPI then
            if observedAPI then observedAPI.UnregisterAllCallbacks(self) end
            observedAPI = api
            if api then
                api.RegisterCallback(self, "OpenMap_StitchedChanged", "RefreshAllData")
                api.RegisterCallback(self, "OpenMap_ViewChanged", "RefreshAllData")
            end
        end
        if not enabled or not currentMap:IsShown() or not mapZones or not next(mapZones) then
            UpdateMapWiseWatcher(false)
            self:RemoveAllData()
            return
        end
        local mapID = Read(currentMap.GetMapID, currentMap)
        local mapWise = MapWiseAPI
        if type(mapWise) ~= "table" or type(mapWise.Map) ~= "table" or type(mapWise.Project) ~= "function" then
            mapWise = nil
        end
        local layout
        if type(CreateFramePool) == "function" then
            layout = MapWiseLayout(mapWise, currentMap) or OpenMapLayout(api, currentMap)
        end
        UpdateMapWiseWatcher(mapWise ~= nil)
        local canvas = layout and layout.frame
        if canvas ~= activeCanvas or (not canvas and mapID ~= displayedMap) then
            self:RemoveAllData()
            displayedMap, activeCanvas = mapID, canvas
        end
        if not mapID then return end
        local ids = ZoneIDs(mapID)
        local shown = {}
        for zone, group in pairs(mapZones) do
            local id = ids[zone]
            if id then
                local x, y
                if layout then x, y = layout.project(layout, id, mapID)
                else x, y = ZoneCenter(id, mapID) end
                if x then
                    shown[zone] = true
                    local pin = pinsByZone[zone]
                    if layout then
                        pin = pin or AcquireOverlayPin(layout, zone)
                        UpdateOverlayPin(pin, layout, x, y)
                        pin:SetZoneMembers(group)
                        pin:Show()
                    elseif pin then
                        local previousX, previousY = pin:GetPosition()
                        if x ~= previousX or y ~= previousY then pin:SetPosition(x, y) end
                        pin:SetZoneMembers(group)
                    else
                        pin = currentMap:AcquirePin(pinTemplate, zone, group, x, y)
                    end
                    pinsByZone[zone] = pin
                end
            end
        end
        for zone, pin in pairs(pinsByZone) do
            if not shown[zone] then
                ReleasePin(currentMap, pin)
                pinsByZone[zone] = nil
            end
        end
    end
    function provider:OnCanvasScaleChanged()
        if activeCanvas then self:RefreshAllData() end
    end
    provider.OnCanvasSizeChanged = provider.OnCanvasScaleChanged
    function provider:OnShow()
        if KnownPlayersSettings and KnownPlayersSettings.showGuildLocationWorldMap then
            ns.RefreshGuildLocations(false, true)
        end
    end
    function provider:OnHide()
        UpdateMapWiseWatcher(false)
        self:RemoveAllData()
        if zoneRoster then zoneRoster:Hide() end
    end
    map:AddDataProvider(provider)
    guildMapProvider = provider
    return provider
end

local requestedGuild, lastRequest
local function RequestGuildZones(guild, force)
    local now = Read(GetTime) or Read(time)
    if not guild or not now or (requestedGuild == guild and (not force or now - lastRequest < 10)) then return end
    requestedGuild, lastRequest = guild, now
    if type(C_GuildInfo) == "table" then Read(C_GuildInfo.GuildRoster) end
end

function ns.RefreshZoneMap()
    local enabled = KnownPlayersSettings and KnownPlayersSettings.showGuildLocationWorldMap
    mapZones = enabled and MapLocationGroups() or nil
    if zoneRoster then
        if not enabled then zoneRoster:Hide()
        elseif zoneRoster.pinned then zoneRoster:UpdateGroup(mapZones[zoneRoster.zone]) end
    end
    local provider = guildMapProvider or (enabled and GetGuildMapProvider())
    if provider then provider:RefreshAllData() end
end

local function UpdateVisibleZoneMap()
    if guildMapProvider and guildMapProvider:GetMap():IsShown() then ns.RefreshZoneMap() end
end

local function RefreshSightings()
    local hadSightings = next(sightings)
    ScanSightings()
    if hadSightings or next(sightings) then UpdateVisibleZoneMap() end
end

function ns.RefreshGuildLocations(canRequestRoster, mapOpened)
    local settings = KnownPlayersSettings
    local worldMap = settings and settings.showGuildLocationWorldMap
    -- The provider can attach on the first opening after Blizzard loads the map.
    mapOpened = mapOpened or (worldMap and not guildMapProvider and WorldMapFrame
        and Read(WorldMapFrame.IsShown, WorldMapFrame) == true)
    local inGuild = worldMap and Read(IsInGuild) == true
    local club = inGuild and type(C_Club) == "table" and Read(C_Club.GetGuildClubId)
    if not IsID(club) then club = nil end
    if not inGuild then
        requestedGuild = nil
    elseif mapOpened or not settings.trackGuild then
        -- The guild roster can be ready before the Communities member list.
        RequestGuildZones(club or true, mapOpened or canRequestRoster)
    end
    guildZones = inGuild and (ReadRosterZones() or ReadClubZones(club)) or nil
    if worldMap and C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
        if not sightingTicker and C_Timer and type(C_Timer.NewTicker) == "function" then
            sightingTicker = C_Timer.NewTicker(2, RefreshSightings)
        end
        ScanSightings()
    elseif not worldMap then
        if sightingTicker then sightingTicker:Cancel() end
        sightingTicker, sightings = nil, {}
    end
    ns.RefreshZoneMap()
end

local guildEvents = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
    "INITIAL_CLUBS_LOADED", "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBERS_UPDATED",
    "CLUB_MEMBER_PRESENCE_UPDATED", "GROUP_ROSTER_UPDATE", "NAME_PLATE_UNIT_ADDED", "ADDON_LOADED"}) do
    guildEvents:RegisterEvent(event)
end
local scheduled, canRequestRoster
guildEvents:SetScript("OnEvent", function(_, event, argument)
    if event == "NAME_PLATE_UNIT_ADDED" then
        if not KnownPlayersDB or not KnownPlayersSettings or not KnownPlayersSettings.showGuildLocationWorldMap
            or Read(IsInInstance) == true then return end
        local zone, now, selfGUID = ns.GetLocalZone(), Read(GetTime), ns.SafePlayerGUID(ns.SafeUnitGUID("player"))
        if zone and now and selfGUID and ObserveUnit(argument, zone, selfGUID, now) then UpdateVisibleZoneMap() end
        return
    end
    if event == "ADDON_LOADED" and argument ~= "Blizzard_WorldMap"
        and argument ~= "OpenMap" and argument ~= "MapWise" then return end
    if event == "PLAYER_GUILD_UPDATE" and ns.SafeString(argument) ~= "player" then return end
    if not KnownPlayersSettings or not KnownPlayersSettings.showGuildLocationWorldMap then return end
    if event == "GROUP_ROSTER_UPDATE" then
        UpdateVisibleZoneMap()
        return
    end
    if event:match("^CLUB_MEMBER") and (not ns.IsAccessibleValue(argument) or type(C_Club) ~= "table"
        or argument ~= Read(C_Club.GetGuildClubId)) then return end
    if event == "GUILD_ROSTER_UPDATE" and ns.IsAccessibleValue(argument) and argument == true then
        canRequestRoster = true
    end
    if scheduled then return end
    local function Refresh()
        local request = canRequestRoster
        scheduled, canRequestRoster = nil, nil
        ns.RefreshGuildLocations(request)
    end
    if C_Timer and type(C_Timer.After) == "function" then
        scheduled = true
        C_Timer.After(0, Refresh)
    else
        Refresh()
    end
end)
