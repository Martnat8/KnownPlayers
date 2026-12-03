-- Run from the repository root with all shipped Lua paths as arguments.
local addon = "KnownPlayers"
local toc = addon .. "/" .. addon .. ".toc"
local manifest = assert(io.open(toc))
local entries, listed = {}, {}
for line in manifest:lines() do
    local path = line:match("^%s*(.-)%s*$")
    if path ~= "" and path:sub(1, 1) ~= "#" then
        path = addon .. "/" .. path:gsub("\\", "/")
        assert(not listed[path], toc .. " lists " .. path .. " twice")
        listed[path] = true
        local file = assert(io.open(path))
        file:close()
        entries[#entries + 1] = path
    end
end
manifest:close()
assert(#arg > 0, "Pass the shipped Lua paths to compare with the TOC")
for _, path in ipairs(arg) do
    assert(listed[path:gsub("\\", "/")], path .. " is missing from " .. toc)
end

local frames, fontStrings, textures = {}, {}, {}
local attachedMinimapMask
local function Noop() end
local widget = setmetatable({
    ClearAllPoints = Noop, Update = Noop, RegisterForClicks = Noop, Disable = Noop,
    EnableMouse = Noop, EnableKeyboard = Noop, Raise = Noop,
}, {__index = function(_, name)
    if name:match("^Set") then return Noop end
end})
function widget:RegisterEvent(event) self.events[event] = true end
function widget:UnregisterEvent(event) self.events[event] = nil end
function widget:SetScript(script, handler) self[script] = handler end
function widget:GetParent() return self.parent end
function widget:RegisterForDrag(button) self.dragButton = button end
function widget:SetupMenu(callback) self.menuSetup = callback end
function widget:SetSelectionText(callback) self.selectionText = callback end
function widget:HookScript(script, handler)
    local previous = rawget(self, script)
    self[script] = function(...)
        if previous then previous(...) end
        handler(...)
    end
end
function widget:SetSize(width, height) self.width, self.height = width, height end
function widget:SetRotation(radians) self.rotation = radians end
function widget:SetResizeBounds(_, _, _, maxHeight) self.maxResizeHeight = maxHeight end
function widget:SetID(id) self.id = id end
function widget:GetID() return self.id end
function widget:SetPoint(point, target, relativePoint, x, y)
    if point == "TOPLEFT" then
        self.leftOffset, self.topOffset = x, y
        self.topLeftTarget, self.topLeftPoint = target, relativePoint
    elseif point == "BOTTOMLEFT" then
        self.bottomLeftTarget, self.bottomLeftPoint, self.bottomLeftOffset = target, relativePoint, y
    elseif point == "BOTTOMRIGHT" then
        self.bottomRightOffset = y
    elseif point == "CENTER" then
        self.centerTarget, self.centerX, self.centerY = target, x, y
    end
end
function widget:SetText(text) self.text = text end
function widget:GetText() return self.text end
function widget:SetChecked(checked) self.checked = checked end
function widget:GetChecked() return self.checked end
function widget:SetAllPoints(target) self.allPointsTarget = target end
function widget:AddMaskTexture(mask) attachedMinimapMask = mask end
function widget:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
function widget:SetValue(value)
    if self.value == value then return end
    self.value = value
    if self.OnValueChanged then self:OnValueChanged(value) end
end
function widget:EnableMouseWheel(enabled) self.mouseWheelEnabled = enabled end
function widget:SetWidth(width) self.width = width end
function widget:SetHeight(height) self.height = height end
function widget:GetWidth() return self.width or 0 end
function widget:GetHeight() return self.height or 0 end
function widget:GetStringHeight() return 12 end
function widget:GetStringWidth() return 40 end
function widget:GetFrameLevel() return 0 end
function widget:IsShown() return self.shown end
widget.IsVisible = widget.IsShown
function widget:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    if shown and self.OnShow then self:OnShow() end
end
function widget:Hide() self:SetShown(false) end
function widget:Show() self:SetShown(true) end
local function NewWidget()
    return setmetatable({shown = true, events = {}}, {__index = widget})
end
function widget:CreateFontString()
    local label = NewWidget()
    label.parent = self
    fontStrings[#fontStrings + 1] = label
    return label
end
function widget:CreateTexture(_, layer)
    local texture = NewWidget()
    texture.parent, texture.layer = self, layer
    textures[#textures + 1] = texture
    return texture
end
widget.GetFontString = NewWidget
widget.CreateMaskTexture = NewWidget

function CreateFrame(_, name, parent, template)
    local frame = NewWidget()
    frame.name, frame.parent = name, parent
    if template == "InterfaceOptionsCheckButtonTemplate" then
        frame.Text = NewWidget()
        frame.height = 26
    end
    if template == "UIPanelScrollFrameTemplate" then frame.ScrollBar = NewWidget() end
    if template == "PanelTopTabButtonTemplate" then frame:SetSize(80, 24) end
    if template == "BasicFrameTemplateWithInset" then frame.TitleText = NewWidget() end
    frames[#frames + 1] = frame
    return frame
end

StaticPopupDialogs, SlashCmdList = {}, {}
Minimap = NewWidget()
Minimap:SetSize(140, 140)
UIParent = NewWidget()
PanelTemplates_TabResize, PanelTemplates_ResizeTabsToFit = Noop, Noop
function PanelTemplates_SetTab(frame, selected) frame.selectedTab = selected end
PanelTemplates_SetNumTabs = Noop
local settingsPanel
function InterfaceOptions_AddCategory(panel) settingsPanel = panel end
time = os.time
function InCombatLockdown() return false end
function GetNumGroupMembers() return 0 end
function IsInGuild() return false end
function BNConnected() return false end
local tickerStarted = false
C_Timer = {NewTicker = function() tickerStarted = true end}

local npcDistance, distanceWrites = "45.25", 0
local nativeNameplates = {}
C_CVar = {
    GetCVar = function(key)
        if key == "nameplateMaxDistance" then return npcDistance end
        return nativeNameplates[key]
    end,
    SetCVar = function(key, value)
        assert(key == "nameplateMaxDistance")
        npcDistance = tonumber(value) > 55 and "55" or value
        distanceWrites = distanceWrites + 1
        return true
    end,
}

local hitTestInsets = {[0] = {1, 2, 3, 4}, [1] = {5, 6, 7, 8}}
Enum = {NamePlateType = {Friendly = 0, Enemy = 1}}
C_NamePlateManager = {
    GetNamePlateHitTestInsets = function(plateType) return unpack(hitTestInsets[plateType]) end,
    SetNamePlateHitTestInsets = function(plateType, ...) hitTestInsets[plateType] = {...} end,
}

local ns = {}
for _, path in ipairs(entries) do
    if path:match("%.lua$") then
        local ok, message = pcall(assert(loadfile(path)), addon, ns)
        assert(ok, "Loading " .. path .. " in TOC order failed: " .. tostring(message))
    end
end

for i = 1, #frames do
    local frame = frames[i]
    if frame.events.ADDON_LOADED then frame:OnEvent("ADDON_LOADED", addon) end
end
assert(settingsPanel and tickerStarted and type(SlashCmdList.KNOWNPLAYERS) == "function",
    "KnownPlayers did not finish ADDON_LOADED startup")
local tabTitles = {"Player Lists", "NPC Lists", "Appearance", "Settings"}
assert(settingsPanel.name == "KnownPlayers" and #settingsPanel.Tabs == #tabTitles and settingsPanel.selectedTab == 4)
for index, title in ipairs(tabTitles) do assert(settingsPanel.Tabs[index]:GetText() == title) end
assert(attachedMinimapMask and attachedMinimapMask.allPointsTarget.width == 20,
    "the minimap icon should fill its circular mask")
local centeredScroller = false
for _, frame in ipairs(frames) do
    if frame.scrollBarHideable then
        assert(not frame.ScrollBar:IsShown() and frame.mouseWheelEnabled == false)
        local leftOffset = frame.leftOffset
        frame:OnScrollRangeChanged(0, 50)
        assert(frame.mouseWheelEnabled)
        assert(frame.leftOffset <= leftOffset)
        centeredScroller = centeredScroller or frame.leftOffset < leftOffset
        frame:OnScrollRangeChanged(0, 0)
        assert(not frame.mouseWheelEnabled)
        assert(frame.leftOffset == leftOffset)
    end
end
assert(centeredScroller, "Appearance should make room for the scrollbar when content overflows")

local playerFilter, npcFilter, clickToggle, badgeClickToggle, minimapToggle, backupsButton, resetButton, setupApplyButton
local chatKeys = {["Whisper"] = "whisper", ["General Chat"] = "generalChat", ["Trade Chat"] = "tradeChat", ["Yells"] = "yell"}
local chatRows, targetRow, avoidRow = {}, nil, nil
for _, frame in ipairs(frames) do
    if frame.Text and frame.Text.text == "Enable player nameplate filtering" then
        playerFilter = frame
    elseif frame.Text and frame.Text.text == "Enable NPC nameplate filtering" then
        npcFilter = frame
    elseif frame.Text and frame.Text.text == "Clickable nameplates" then
        clickToggle = frame
    elseif frame.Text and frame.Text.text == "Clickable chat badges" then
        badgeClickToggle = frame
    elseif frame.Text and frame.parent.tracking == frame and chatKeys[frame.Text.text] then
        chatRows[chatKeys[frame.Text.text]] = frame.parent
    elseif frame.Text and frame.parent.tracking == frame and frame.Text.text == "Target" then
        targetRow = frame.parent
    elseif frame.Text and frame.parent.tracking == frame and frame.Text.text == "Avoid" then
        avoidRow = frame.parent
    elseif frame.Text and frame.Text.text == "Show minimap button" then
        minimapToggle = frame
    elseif frame:GetText() == "Backup & Restore" then
        backupsButton = frame
    elseif frame:GetText() == "Reset Settings to Defaults" then
        resetButton = frame
    elseif frame:GetText() == "Enable nameplate settings" then
        setupApplyButton = frame
    end
end
assert(playerFilter and npcFilter and playerFilter.topOffset > npcFilter.topOffset,
    "Both nameplate filtering toggles must be available on the main page")
assert(clickToggle)
assert(badgeClickToggle and badgeClickToggle.parent == clickToggle.parent
    and badgeClickToggle.topOffset < clickToggle.topOffset and badgeClickToggle.leftOffset == clickToggle.leftOffset)
assert(minimapToggle and minimapToggle.parent == clickToggle.parent
    and minimapToggle.topOffset < badgeClickToggle.topOffset and minimapToggle.leftOffset == clickToggle.leftOffset)
local homeContent = clickToggle.parent
local homeScroller = homeContent.parent
local homePage = homeScroller.parent
local filterHeader = playerFilter.parent
assert(npcFilter.parent == filterHeader and filterHeader.parent == homePage
    and filterHeader.topLeftTarget == homePage and filterHeader:IsShown())
assert(filterHeader.topOffset - filterHeader:GetHeight() == homeScroller.topOffset,
    "The filtering controls should sit above the scrolling viewport")
assert(npcFilter.topOffset - npcFilter:GetHeight() > -filterHeader:GetHeight())
local versionLabel, repositoryLabel, setupCard, chatMemoryLabel, locationsSection
for _, label in ipairs(fontStrings) do
    local value = label:GetText()
    assert(value ~= "Saved players", "Player Lists should omit the Saved players header")
    if label.parent == homePage or label.parent == clickToggle.parent then
        assert(value ~= "Minimap" and value ~= "Settings maintenance")
        if value == "Version " .. ns.AddonVersion then versionLabel = label end
        if value == "https://github.com/Martnat8/KnownPlayers" then repositoryLabel = label end
    end
    if value == "Nameplate setup" and label.parent.parent == homeContent then setupCard = label.parent end
    if value == "Player locations" and label.parent.parent == homeContent then locationsSection = label.parent end
    assert(value ~= "Map counts combine guild reports and recent nearby sightings.")
    assert(value ~= "Chat Memory", "Chat memory must use the category controls")
    if value == "Chat memory is tied to each chat category’s Remember for setting." then chatMemoryLabel = label end
end
assert(chatMemoryLabel and chatMemoryLabel.parent ~= homeContent)
assert(locationsSection, "Location settings must be in the Settings page's scrolling content")
local summonSettingKeys = {
    Minions = {"minionHealthBarMode", "showMinionName", "Show minion name", "Show friendly minions"},
    Totems = {"totemHealthBarMode", "showTotemName", "Show totem name", "Show friendly totems"},
}
for _, label in ipairs(fontStrings) do
    local keys = summonSettingKeys[label:GetText()]
    if keys then
        local healthKey, nameKey, nameLabel, visibilityLabel = unpack(keys)
        local choices = {Default = "default", Always = "always", ["In combat"] = "combat", Never = "never"}
        local dropdown, nameToggle, visibilityToggle
        for _, frame in ipairs(frames) do
            if frame.Text and frame.Text.text == visibilityLabel then
                assert(frame.parent == label.parent and not visibilityToggle)
                visibilityToggle = frame
            end
            if frame.parent == label.parent then
                if frame.menuSetup then dropdown = frame end
                if frame.Text and frame.Text.text == nameLabel then nameToggle = frame end
            end
        end
        assert(visibilityToggle and nameToggle and visibilityToggle.topOffset > nameToggle.topOffset)
        assert(nameToggle and nameToggle:GetChecked(), "name checkbox should start checked")
        assert(dropdown and dropdown.selectionText() == "Default")
        assert(nameToggle.topOffset - dropdown.topOffset == 53, "health bar spacing should match player and NPC panels")
        nameToggle:SetChecked(false)
        nameToggle:OnClick()
        assert(KnownPlayersSettings[nameKey] == false and KnownPlayersSettings[healthKey] == "default")
        dropdown.menuSetup(nil, {CreateRadio = function(_, text, _, select, option)
            assert(choices[text] == option)
            choices[text] = nil
            select(option)
            assert(KnownPlayersSettings[healthKey] == option and dropdown.selectionText() == text)
            assert(KnownPlayersSettings[nameKey] == false)
        end})
        assert(not next(choices), "missing minion or totem health-bar option")
        nameToggle:SetChecked(true)
        nameToggle:OnClick()
        assert(KnownPlayersSettings[nameKey] == true and KnownPlayersSettings[healthKey] == "never")
        KnownPlayersSettings[healthKey] = "default"
        summonSettingKeys[label:GetText()] = nil
    end
end
assert(not next(summonSettingKeys), "Appearance needs both minion and totem health-bar controls")

local function RetentionMenu(row)
    assert(row)
    for _, frame in ipairs(frames) do
        if frame.parent == row and frame.menuSetup then return frame end
    end
end
for _, key in pairs(chatKeys) do
    local dropdown = assert(RetentionMenu(chatRows[key]))
    assert(dropdown.selectionText() == (key == "whisper" and "30 seconds" or "1 minute"))
    local memoryOptions = {["30 seconds"] = 30, ["1 minute"] = 60, ["2 minutes"] = 120, ["5 minutes"] = 300}
    dropdown.menuSetup(nil, {CreateRadio = function(_, label, _, select, option)
        local seconds = assert(memoryOptions[label], "Unexpected chat retention option: " .. label)
        select(option)
        assert(ns.GetCategoryRetentionSeconds(key) == seconds and dropdown.selectionText() == label)
        memoryOptions[label] = nil
    end})
    assert(not next(memoryOptions), "Every short chat retention option should be available")
    for _, frame in ipairs(frames) do
        assert(not (frame.OnEditFocusLost and frame.parent.parent == chatRows[key]), "Chat timers have no edit fields")
    end
end
local whisperTimer = ns.GetCategoryRetention("whisper")
whisperTimer.enabled = false
ns.InitializeDatabase()
assert(RetentionMenu(chatRows.whisper).selectionText() == "30 seconds")
assert(RetentionMenu(chatRows.generalChat).selectionText() == "5 minutes")
local targetOptions = {}
RetentionMenu(targetRow).menuSetup(nil, {CreateRadio = function(_, label) targetOptions[label] = true end})
assert(targetOptions["Forever"] and targetOptions["Custom..."] and targetOptions["1 hour"])

local order = KnownPlayersSettings.nameplateColorOrder
assert(table.concat(order, ",", 1, 3) == "yell,tradeChat,generalChat")
assert(chatRows.generalChat.topOffset - avoidRow.topOffset > chatRows.generalChat:GetHeight(),
    "A divider should leave space between public chat and other trackers")
local listRows = {}
for _, frame in ipairs(frames) do
    if frame:GetText() == "List" then listRows[frame.parent] = true end
end
assert(listRows[chatRows.whisper] and listRows[targetRow] and listRows[avoidRow])
assert(not (listRows[chatRows.yell] or listRows[chatRows.tradeChat] or listRows[chatRows.generalChat]))
local priorityBody, dragHandle = chatRows.yell.parent, nil
local dragGlow
for _, texture in ipairs(textures) do
    if texture.parent == priorityBody and texture.layer == "BACKGROUND" then dragGlow = texture end
end
assert(dragGlow and not dragGlow:IsShown())
local priorityScroller = priorityBody.parent
local cursorX, cursorY = 160, 0
local function SetCursorAtRow(row) cursorY = (row:GetBottom() + 8) * 2 end
local scroll = 0
function GetCursorPosition() return cursorX, cursorY end
function priorityScroller:GetEffectiveScale() return 2 end
function priorityScroller:GetLeft() return 20 end
function priorityScroller:GetRight() return 485 end
function priorityScroller:GetTop() return 540 end
function priorityScroller:GetBottom() return 40 end
function priorityScroller:GetVerticalScroll() return scroll end
function priorityScroller:GetVerticalScrollRange() return 100 end
function priorityScroller:SetVerticalScroll(offset) scroll = offset end
for _, frame in ipairs(frames) do
    if frame.parent == priorityBody and frame:GetHeight() == 31 then
        function frame:GetBottom() return priorityScroller:GetTop() + self.topOffset - self:GetHeight() + scroll end
    elseif frame.parent == chatRows.yell and frame.OnDragStart then
        dragHandle = frame
    end
end
assert(dragHandle and dragHandle.dragButton == "LeftButton" and dragHandle.leftOffset == 0)
local arrowShaft, arrowTips = nil, 0
for _, texture in ipairs(textures) do
    if texture.parent == dragHandle then
        if texture.rotation then arrowTips = arrowTips + 1
        else arrowShaft = texture end
    end
end
assert(arrowShaft and arrowShaft.height == 13 and arrowTips == 4, "The drag handle should show a vertical double arrow")
assert(chatRows.yell.tracking.leftOffset > dragHandle.leftOffset)
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
assert(dragGlow:IsShown() and dragGlow.allPointsTarget == chatRows.yell)
cursorY = 82
priorityBody:OnUpdate(0.1)
assert(scroll > 0 and order[1] == "yell", "Scrolling while dragging must leave the saved order intact")
SetCursorAtRow(targetRow)
dragHandle:OnDragStop()
assert(not dragGlow:IsShown() and order[1] == "yell", "A drop across the divider should cancel the drag")
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
SetCursorAtRow(chatRows.generalChat)
dragHandle:OnDragStop()
assert(not dragGlow:IsShown() and table.concat(order, ",", 1, 3) == "tradeChat,generalChat,yell",
    "A drop should reorder public chat rows and clear the glow")
KnownPlayersSettings.nameplateColorOrder = {"target", "tradeChat", "manual", "generalChat", "yell"}
ns.InitializeNameplateColors()
assert(table.concat(KnownPlayersSettings.nameplateColorOrder, ",", 1, 5) == "tradeChat,generalChat,yell,target,manual",
    "Initialization should group older mixed priorities and preserve ordering within each group")
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
cursorX = 0
dragHandle:OnDragStop()
assert(not dragGlow:IsShown() and KnownPlayersSettings.nameplateColorOrder[3] == "yell",
    "Dropping outside the table should cancel")
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
assert(dragGlow:IsShown())
dragHandle:OnHide()
assert(not dragGlow:IsShown() and not priorityBody.OnUpdate, "Hiding the handle should cancel the drag")

local npcPriorityBody, npcHandle, npcGlow
for _, label in ipairs(fontStrings) do
    if label:GetText() == "Show category" then npcPriorityBody = label.parent end
end
assert(npcPriorityBody)
for _, frame in ipairs(frames) do
    if frame.parent and frame.parent.parent == npcPriorityBody and frame.OnDragStart then npcHandle = frame end
end
for _, texture in ipairs(textures) do
    if texture.parent == npcPriorityBody and texture.layer == "BACKGROUND" then npcGlow = texture end
end
assert(npcHandle and npcGlow and not npcGlow:IsShown())
function npcPriorityBody.parent:GetEffectiveScale() return nil end
npcHandle:OnDragStart()
assert(npcGlow:IsShown() and npcGlow.allPointsTarget == npcHandle.parent)
npcHandle:OnDragStop()
assert(not npcGlow:IsShown())

assert(backupsButton and backupsButton.parent == homeContent and backupsButton.topLeftTarget == locationsSection
    and backupsButton.topLeftPoint == "BOTTOMLEFT" and backupsButton.topOffset < 0)
assert(resetButton and resetButton.parent == homeContent and resetButton.topLeftTarget == backupsButton
    and resetButton.topLeftPoint == "BOTTOMLEFT")
assert(versionLabel and versionLabel.parent == homeContent and versionLabel.topLeftTarget == resetButton)
assert(repositoryLabel and repositoryLabel.parent == homeContent and repositoryLabel.topLeftTarget == versionLabel)
local function FooterBottom()
    return locationsSection.topOffset - locationsSection:GetHeight()
        + backupsButton.topOffset - backupsButton:GetHeight() + resetButton.topOffset - resetButton:GetHeight()
        + versionLabel.topOffset - versionLabel:GetStringHeight() + repositoryLabel.topOffset - repositoryLabel:GetStringHeight()
end
local function CheckSectionGaps(filteringBottom)
    local above = filteringBottom - clickToggle.topOffset
    local below = homeContent:GetHeight() + FooterBottom()
    assert(above >= 18 and above == below, "the two sections must leave equal space around the options")
    assert(locationsSection.topOffset < minimapToggle.topOffset - minimapToggle:GetHeight())
end

homeScroller:SetHeight(650)
homeScroller:OnSizeChanged()
CheckSectionGaps(0)
assert(homeContent:GetHeight() == homeScroller:GetHeight())
homeScroller:SetHeight(180)
homeScroller:OnSizeChanged()
local collapsedFooter = FooterBottom()
npcFilter:SetChecked(true)
npcFilter:OnClick()
assert(setupCard and setupCard:IsShown() and homeContent:GetHeight() > homeScroller:GetHeight())
CheckSectionGaps(setupCard.topOffset - setupCard:GetHeight())
assert(FooterBottom() < collapsedFooter, "The actions should move down with expanding settings content")
assert(filterHeader:IsShown() and playerFilter:IsShown() and npcFilter:IsShown())
local readNameplateSetting, enableNameplateSettings = ns.GetNameplateSetting, ns.EnableNameplateSettings
local applied
ns.GetNameplateSetting = function() return applied == true end
ns.EnableNameplateSettings = function(pending)
    assert(table.concat(pending, ",") == "npc,always")
    applied = true
    return true
end
npcFilter:OnClick()
assert(setupApplyButton and setupApplyButton.parent == setupCard and setupApplyButton:IsShown())
setupApplyButton:OnClick()
assert(applied and not setupApplyButton:IsShown())
ns.GetNameplateSetting, ns.EnableNameplateSettings = readNameplateSetting, enableNameplateSettings
npcFilter:SetChecked(false)
npcFilter:OnClick()
assert(not setupCard:IsShown())
CheckSectionGaps(0)
assert(clickToggle:GetChecked() and hitTestInsets[0][1] == 1 and hitTestInsets[1][4] == 8)
assert(badgeClickToggle:GetChecked() and badgeClickToggle.parent == clickToggle.parent)
clickToggle:SetChecked(false)
clickToggle:OnClick()
assert(not KnownPlayersSettings.nameplatesClickable and hitTestInsets[0][1] > 100 and hitTestInsets[1][4] > 100)
assert(KnownPlayersSettings.chatBadgesClickable)
badgeClickToggle:SetChecked(false)
badgeClickToggle:OnClick()
assert(not KnownPlayersSettings.chatBadgesClickable and not KnownPlayersSettings.nameplatesClickable
    and hitTestInsets[0][1] > 100 and hitTestInsets[1][4] > 100)
clickToggle:SetChecked(true)
clickToggle:OnClick()
assert(KnownPlayersSettings.nameplatesClickable and hitTestInsets[0][1] == 1 and hitTestInsets[1][4] == 8)
assert(not KnownPlayersSettings.chatBadgesClickable)

local npcDistanceSlider, appearanceEvents
for _, frame in ipairs(frames) do
    if frame.OnValueChanged and frame.value == 45.25 then npcDistanceSlider = frame end
    if not appearanceEvents and frame.events.CVAR_UPDATE and frame.parent and frame.parent.fitHeightContent then
        appearanceEvents = frame
    end
end
assert(npcDistanceSlider and appearanceEvents and distanceWrites == 0)
assert(npcDistanceSlider.minimum == 20 and npcDistanceSlider.maximum == 60)
appearanceEvents.parent.shown = true
npcDistance = "75"
appearanceEvents:OnEvent("CVAR_UPDATE", "nameplateMaxDistance")
assert(npcDistanceSlider.value == 60 and npcDistance == "75" and distanceWrites == 0,
    "refresh must preserve an external change beyond the slider range")
npcDistanceSlider:SetValue(48)
assert(npcDistance == "48" and distanceWrites == 1, "moving the NPC distance slider should apply the new value")
npcDistanceSlider:SetValue(58)
assert(npcDistanceSlider.value == 55 and npcDistance == "55" and distanceWrites == 2,
    "show the value the client actually accepted without issuing another write")

local zone, subzone, uiMapID, mapX, mapY = "Test Zone", "Test Subzone", 123, 0, 0.5
local positionReads = 0
function GetRealZoneText() return zone end
function GetSubZoneText() return subzone end
C_Map = {
    GetBestMapForUnit = function(unit)
        assert(unit == "player")
        return uiMapID
    end,
    GetPlayerMapPosition = function(mapID, unit)
        assert(mapID == uiMapID and unit == "player")
        positionReads = positionReads + 1
        return {GetXY = function() return mapX, mapY end}
    end,
}

local function OpenLocationControls(window)
    for _, tab in ipairs(window.Tabs) do
        if tab:GetText() == "Settings" then
            tab:OnClick()
            for _, frame in ipairs(frames) do
                if frame.Text and frame.Text:GetText() == "Show player location bubbles on the world map" then
                    local page = frame.parent.parent.parent.parent
                    if page.parent == window then
                        assert(page:IsShown())
                        return frame
                    end
                end
            end
        end
    end
    error("No accessible location controls on the Settings tab")
end

local function WorldMapListToggles(section)
    local box
    for _, label in ipairs(fontStrings) do
        if label:GetText() == "Lists on the world map" and label.parent.parent == section then
            box = label.parent
        end
    end
    assert(box, "the map lists should have their own box")
    local toggles, columns, count = {}, {}, 0
    for _, frame in ipairs(frames) do
        if frame.parent == box and frame.Text then
            toggles[frame.Text:GetText()] = frame
            columns[frame.leftOffset] = (columns[frame.leftOffset] or 0) + 1
            count = count + 1
        end
    end
    assert(count == 9 and not (toggles.Yells or toggles["General Chat"] or toggles["Trade Chat"]))
    local order = ns.GetMapLocationCategoryOrder()
    local left = toggles[ns.GetPlayerCategoryLabel(order[1])]
    local right = toggles[ns.GetPlayerCategoryLabel(order[2])]
    assert(left.leftOffset < right.leftOffset and left.topOffset == right.topOffset)
    assert(columns[left.leftOffset] == 5 and columns[right.leftOffset] == 4)
    return toggles
end

local bubbleToggle = OpenLocationControls(settingsPanel)
local mapMemoryDropdown
for _, frame in ipairs(frames) do
    assert(not frame.Text or frame.Text:GetText() ~= "Show guildmates in your zone on the minimap button")
    if frame.parent == bubbleToggle.parent and frame.menuSetup then mapMemoryDropdown = frame end
end
assert(not bubbleToggle:GetChecked())
bubbleToggle:SetChecked(true)
bubbleToggle:OnClick()
assert(KnownPlayersSettings.showGuildLocationWorldMap)
bubbleToggle:SetChecked(false)
bubbleToggle:OnClick()
assert(not KnownPlayersSettings.showGuildLocationWorldMap)
local mapListToggles = WorldMapListToggles(bubbleToggle.parent)
for label, toggle in pairs(mapListToggles) do
    assert(toggle:GetChecked() == (label ~= "Whisper" and label ~= "Trade" and label ~= "Target"))
end
mapListToggles.Trade:SetChecked(true)
mapListToggles.Trade:OnClick()
assert(KnownPlayersSettings.mapLocationCategories.trade)
assert(mapMemoryDropdown and mapMemoryDropdown.selectionText() == "1 minute")
mapMemoryDropdown.menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
    if label == "5 minutes" then select(value) end
end})
assert(KnownPlayersSettings.mapSightingSeconds == 300 and mapMemoryDropdown.selectionText() == "5 minutes")
local location = ns.GetLocalLocation()
assert(location.uiMapID == uiMapID and location.x == 0 and location.y == mapY)

local launcher
for _, frame in ipairs(frames) do
    if frame.name == "KnownPlayersMinimapButton" then launcher = frame end
end
assert(launcher and launcher.parent == Minimap and launcher.centerTarget == Minimap
    and launcher.centerX == -0.43 * Minimap:GetWidth() and launcher.centerY == -0.27 * Minimap:GetHeight())
local tooltipLines = {}
GameTooltip = {SetOwner = Noop, SetText = Noop, Show = Noop, AddLine = function(_, line)
    tooltipLines[#tooltipLines + 1] = line
end}
zone, subzone, mapX = "Next Zone", "Next Subzone", 0.25
local reads = positionReads
launcher:OnEnter()
assert(tooltipLines[1] == "Next Zone · Next Subzone"
    and tooltipLines[2] == "Map coordinates 25.0, 50.0"
    and tooltipLines[3] == "Click to open the KnownPlayers window." and positionReads == reads + 1)
local restricted = {}
canaccessvalue = function(value) return value ~= restricted end
subzone, mapY = "", restricted
tooltipLines = {}
launcher:OnEnter()
assert(tooltipLines[1] == "Next Zone" and tooltipLines[2] == "Click to open the KnownPlayers window.")
canaccessvalue = nil
GameTooltip = nil
UIParent:SetHeight(1200)
launcher:OnClick()
local settingsWindow
for _, frame in ipairs(frames) do
    if frame.name == "KnownPlayersSettingsWindow" then
        settingsWindow = frame
        break
    end
end
assert(settingsWindow and settingsWindow:IsShown(), "The minimap launcher did not open the KnownPlayers window")
assert(settingsWindow.selectedTab == 4 and #settingsWindow.Tabs == #tabTitles)
for index, title in ipairs(tabTitles) do assert(settingsWindow.Tabs[index]:GetText() == title) end
local function ActiveStandalonePage()
    for _, frame in ipairs(frames) do
        if frame.parent == settingsWindow and frame.fitHeightContent and frame:IsShown() then return frame end
    end
end
local function UnclippedWindowHeight(page)
    return math.ceil((page.naturalContentHeight or page.fitHeightContent:GetHeight()) + settingsWindow.Tabs[1]:GetHeight()
        + 65 + page.fixedTopHeight)
end
assert(settingsWindow:GetHeight() == UnclippedWindowHeight(assert(ActiveStandalonePage())))
settingsWindow.Tabs[1]:OnClick()
local playerPage = assert(ActiveStandalonePage())
assert(settingsWindow:GetHeight() == UnclippedWindowHeight(playerPage))
UIParent:SetHeight(480)
UIParent:OnSizeChanged()
assert(settingsWindow:GetHeight() == 360 and settingsWindow.maxResizeHeight == 360)
local activeScroller = playerPage.fitHeightContent.parent
activeScroller:OnScrollRangeChanged(0, UnclippedWindowHeight(playerPage) - settingsWindow:GetHeight())
assert(activeScroller.mouseWheelEnabled)
UIParent:SetHeight(1200)
UIParent:OnSizeChanged()
assert(settingsWindow:GetHeight() == UnclippedWindowHeight(playerPage))
activeScroller:OnScrollRangeChanged(0, 0)
assert(not activeScroller.mouseWheelEnabled)
local windowToggle = OpenLocationControls(settingsWindow)
assert(not windowToggle:GetChecked())
local windowMapToggles = WorldMapListToggles(windowToggle.parent)
assert(windowMapToggles.Trade:GetChecked())
windowMapToggles.Trade:SetChecked(false)
windowMapToggles.Trade:OnClick()
assert(KnownPlayersSettings.mapLocationCategories.trade == false and not mapListToggles.Trade:GetChecked())
local function CheckDefaultTab(expectedTab, message)
    settingsWindow:Hide()
    settingsPanel:Hide()
    launcher:OnClick()
    settingsPanel:Show()
    assert(settingsWindow.selectedTab == expectedTab and settingsPanel.selectedTab == expectedTab, message)
end

KnownPlayersSettings.knownOnlyNameplates = true
nativeNameplates.nameplateShowFriendlyPlayers = "0"
settingsWindow.Tabs[3]:OnClick()
launcher:OnClick()
assert(settingsWindow.selectedTab == 3, "raising an already open window should retain its tab")
settingsPanel.Tabs[3]:OnClick()
CheckDefaultTab(4, "open Settings when friendly player nameplates are off")
assert(setupCard:IsShown() and setupApplyButton:IsShown())
nativeNameplates.nameplateShowFriendlyPlayers = "1"
nativeNameplates.nameplateShowAll = "0"
CheckDefaultTab(4, "open Settings when Always Show Nameplates is off")
nativeNameplates.nameplateShowAll = "1"
nativeNameplates.nameplateShowFriendlyNpcs = "0"
CheckDefaultTab(1, "open Player Lists when the missing NPC setting is unused")
KnownPlayersSettings.filterNPCNameplates = true
CheckDefaultTab(4, "open Settings when the enabled NPC filter needs friendly NPC nameplates")
nativeNameplates.nameplateShowFriendlyNpcs = "1"
CheckDefaultTab(1, "open Player Lists when Nameplate setup only has informational notes")
KnownPlayersSettings.knownOnlyNameplates = false
CheckDefaultTab(4, "open Settings when player nameplate filtering is disabled")
