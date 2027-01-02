local addonName, ns = ...
local panel, settingsWindow
local settingsRefreshers = {}

local TABLE_LEFT, ROW_HEIGHT = 18, 31
local TRACKING_CONTROLS = {
    handle = 24, trackingX = 29, durationX = 190, duration = 123,
    manageX = 359, manage = 70, color = 28,
}
local CONTENT_RIGHT_PADDING = 18
local SCROLL_LEFT, SCROLL_RIGHT = 3, 28
local SCROLL_TOP, SCROLL_BOTTOM = 4, 6
local PAGE_PADDING, WINDOW_PADDING = 6, 10
local MIN_SETTINGS_HEIGHT = 340
local DISCLOSURE_HEIGHT = 28
local APPEARANCE_PADDING = 12
local CONTENT_WIDTH = TABLE_LEFT + TRACKING_CONTROLS.manageX + TRACKING_CONTROLS.manage + CONTENT_RIGHT_PADDING
local SETTINGS_SECTION_WIDTH = CONTENT_WIDTH - TABLE_LEFT - CONTENT_RIGHT_PADDING
local SETTINGS_VALUE_X = 114
local SETTINGS_COLUMN_GAP = 12
local SETTINGS_COLUMN_WIDTH = math.floor((SETTINGS_SECTION_WIDTH - SETTINGS_COLUMN_GAP) / 2)
local SETTINGS_SECOND_COLUMN = SETTINGS_COLUMN_WIDTH + SETTINGS_COLUMN_GAP
local INSET_WIDTH = CONTENT_WIDTH + SCROLL_LEFT + SCROLL_RIGHT + 2 * PAGE_PADDING
local function RegisterSettingsRefresher(callback)
    settingsRefreshers[#settingsRefreshers + 1] = callback
end
local function RefreshSettingsControls()
    for _, callback in ipairs(settingsRefreshers) do callback() end
end

local function RunInitialTrackingScan(key)
    if key == "party" or key == "raid" then
        if ns.ScanGroupRoster then ns.ScanGroupRoster() end
    elseif key == "guild" then
        if ns.RequestGuildRoster then ns.RequestGuildRoster() end
        if ns.ScanGuildRoster then ns.ScanGuildRoster() end
    elseif key == "associated" and ns.ScanBattleNetFriends then
        ns.ScanBattleNetFriends()
    end
end

function ns.GetInitialTrackingScans(settings)
    ns.FillKnownPlayersSettingsDefaults(settings)
    local function TurnsOn(key)
        return not ns.CategoryTrackingEnabled(key) and ns.CategoryTrackingEnabled(key, settings)
    end
    local scans = {}
    if TurnsOn("party") or TurnsOn("raid") then scans[#scans + 1] = "party" end
    if TurnsOn("guild") then scans[#scans + 1] = "guild" end
    if TurnsOn("associated") then scans[#scans + 1] = "associated" end
    return scans
end

local function RefreshImmediately(callback)
    if callback then callback() end
end

function ns.ApplyKnownPlayersSettings(settings, initialScans, refresh)
    initialScans = initialScans or ns.GetInitialTrackingScans(settings)
    refresh = refresh or RefreshImmediately
    -- The CVar backups describe this client and travel with its live settings.
    local previous = KnownPlayersSettings or {}
    previous.knownOnlyNameplates = false
    previous.filterNPCNameplates = false
    if ns.RestoreNativeOverheadNames then ns.RestoreNativeOverheadNames() end
    if ns.RestoreNPCNameplateCVars then ns.RestoreNPCNameplateCVars() end
    settings.overheadNameCVarsBackup = previous.overheadNameCVarsBackup
    settings.npcCVarBackup = previous.npcCVarBackup
    settings.nameplateClickInsetsBackup = previous.nameplateClickInsetsBackup
    if ns.PruneRecentChatMessages and KnownPlayersSettings then ns.PruneRecentChatMessages(time()) end
    KnownPlayersSettings = settings
    ns.InitializeDatabase()
    if ns.PruneRecentChatMessages then ns.PruneRecentChatMessages(time()) end
    if not ns.CategoryTrackingEnabled("associated") then ns.ClearPendingBattleNetObservations() end
    if ns.InitializeNameplateColors then ns.InitializeNameplateColors() end
    if ns.InvalidateBattleNetIndex then ns.InvalidateBattleNetIndex() end
    for _, key in ipairs(initialScans) do RunInitialTrackingScan(key) end
    if ns.SyncNativeOverheadNames then ns.SyncNativeOverheadNames() end
    if ns.SyncNPCNameplateCVars then ns.SyncNPCNameplateCVars() end
    if ns.SyncNameplateClicks then ns.SyncNameplateClicks() end
    refresh(RefreshSettingsControls)
    refresh(ns.RefreshMinimapButton)
    if ns.RefreshGuildLocations then refresh(ns.RefreshGuildLocations) end
    refresh(ns.RefreshKnownNameplates)
    refresh(ns.RefreshPlayerListWindows)
end

StaticPopupDialogs["KNOWNPLAYERS_RESET_SETTINGS"] = {
    text = "Reset all KnownPlayers settings to their defaults?\n\nYour saved player and NPC lists will be kept. A restore point will be saved in Backup & Restore.",
    button1 = "Reset Settings",
    button2 = CANCEL,
    OnAccept = function()
        local defaults = {}
        local scans = ns.GetInitialTrackingScans(defaults)
        if not ns.BackupBeforeChange("Before resetting settings", {settings = true, players = #scans > 0}) then return end
        ns.ApplyKnownPlayersSettings(defaults, scans)
        print("|cff33ff99KnownPlayers:|r Settings restored to defaults.")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function Label(parent, value, x, y, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(value)
    return label
end

local function Button(parent, value, width, click)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 115, 25)
    button:SetText(value)
    button:SetScript("OnClick", click)
    return button
end

local function AddControlTooltip(control, text)
    control:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(text) == "function" and text() or text)
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    control:HookScript("OnLeave", HideTooltip)
    control:HookScript("OnHide", HideTooltip)
end

local function ColorButton(parent, getCategory, click)
    local button = Button(parent, "", TRACKING_CONTROLS.color, click)
    local swatch = button:CreateTexture(nil, "OVERLAY")
    swatch:SetSize(14, 14)
    swatch:SetPoint("CENTER")
    AddControlTooltip(button, function() return "Edit color for " .. getCategory() end)
    return button, swatch
end

local function ShowAbout(parent)
    if parent.aboutWindow then
        ns.ShowWindow(parent.aboutWindow)
        return
    end

    local standalone = settingsWindow and parent:GetParent() == settingsWindow
    local name = standalone and "KnownPlayersStandaloneAboutWindow" or "KnownPlayersAboutWindow"
    local frame = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    frame:SetWidth(520)
    frame:SetPoint("CENTER", UIParent, "CENTER")
    frame:SetFrameStrata("DIALOG")
    ns.EnableWindowDragging(frame)
    if frame.TitleText then frame.TitleText:SetText("About KnownPlayers") end
    frame:Hide()
    ns.EnableWindowEscape(frame)
    if not standalone then parent:HookScript("OnHide", function() frame:Hide() end) end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -30)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -32, 16)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetWidth(472)
    scroll:SetScrollChild(body)
    Label(body, "Version " .. ns.AddonVersion, 6, -8)
    Label(body, "https://github.com/Martnat8/KnownPlayers", 6, -24)
    local intro = Label(body,
        "KnownPlayers helps you recognize familiar faces in WoW Forever and remember the NPCs you meet. " ..
        "Open settings from the minimap button.",
        6, -48, "GameFontHighlight")
    intro:SetWidth(460)
    intro:SetJustifyH("LEFT")
    local y = -62 - intro:GetStringHeight()
    for _, section in ipairs({
        {"Player Lists & Tracking",
            "Remember players from parties, raids, guild rosters, trades, whispers, and targeting. " ..
            "Set retention for timed categories with Remember for. Drag categories to set nameplate color priority. " ..
            "Right-click a player's portrait or name in chat to remember them or open their saved history. " ..
            "Enable Enemy Players to remember enemies you target. Use Add to Rivals from a hostile player's portrait menu."},
        {"All Players & Player History",
            "Click List to browse a category. Search All Players by name, realm, reason, note, or tag. " ..
            "Filter by class or reason and use class and race icons and status dots to scan the list. " ..
            "Sort by name, Known for, or latest activity in All Players. " ..
            "Open History for the last activity by category, dated encounters, and editable notes and tags. " ..
            "Right-click a player row to whisper or invite."},
        {"Favorites & Avoid",
            "Star a player or NPC to keep them through inactivity and list clearing. " ..
            "Use the skull button or Add to Avoid on a player's portrait to flag them in the Avoid list. " ..
            "Use Undo within 30 seconds of an individual removal."},
        {"Known Battle.net Alts",
            "Recognize other characters of Battle.net friends when one of their characters is already known. " ..
            "Enable Known Battle.net Alts in Player Lists. Linked History opens the record for the character you know."},
        {"NPC Lists",
            "Use QuestieDB to recognize service NPCs such as vendors, trainers, and flight masters. " ..
            "Choose which categories show and drag to set their priority. Select Remember NPC from a portrait menu. " ..
            "View List shows saved titles and locations and lets you search by name, title, " ..
            "location, or NPC ID. Set Remember for to control retention. " ..
            "Use Always Show, Always Hide, or Automatic on the portrait to override visibility."},
        {"Nameplates & Appearance",
            "Enable player and NPC filters separately in Settings. Player filtering shows nameplates for people " ..
            "you know. The setup notice can enable the required WoW options. Choose how friendly players, friendly NPCs, " ..
            "and enemy nameplates handle clicks in and out of combat. In Appearance, set name formats, guild names or NPC titles, health-bar modes, " ..
            "category colors, distances, and minimum opacity. Under Names & Health, expand Minions & Totems " ..
            "or Hostile Creatures to adjust their appearance."},
        {"Chat Badges",
            "Opt into General Chat, Trade Chat, or Yells and choose how long to remember each channel. " ..
            "Open messages by clicking or hovering over a badge, targeting the player, or while the badge is visible. " ..
            "While badge is visible shows the newest remembered message for the channel's Remember for duration. " ..
            "Click an item link to inspect it."},
        {"Map & Minimap",
            "Show recent player sightings and reported guildmate locations on the world map. " ..
            "Choose which lists appear and how long sightings stay on the map. Hover over a zone bubble to preview " ..
            "its roster or click to pin it. Right-click a name in the pinned roster to whisper, invite, or open history " ..
            "when available. The minimap tooltip shows your zone, subzone, and available coordinates."},
    }) do
        Label(body, section[1], 6, y, "GameFontNormal")
        local details = Label(body, section[2], 6, y - 19, "GameFontHighlight")
        details:SetWidth(460)
        details:SetJustifyH("LEFT")
        y = y - 19 - details:GetStringHeight() - 14
    end
    body:SetHeight(-y)
    local function FitAbout()
        frame:SetHeight(math.min(body:GetHeight() + 46, math.max(120, UIParent:GetHeight() - 32)))
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    end
    FitAbout()
    frame:HookScript("OnShow", FitAbout)

    parent.aboutWindow = frame
    ns.ShowWindow(frame)
end

local function Checkbox(parent, x, y, title, current, onClick, getCurrent)
    local button = CreateFrame("CheckButton", nil, parent, "InterfaceOptionsCheckButtonTemplate")
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button.Text:SetText(title)
    button:SetChecked(current)
    button:SetScript("OnClick", function(self)
        onClick(self:GetChecked() and true or false)
    end)
    if getCurrent then
        RegisterSettingsRefresher(function() button:SetChecked(getCurrent() and true or false) end)
    end
    return button
end

local function AddFriendlyMinionVisibility(parent, x, y, isTotem)
    local unitLabel = isTotem and "totems" or "minions"
    local toggle
    local function Refresh()
        local visible, available = ns.GetFriendlyMinionVisibility(isTotem)
        toggle:SetChecked(visible)
        toggle:SetEnabled(available and not InCombatLockdown())
    end

    toggle = Checkbox(parent, x, y, "Show friendly " .. unitLabel, false, function(checked)
        if not InCombatLockdown() and not ns.SetFriendlyMinionVisibility(checked, isTotem) then
            print("|cff33ff99KnownPlayers:|r WoW could not change visibility for friendly " .. unitLabel .. ".")
        end
        ns.RefreshKnownNameplates()
        Refresh()
    end)
    toggle:RegisterEvent("CVAR_UPDATE")
    toggle:RegisterEvent("PLAYER_REGEN_DISABLED")
    toggle:RegisterEvent("PLAYER_REGEN_ENABLED")
    toggle:SetScript("OnEvent", Refresh)
    RegisterSettingsRefresher(Refresh)
    Refresh()
end

local function NewScrollingPage(parent, centerWhenFits, fixedTopHeight)
    local page = CreateFrame("Frame", nil, parent)
    page.fixedTopHeight = fixedTopHeight or 0
    local scroller = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroller.scrollBarHideable = true
    if scroller.ScrollBar then scroller.ScrollBar:Hide() end
    scroller:EnableMouseWheel(false)
    local offset
    local function SetCentered(centered)
        local newOffset = centered and math.floor((SCROLL_RIGHT - SCROLL_LEFT) / 2) or 0
        if newOffset == offset then return end
        offset = newOffset
        scroller:SetPoint("TOPLEFT", page, "TOPLEFT", SCROLL_LEFT + offset, -SCROLL_TOP - page.fixedTopHeight)
        scroller:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -SCROLL_RIGHT + offset, SCROLL_BOTTOM)
    end
    SetCentered(centerWhenFits)
    scroller:HookScript("OnScrollRangeChanged", function(self, _, verticalRange)
        local canScroll = verticalRange >= 1
        self:EnableMouseWheel(canScroll)
        SetCentered(centerWhenFits and not canScroll)
    end)
    local content = CreateFrame("Frame", nil, scroller)
    content:SetSize(CONTENT_WIDTH, 600)
    scroller:SetScrollChild(content)
    page.fitHeightContent = content
    scroller:SetScript("OnSizeChanged", function(self)
        local width = self:GetWidth()
        if width > 0 then content:SetWidth(math.min(CONTENT_WIDTH, width)) end
    end)
    return page, content, scroller
end

local function SetNaturalContentHeight(page, height)
    if page.naturalContentHeight == height then return end
    page.naturalContentHeight = height
    page.fitHeightContent:SetHeight(height)
    if page.OnNaturalHeightChanged then page.OnNaturalHeightChanged() end
end

local function SetCategoryTracking(key, checked)
    local category = key == "associated" and ns.AssociatedCategory or ns.PlayerCategoryByKey[key]
    if category.group then
        KnownPlayersSettings.trackGroup[category.group] = checked
    else
        KnownPlayersSettings[category.tracking] = checked
    end
    if checked then
        RunInitialTrackingScan(key)
    elseif key == "associated" then
        ns.ClearPendingBattleNetObservations()
    end
    if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
end

local RETENTION_PRESETS = {
    {"1 hour", 0, 1, 0}, {"6 hours", 0, 6, 0},
    {"12 hours", 0, 12, 0}, {"1 day", 1, 0, 0},
    {"3 days", 3, 0, 0}, {"7 days", 7, 0, 0},
    {"14 days", 14, 0, 0}, {"30 days", 30, 0, 0},
    {"90 days", 90, 0, 0},
}
for index, choice in ipairs(ns.ChatRetentionChoices) do
    local seconds, label = choice[1], choice[2]
    table.insert(RETENTION_PRESETS, index, {label, 0, 0, math.floor(seconds / 60), seconds % 60})
end

local function Dropdown(parent, x, y, width)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    dropdown:SetSize(width, 24)
    dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return dropdown
end

local function SetupChoiceDropdown(dropdown, choices, get, set)
    local function IsSelected(value) return get() == value end
    dropdown:SetSelectionText(function()
        for _, choice in ipairs(choices) do
            if IsSelected(choice[1]) then return choice[2] end
        end
    end)
    dropdown:SetupMenu(function(_, menu)
        for _, choice in ipairs(choices) do menu:CreateRadio(choice[2], IsSelected, set, choice[1]) end
    end)
    RegisterSettingsRefresher(function() dropdown:Update() end)
end

local function AddSettingsDropdown(section, title, y, choices, get, set)
    Label(section, title, 3, y - 6, "GameFontHighlight")
    local dropdown = Dropdown(section, SETTINGS_VALUE_X, y, 142)
    SetupChoiceDropdown(dropdown, choices, get, set)
    return dropdown
end

local function AddChoiceDropdown(body, x, y, width, title, choices, get, set)
    Label(body, title, x + 3, y + 19, "GameFontNormalSmall")
    local dropdown = Dropdown(body, x, y, width)
    SetupChoiceDropdown(dropdown, choices, get, set)
    return dropdown
end

local function AddRetentionDropdown(row, key, x, relayout)
    if not ns.GetCategoryRetention(key) then
        local status = CreateFrame("Frame", nil, row)
        status:SetSize(78, 25)
        status:SetPoint("TOPLEFT", row, "TOPLEFT", x, -2)
        status:EnableMouse(true)
        local isRival = key == "rival"
        Label(status, isRival and "Forever" or "No timer", 7, -6)
        AddControlTooltip(status, isRival and "Rivals are saved until you remove them."
            or "This category has no configurable retention timer.")
        return
    end
    local dropdown = Dropdown(row, x, -2, TRACKING_CONTROLS.duration)
    if ns.IsPublicChatCategory(key) then
        SetupChoiceDropdown(dropdown, ns.ChatRetentionChoices,
            function() return ns.GetCategoryRetentionSeconds(key) end,
            function(seconds)
                local now = time()
                ns.PruneRecentChatMessages(now)
                local duration = ns.GetCategoryRetention(key)
                duration.enabled, duration.days, duration.hours = true, 0, 0
                duration.minutes, duration.seconds = math.floor(seconds / 60), seconds % 60
                ns.PruneRecentChatMessages(now)
                ns.RefreshKnownNameplates()
                dropdown:Update()
            end)
        return
    end

    local fields = {}
    local units = {"days", "hours", "minutes", "seconds"}
    local limits = {days = 180, hours = 23, minutes = 59, seconds = 59}
    local shortLabels = {days = "d", hours = "h", minutes = "m", seconds = "s"}
    local custom = CreateFrame("Frame", nil, row)
    custom:SetSize(288, 24)
    custom:SetPoint("TOPLEFT", row, "TOPLEFT", x, -32)
    local customSelected = false
    local forever, customOption = {"Forever"}, {"Custom..."}

    local function GetSelection()
        local duration = ns.GetCategoryRetention(key)
        if not duration.enabled then return forever end
        if not customSelected then
            for _, preset in ipairs(RETENTION_PRESETS) do
                if (duration.days or 0) == preset[2] and (duration.hours or 0) == preset[3]
                    and (duration.minutes or 0) == preset[4] and (duration.seconds or 0) == (preset[5] or 0) then
                    return preset
                end
            end
        end
        return customOption
    end

    local function Refresh()
        local duration = ns.GetCategoryRetention(key)
        local showCustom = GetSelection() == customOption
        custom:SetShown(showCustom)
        for _, unit in ipairs(units) do
            fields[unit]:SetText(tostring(duration[unit] or 0))
        end
        dropdown:Update()
        local height = showCustom and ROW_HEIGHT + 29 or ROW_HEIGHT
        if row:GetHeight() ~= height then
            row:SetHeight(height)
            relayout()
        end
    end

    local function SaveDuration()
        if GetSelection() ~= customOption then return end
        local duration = ns.GetCategoryRetention(key)
        for _, unit in ipairs(units) do
            local value = math.floor(tonumber(fields[unit]:GetText()) or 0)
            duration[unit] = math.max(0, math.min(limits[unit], value))
        end
        if duration.days + duration.hours + duration.minutes + duration.seconds == 0 then duration.minutes = 1 end
        Refresh()
    end

    for i, unit in ipairs(units) do
        local field = CreateFrame("EditBox", nil, custom, "InputBoxTemplate")
        field:SetSize(38, 22)
        field:SetPoint("TOPLEFT", custom, "TOPLEFT", (i - 1) * 72 + 4, 0)
        field:SetAutoFocus(false)
        field:SetNumeric(true)
        field:SetMaxLetters(3)
        field:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        field:SetScript("OnEditFocusLost", SaveDuration)
        local caption = field:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("LEFT", field, "RIGHT", 5, 0)
        caption:SetText(shortLabels[unit])
        fields[unit] = field
    end

    local function IsSelected(option)
        return GetSelection() == option
    end
    local function Select(option)
        local duration = ns.GetCategoryRetention(key)
        duration.enabled = option ~= forever
        customSelected = option == customOption
        if option[2] then
            duration.days, duration.hours, duration.minutes = option[2], option[3], option[4]
            duration.seconds = option[5] or 0
        else
            duration.seconds = duration.seconds or 0
        end
        Refresh()
    end

    dropdown:SetSelectionText(function() return GetSelection()[1] end)
    dropdown:SetupMenu(function(_, menu)
        menu:CreateRadio(forever[1], IsSelected, Select, forever)
        for _, option in ipairs(RETENTION_PRESETS) do
            menu:CreateRadio(option[1], IsSelected, Select, option)
        end
        menu:CreateRadio(customOption[1], IsSelected, Select, customOption)
    end)
    RegisterSettingsRefresher(function()
        customSelected = false
        Refresh()
    end)
    Refresh()
end

local function SettingsSlider(parent, x, y, width, min, max, step)
    local slider = CreateFrame("Slider", nil, parent, "UISliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    slider:SetSize(width, 17)
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    return slider
end

local function NameplateSliderRow(parent, anchor, option)
    local rowWidth = parent:GetWidth() - 2 * APPEARANCE_PADDING
    local labelWidth, valueWidth, buttonWidth, columnGap = 136, 46, 74, 10
    local sliderX = labelWidth + columnGap
    local valueX = rowWidth - buttonWidth - columnGap - valueWidth
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
    row:SetSize(rowWidth, 34)
    local label = Label(row, option.label, 0, -7, "GameFontHighlight")
    label:SetWidth(labelWidth)
    label:SetJustifyH("LEFT")
    local slider = SettingsSlider(row, sliderX, -4, valueX - sliderX - columnGap, option.min, option.max, 1)
    local valueLabel = Label(row, "", valueX, -7)
    valueLabel:SetWidth(valueWidth)
    valueLabel:SetJustifyH("RIGHT")
    local status = Label(row, "", sliderX, -22)

    local function ReadNumber(getter)
        local ok, value = pcall(getter, option.cvar)
        if ok and ns.IsAccessibleValue(value) then return tonumber(value) end
    end

    local function Availability(current)
        if current == nil then return "Unavailable on this client" end
        if InCombatLockdown() then return "Unavailable in combat" end
        if not C_CVar or type(C_CVar.SetCVar) ~= "function" then
            return "Unavailable on this client"
        end
        if type(C_CVar.GetCVarInfo) == "function" then
            local ok, _, _, _, _, locked, secure, readOnly = pcall(C_CVar.GetCVarInfo, option.cvar)
            if ok then
                if locked or readOnly then return "Restricted by WoW" end
                return nil, secure
            end
        end
    end

    local refreshing = false
    local defaultButton
    local function Refresh(message)
        local current = ReadNumber(C_CVar and C_CVar.GetCVar)
        local unavailable = Availability(current)
        refreshing = true
        slider:SetValue(current and math.max(option.min, math.min(option.max,
            current * option.scale)) or option.min)
        slider:SetEnabled(not unavailable)
        defaultButton:SetEnabled(not unavailable and ReadNumber(C_CVar.GetCVarDefault) ~= nil)
        valueLabel:SetText(current and string.format("%g%s", current * option.scale, option.suffix) or "N/A")
        status:SetText(unavailable or message or "")
        refreshing = false
    end

    local function Apply(value)
        local current = ReadNumber(C_CVar and C_CVar.GetCVar)
        local unavailable, secure = Availability(current)
        if unavailable then Refresh(); return end
        -- Even out of combat, WoW can reject protected values or clamp the range.
        -- Use the normal client setter and always show the value read back.
        local ok, applied = pcall(C_CVar.SetCVar, option.cvar, tostring(value))
        local actual = ReadNumber(C_CVar.GetCVar)
        if not ok or applied ~= true or actual == nil then
            Refresh(secure and "Restricted by WoW" or "WoW rejected the change")
        elseif math.abs(actual - value) > 0.00001 then
            Refresh("WoW kept the displayed value")
        else
            Refresh()
        end
    end

    defaultButton = Button(row, "Default", buttonWidth, function()
        local defaultValue = ReadNumber(C_CVar and C_CVar.GetCVarDefault)
        if defaultValue then Apply(defaultValue) end
    end)
    defaultButton:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    slider:SetScript("OnValueChanged", function(_, value)
        if not refreshing then Apply(math.floor(value + 0.5) / option.scale) end
    end)
    Refresh()
    return row, Refresh
end

local function PlaceAt(control, parent, x, y)
    control:ClearAllPoints()
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
end

local function SettingsHeading(parent, title, x, y, width)
    local heading = Label(parent, title, x, y, "GameFontNormal")
    local divider = parent:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.55, 0.42, 0.23, 0.72)
    divider:SetHeight(1)
    divider:SetPoint("LEFT", heading, "RIGHT", 8, 0)
    divider:SetPoint("RIGHT", parent, "TOPLEFT", x + width, y - heading:GetStringHeight() / 2)
end

local function SettingsDisclosure(parent, title, width, panel, relayout)
    local disclosure = CreateFrame("Button", nil, parent, "BackdropTemplate")
    disclosure:SetSize(width, DISCLOSURE_HEIGHT)
    disclosure:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    disclosure:SetBackdropColor(0.15, 0.12, 0.09, 0.75)
    disclosure:SetBackdropBorderColor(0.46, 0.35, 0.21, 0.85)
    disclosure:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local indicator = Label(disclosure, "+", 10, -8, "GameFontNormal")
    Label(disclosure, title, 27, -8, "GameFontNormal")
    panel:Hide()
    disclosure:SetScript("OnClick", function()
        local expanded = not panel:IsShown()
        panel:SetShown(expanded)
        indicator:SetText(expanded and "-" or "+")
        relayout(expanded)
    end)
    return disclosure
end

local NAMEPLATE_SETUP_OPTIONS = {
    {key = "player", label = "Friendly Player Nameplates"},
    {key = "npc", label = "Friendly NPC Nameplates"},
    {key = "always", label = "Always Show Nameplates"},
}

local function NeedsFriendlyNPCPlates()
    if KnownPlayersSettings.filterNPCNameplates
        or KnownPlayersSettings.npcServiceCategories.manual and next(KnownPlayersDB.npcs) then return true end
    for _, override in pairs(KnownPlayersDB.npcOverrides) do
        if type(override) == "table" and override.mode == "show" then return true end
    end
    return false
end

local function GetMissingNameplateSettings()
    local players = KnownPlayersSettings.knownOnlyNameplates
    local npcs = NeedsFriendlyNPCPlates()
    local needed = {player = players, npc = npcs, always = players or npcs}
    local missing = {}
    for _, option in ipairs(NAMEPLATE_SETUP_OPTIONS) do
        local key = option.key
        if needed[key] and ns.GetNameplateSetting(key) == false then missing[key] = true end
    end
    return missing
end

local function AddNameplateSetup(content, refresh)
    local padding, buttonWidth = 10, 145
    local textWidth = SETTINGS_SECTION_WIDTH - 2 * padding
    local card = CreateFrame("Frame", nil, content)
    card:SetWidth(SETTINGS_SECTION_WIDTH)
    local highlight = card:CreateTexture(nil, "BACKGROUND")
    highlight:SetPoint("TOPLEFT", card, "TOPLEFT")
    highlight:SetPoint("TOPRIGHT", card, "TOPRIGHT")
    highlight:SetColorTexture(0.46, 0.28, 0.09, 0.32)

    local function Text(width, font)
        local text = Label(card, "", padding, 0, font)
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        return text
    end
    local function PlaceText(text, y, value)
        text:SetShown(value ~= nil)
        if not value then return y end
        text:SetText(value)
        PlaceAt(text, card, padding, y)
        return y - text:GetStringHeight() - 5
    end

    local rows = {}
    for _, option in ipairs(NAMEPLATE_SETUP_OPTIONS) do
        rows[option.key] = Text(textWidth - buttonWidth - padding, "GameFontNormal")
    end
    local status = Text(textWidth)
    status:SetTextColor(1, 0.78, 0.26)
    local notes = {Text(textWidth), Text(textWidth), Text(textWidth)}
    local pending, applying, failed = {}, false, false
    local apply = Button(card, "Enable WoW settings", buttonWidth, function()
        if InCombatLockdown() then return end
        applying = true
        failed = not ns.EnableNameplateSettings(pending)
        applying = false
        refresh()
    end)
    apply:SetPoint("TOPRIGHT", card, "TOPRIGHT", -padding, -6)

    return function(messages, top)
        if applying then return top - card:GetHeight() end
        local missing = GetMissingNameplateSettings()
        pending = {}
        local y = -12
        for _, option in ipairs(NAMEPLATE_SETUP_OPTIONS) do
            local key = option.key
            if missing[key] then pending[#pending + 1] = key end
            y = PlaceText(rows[key], y, missing[key] and (option.label .. " is off.") or nil)
        end
        local hasSettings, hasNotes = #pending > 0, #messages > 0
        if not hasSettings then failed = false end
        card:SetShown(hasSettings or hasNotes)
        apply:SetShown(hasSettings)
        highlight:SetShown(hasSettings)
        if not hasSettings and not hasNotes then return end
        PlaceAt(card, content, TABLE_LEFT, top)

        if hasSettings then
            local inCombat = InCombatLockdown()
            apply:SetEnabled(not inCombat)
            local feedback
            if inCombat then
                feedback = "Leave combat to apply these WoW settings."
            elseif failed then
                feedback = "WoW kept some settings off. You can change them in WoW’s Nameplates options."
            end
            y = PlaceText(status, math.min(y, -36), feedback) - 3
            highlight:SetHeight(-y)
        else
            status:Hide()
            y = 0
        end
        if hasNotes then y = y - 6 end
        for index, note in ipairs(notes) do y = PlaceText(note, y, messages[index]) end
        card:SetHeight(-y)
        return top + y
    end
end

local function AnyPlayerTrackingEnabled()
    for _, category in ipairs(ns.PlayerCategories) do
        if ns.CategoryTrackingEnabled(category.key) then return true end
    end
    return false
end

local function AddLocationControls(parent, relayout)
    local width = SETTINGS_SECTION_WIDTH
    local section = CreateFrame("Frame", nil, parent)
    section:SetWidth(width)
    SettingsHeading(section, "Map & Minimap", 0, 0, width)
    Checkbox(section, 0, -21, "Show minimap button", KnownPlayersSettings.showMinimapButton, function(checked)
        KnownPlayersSettings.showMinimapButton = checked
        ns.RefreshMinimapButton()
    end, function() return KnownPlayersSettings.showMinimapButton end)
    Checkbox(section, SETTINGS_SECOND_COLUMN, -21, "Show world map bubbles",
        KnownPlayersSettings.showGuildLocationWorldMap, function(checked)
            KnownPlayersSettings.showGuildLocationWorldMap = checked
            ns.RefreshGuildLocations()
            RefreshSettingsControls()
        end, function() return KnownPlayersSettings.showGuildLocationWorldMap end)
    AddSettingsDropdown(section, "Map memory", -48, ns.LocationMemoryChoices, ns.GetLocationMemory, function(seconds)
        KnownPlayersSettings.mapSightingSeconds = seconds
        ns.RefreshGuildLocations()
    end)

    local rowTop, rowHeight, padding = 80, 26, 8
    local mapOrder = ns.GetMapLocationCategoryOrder()
    local box = CreateFrame("Frame", nil, section, "InsetFrameTemplate")
    box:SetSize(width, 2 * padding + math.ceil(#mapOrder / 2) * rowHeight)
    local collapsedHeight = rowTop + DISCLOSURE_HEIGHT
    local disclosure = SettingsDisclosure(section, "Lists on the world map", width, box, function(expanded)
        section:SetHeight(expanded and collapsedHeight + 3 + box:GetHeight() or collapsedHeight)
        relayout()
    end)
    disclosure:SetPoint("TOPLEFT", section, "TOPLEFT", 0, -rowTop)
    box:SetPoint("TOPLEFT", disclosure, "BOTTOMLEFT", 0, -3)
    section:SetHeight(collapsedHeight)
    local summary = disclosure:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summary:SetPoint("RIGHT", disclosure, "RIGHT", -10, 0)

    local toggles = {}
    for _, category in ipairs(mapOrder) do
        toggles[category] = Checkbox(box, 0, 0, ns.GetPlayerCategoryLabel(category),
            ns.IsMapLocationCategoryEnabled(category), function(checked)
                KnownPlayersSettings.mapLocationCategories[category] = checked
                ns.RefreshZoneMap()
                RefreshSettingsControls()
            end, function() return ns.IsMapLocationCategoryEnabled(category) end)
    end
    local function LayoutCategories()
        local order, selected = ns.GetMapLocationCategoryOrder(), 0
        for index, category in ipairs(order) do
            local toggle = toggles[category]
            local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
            PlaceAt(toggle, box, padding + column * math.floor(width / 2), -padding - row * rowHeight)
            toggle.Text:SetText(ns.GetPlayerCategoryLabel(category))
            if ns.IsMapLocationCategoryEnabled(category) then selected = selected + 1 end
        end
        summary:SetText(("%d of %d selected"):format(selected, #order))
    end
    LayoutCategories()
    RegisterSettingsRefresher(LayoutCategories)
    return section
end

local function AddAvoidTrackingLabel(row)
    local label = row.tracking.Text
    local button = CreateFrame("Button", nil, row)
    button:SetPoint("CENTER", label, "CENTER")
    row.avoidLabelButton = button
    local firstClick, clicks
    button:SetScript("OnClick", function()
        local now = GetTime()
        if not firstClick or now - firstClick > 2 then firstClick, clicks = now, 0 end
        clicks = clicks + 1
        if clicks == 6 then
            firstClick, clicks = nil, 0
            KnownPlayersSettings.useAlternateAvoidName = not KnownPlayersSettings.useAlternateAvoidName
            RefreshSettingsControls()
            if ns.RefreshZoneMap then ns.RefreshZoneMap() end
            if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows(true) end
        end
    end)
end

local function AddPriorityTable(body, top, options)
    local orderKey = options.orderKey
    local left = options.chat and 10 or TABLE_LEFT
    local rowWidth = options.chat and body:GetWidth() - 2 * left or SETTINGS_SECTION_WIDTH
    local retain = options.player or options.chat
    local heading = options.chat and "Track channel" or (options.player and "Track category" or "Show category")
    Label(body, heading, left + TRACKING_CONTROLS.trackingX + 6, top, "GameFontNormalSmall")
    if retain then
        Label(body, "Remember for", left + TRACKING_CONTROLS.durationX + 3, top, "GameFontNormalSmall")
    end

    local rows = {}
    local scroller = options.scroller or body:GetParent()
    local guide = body:CreateTexture(nil, "OVERLAY")
    guide:SetColorTexture(0.96, 0.77, 0.33, 1)
    guide:SetHeight(2)
    guide:Hide()
    local dragGlow = body:CreateTexture(nil, "BACKGROUND")
    dragGlow:SetColorTexture(0.96, 0.77, 0.33, 0.15)
    dragGlow:Hide()
    local drag

    local function Layout()
        local order = KnownPlayersSettings[orderKey]
        local y = top - 22
        for _, key in ipairs(order) do
            local row = rows[key]
            if row then
                PlaceAt(row, body, left, y)
                row.tracking:SetChecked(options.enabled(key))
                if row.avoidLabelButton then
                    local label = row.tracking.Text
                    label:SetText(options.getLabel(key))
                    row.avoidLabelButton:SetSize(label:GetStringWidth(), label:GetStringHeight())
                end
                y = y - row:GetHeight()
            end
        end
        if options.afterRows then options.afterRows(y)
        else body:SetHeight(-y + 16) end
    end

    local function DropIndex(elapsed)
        if drag.order ~= KnownPlayersSettings[orderKey] then return end
        local scale = scroller:GetEffectiveScale()
        if not scale or scale <= 0 then return end
        local x, y = GetCursorPosition()
        x, y = x / scale, y / scale
        local left, right, upper, lower = scroller:GetLeft(), scroller:GetRight(), scroller:GetTop(), scroller:GetBottom()
        if not (left and right and upper and lower) or x < left or x > right or y < lower or y > upper then return end
        if elapsed then
            local direction = y > upper - 18 and -1 or (y < lower + 18 and 1 or 0)
            if direction ~= 0 then
                local scroll = scroller:GetVerticalScroll()
                local nextScroll = math.max(0, math.min(scroller:GetVerticalScrollRange(), scroll + direction * 190 * elapsed))
                if nextScroll ~= scroll then scroller:SetVerticalScroll(nextScroll) end
            end
        end
        if options.chat then
            local topEdge, bottomEdge = body:GetTop(), body:GetBottom()
            if not topEdge or not bottomEdge or y > topEdge or y < bottomEdge then return end
        end
        local destination
        for index, key in ipairs(drag.order) do
            local row = rows[key]
            if row then
                destination = index
                local bottom = row:GetBottom()
                if bottom and y >= bottom then break end
            end
        end
        return destination
    end

    local function Preview(_, elapsed)
        local destination = DropIndex(elapsed)
        if not destination or destination == drag.index then guide:Hide(); return end
        local row = rows[drag.order[destination]]
        local edge = destination < drag.index and "TOP" or "BOTTOM"
        guide:ClearAllPoints()
        guide:SetPoint("LEFT", row, edge .. "LEFT")
        guide:SetPoint("RIGHT", row, edge .. "RIGHT")
        guide:Show()
    end

    local function CancelDrag()
        if not drag then return end
        body:SetScript("OnUpdate", nil)
        guide:Hide()
        dragGlow:Hide()
        drag = nil
    end

    local ready = false
    local function AddRow(key)
        local row = CreateFrame("Frame", nil, body)
        row:SetSize(rowWidth, options.rowHeight or ROW_HEIGHT)
        rows[key] = row
        local handle = CreateFrame("Button", nil, row)
        handle:SetSize(TRACKING_CONTROLS.handle, 25)
        handle:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        local shaft = handle:CreateTexture(nil, "ARTWORK")
        shaft:SetColorTexture(0.75, 0.75, 0.75, 1)
        shaft:SetSize(2, 13)
        shaft:SetPoint("CENTER", handle, "CENTER")
        for _, direction in ipairs({-1, 1}) do
            for _, side in ipairs({-1, 1}) do
                local barb = handle:CreateTexture(nil, "ARTWORK")
                barb:SetColorTexture(0.75, 0.75, 0.75, 1)
                barb:SetSize(5.5, 1.7)
                barb:SetPoint("CENTER", handle, "CENTER", side * 1.8, direction * 4.5)
                barb:SetRotation(-direction * side * math.pi / 4)
            end
        end
        AddControlTooltip(handle, "Drag to change priority")
        handle:SetScript("OnDragStart", function(self)
            CancelDrag()
            local order = KnownPlayersSettings[orderKey]
            for index, current in ipairs(order) do
                if current == key then
                    drag = {handle = self, order = order, index = index}
                    dragGlow:ClearAllPoints()
                    dragGlow:SetAllPoints(row)
                    dragGlow:Show()
                    body:SetScript("OnUpdate", Preview)
                    Preview()
                    return
                end
            end
        end)
        handle:SetScript("OnDragStop", function(self)
            if not drag or drag.handle ~= self then return end
            local order, from = drag.order, drag.index
            local destination = DropIndex()
            CancelDrag()
            if not destination or destination == from or order[from] ~= key then return end
            table.remove(order, from)
            table.insert(order, destination, key)
            if options.player then ns.RefreshZoneMap() end
            RefreshSettingsControls()
            ns.RefreshKnownNameplates()
        end)
        handle:HookScript("OnHide", function(self)
            if drag and drag.handle == self then CancelDrag() end
        end)
        row.tracking = Checkbox(row, TRACKING_CONTROLS.trackingX, -1, options.getLabel(key), options.enabled(key), function(checked)
            options.setEnabled(key, checked)
        end)
        if options.player and key == "avoid" then AddAvoidTrackingLabel(row) end
        if key == "enemy" then
            AddControlTooltip(row.tracking, "Remember enemy players when you target them.")
        elseif key == "rival" then
            AddControlTooltip(row.tracking, "Show a distinct nameplate color for players you add to Rivals.")
        end
        if retain then
            AddRetentionDropdown(row, key, TRACKING_CONTROLS.durationX, function()
                if ready then Layout() end
            end)
        end
        if options.player then
            local list = Button(row, "List", TRACKING_CONTROLS.manage, function()
                ns.OpenPlayerList(key, options.page)
            end)
            list:SetPoint("TOPLEFT", row, "TOPLEFT", TRACKING_CONTROLS.manageX, -1)
        end
    end
    for _, key in ipairs(KnownPlayersSettings[orderKey]) do
        if ns.IsPublicChatCategory(key) == (options.chat == true) then AddRow(key) end
    end
    ready = true
    Layout()
    RegisterSettingsRefresher(Layout)
end

local function AddChatBadgeControls(parent, scroller, relayout)
    local width = SETTINGS_SECTION_WIDTH
    local section = CreateFrame("Frame", nil, parent)
    section:SetWidth(width)
    SettingsHeading(section, "Chat Badges", 0, 0, width)
    local range = ns.ChatBadgeSizeRange
    local sliderX, valueWidth = 76, 40
    local valueX = width - valueWidth
    local badgeSize = SettingsSlider(section, sliderX, -96, valueX - sliderX - 8, range.min, range.max, range.step)
    Label(section, "Badge size", 3, -99, "GameFontHighlight")
    local badgeSizeValue = Label(section, "", valueX, -99)
    badgeSizeValue:SetWidth(valueWidth)
    badgeSizeValue:SetJustifyH("RIGHT")
    local function RefreshBadgeSize()
        local percent = KnownPlayersSettings.chatBadgeSize
        badgeSize:SetValue(percent)
        badgeSizeValue:SetText(("%d%%"):format(percent))
    end
    badgeSize:SetScript("OnValueChanged", function(_, percent)
        if not ns.IsChatBadgeSize(percent) or KnownPlayersSettings.chatBadgeSize == percent then return end
        KnownPlayersSettings.chatBadgeSize = percent
        RefreshBadgeSize()
        ns.RefreshKnownNameplates()
    end)
    RefreshBadgeSize()
    RegisterSettingsRefresher(RefreshBadgeSize)
    local openMessage, bubbleDuration
    local function RefreshAvailability()
        local enabled = KnownPlayersSettings.showChatBadges
        local mode = KnownPlayersSettings.chatBadgeMessageMode
        openMessage:SetEnabled(enabled)
        bubbleDuration:SetEnabled(enabled and mode ~= "off" and mode ~= "visible")
        badgeSize:SetEnabled(enabled)
    end
    Checkbox(section, 0, -21, "Enable chat badges", KnownPlayersSettings.showChatBadges, function(checked)
        KnownPlayersSettings.showChatBadges = checked
        RefreshAvailability()
        ns.RefreshKnownNameplates()
    end, function() return KnownPlayersSettings.showChatBadges end)
    openMessage = AddChoiceDropdown(section, 0, -64, SETTINGS_COLUMN_WIDTH, "Open message", ns.ChatBadgeMessageChoices,
        function() return KnownPlayersSettings.chatBadgeMessageMode end, function(mode)
            KnownPlayersSettings.chatBadgeMessageMode = mode
            RefreshAvailability()
            ns.RefreshKnownNameplates()
        end)
    AddControlTooltip(openMessage, "While badge is visible shows the newest remembered message until its channel's Remember for timer runs out.")
    bubbleDuration = AddChoiceDropdown(section, SETTINGS_SECOND_COLUMN, -64, SETTINGS_COLUMN_WIDTH,
        "Bubble duration", ns.ChatBubbleDurationChoices,
        function() return KnownPlayersSettings.chatBubbleSeconds end,
        function(seconds) KnownPlayersSettings.chatBubbleSeconds = seconds end)
    RefreshAvailability()
    RegisterSettingsRefresher(RefreshAvailability)

    local rowTop = 121
    local collapsedHeight = rowTop + DISCLOSURE_HEIGHT
    local panel = CreateFrame("Frame", nil, section, "InsetFrameTemplate")
    panel:SetWidth(width)
    local disclosure = SettingsDisclosure(section, "Tracked chat channels", width, panel, function(expanded)
        section:SetHeight(expanded and collapsedHeight + 3 + panel:GetHeight() or collapsedHeight)
        relayout()
    end)
    disclosure:SetPoint("TOPLEFT", section, "TOPLEFT", 0, -rowTop)
    panel:SetPoint("TOPLEFT", disclosure, "BOTTOMLEFT", 0, -3)
    section:SetHeight(collapsedHeight)
    local summary = disclosure:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summary:SetPoint("RIGHT", disclosure, "RIGHT", -10, 0)
    local function RefreshCount()
        local selected, total = 0, 0
        for _, category in ipairs(ns.PlayerCategories) do
            if category.publicChat then
                total = total + 1
                if ns.CategoryTrackingEnabled(category.key) then selected = selected + 1 end
            end
        end
        summary:SetText(("%d of %d selected"):format(selected, total))
    end
    AddPriorityTable(panel, -9, {
        chat = true,
        scroller = scroller,
        orderKey = "nameplateColorOrder",
        getLabel = ns.GetPlayerCategoryLabel,
        enabled = ns.CategoryTrackingEnabled,
        setEnabled = function(key, checked)
            SetCategoryTracking(key, checked)
            RefreshCount()
            relayout()
        end,
    })
    RefreshCount()
    RegisterSettingsRefresher(RefreshCount)
    return section
end

local function AddNameplateClickControls(parent)
    local section = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    local padding, gap, firstColumnX = 12, 10, 144
    local columnWidth = math.floor((SETTINGS_SECTION_WIDTH - firstColumnX - gap - padding) / 2)
    local rows = {
        {group = "friendlyPlayer", label = "Friendly players"},
        {group = "friendlyNPC", label = "Friendly NPCs"},
        {group = "enemy", label = "Enemy nameplates"},
    }
    local columns = {
        {label = "Out of combat", inCombat = false, x = firstColumnX},
        {label = "In combat", inCombat = true, x = firstColumnX + columnWidth + gap},
    }
    local firstRowY, rowHeight = -45, 28
    local helpY = firstRowY - #rows * rowHeight - 2
    section:SetSize(SETTINGS_SECTION_WIDTH, -helpY + 21)
    Label(section, "Click behavior", padding, -10, "GameFontHighlight")
    for _, column in ipairs(columns) do
        Label(section, column.label, column.x + 3, -28, "GameFontNormalSmall")
    end
    local choices = {{"default", "WoW default"}, {"through", "Click-through"}}
    local controls = {}
    for index, row in ipairs(rows) do
        local y = firstRowY - (index - 1) * rowHeight
        Label(section, row.label, padding, y - 6, "GameFontHighlight")
        for _, column in ipairs(columns) do
            local dropdown = Dropdown(section, column.x, y, columnWidth)
            SetupChoiceDropdown(dropdown, choices, function()
                return ns.NameplatesClickable(row.group, column.inCombat) and "default" or "through"
            end, function(mode)
                if not ns.SetNameplatesClickable(row.group, column.inCombat, mode == "default") then
                    print("|cff33ff99KnownPlayers:|r WoW could not change clicks for " .. row.label:lower()
                        .. " " .. column.label:lower() .. ".")
                end
                dropdown:Update()
            end)
            controls[#controls + 1] = dropdown
        end
    end
    Label(section, "Click-through lets you click what's behind the nameplate.", padding, helpY)
    return section, controls
end

local function BuildSettingsPage(parent)
    local filterHeight = 70
    local rightColumn = TABLE_LEFT + SETTINGS_SECOND_COLUMN
    local page, content, scroller = NewScrollingPage(parent, false, filterHeight)
    local filterHeader = CreateFrame("Frame", nil, page)
    filterHeader:SetPoint("TOPLEFT", page, "TOPLEFT", SCROLL_LEFT, -SCROLL_TOP)
    filterHeader:SetPoint("TOPRIGHT", page, "TOPRIGHT", -SCROLL_RIGHT, -SCROLL_TOP)
    filterHeader:SetHeight(filterHeight)
    local about = Button(page, "About", 80, function() ShowAbout(page) end)
    about:SetPoint("TOPRIGHT", page, "TOPRIGHT", -SCROLL_RIGHT - CONTENT_RIGHT_PADDING, -12)

    SettingsHeading(filterHeader, "Nameplates", TABLE_LEFT, -16, SETTINGS_SECTION_WIDTH - about:GetWidth() - 12)
    local playerFilter = Checkbox(filterHeader, TABLE_LEFT, -38, "Filter player nameplates",
        KnownPlayersSettings.knownOnlyNameplates, ns.SetKnownOnlyNameplates,
        function() return KnownPlayersSettings.knownOnlyNameplates end)
    local npcFilter = Checkbox(filterHeader, rightColumn, -38, "Filter NPC nameplates",
        KnownPlayersSettings.filterNPCNameplates, function(checked)
            KnownPlayersSettings.filterNPCNameplates = checked
            ns.SyncNPCNameplateCVars()
            ns.RefreshKnownNameplates()
        end, function() return KnownPlayersSettings.filterNPCNameplates end)

    local clickable, clickControls = AddNameplateClickControls(content)
    local Layout
    local function Refresh() Layout() end
    local layoutSetup = AddNameplateSetup(content, Refresh)
    local chat = AddChatBadgeControls(content, scroller, Refresh)
    local locations = AddLocationControls(content, Refresh)

    local data = CreateFrame("Frame", nil, content)
    data:SetSize(SETTINGS_SECTION_WIDTH, 51)
    SettingsHeading(data, "Saved Data", 0, 0, SETTINGS_SECTION_WIDTH)
    local backups = Button(data, "Backup & Restore", 135, function() ns.OpenBackupWindow(page) end)
    backups:SetPoint("TOPLEFT", data, "TOPLEFT", 0, -26)
    local reset = Button(data, "Reset Settings…", 124, function()
        StaticPopup_Show("KNOWNPLAYERS_RESET_SETTINGS")
    end)
    reset:SetNormalFontObject(GameFontHighlightSmall)
    reset:SetPoint("TOPRIGHT", data, "TOPRIGHT", 0, -26)

    Layout = function()
        local canSetClicks = ns.CanSetNameplateClicks and ns.CanSetNameplateClicks() and not InCombatLockdown()
        for _, control in ipairs(clickControls) do control:SetEnabled(canSetClicks == true) end
        local players = KnownPlayersSettings.knownOnlyNameplates
        local npcs = KnownPlayersSettings.filterNPCNameplates
        local questieReady = npcs and ns.IsQuestieDBConnected()
        local messages = {}
        if players and not AnyPlayerTrackingEnabled() then
            messages[#messages + 1] = "Enable tracking in Player Lists or Chat Badges so KnownPlayers can learn who you know."
        end
        if npcs then
            if not questieReady then
                messages[#messages + 1] = "Enable QuestieDB with API contract 4 for automatic NPC roles. Remembered NPCs and overrides can work without it."
            else
                local hasRole = false
                for key, enabled in pairs(KnownPlayersSettings.npcServiceCategories) do
                    if key ~= "manual" and enabled then hasRole = true; break end
                end
                if not hasRole then
                    messages[#messages + 1] = "Enable the automatic roles you want to see in NPC Lists."
                end
            end
        end
        if (players and ns.HasUnfilteredOverheadNames("player"))
            or (questieReady and ns.HasUnfilteredOverheadNames("npc")) then
            messages[#messages + 1] = "WoW is still showing some overhead names outside the filter. Check WoW’s Names settings."
        end
        local setupBottom = layoutSetup(messages, -4)
        local optionsY = setupBottom and setupBottom - 10 or -4
        local chatY = optionsY - clickable:GetHeight() - 16
        local locationsY = chatY - chat:GetHeight() - 18
        local dataY = locationsY - locations:GetHeight() - 18
        PlaceAt(clickable, content, TABLE_LEFT, optionsY)
        PlaceAt(chat, content, TABLE_LEFT, chatY)
        PlaceAt(locations, content, TABLE_LEFT, locationsY)
        PlaceAt(data, content, TABLE_LEFT, dataY)
        SetNaturalContentHeight(page, -dataY + data:GetHeight() + 14)
    end
    playerFilter:HookScript("OnClick", Refresh)
    npcFilter:HookScript("OnClick", Refresh)
    page:HookScript("OnShow", Refresh)
    RegisterSettingsRefresher(Refresh)
    Refresh()

    local events = CreateFrame("Frame", nil, page)
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("CVAR_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event, key)
        if page:IsVisible() and (event ~= "ADDON_LOADED" or key == "QuestieDB") then Refresh() end
    end)
    return page
end

local function NPCLabelLookup()
    local labels = {}
    for _, category in ipairs(ns.GetNPCServiceCategories()) do labels[category.key] = category.label end
    return function(key) return labels[key] end
end

local function BuildPlayerPage(parent)
    local page, body = NewScrollingPage(parent)
    Label(body, "Memory scope", 21, -13, "GameFontNormal")
    local scope = Dropdown(body, 145, -5, 168)
    SetupChoiceDropdown(scope, {{"account", "Account-wide"}, {"character", "Character-specific"}},
        function() return KnownPlayersSettings.memoryScope end,
        function(value)
            KnownPlayersSettings.memoryScope = value
            if ns.InvalidateBattleNetIndex then ns.InvalidateBattleNetIndex() end
            if ns.RefreshGuildLocations then ns.RefreshGuildLocations() end
            if ns.RefreshKnownNameplates then ns.RefreshKnownNameplates() end
            if ns.RefreshPlayerListWindows then ns.RefreshPlayerListWindows() end
        end)
    local scopeHelp = Label(body, "Notes, favorites and manual statuses are shared. Older unassigned encounters stay in Account-wide memory.", 21, -36)
    scopeHelp:SetWidth(CONTENT_WIDTH - 42)
    scopeHelp:SetJustifyH("LEFT")
    Label(body, "The highest enabled category sets the color. Click List to see its saved players.", 21, -76)
    AddPriorityTable(body, -98, {
        player = true,
        page = page,
        orderKey = "nameplateColorOrder",
        getLabel = ns.GetPlayerCategoryLabel,
        enabled = ns.CategoryTrackingEnabled,
        setEnabled = SetCategoryTracking,
    })
    return page
end

local function BuildNPCPage(parent)
    local page, body, scroller = NewScrollingPage(parent)

    local sectionGap = 12
    local categories = CreateFrame("Frame", nil, body)
    categories:SetWidth(CONTENT_WIDTH)
    categories:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -sectionGap)
    SettingsHeading(categories, "Nameplate Categories", TABLE_LEFT, 0, SETTINGS_SECTION_WIDTH)
    local sourceStatus = categories:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sourceStatus:SetPoint("TOPRIGHT", categories, "TOPRIGHT", -CONTENT_RIGHT_PADDING, -21)
    local function RefreshSourceStatus()
        local status = ns.GetNPCDataSourceStatus():gsub("^QuestieDB ", ""):gsub(" %- automatic NPC categories unavailable$", "")
        local color = ns.IsQuestieDBConnected() and "ff59ff73" or "ffff5454"
        sourceStatus:SetText("QuestieDB |c" .. color .. status .. "|r")
    end
    RegisterSettingsRefresher(RefreshSourceStatus)
    local sourceEvents = CreateFrame("Frame", nil, page)
    sourceEvents:RegisterEvent("ADDON_LOADED")
    sourceEvents:SetScript("OnEvent", function(_, _, addon)
        if addon == "QuestieDB" then RefreshSourceStatus() end
    end)
    RefreshSourceStatus()

    local remembered = CreateFrame("Frame", nil, body)
    remembered:SetWidth(CONTENT_WIDTH)
    remembered:SetPoint("TOPLEFT", categories, "BOTTOMLEFT", 0, -sectionGap)
    local list = Button(remembered, "View List", 106, function() ns.OpenPlayerList("npc", page) end)
    list:SetPoint("TOPRIGHT", remembered, "TOPRIGHT", -CONTENT_RIGHT_PADDING, 3)
    SettingsHeading(remembered, "Remembered NPCs", TABLE_LEFT, -3, SETTINGS_SECTION_WIDTH - list:GetWidth() - 12)
    local retentionTop = 29
    local retention = CreateFrame("Frame", nil, remembered)
    retention:SetSize(SETTINGS_SECTION_WIDTH, ROW_HEIGHT)
    retention:SetPoint("TOPLEFT", remembered, "TOPLEFT", TABLE_LEFT, -retentionTop)
    Label(retention, "Remember for", 3, -8, "GameFontHighlight")
    local function UpdatePageHeight()
        remembered:SetHeight(retentionTop + retention:GetHeight())
        SetNaturalContentHeight(page, 3 * sectionGap + categories:GetHeight() + remembered:GetHeight())
    end
    AddRetentionDropdown(retention, "npc", SETTINGS_VALUE_X, UpdatePageHeight)

    local priorityHint = Label(categories, "Drag to set priority.", 0, 0)
    AddPriorityTable(categories, -21, {
        orderKey = "npcNameplateColorOrder",
        rowHeight = 28,
        scroller = scroller,
        getLabel = NPCLabelLookup(),
        enabled = function(key) return KnownPlayersSettings.npcServiceCategories[key] == true end,
        setEnabled = function(key, checked)
            KnownPlayersSettings.npcServiceCategories[key] = checked
            ns.RefreshKnownNameplates()
        end,
        afterRows = function(y)
            PlaceAt(priorityHint, categories, TABLE_LEFT + 3, y - 6)
            categories:SetHeight(-y + priorityHint:GetStringHeight() + 18)
            UpdatePageHeight()
        end,
    })
    page:HookScript("OnShow", function(self)
        -- The selected tab is fitted to the window after OnShow.
        self:SetScript("OnUpdate", function(visiblePage)
            visiblePage:SetScript("OnUpdate", nil)
            if scroller.UpdateScrollChildRect then scroller:UpdateScrollChildRect() end
        end)
    end)
    return page
end

local NAME_CHOICES = {{"full", "Full name"}, {"first", "First name"}}
local HEALTH_CHOICES = {{"always", "Always"}, {"combat", "In combat"}, {"never", "Never"}}
local SUMMON_HEALTH_CHOICES = {{"default", "Default"}, unpack(HEALTH_CHOICES)}
local HEALTH_BAR_OFFSET = 53
local NAME_FORMAT_Y, HEALTH_BAR_Y = -48, -78

local function AddNameplateDisplayColumn(box, x, width, isNPC)
    local heading = Label(box, isNPC and "NPCs" or "Players", x, -29, "GameFontNormalSmall")
    heading:SetWidth(width)
    heading:SetJustifyH("CENTER")
    local nameKey = isNPC and "npcNameDisplayMode" or "nameDisplayMode"
    local healthKey = isNPC and "npcHealthBarMode" or "playerHealthBarMode"
    local setHealth = isNPC and ns.SetNPCHealthBarMode or ns.SetPlayerHealthBarMode
    SetupChoiceDropdown(Dropdown(box, x, NAME_FORMAT_Y, width),
        NAME_CHOICES, function() return KnownPlayersSettings[nameKey] end, function(mode)
            KnownPlayersSettings[nameKey] = mode
            ns.RefreshKnownNameplates()
        end)
    SetupChoiceDropdown(Dropdown(box, x, HEALTH_BAR_Y, width), HEALTH_CHOICES,
        function() return KnownPlayersSettings[healthKey] end, setHealth)
    local label = isNPC and "Show NPC title" or "Show guild name"
    local extraKey = isNPC and "showNPCTitle" or "showGuildInNamesOnly"
    Checkbox(box, x, -106, label, KnownPlayersSettings[extraKey], function(checked)
        KnownPlayersSettings[extraKey] = checked
        ns.RefreshKnownNameplates()
    end, function() return KnownPlayersSettings[extraKey] end)
end

local function AddSummonAppearanceControls(box, isTotem)
    local padding = APPEARANCE_PADDING
    local nameToggleY = -61
    local healthKey = isTotem and "totemHealthBarMode" or "minionHealthBarMode"
    local nameKey = isTotem and "showTotemName" or "showMinionName"
    Label(box, isTotem and "Totems" or "Minions", padding, -12, "GameFontNormal")
    AddFriendlyMinionVisibility(box, padding, -35, isTotem)
    Checkbox(box, padding, nameToggleY, isTotem and "Show totem name" or "Show minion name",
        KnownPlayersSettings[nameKey] ~= false, function(checked)
            KnownPlayersSettings[nameKey] = checked
            ns.RefreshKnownNameplates()
        end, function() return KnownPlayersSettings[nameKey] ~= false end)
    AddChoiceDropdown(box, padding, nameToggleY - HEALTH_BAR_OFFSET, box:GetWidth() - 2 * padding,
        "Health bar", SUMMON_HEALTH_CHOICES,
        function() return KnownPlayersSettings[healthKey] end, function(mode)
            KnownPlayersSettings[healthKey] = mode
            ns.RefreshKnownNameplates()
        end)
end

local function AddNameplateSliders(page, body, anchor)
    local row = anchor
    local height = 0
    local refreshByCVar = {}
    for _, option in ipairs({
        {label = "Player distance", cvar = "nameplatePlayerMaxDistance",
            min = 20, max = 60, scale = 1, suffix = " yd"},
        {label = "NPC distance", cvar = "nameplateMaxDistance",
            min = 20, max = 60, scale = 1, suffix = " yd"},
        {label = "Minimum opacity", cvar = "nameplateMinAlpha",
            min = 0, max = 100, scale = 100, suffix = "%"},
    }) do
        row, refreshByCVar[option.cvar:lower()] = NameplateSliderRow(body, row, option)
        height = height + row:GetHeight() + 6
    end
    local function Refresh()
        for _, callback in pairs(refreshByCVar) do callback() end
    end
    RegisterSettingsRefresher(Refresh)
    local events = CreateFrame("Frame", nil, page)
    events:RegisterEvent("CVAR_UPDATE")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:SetScript("OnEvent", function(_, event, key)
        if not page:IsVisible() then return end
        if event ~= "CVAR_UPDATE" then
            Refresh()
        elseif type(key) == "string" and ns.IsAccessibleValue(key) then
            local callback = refreshByCVar[key:lower()]
            if callback then callback() end
        end
    end)
    return height
end

local function PickNameplateColor(color, save)
    local picker = ColorPickerFrame
    if not picker then return end
    local function Apply() save(picker:GetColorRGB()) end
    if type(picker.SetupColorPickerAndShow) == "function" then
        picker:SetupColorPickerAndShow({
            r = color[1], g = color[2], b = color[3], hasOpacity = false,
            swatchFunc = Apply,
            cancelFunc = function() save(color[1], color[2], color[3]) end,
        })
    else
        picker.func = Apply
        picker.hasOpacity = false
        picker:SetColorRGB(color[1], color[2], color[3])
        picker:Show()
    end
end

local function AddHostileCreatureControls(panel)
    panel:SetHeight(89)
    local colorButton, swatch
    local function RefreshColor()
        local settings = KnownPlayersSettings
        local color = settings.hostileCreatureNameColor
        colorButton:SetShown(settings.hostileCreatureColorMode == "custom")
        swatch:SetColorTexture(color[1], color[2], color[3], 1)
    end
    local function AddRow(title, y, key, choices)
        AddSettingsDropdown(panel, title, y, choices, function() return KnownPlayersSettings[key] end,
            function(value)
                KnownPlayersSettings[key] = value
                RefreshColor()
                ns.RefreshKnownNameplates()
            end)
    end
    AddRow("Creature name", -1, "hostileCreatureNameMode",
        {{"default", "WoW default"}, {"show", "Show"}, {"hide", "Hide"}})
    AddRow("Health bar", -30, "hostileCreatureHealthBarMode", {{"default", "WoW default"}, unpack(HEALTH_CHOICES)})
    AddRow("Name color", -59, "hostileCreatureColorMode", {{"default", "WoW default"}, {"custom", "Custom"}})
    colorButton, swatch = ColorButton(panel, function() return "hostile creatures" end, function()
        PickNameplateColor(KnownPlayersSettings.hostileCreatureNameColor, function(r, g, b)
            KnownPlayersSettings.hostileCreatureNameColor = {r, g, b}
            RefreshColor()
            ns.RefreshKnownNameplates()
        end)
    end)
    colorButton:SetPoint("TOPLEFT", panel, "TOPLEFT", SETTINGS_VALUE_X + 149, -60)
    RefreshColor()
    RegisterSettingsRefresher(RefreshColor)
end

local function AddColorTable(box, title, orderKey, getLabel, getColor, colorKey)
    Label(box, title, 10, -11, "GameFontNormal")
    local rows = {}

    local function Refresh()
        for index, key in ipairs(KnownPlayersSettings[orderKey]) do
            local row = rows[key]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -32 - (index - 1) * ROW_HEIGHT)
            row.label:SetText(getLabel(key))
            local rgb = getColor(key)
            row.swatch:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
        end
    end

    local function PickColor(key)
        PickNameplateColor(getColor(key), function(r, g, b)
            KnownPlayersSettings[colorKey][key] = {r, g, b}
            Refresh()
            ns.RefreshKnownNameplates()
        end)
    end

    for _, key in ipairs(KnownPlayersSettings[orderKey]) do
        local row = CreateFrame("Frame", nil, box)
        row:SetSize(box:GetWidth() - 16, ROW_HEIGHT)
        rows[key] = row
        local label = Label(row, getLabel(key), 0, -7, "GameFontHighlightSmall")
        row.label = label
        label:SetWidth(row:GetWidth() - TRACKING_CONTROLS.color - 6)
        label:SetMaxLines(1)
        label:SetJustifyH("LEFT")
        local button
        button, row.swatch = ColorButton(row, function() return getLabel(key) end, function() PickColor(key) end)
        button:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -1)
    end
    Refresh()
    RegisterSettingsRefresher(Refresh)
end

local function AddAppearanceBoxes(parent, height)
    local gap = 12
    local width = math.floor((parent:GetWidth() - gap) / 2)
    local left = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    left:SetSize(width, height)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    local right = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    right:SetSize(width, height)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", gap, 0)
    return left, right
end

local function BuildAppearancePage(parent)
    local page, body = NewScrollingPage(parent, true)
    local width, padding, gap = SETTINGS_SECTION_WIDTH, APPEARANCE_PADDING, 12
    local names = CreateFrame("Frame", nil, body, "InsetFrameTemplate")
    names:SetWidth(width)
    local insideWidth = width - 2 * padding
    SettingsHeading(names, "Names & Health", padding, -9, insideWidth)
    local labelWidth = 98
    local columnWidth = math.floor((insideWidth - labelWidth - gap) / 2)
    Label(names, "Name format", padding, NAME_FORMAT_Y - 6, "GameFontHighlight")
    Label(names, "Health bar", padding, HEALTH_BAR_Y - 6, "GameFontHighlight")
    AddNameplateDisplayColumn(names, padding + labelWidth, columnWidth, false)
    AddNameplateDisplayColumn(names, padding + labelWidth + columnWidth + gap, columnWidth, true)

    local summons = CreateFrame("Frame", nil, names)
    summons:SetWidth(insideWidth)
    local summonTop = 140
    local summonHeight = 148
    local minionAppearance, totemAppearance = AddAppearanceBoxes(summons, summonHeight)
    AddSummonAppearanceControls(minionAppearance, false)
    AddSummonAppearanceControls(totemAppearance, true)
    local summonHelp = Label(summons,
        "Default follows the player health-bar setting for friendly units while player filtering is on.",
        0, -summonHeight - 8, "GameFontHighlightSmall")
    summonHelp:SetWidth(insideWidth)
    summonHelp:SetJustifyH("LEFT")
    summons:SetHeight(summonHeight + 8 + summonHelp:GetStringHeight())

    local hostile = CreateFrame("Frame", nil, names)
    hostile:SetWidth(insideWidth)
    AddHostileCreatureControls(hostile)

    local distance = CreateFrame("Frame", nil, body, "InsetFrameTemplate")
    distance:SetWidth(width)
    local heading = Label(distance, "Distance & Opacity", padding, -padding, "GameFontNormal")
    local sliderHeight = AddNameplateSliders(page, distance, heading)
    distance:SetHeight(2 * padding + heading:GetStringHeight() + sliderHeight)

    local colorHeight = 40 + math.max(#KnownPlayersSettings.nameplateColorOrder,
        #KnownPlayersSettings.npcNameplateColorOrder) * ROW_HEIGHT
    local colors = CreateFrame("Frame", nil, body)
    colors:SetSize(width, colorHeight)
    local playerColors, npcColors = AddAppearanceBoxes(colors, colorHeight)
    AddColorTable(playerColors, "Player category colors", "nameplateColorOrder",
        ns.GetPlayerCategoryLabel, ns.GetNameplateCategoryColor, "nameplateCategoryColors")
    AddColorTable(npcColors, "NPC category colors", "npcNameplateColorOrder",
        NPCLabelLookup(), ns.GetNPCNameplateCategoryColor, "npcNameplateCategoryColors")

    local function PlaceSection(section, y)
        PlaceAt(section, body, TABLE_LEFT, y)
        return y - section:GetHeight()
    end

    local disclosureGap = 4
    local hostileButton
    local function Layout()
        local hostileTop = summonTop + DISCLOSURE_HEIGHT + disclosureGap
        if summons:IsShown() then hostileTop = hostileTop + disclosureGap + summons:GetHeight() end
        PlaceAt(hostileButton, names, padding, -hostileTop)
        local namesHeight = hostileTop + DISCLOSURE_HEIGHT + padding
        if hostile:IsShown() then namesHeight = namesHeight + disclosureGap + hostile:GetHeight() end
        names:SetHeight(namesHeight)
        local bottom = PlaceSection(names, -gap)
        bottom = PlaceSection(distance, bottom - gap)
        bottom = PlaceSection(colors, bottom - gap)
        SetNaturalContentHeight(page, -bottom + gap)
    end
    local summonButton = SettingsDisclosure(names, "Minions & Totems", insideWidth, summons, Layout)
    summonButton:SetPoint("TOPLEFT", names, "TOPLEFT", padding, -summonTop)
    summons:SetPoint("TOPLEFT", summonButton, "BOTTOMLEFT", 0, -disclosureGap)
    hostileButton = SettingsDisclosure(names, "Hostile Creatures", insideWidth, hostile, Layout)
    hostile:SetPoint("TOPLEFT", hostileButton, "BOTTOMLEFT", 0, -disclosureGap)
    Layout()
    return page
end

local SETTINGS_PAGES = {
    {title = "Player Lists", build = BuildPlayerPage},
    {title = "NPC Lists", build = BuildNPCPage},
    {title = "Appearance", build = BuildAppearancePage},
    {title = "Settings", build = BuildSettingsPage},
}

local function CreateSettingsPage(definition, parent)
    local firstRefresher = #settingsRefreshers + 1
    local page = definition.build(parent)
    local lastRefresher = #settingsRefreshers
    -- Either window can edit the same settings. Refresh only the page becoming visible.
    page:HookScript("OnShow", function()
        for i = firstRefresher, lastRefresher do settingsRefreshers[i]() end
    end)
    return page
end

local function CreateSettingsTabs(frame, tabTop, bottomInset, autoFitHeight)
    local pages = {}
    local selectedTab
    local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    inset:SetPoint("BOTTOM", frame, "BOTTOM", 0, bottomInset)
    frame.Tabs = {}
    local function FitTabs(width)
        local available = width - 2 * WINDOW_PADDING
        local insetWidth = available > 0 and math.min(INSET_WIDTH, available) or INSET_WIDTH
        inset:SetWidth(insetWidth)
        -- Blizzard's tab anchors leave three units between adjacent tabs.
        local spacing = 3 * (#frame.Tabs - 1)
        for _, tab in ipairs(frame.Tabs) do PanelTemplates_TabResize(tab, 10) end
        local tabSpace = insetWidth - 16 - spacing
        if tabSpace > 0 then PanelTemplates_ResizeTabsToFit(frame, tabSpace) end
        local tabWidth = spacing
        for _, tab in ipairs(frame.Tabs) do tabWidth = tabWidth + tab:GetWidth() end
        local first = frame.Tabs[1]
        first:ClearAllPoints()
        first:SetPoint("TOPLEFT", frame, "TOP", -tabWidth / 2, tabTop)
    end
    local function FitPageHeight(page)
        -- Blizzard owns the enclosing window for the AddOns settings panel.
        if not autoFitHeight then return end
        local chrome = frame.Tabs[1]:GetHeight() - tabTop - 1 + bottomInset
            + 2 * PAGE_PADDING + SCROLL_TOP + SCROLL_BOTTOM + page.fixedTopHeight
        local height = math.ceil((page.naturalContentHeight or page.fitHeightContent:GetHeight()) + chrome)
        local screenHeight = UIParent:GetHeight()
        local maximum = screenHeight > 0 and math.max(1, math.floor(screenHeight * 0.75)) or nil
        if maximum then height = math.min(height, maximum) end
        local width = frame:GetWidth()
        frame:SetResizeBounds(width, math.min(MIN_SETTINGS_HEIGHT, height), width, maximum)
        if frame:GetHeight() ~= height then frame:SetHeight(height) end
    end
    local function SelectTab(selected)
        if selectedTab and selectedTab ~= selected then
            ns.CloseWindowsFromSettingsPage(pages[selectedTab])
        end
        selectedTab = selected
        PanelTemplates_SetTab(frame, selected)
        FitTabs(frame:GetWidth())
        for index, page in ipairs(pages) do page:SetShown(index == selected) end
        FitPageHeight(pages[selected])
    end
    for index, definition in ipairs(SETTINGS_PAGES) do
        local page = CreateSettingsPage(definition, frame)
        page:SetPoint("TOPLEFT", inset, "TOPLEFT", PAGE_PADDING, -PAGE_PADDING)
        page:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -PAGE_PADDING, PAGE_PADDING)
        page:Hide()
        pages[index] = page
        if autoFitHeight then
            local function FitSelectedPage()
                if pages[selectedTab] == page then FitPageHeight(page) end
            end
            if page.naturalContentHeight then
                page.OnNaturalHeightChanged = FitSelectedPage
            else
                page.fitHeightContent:HookScript("OnSizeChanged", FitSelectedPage)
            end
        end

        local tab = CreateFrame("Button", nil, frame, "PanelTopTabButtonTemplate")
        tab:SetID(index)
        tab:SetText(definition.title)
        PanelTemplates_TabResize(tab, 10)
        tab:SetScript("OnClick", function(self) SelectTab(self:GetID()) end)
        frame.Tabs[index] = tab
    end
    inset:SetPoint("TOP", frame, "TOP", 0, tabTop - frame.Tabs[1]:GetHeight() + 1)
    PanelTemplates_SetNumTabs(frame, #pages)
    function frame.SelectDefaultTab()
        local showPlayerLists = KnownPlayersSettings.knownOnlyNameplates and next(GetMissingNameplateSettings()) == nil
        SelectTab(showPlayerLists and 1 or #pages)
    end
    frame.SelectDefaultTab()
    if autoFitHeight then
        frame:HookScript("OnShow", function() FitPageHeight(pages[selectedTab]) end)
        UIParent:HookScript("OnSizeChanged", function()
            if frame:IsShown() then FitPageHeight(pages[selectedTab]) end
        end)
    end
    local previousWidth = frame:GetWidth()
    frame:HookScript("OnSizeChanged", function(_, width)
        if width == previousWidth then return end
        previousWidth = width
        FitTabs(width)
    end)
end

local function CreateSettingsWindow()
    local frame = CreateFrame("Frame", "KnownPlayersSettingsWindow", UIParent, "BasicFrameTemplateWithInset")
    local width = INSET_WIDTH + 2 * WINDOW_PADDING
    frame:SetSize(width, 560)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetResizeBounds(width, MIN_SETTINGS_HEIGHT, width)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:Hide()
    frame.hideOtherWindows = true
    ns.EnableWindowEscape(frame)
    frame:HookScript("OnHide", function(self) self:StopMovingOrSizing() end)
    frame.TitleText:SetText("KnownPlayers")

    local resize = CreateFrame("Button", nil, frame, "PanelResizeButtonTemplate")
    resize:SetPoint("BOTTOMRIGHT", -6, 6)
    resize:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" then frame:StartSizing("BOTTOM", true) end
    end)
    resize:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" then frame:StopMovingOrSizing() end
    end)

    CreateSettingsTabs(frame, -22, 22, true)
    return frame
end

function ns.OpenSettingsWindow()
    if not settingsWindow then settingsWindow = CreateSettingsWindow() end
    if not settingsWindow:IsShown() then settingsWindow.SelectDefaultTab() end
    ns.ShowWindow(settingsWindow)
end

function ns.OpenSettings()
    if not panel then return end
    if Settings and Settings.OpenToCategory and panel.categoryID then
        Settings.OpenToCategory(panel.categoryID)
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

function ns.CreateSettingsPanel()
    if panel then return end
    panel = CreateFrame("Frame")
    panel.name = "KnownPlayers"
    CreateSettingsTabs(panel, -12, 6)
    panel:HookScript("OnShow", panel.SelectDefaultTab)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        panel.categoryID = category:GetID()
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    else
        print("|cffff5555KnownPlayers:|r Unable to register settings panel on this client.")
    end
end
