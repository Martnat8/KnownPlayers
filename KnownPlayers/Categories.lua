local _, ns = ...

ns.PlayerCategories = {
    {key = "trade", label = "Trade", tracking = "trackTrades"},
    {key = "party", label = "Party", group = "party"},
    {key = "raid", label = "Raid", group = "raid"},
    {key = "guild", label = "Guild", tracking = "trackGuild"},
    {key = "whisper", label = "Whisper", tracking = "trackWhispers"},
    {key = "target", label = "Target", tracking = "trackTargets"},
    {key = "manual", label = "Manually Remembered", tracking = "trackManual"},
    {key = "avoid", label = "Avoid", tracking = "trackAvoid"},
    {key = "enemy", label = "Enemy Players", tracking = "trackEnemyPlayers"},
    {key = "rival", label = "Rivals", tracking = "trackRivals"},
    {key = "generalChat", label = "General Chat", tracking = "trackGeneralChat", publicChat = true},
    {key = "tradeChat", label = "Trade Chat", tracking = "trackTradeChat", publicChat = true},
    {key = "yell", label = "Yells", tracking = "trackYells", publicChat = true},
}

local categories = {}
for _, category in ipairs(ns.PlayerCategories) do categories[category.key] = category end
ns.PlayerCategoryByKey = categories
ns.AssociatedCategory = {key = "associated", label = "Known Battle.net Alts", tracking = "trackBattleNetAssociations"}
ns.ChatRetentionChoices = {{30, "30 seconds"}, {60, "1 minute"}, {120, "2 minutes"}, {300, "5 minutes"}}
ns.ChatBadgeMessageChoices = {
    {"click", "On click"}, {"hover", "On hover"}, {"target", "On target"},
    {"visible", "While badge is visible"}, {"off", "Off"},
}
ns.ChatBubbleDurationChoices = {{3, "3 seconds"}, {5, "5 seconds"}, {10, "10 seconds"}, {15, "15 seconds"}}
ns.ChatBadgeSizeRange = {min = 50, max = 200, step = 5, default = 100}
ns.LocationMemoryChoices = {
    {30, "30 seconds"}, {60, "1 minute"}, {120, "2 minutes"}, {300, "5 minutes"},
    {900, "15 minutes"}, {1800, "30 minutes"},
}

local function IsChoice(value, choices)
    for _, choice in ipairs(choices) do
        if value == choice[1] then return true end
    end
    return false
end

function ns.IsChatBadgeMessageMode(mode)
    return IsChoice(mode, ns.ChatBadgeMessageChoices)
end

function ns.IsChatBubbleDuration(seconds)
    return IsChoice(seconds, ns.ChatBubbleDurationChoices)
end

function ns.IsChatBadgeSize(percent)
    local range = ns.ChatBadgeSizeRange
    return type(percent) == "number" and percent >= range.min and percent <= range.max
        and (percent - range.min) % range.step == 0
end

function ns.IsLocationMemoryDuration(seconds)
    return IsChoice(seconds, ns.LocationMemoryChoices)
end

function ns.GetLocationMemory()
    local seconds = KnownPlayersSettings and KnownPlayersSettings.mapSightingSeconds
    return ns.IsLocationMemoryDuration(seconds) and seconds or 60
end

function ns.IsPublicChatCategory(key)
    local category = categories[key]
    return category ~= nil and category.publicChat == true
end

function ns.GetPlayerCategoryLabel(key)
    if key == "avoid" and KnownPlayersSettings and KnownPlayersSettings.useAlternateAvoidName then
        return "Shitbags"
    end
    local category = key == "associated" and ns.AssociatedCategory or categories[key]
    return category and category.label
end

function ns.IsPlayerCategory(key)
    return categories[key] ~= nil
end

function ns.CategoryTrackingEnabled(key, settings)
    settings = settings or KnownPlayersSettings
    local category = key == "associated" and ns.AssociatedCategory or categories[key]
    if not settings or not category then return false end
    if category.group then
        return type(settings.trackGroup) == "table" and settings.trackGroup[category.group] == true
    end
    return settings[category.tracking] == true
end
