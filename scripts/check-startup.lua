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
    elseif point == "TOPRIGHT" then
        self.rightOffset, self.topRightOffset = x, y
        self.topRightTarget = target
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
function widget:SetEnabled(enabled) self.enabled = enabled end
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

do
    local lib = {
        RequireContract = function(contract) return contract == 4 end,
        Npc = {GetAll = function() return {1} end},
        Enum = {npcFlags = {VENDOR = 1}},
    }
    local function LoadBridge(env)
        env._G = env
        setmetatable(env, {__index = _G})
        local bridge = {}
        setfenv(assert(loadfile(addon .. "/QuestieDBBridge.lua")), env)(addon, bridge)
        return bridge
    end

    local requests = 0
    local function RequestContract(contract, name)
        requests = requests + 1
        assert(contract == 6 and name == addon, "Request QuestieDB contract 6 with the addon name")
    end
    local modernLib = {Npc = lib.Npc, Enum = lib.Enum}
    local modern = LoadBridge({GetLibQuestieDB = function(contract, name)
        RequestContract(contract, name)
        return modernLib
    end})
    assert(requests == 1 and modern.LibQuestieDB == modernLib, "Request the modern library during startup")
    assert(modern.IsQuestieDBConnected())
    assert(modern.GetNPCServiceInfo(1).vendor and requests == 1, "Request the modern library only once")

    local refused = LoadBridge({LibQuestieDB = lib, GetLibQuestieDB = RequestContract})
    assert(not refused.IsQuestieDBConnected() and not refused.GetNPCServiceInfo(1) and requests == 2,
        "Do not use the legacy global when QuestieDB refuses the contract")

    local legacy = LoadBridge({LibQuestieDB = lib})
    assert(legacy.LibQuestieDB == lib and legacy.GetNPCServiceInfo(1).vendor)
end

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

local playerFilter, npcFilter, badgeToggle, minimapToggle, backupsButton, resetButton, setupApplyButton
local aboutButton
local chatKeys = {["Whisper"] = "whisper", ["General Chat"] = "generalChat", ["Trade Chat"] = "tradeChat", ["Yells"] = "yell"}
local chatRows, targetRow, avoidRow = {}, nil, nil
for _, frame in ipairs(frames) do
    if frame.Text and frame.Text.text == "Filter player nameplates" then
        playerFilter = frame
    elseif frame.Text and frame.Text.text == "Filter NPC nameplates" then
        npcFilter = frame
    elseif frame.Text and frame.Text.text == "Enable chat badges" then
        badgeToggle = frame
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
    elseif frame:GetText() == "Reset Settings…" then
        resetButton = frame
    elseif frame:GetText() == "Enable WoW settings" then
        setupApplyButton = frame
    elseif frame:GetText() == "About" then
        aboutButton = frame
    end
end
assert(playerFilter and npcFilter and playerFilter.topOffset == npcFilter.topOffset
    and playerFilter.leftOffset < npcFilter.leftOffset, "Both filters should share the primary row")
local homeContent = assert(badgeToggle).parent.parent
local homeScroller = homeContent.parent
local homePage = homeScroller.parent
local filterHeader = playerFilter.parent
assert(npcFilter.parent == filterHeader and filterHeader.parent == homePage
    and filterHeader.topLeftTarget == homePage and filterHeader:IsShown())
assert(filterHeader.topOffset - filterHeader:GetHeight() == homeScroller.topOffset,
    "The filtering controls should sit above the scrolling viewport")
assert(npcFilter.topOffset - npcFilter:GetHeight() > -filterHeader:GetHeight())
local setupCard = assert(setupApplyButton).parent
local setupHighlight, clickSection, chatSection, chatDisclosure, chatSummary, locationsSection, dataSection
for _, texture in ipairs(textures) do
    if texture.parent == setupCard and texture.layer == "BACKGROUND" then setupHighlight = texture end
end
assert(setupHighlight and not setupHighlight:IsShown())
for _, label in ipairs(fontStrings) do
    local value = label:GetText()
    assert(value ~= "Saved players", "Player Lists should omit the Saved players header")
    if label.parent == homePage or label.parent == homeContent then
        assert(value ~= "Version " .. ns.AddonVersion and value ~= "https://github.com/Martnat8/KnownPlayers")
    end
    if value == "Click behavior" and label.parent.parent == homeContent then clickSection = label.parent end
    if value == "Chat Badges" and label.parent.parent == homeContent then chatSection = label.parent end
    if value == "Tracked chat channels" then chatDisclosure = label.parent end
    if label.parent == chatDisclosure and value:match(" selected$") then chatSummary = label end
    if value == "Map & Minimap" and label.parent.parent == homeContent then locationsSection = label.parent end
    if value == "Saved Data" and label.parent.parent == homeContent then dataSection = label.parent end
    assert(value ~= "Map counts combine guild reports and recent nearby sightings.")
    assert(value ~= "Chat Memory", "Chat memory must use the category controls")
end
assert(chatSection and badgeToggle.parent == chatSection and badgeToggle:GetChecked())
assert(clickSection and clickSection.leftOffset == playerFilter.leftOffset)
assert(chatDisclosure.parent == chatSection and chatSummary:GetText() == "0 of 3 selected")
local chatPanel = chatRows.yell.parent
assert(chatPanel.parent == chatSection and chatPanel.topLeftTarget == chatDisclosure and not chatPanel:IsShown())
assert(chatRows.tradeChat.parent == chatPanel and chatRows.generalChat.parent == chatPanel)
assert(chatRows.whisper.parent == targetRow.parent and targetRow.parent ~= chatPanel)
assert(locationsSection and minimapToggle.parent == locationsSection, "Group the minimap button with location settings")
assert(dataSection and backupsButton.parent == dataSection and resetButton.parent == dataSection)

local function AppearanceSections(window)
    local sections = {}
    for _, label in ipairs(fontStrings) do
        if label:GetText() == "Names & Health" then
            local names = label.parent
            local body = names.parent
            if body.parent.parent.parent == window then
                sections.body, sections.names = body, names
                break
            end
        end
    end
    assert(sections.body and sections.names, "Appearance needs a shared player and NPC display section")
    for _, label in ipairs(fontStrings) do
        local title, frame = label:GetText(), label.parent
        if frame.parent == sections.body then
            assert(title ~= "Category Colors", "Each color box supplies its own heading")
            if title == "Distance & Opacity" then sections.distance = frame end
        elseif frame.parent == sections.names then
            if title == "Minions & Totems" then sections.summonButton = frame end
            if title == "Hostile Creatures" then sections.hostileButton = frame end
        elseif frame.parent and frame.parent.parent == sections.names then
            if title == "Minions" then sections.summons = frame.parent end
        elseif frame.parent and frame.parent.parent == sections.body then
            if title == "Player category colors" then sections.playerColors = frame end
            if title == "NPC category colors" then sections.npcColors = frame end
        end
    end
    assert(sections.playerColors and sections.npcColors)
    sections.colors = sections.playerColors.parent
    assert(sections.summonButton and sections.summons and sections.hostileButton and sections.distance and sections.colors)
    assert(sections.summonButton.topLeftTarget == sections.names and sections.summons.topLeftTarget == sections.summonButton
        and sections.summons.topLeftPoint == "BOTTOMLEFT")
    assert(sections.playerColors.parent == sections.colors and sections.npcColors.parent == sections.colors)
    return sections
end

do
    local appearance = AppearanceSections(settingsPanel)
    local baseHeight = appearance.body:GetHeight()
    local namesHeight = appearance.names:GetHeight()
    local distanceTop = appearance.distance.topOffset
    local colorsTop = appearance.colors.topOffset
    assert(not appearance.summons:IsShown() and appearance.colors:IsShown() and not appearance.colors.OnClick)
    assert(appearance.playerColors:IsShown() and appearance.npcColors:IsShown())
    assert(colorsTop < distanceTop - appearance.distance:GetHeight())
    appearance.summonButton:OnClick()
    assert(appearance.summons:IsShown() and appearance.distance.topOffset < distanceTop)
    assert(appearance.names:GetHeight() > namesHeight)
    assert(appearance.body:GetHeight() > baseHeight and appearance.colors:IsShown()
        and appearance.colors.topOffset < colorsTop)
    appearance.summonButton:OnClick()
    assert(not appearance.summons:IsShown() and appearance.distance.topOffset == distanceTop)
    assert(appearance.names:GetHeight() == namesHeight)
    assert(appearance.colors:IsShown() and appearance.colors.topOffset == colorsTop
        and appearance.body:GetHeight() == baseHeight)

    local hostilePanel
    for _, frame in ipairs(frames) do
        if frame.parent == appearance.names and frame.topLeftTarget == appearance.hostileButton then hostilePanel = frame end
    end
    assert(hostilePanel and not hostilePanel:IsShown())
    appearance.hostileButton:OnClick()
    assert(hostilePanel:IsShown() and appearance.distance.topOffset < distanceTop)
    local hostileChoices = {Hide = "hostileCreatureNameMode", Never = "hostileCreatureHealthBarMode",
        Custom = "hostileCreatureColorMode"}
    for _, frame in ipairs(frames) do
        if frame.parent == hostilePanel and frame.menuSetup then
            assert(frame.selectionText() == "WoW default")
            frame.menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
                local key = hostileChoices[label]
                if key then
                    select(value)
                    assert(KnownPlayersSettings[key] == value and frame.selectionText() == label)
                    hostileChoices[label] = nil
                end
            end})
            frame.menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
                if label == "WoW default" then select(value) end
            end})
        end
    end
    assert(not next(hostileChoices))
    appearance.hostileButton:OnClick()
    assert(not hostilePanel:IsShown() and appearance.names:GetHeight() == namesHeight)

    local dropdowns = {}
    for _, frame in ipairs(frames) do
        if frame.parent == appearance.names and frame.menuSetup then dropdowns[#dropdowns + 1] = frame end
    end
    table.sort(dropdowns, function(a, b)
        if a.topOffset ~= b.topOffset then return a.topOffset > b.topOffset end
        return a.leftOffset < b.leftOffset
    end)
    assert(#dropdowns == 4 and dropdowns[1].topOffset == dropdowns[2].topOffset
        and dropdowns[3].topOffset == dropdowns[4].topOffset)
    assert(dropdowns[1].leftOffset == dropdowns[3].leftOffset
        and dropdowns[2].leftOffset == dropdowns[4].leftOffset and dropdowns[1].leftOffset < dropdowns[2].leftOffset)

    dropdowns[1].menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
        if label == "First name" then select(value) end
    end})
    assert(dropdowns[1].selectionText() == "First name" and dropdowns[2].selectionText() == "Full name")
    dropdowns[1].menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
        if label == "Full name" then select(value) end
    end})
    dropdowns[4].menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
        if label == "In combat" then select(value) end
    end})
    assert(dropdowns[3].selectionText() == "Always" and dropdowns[4].selectionText() == "In combat")
    dropdowns[4].menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
        if label == "Always" then select(value) end
    end})
end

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
        assert(nameToggle.topOffset - dropdown.topOffset == 53, "the health menu should follow the summon name option")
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

local function FirstDropdown(row)
    assert(row)
    for _, frame in ipairs(frames) do
        if frame.parent == row and frame.menuSetup then return frame end
    end
end
for _, key in ipairs({"generalChat", "tradeChat", "yell"}) do
    local dropdown = assert(FirstDropdown(chatRows[key]))
    assert(dropdown.selectionText() == "1 minute")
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
ns.InitializeDatabase()
assert(FirstDropdown(chatRows.generalChat).selectionText() == "5 minutes")

local targetOptions = {}
FirstDropdown(targetRow).menuSetup(nil, {CreateRadio = function(_, label) targetOptions[#targetOptions + 1] = label end})
local whisperDropdown = assert(FirstDropdown(chatRows.whisper))
local whisperOptions, selectWhisper = {}, {}
whisperDropdown.menuSetup(nil, {CreateRadio = function(_, label, _, select, option)
    whisperOptions[#whisperOptions + 1] = label
    selectWhisper[label] = function() select(option) end
end})
assert(table.concat(whisperOptions, ",") == table.concat(targetOptions, ","), "Whisper and Target need the same retention menu")
assert(selectWhisper["1 hour"])
assert(whisperDropdown.selectionText() == "30 seconds")
selectWhisper["2 minutes"]()
ns.InitializeDatabase()
assert(ns.GetCategoryRetentionSeconds("whisper") == 120 and whisperDropdown.selectionText() == "2 minutes")
selectWhisper["6 hours"]()
ns.InitializeDatabase()
assert(ns.GetCategoryRetentionSeconds("whisper") == 21600 and whisperDropdown.selectionText() == "6 hours")
selectWhisper["Custom..."]()
local whisperMinutes
for _, label in ipairs(fontStrings) do
    local field = label.parent
    if label:GetText() == "m" and field.OnEditFocusLost and field.parent.parent == chatRows.whisper then
        whisperMinutes = field
    end
end
assert(whisperMinutes and whisperMinutes.parent:IsShown())
whisperMinutes:SetText("15")
whisperMinutes:OnEditFocusLost()
ns.InitializeDatabase()
assert(ns.GetCategoryRetentionSeconds("whisper") == 22500 and whisperDropdown.selectionText() == "Custom...")
selectWhisper.Forever()
ns.InitializeDatabase()
assert(ns.GetCategoryRetentionSeconds("whisper") == nil and whisperDropdown.selectionText() == "Forever")
selectWhisper["30 seconds"]()

local order = KnownPlayersSettings.nameplateColorOrder
assert(table.concat(order, ",", 1, 3) == "yell,tradeChat,generalChat")
local listOrder = table.concat(order, ",", 4)
assert(listOrder == "avoid,rival,enemy,guild,associated,manual,raid,party,trade,whisper,target",
    "Player Lists should start in default priority order")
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
local priorityScroller = homeScroller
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
function priorityBody:GetTop() return 350 + scroll end
function priorityBody:GetBottom() return self:GetTop() - self:GetHeight() end
for _, frame in ipairs(frames) do
    if frame.parent == priorityBody and frame:GetHeight() == 31 then
        function frame:GetBottom() return priorityBody:GetTop() + self.topOffset - self:GetHeight() end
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
local settingsCollapsedHeight = homeContent:GetHeight()
chatDisclosure:OnClick()
assert(chatPanel:IsShown() and homeContent:GetHeight() > settingsCollapsedHeight)
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
assert(dragGlow:IsShown() and dragGlow.allPointsTarget == chatRows.yell)
cursorY = 82
priorityBody:OnUpdate(0.1)
assert(scroll > 0 and order[1] == "yell", "Scrolling while dragging must leave the saved order intact")
cursorY = 180
dragHandle:OnDragStop()
assert(not dragGlow:IsShown() and order[1] == "yell", "Dropping below the chat section should cancel the drag")
SetCursorAtRow(chatRows.yell)
dragHandle:OnDragStart()
SetCursorAtRow(chatRows.generalChat)
dragHandle:OnDragStop()
assert(not dragGlow:IsShown() and table.concat(order, ",", 1, 3) == "tradeChat,generalChat,yell",
    "A drop should reorder public chat rows and clear the glow")
assert(table.concat(order, ",", 4) == listOrder, "Reordering channels should preserve Player Lists priority")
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
chatDisclosure:OnClick()
assert(not chatPanel:IsShown() and homeContent:GetHeight() == settingsCollapsedHeight)

do
    local npcCategories, rememberedHeading, sourceStatus, npcHandle, npcGlow, viewList
    for _, label in ipairs(fontStrings) do
        local text = label:GetText()
        if text == "Show category" then npcCategories = label.parent end
        if text == "Remembered NPCs" then rememberedHeading = label end
        if text and text:match("^QuestieDB |c") then sourceStatus = label end
    end
    assert(npcCategories and rememberedHeading and sourceStatus.parent == npcCategories)
    local remembered, npcBody = rememberedHeading.parent, npcCategories.parent
    assert(remembered.parent == npcBody and remembered.topLeftTarget == npcCategories
        and remembered.topLeftPoint == "BOTTOMLEFT", "Remembered NPCs belongs below nameplate categories")
    local retention
    for _, frame in ipairs(frames) do
        if frame.parent == remembered and FirstDropdown(frame) then retention = frame end
    end
    assert(retention and retention.topOffset < rememberedHeading.topOffset)
    local dropdown = assert(FirstDropdown(retention))
    local previous = dropdown.selectionText()
    local height = npcBody:GetHeight()
    local function SelectRetention(value)
        dropdown.menuSetup(nil, {CreateRadio = function(_, label, _, select, entry)
            if label == value then select(entry) end
        end})
        assert(dropdown.selectionText() == value)
    end
    SelectRetention("Custom...")
    assert(npcBody:GetHeight() > height)
    SelectRetention(previous)
    assert(npcBody:GetHeight() == height)

    for _, frame in ipairs(frames) do
        assert(frame:GetText() ~= "NPC Manager")
        if frame.parent == remembered and frame:GetText() == "View List" then viewList = frame end
        if frame.parent and frame.parent.parent == npcCategories and frame.OnDragStart then npcHandle = frame end
    end
    for _, texture in ipairs(textures) do
        if texture.parent == npcCategories and texture.layer == "BACKGROUND" then npcGlow = texture end
    end
    assert(npcHandle and npcGlow and not npcGlow:IsShown())
    local npcScroller = npcBody.parent
    local npcPage = npcScroller.parent
    local scrollRectUpdates = 0
    function npcScroller:UpdateScrollChildRect()
        assert(self.parent:IsShown() and npcBody:GetHeight() == height)
        scrollRectUpdates = scrollRectUpdates + 1
    end
    function npcScroller:GetEffectiveScale() return nil end
    npcHandle:OnDragStart()
    assert(npcGlow:IsShown() and npcGlow.allPointsTarget == npcHandle.parent)
    npcHandle:OnDragStop()
    assert(not npcGlow:IsShown())

    assert(viewList and viewList.topRightTarget == remembered)
    assert(sourceStatus:GetText() == "QuestieDB |cffff5454not connected|r")
    local originalQuestieDB = ns.LibQuestieDB
    ns.LibQuestieDB = {RequireContract = function(contract) return contract == 4 end,
        Npc = {GetAll = function() end}, Enum = {npcFlags = {}}}
    settingsPanel.Tabs[2]:OnClick()
    assert(sourceStatus:GetText() == "QuestieDB |cff59ff73connected|r")
    assert(scrollRectUpdates == 0 and npcPage.OnUpdate)
    npcPage:OnUpdate()
    assert(scrollRectUpdates == 1 and not npcPage.OnUpdate, "Refresh NPC Lists after it opens without mouse input")
    ns.LibQuestieDB = originalQuestieDB

    viewList:OnClick()
    local rememberedWindow
    for _, frame in ipairs(frames) do
        if frame.name == "KnownPlayersRememberedNPCsListWindow" then
            rememberedWindow = frame
        end
        assert(frame.name ~= "KnownPlayersNPCManagerWindow")
    end
    assert(rememberedWindow and rememberedWindow:IsShown() and rememberedWindow.settingsPage == npcPage)
    settingsPanel.Tabs[4]:OnClick()
    assert(not rememberedWindow:IsShown(), "Leaving NPC Lists closes the saved NPC list")
end

assert(backupsButton.topLeftTarget == dataSection and resetButton.topRightTarget == dataSection
    and backupsButton.topOffset == resetButton.topRightOffset, "Keep backup and reset on the same row")
assert(StaticPopupDialogs.KNOWNPLAYERS_RESET_SETTINGS.text:find("Your saved player and NPC lists will be kept.", 1, true))
local function CheckSettingsLayout(setupBottom)
    assert(clickSection.topOffset < setupBottom)
    assert(chatSection.topOffset < clickSection.topOffset - clickSection:GetHeight())
    assert(locationsSection.topOffset < chatSection.topOffset - chatSection:GetHeight())
    assert(dataSection.topOffset < locationsSection.topOffset - locationsSection:GetHeight())
    local bottomPadding = homeContent:GetHeight() + dataSection.topOffset - dataSection:GetHeight()
    assert(bottomPadding > 0 and bottomPadding <= 20, "The scrolling content should end just below Saved Data")
end

local collapsedHeight = homeContent:GetHeight()
homeScroller:SetHeight(650)
homeScroller:OnSizeChanged()
CheckSettingsLayout(0)
assert(homeContent:GetHeight() == collapsedHeight, "A taller viewport should not insert space between sections")
homeScroller:SetHeight(180)
homeScroller:OnSizeChanged()
npcFilter:SetChecked(true)
npcFilter:OnClick()
assert(setupCard:IsShown() and not setupHighlight:IsShown() and homeContent:GetHeight() > collapsedHeight,
    "QuestieDB guidance should appear without a WoW settings alert")
CheckSettingsLayout(setupCard.topOffset - setupCard:GetHeight())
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
assert(setupApplyButton:IsShown() and setupHighlight:IsShown())
setupApplyButton:OnClick()
assert(applied and not setupApplyButton:IsShown() and not setupHighlight:IsShown())
ns.GetNameplateSetting, ns.EnableNameplateSettings = readNameplateSetting, enableNameplateSettings
npcFilter:SetChecked(false)
npcFilter:OnClick()
assert(not setupCard:IsShown())
assert(homeContent:GetHeight() == collapsedHeight)
CheckSettingsLayout(0)
local clickDropdowns = {}
for _, frame in ipairs(frames) do
    if frame.parent == clickSection and frame.menuSetup then clickDropdowns[#clickDropdowns + 1] = frame end
end
table.sort(clickDropdowns, function(a, b)
    if a.topOffset == b.topOffset then return a.leftOffset < b.leftOffset end
    return a.topOffset > b.topOffset
end)
assert(#clickDropdowns == 6)
for index = 1, #clickDropdowns, 2 do
    local outside, inside = clickDropdowns[index], clickDropdowns[index + 1]
    assert(outside.selectionText() == "WoW default" and inside.selectionText() == "WoW default")
    assert(outside.topOffset == inside.topOffset and outside.leftOffset == clickDropdowns[1].leftOffset
        and inside.leftOffset == clickDropdowns[2].leftOffset and outside.leftOffset + outside:GetWidth() < inside.leftOffset)
end
assert(hitTestInsets[0][1] == 1 and hitTestInsets[1][4] == 8)
local messageModeDropdown, bubbleDurationDropdown, badgeSizeSlider
for _, frame in ipairs(frames) do
    if frame.parent == chatSection and frame.menuSetup then
        if frame.selectionText() == "On hover" then messageModeDropdown = frame
        elseif frame.selectionText() == "5 seconds" then bubbleDurationDropdown = frame end
    end
    if frame.parent == chatSection and frame.OnValueChanged then badgeSizeSlider = frame end
end
assert(messageModeDropdown.enabled and bubbleDurationDropdown.enabled)
assert(messageModeDropdown.topOffset == bubbleDurationDropdown.topOffset
    and messageModeDropdown.leftOffset + messageModeDropdown:GetWidth() < bubbleDurationDropdown.leftOffset)
assert(badgeSizeSlider.enabled and badgeSizeSlider.minimum == 50 and badgeSizeSlider.maximum == 200
    and badgeSizeSlider.value == 100 and badgeSizeSlider.leftOffset + badgeSizeSlider:GetWidth() > bubbleDurationDropdown.leftOffset)
badgeSizeSlider:SetValue(150)
assert(KnownPlayersSettings.chatBadgeSize == 150)
local function Choose(dropdown, text)
    dropdown.menuSetup(nil, {CreateRadio = function(_, label, _, select, value)
        if label == text then select(value) end
    end})
    assert(dropdown.selectionText() == text)
end
Choose(messageModeDropdown, "On click")
Choose(clickDropdowns[1], "Click-through")
assert(not KnownPlayersSettings.friendlyPlayerClicksOutOfCombat and KnownPlayersSettings.friendlyPlayerClicksInCombat)
assert(hitTestInsets[0][1] == 1 and hitTestInsets[1][4] == 8)
Choose(clickDropdowns[2], "Click-through")
assert(not KnownPlayersSettings.friendlyPlayerClicksInCombat and KnownPlayersSettings.friendlyNPCClicksOutOfCombat)
assert(hitTestInsets[0][1] == 1)
Choose(clickDropdowns[3], "Click-through")
assert(not KnownPlayersSettings.friendlyNPCClicksOutOfCombat and KnownPlayersSettings.friendlyNPCClicksInCombat)
assert(hitTestInsets[0][1] == 1)
Choose(clickDropdowns[4], "Click-through")
assert(not KnownPlayersSettings.friendlyNPCClicksInCombat and hitTestInsets[0][1] > 100)
Choose(clickDropdowns[5], "Click-through")
assert(not KnownPlayersSettings.enemyClicksOutOfCombat and KnownPlayersSettings.enemyClicksInCombat)
assert(hitTestInsets[0][1] > 100 and hitTestInsets[1][4] == 8)
Choose(clickDropdowns[6], "Click-through")
assert(hitTestInsets[0][1] > 100 and hitTestInsets[1][4] > 100)
assert(KnownPlayersSettings.chatBadgeMessageMode == "click")
Choose(messageModeDropdown, "On hover")
Choose(bubbleDurationDropdown, "10 seconds")
assert(KnownPlayersSettings.chatBadgeMessageMode == "hover" and KnownPlayersSettings.chatBubbleSeconds == 10)
Choose(messageModeDropdown, "On target")
ns.InitializeDatabase()
assert(KnownPlayersSettings.chatBadgeMessageMode == "target" and bubbleDurationDropdown.enabled)
Choose(messageModeDropdown, "While badge is visible")
ns.InitializeDatabase()
assert(KnownPlayersSettings.chatBadgeMessageMode == "visible" and not bubbleDurationDropdown.enabled)
Choose(messageModeDropdown, "Off")
assert(messageModeDropdown.enabled and not bubbleDurationDropdown.enabled)
assert(badgeSizeSlider.enabled)
Choose(messageModeDropdown, "On hover")
badgeToggle:SetChecked(false)
badgeToggle:OnClick()
assert(not KnownPlayersSettings.showChatBadges and not messageModeDropdown.enabled and not bubbleDurationDropdown.enabled)
assert(not badgeSizeSlider.enabled)
chatDisclosure:OnClick()
local yellToggle = chatRows.yell.tracking
yellToggle:SetChecked(true)
yellToggle:OnClick()
assert(chatPanel:IsShown() and KnownPlayersSettings.trackYells and chatSummary:GetText() == "1 of 3 selected")
Choose(FirstDropdown(chatRows.yell), "2 minutes")
yellToggle:SetChecked(false)
yellToggle:OnClick()
chatDisclosure:OnClick()
badgeToggle:SetChecked(true)
badgeToggle:OnClick()
assert(KnownPlayersSettings.showChatBadges and messageModeDropdown.enabled and bubbleDurationDropdown.enabled)
assert(badgeSizeSlider.enabled and badgeSizeSlider.value == 150)
for _, dropdown in ipairs(clickDropdowns) do Choose(dropdown, "WoW default") end
assert(KnownPlayersSettings.friendlyPlayerClicksOutOfCombat and KnownPlayersSettings.friendlyPlayerClicksInCombat)
assert(KnownPlayersSettings.friendlyNPCClicksOutOfCombat and KnownPlayersSettings.friendlyNPCClicksInCombat
    and KnownPlayersSettings.enemyClicksOutOfCombat and KnownPlayersSettings.enemyClicksInCombat)
assert(hitTestInsets[0][1] == 1 and hitTestInsets[1][4] == 8)
assert(KnownPlayersSettings.chatBadgeMessageMode == "hover" and KnownPlayersSettings.chatBubbleSeconds == 10)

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
local sliderRow = npcDistanceSlider.parent
assert(sliderRow:GetHeight() - sliderRow.topOffset == 40)
local sliderFeedback
for _, label in ipairs(fontStrings) do
    if label.parent == sliderRow and label:GetText() == "WoW kept the displayed value" then sliderFeedback = label end
end
assert(sliderFeedback and sliderFeedback:GetStringHeight() - sliderFeedback.topOffset <= sliderRow:GetHeight(),
    "Feedback needs to fit beneath the slider within the tighter row")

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
                if frame.Text and frame.Text:GetText() == "Show world map bubbles" then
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
    local disclosure, summary, box
    for _, label in ipairs(fontStrings) do
        if label:GetText() == "Lists on the world map" and label.parent.parent == section then
            disclosure = label.parent
        end
    end
    assert(disclosure and disclosure.OnClick, "the map lists should have a disclosure button")
    for _, label in ipairs(fontStrings) do
        if label.parent == disclosure and label:GetText():match(" selected$") then summary = label end
    end
    assert(summary, "show how many map lists are selected")
    local toggles, columns, count = {}, {}, 0
    for _, frame in ipairs(frames) do
        if frame.parent == section and frame.topLeftTarget == disclosure then box = frame end
        if box and frame.parent == box and frame.Text then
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
    return toggles, disclosure, box, summary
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
local mapListToggles, listsDisclosure, listsBox, listsSummary = WorldMapListToggles(bubbleToggle.parent)
assert(not listsBox:IsShown() and listsSummary:GetText() == "6 of 9 selected")
assert(minimapToggle.topOffset == bubbleToggle.topOffset and bubbleToggle.topOffset > mapMemoryDropdown.topOffset
    and minimapToggle.leftOffset < bubbleToggle.leftOffset)
listsDisclosure:OnClick()
assert(listsBox:IsShown() and homeContent:GetHeight() > collapsedHeight)
CheckSettingsLayout(0)
for label, toggle in pairs(mapListToggles) do
    assert(toggle:GetChecked() == (label ~= "Whisper" and label ~= "Trade" and label ~= "Target"))
end
mapListToggles.Trade:SetChecked(true)
mapListToggles.Trade:OnClick()
assert(KnownPlayersSettings.mapLocationCategories.trade)
assert(listsSummary:GetText() == "7 of 9 selected")
listsDisclosure:OnClick()
assert(not listsBox:IsShown() and homeContent:GetHeight() == collapsedHeight)
assert(mapListToggles.Trade:GetChecked() and listsSummary:GetText() == "7 of 9 selected")
assert(mapMemoryDropdown and mapMemoryDropdown.selectionText() == "1 minute")
assert(minimapToggle.leftOffset == messageModeDropdown.leftOffset
    and bubbleToggle.leftOffset == bubbleDurationDropdown.leftOffset
    and mapMemoryDropdown.leftOffset > minimapToggle.leftOffset)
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
assert(launcher and launcher.parent == Minimap and launcher.centerTarget == Minimap and launcher.dragButton == "LeftButton"
    and launcher.centerX < 0 and launcher.centerY < 0)
function launcher:GetPoint() return "CENTER", self.centerTarget end
function Minimap:GetCenter() return 200, 100 end
function Minimap:GetEffectiveScale() return 2 end
local tooltipLines = {}
GameTooltip = {SetOwner = Noop, SetText = Noop, Show = Noop, AddLine = function(_, line)
    tooltipLines[#tooltipLines + 1] = line
end}
zone, subzone, mapX = "Next Zone", "Next Subzone", 0.25
local reads = positionReads
launcher:OnEnter()
assert(tooltipLines[1] == "Next Zone · Next Subzone"
    and tooltipLines[2] == "Map coordinates 25.0, 50.0"
    and tooltipLines[3] == "Click to open the KnownPlayers window."
    and tooltipLines[4] == "Drag to move around the minimap." and positionReads == reads + 1)
local restricted = {}
canaccessvalue = function(value) return value ~= restricted end
subzone, mapY = "", restricted
tooltipLines = {}
launcher:OnEnter()
assert(tooltipLines[1] == "Next Zone" and tooltipLines[2] == "Click to open the KnownPlayers window.")
canaccessvalue = nil
GameTooltip = nil
local defaultAngle = KnownPlayersSettings.minimapButtonAngle
cursorX, cursorY = 560, 200
launcher:OnDragStart()
assert(launcher.dragging and launcher.centerX == Minimap:GetWidth() / 2 and launcher.centerY == 0)
cursorX, cursorY = 400, 320
launcher:OnUpdate()
launcher:OnDragStop()
assert(not launcher.dragging and not launcher.OnUpdate and KnownPlayersSettings.minimapButtonAngle == 90)
assert(math.abs(launcher.centerX) < 0.001 and launcher.centerY == Minimap:GetHeight() / 2)
local collector = NewWidget()
launcher.parent = collector
launcher:OnDragStart()
assert(not launcher.dragging, "The minimap launcher must leave a button collector's layout alone")
KnownPlayersSettings.minimapButtonAngle = defaultAngle
ns.RefreshMinimapButton()
assert(launcher.centerY == Minimap:GetHeight() / 2)
launcher.parent = Minimap
ns.RefreshMinimapButton()
assert(launcher.centerX < 0 and launcher.centerY < 0)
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
settingsWindow.Tabs[2]:OnClick()
do
    local npcPage = assert(ActiveStandalonePage())
    local npcScroller = npcPage.fitHeightContent.parent
    local scrollRectUpdated
    function npcScroller:UpdateScrollChildRect()
        assert(settingsWindow:GetHeight() == UnclippedWindowHeight(npcPage))
        scrollRectUpdated = true
    end
    assert(not scrollRectUpdated and npcPage.OnUpdate)
    npcPage:OnUpdate()
    assert(scrollRectUpdated and not npcPage.OnUpdate, "Update the scroll bounds after fitting the standalone window")
end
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
local windowMapToggles, windowDisclosure, windowLists, windowSummary = WorldMapListToggles(windowToggle.parent)
assert(not windowLists:IsShown() and windowSummary:GetText() == "7 of 9 selected")
local closedWindowHeight = settingsWindow:GetHeight()
windowDisclosure:OnClick()
assert(windowLists:IsShown() and settingsWindow:GetHeight() > closedWindowHeight)
assert(settingsWindow:GetHeight() == UnclippedWindowHeight(assert(ActiveStandalonePage())))
assert(windowMapToggles.Trade:GetChecked())
windowMapToggles.Trade:SetChecked(false)
windowMapToggles.Trade:OnClick()
assert(KnownPlayersSettings.mapLocationCategories.trade == false and not mapListToggles.Trade:GetChecked())
assert(listsSummary:GetText() == "6 of 9 selected" and windowSummary:GetText() == "6 of 9 selected")
windowDisclosure:OnClick()
assert(not windowLists:IsShown() and settingsWindow:GetHeight() == closedWindowHeight)

do
    UIParent:SetHeight(1800)
    UIParent:OnSizeChanged()
    settingsWindow.Tabs[3]:OnClick()
    local appearance = AppearanceSections(settingsWindow)
    local page = assert(ActiveStandalonePage())
    local height = settingsWindow:GetHeight()
    assert(height == UnclippedWindowHeight(page))
    appearance.summonButton:OnClick()
    assert(appearance.summons:IsShown() and appearance.colors:IsShown() and settingsWindow:GetHeight() > height)
    assert(settingsWindow:GetHeight() == UnclippedWindowHeight(page))
    UIParent:SetHeight(480)
    UIParent:OnSizeChanged()
    assert(settingsWindow:GetHeight() == 360)
    local scroller = appearance.body.parent
    scroller:OnScrollRangeChanged(0, UnclippedWindowHeight(page) - settingsWindow:GetHeight())
    assert(scroller.mouseWheelEnabled)
    UIParent:SetHeight(1800)
    UIParent:OnSizeChanged()
    appearance.summonButton:OnClick()
    assert(not appearance.summons:IsShown() and appearance.colors:IsShown() and settingsWindow:GetHeight() == height)
    UIParent:SetHeight(1200)
    UIParent:OnSizeChanged()
end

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

do
    assert(aboutButton and aboutButton.parent == homePage)
    aboutButton:OnClick()
    local about = assert(homePage.aboutWindow)
    assert(about.dragButton == "LeftButton")
    local moving
    function about:StartMoving() moving = true end
    function about:StopMovingOrSizing() moving = false end
    about:OnDragStart()
    assert(moving, "The About window should start moving when dragged")
    about:OnDragStop()
    assert(moving == false, "The About window should stop moving when released")
    local versionLabel, repositoryLabel, summary, npcHelp
    for _, label in ipairs(fontStrings) do
        if label.parent.parent and label.parent.parent.parent == about then
            local text = label:GetText() or ""
            assert(text ~= "Backup & Restore" and text ~= "Privacy & Commands")
            assert(not text:find("/kp", 1, true), "About should omit slash commands")
            if text == "Version " .. ns.AddonVersion then versionLabel = label end
            if text == "https://github.com/Martnat8/KnownPlayers" then repositoryLabel = label end
            if text:find("familiar faces in WoW Forever", 1, true) then summary = label end
            if text:find("saved titles and locations", 1, true) then npcHelp = label end
        end
    end
    assert(versionLabel and repositoryLabel, "About should show the version and repository")
    assert(summary and npcHelp, "About should describe the addon and saved NPC details")
end

do
    local npcID, title = "12001", "Fixture Quartermaster"
    function UnitExists(unit) return unit == "target" end
    function UnitIsPlayer() return false end
    function UnitName() return "Fixture NPC" end
    function UnitGUID() return "Creature-0-0-0-0-" .. npcID .. "-0000000001" end
    function GetRealZoneText() return "Fixture Zone" end
    function GetSubZoneText() return "Fixture Subzone" end
    C_TooltipInfo = {GetUnit = function()
        return {lines = {{leftText = UnitName()}, {leftText = title}}}
    end}
    SlashCmdList.KNOWNPLAYERS("npctoggle")
    local saved = KnownPlayersDB.npcs[npcID]
    assert(saved and saved.title == title and saved.location.zone == "Fixture Zone"
        and saved.location.subzone == "Fixture Subzone")

    local menuBuilder
    Menu = {ModifyMenu = function(tag, build)
        assert(tag == "MENU_UNIT_TARGET")
        menuBuilder = build
    end}
    ns.InitializeNPCMenu()
    npcID, title = "12002", "Level 60"
    local actions = {}
    menuBuilder(nil, {CreateDivider = Noop, CreateTitle = Noop,
        CreateButton = function(_, label, callback) actions[label] = callback end}, {unit = "target"})
    actions["Remember NPC"]()
    assert(KnownPlayersDB.npcs[npcID].title == nil and KnownPlayersDB.npcs[npcID].location.zone == "Fixture Zone")
end
