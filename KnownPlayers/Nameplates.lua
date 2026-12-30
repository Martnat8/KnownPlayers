local addonName, ns = ...

-- The names-only appearance fades the UnitFrame and draws its own labels.
local changedFrames = setmetatable({}, { __mode = "k" })
local combatFades = setmetatable({}, { __mode = "k" })
local COMBAT_FADE_SECONDS = 0.25
local PLATE_RETRY_TIMES = {0, 0.1, 0.35}
local SELECTED_PLATE_WAIT = 0.75
local plateUnits = {} -- unit token -> outer plate and its current pooled UnitFrame
local nameLabels = setmetatable({}, { __mode = "k" }) -- owned by the outer plate
local activeNameLabels = {}
local originalNameColors = setmetatable({}, { __mode = "k" })
local originalVertexColors = setmetatable({}, { __mode = "k" })
local originalNativeNameAlpha = setmetatable({}, { __mode = "k" })
local hostileRegions = setmetatable({}, { __mode = "k" })
local hostileObjectiveAnchors = setmetatable({}, { __mode = "k" })
local elapsed = 0
local plateRetryStep, plateRetryElapsed
local selectedPlateWait = 0
local hiddenOuterPlates = setmetatable({}, { __mode = "k" })
local unlistedOuterPlates = setmetatable({}, { __mode = "k" })
local clickProxies = setmetatable({}, { __mode = "k" })
local clickCombat
local function PlayerHealthBarMode()
    return KnownPlayersSettings and KnownPlayersSettings.playerHealthBarMode or "always"
end

local function NPCHealthBarMode()
    return KnownPlayersSettings and KnownPlayersSettings.npcHealthBarMode or "always"
end

local function HealthBarVisible(mode)
    if mode == "never" then return false end
    if mode == "always" then return true end
    -- "In Combat" refers to this character entering/leaving combat.
    return type(InCombatLockdown) == "function" and InCombatLockdown() or false
end

local function PlayerHealthBarVisible()
    return HealthBarVisible(PlayerHealthBarMode())
end

local nativeNameCheckElapsed = 0

local function IsProtected(frame)
    return not frame or (frame.IsForbidden and frame:IsForbidden())
end

local function IsCombatRestricted(frame)
    return InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected()
end

local function ReadAppearanceValue(getter, object, ...)
    if type(getter) ~= "function" then return nil end
    local ok, value = pcall(getter, object, ...)
    if ok and ns.IsAccessibleValue(value) then return value end
end

local function RestoreFrame(frame, allowCombat)
    local alpha = changedFrames[frame]
    if alpha == nil or IsProtected(frame) or IsCombatRestricted(frame) then return false end
    -- Keep the saved alpha for a later retry if the client rejects the call.
    if InCombatLockdown and InCombatLockdown() and not allowCombat then return false end
    local current = ReadAppearanceValue(frame.GetAlpha, frame)
    local fade = combatFades[frame]
    if type(current) == "number" and current ~= 0 and (not fade or current ~= fade.alpha) then
        changedFrames[frame], combatFades[frame] = nil, nil
        return false -- Blizzard already set the alpha for this plate.
    end
    local ok = pcall(frame.SetAlpha, frame, alpha)
    if ok then changedFrames[frame], combatFades[frame] = nil, nil end
    return ok
end

local function RestoreAll()
    for frame in pairs(changedFrames) do RestoreFrame(frame) end
end

local function MakeTransparent(frame, allowCombat)
    if IsProtected(frame) or IsCombatRestricted(frame) then return false end
    if not allowCombat and InCombatLockdown and InCombatLockdown() then return false end
    local alpha = ReadAppearanceValue(frame.GetAlpha, frame)
    if type(alpha) ~= "number" then return false end
    if alpha ~= 0 then
        if not pcall(frame.SetAlpha, frame, 0) then return false end
        if not combatFades[frame] then changedFrames[frame] = alpha end
    end
    combatFades[frame] = nil
    return true
end

local function StartCombatFade(frame)
    if IsProtected(frame) or IsCombatRestricted(frame) then return end
    local alpha = ReadAppearanceValue(frame.GetAlpha, frame)
    if type(alpha) ~= "number" or alpha <= 0 then return end
    changedFrames[frame] = alpha
    combatFades[frame] = { elapsed = 0, alpha = alpha }
end

-- With health bars visible, use the same custom text layer to support
-- Full/First Name and Guild Name. Only the native name FONT STRING is faded;
-- the health bar and clickable frame remain untouched.
local function RestoreNativeNameAlpha(frame)
    local name = not IsProtected(frame) and not IsCombatRestricted(frame) and frame.name
    if IsProtected(name) or IsCombatRestricted(name) then return end
    local alpha = originalNativeNameAlpha[name]
    if alpha == nil then return end
    local current = ReadAppearanceValue(name.GetAlpha, name)
    if (type(current) == "number" and current ~= 0) or pcall(name.SetAlpha, name, alpha) then
        originalNativeNameAlpha[name] = nil
    end
end

local function SuppressNativeName(frame)
    if IsProtected(frame) then return false end
    local name = frame.name
    if IsProtected(name) or type(name.SetAlpha) ~= "function" then return false end
    local alpha = ReadAppearanceValue(name.GetAlpha, name)
    if type(alpha) ~= "number" then return false end
    if alpha == 0 then return true end
    if IsCombatRestricted(frame) or IsCombatRestricted(name) or not pcall(name.SetAlpha, name, 0) then return false end
    originalNativeNameAlpha[name] = alpha
    return true
end

local chatBubble
local targetChat

local function ReadBubbleColor(text, start)
    return text:match("^(|cn[%w_]+:)", start)
        or text:match("^(|cnIQ%d+)|H", start)
        or text:match("^(|c%x%x%x%x%x%x%x%x)", start)
end

local function BubbleItemColor(color)
    if not color then return nil end
    local quality = color:match("^|cnIQ([0-8]):?$")
    if quality then return "|cnIQ" .. quality .. ":" end
    if color:match("^|c%x%x%x%x%x%x%x%x$") then return color end
end

local function BubbleItemLink(link)
    local id, fields = link:match("^item:([1-9]%d*)(.*)$")
    return id and (fields == "" or fields:match("^:[%d:%-]*$"))
end

local function FormatBubbleMessage(message)
    local plain, rich, items = {}, {}, {}
    local function Append(text, item, color)
        text = text:gsub("|", "||")
        plain[#plain + 1] = text
        if item then
            local markup = (color or "|cff80c7ff") .. "|H" .. item .. "|h" .. text .. "|h|r"
            items[item] = markup
            rich[#rich + 1] = markup
        else
            rich[#rich + 1] = text
        end
    end

    local cursor, color = 1, nil
    while cursor <= #message do
        local start = message:find("|", cursor, true)
        if not start then
            Append(message:sub(cursor))
            break
        end
        if start > cursor then
            Append(message:sub(cursor, start - 1))
            color = nil
        end
        local command = message:sub(start + 1, start + 1)
        local colorCode = command == "c" and ReadBubbleColor(message, start)
        if colorCode then
            color = BubbleItemColor(colorCode)
            cursor = start + #colorCode
        elseif command == "r" then
            color = nil
            cursor = start + 2
        elseif command == "|" then
            Append("|")
            color = nil
            cursor = start + 2
        else
            local link, label, afterLink = message:match("^|H([^|\r\n]+)|h([^\r\n]-)|h()", start)
            if link then
                local labelColor = BubbleItemColor(ReadBubbleColor(label, 1))
                local item = BubbleItemLink(link) and not label:find("|H", 1, true) and link or nil
                label = label:gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                Append((label:gsub("||", "|")), item, labelColor or color)
                cursor = afterLink
            else
                Append("|")
                cursor = start + 1
            end
            color = nil
        end
    end
    return table.concat(plain), table.concat(rich), items
end

local function CreateBubbleMessages(bubble)
    local ok, messages = pcall(CreateFrame, "ScrollingMessageFrame", nil, bubble)
    if not ok or not messages or type(messages.SetHyperlinksEnabled) ~= "function" then return nil end
    messages:SetPoint("TOPLEFT", bubble, "TOPLEFT", 10, -9)
    messages:SetPoint("BOTTOMRIGHT", bubble, "BOTTOMRIGHT", -10, 9)
    messages:SetFontObject(GameFontHighlight)
    messages:SetJustifyH("LEFT")
    messages:SetFading(false)
    messages:SetInsertMode("TOP")
    messages:SetHyperlinksEnabled(true)
    messages:EnableMouse(true)
    messages:SetScript("OnHyperlinkClick", function(self, link, _, button)
        link = ns.SafeString(link)
        local item = link and bubble.items and bubble.items[link]
        local labels = bubble.labels
        if button ~= "LeftButton" or not item or not labels or not self:IsVisible()
            or bubble.expires <= time() or not KnownPlayersSettings or not KnownPlayersSettings.showChatBadges
            or KnownPlayersSettings.chatBadgeMessageMode ~= bubble.mode
            or (bubble.mode == "target" and ns.CompareUnits(labels.unit, "target") ~= true)
            or labels.chatGUID ~= bubble.guid or ns.SafeUnitGUID(labels.unit) ~= bubble.guid
            or not ns.GetRecentChatMessage(bubble.guid, bubble.category)
            or type(SetItemRef) ~= "function" then return end
        pcall(SetItemRef, link, item, button, nil)
    end)
    messages:Hide()
    return messages
end

local function ClearBubbleMessages(bubble)
    bubble.items = nil
    if bubble.messages then
        bubble.messages:Hide()
        bubble.messages:Clear()
    end
end

local function HideChatBubble(bubble)
    if not bubble or not bubble.labels then return end
    bubble:Hide()
    bubble.body:SetText("")
    ClearBubbleMessages(bubble)
    bubble:ClearAllPoints()
    bubble.labels, bubble.guid, bubble.category, bubble.mode, bubble.sequence = nil, nil, nil, nil, nil
end

local function ReleaseChatBadge(button)
    button:Hide()
    button:ClearAllPoints()
    button.plate, button.labels = nil, nil
end

local function HideNameLabels(plate, frame, keepNativeNameHidden)
    if not keepNativeNameHidden then RestoreNativeNameAlpha(frame) end
    local labels = activeNameLabels[plate]
    if not labels or labels.frame ~= frame then return end
    labels.name:Hide()
    labels.name:ClearAllPoints()
    if labels.subtitle then
        labels.subtitle:Hide()
        labels.subtitle:ClearAllPoints()
    end
    if labels.interactionIcon then labels.interactionIcon:Hide() end
    if labels.chatButtons then
        for _, button in ipairs(labels.chatButtons) do ReleaseChatBadge(button) end
        labels.chatCount, labels.chatGUID = 0, nil
    end
    if chatBubble and chatBubble.labels == labels then HideChatBubble(chatBubble) end
    HideChatBubble(labels.badgeBubble)
    labels.interactionIconReady = nil
    labels.unit, labels.frame = nil, nil
    activeNameLabels[plate] = nil
end

local function CreateNameLabel(plate, fontObject)
    local label = plate:CreateFontString(nil, "OVERLAY", fontObject)
    label:SetJustifyH("CENTER")
    if label.SetSmoothScaling then label:SetSmoothScaling(true) end
    label:Hide()
    return label
end

local function CreateChatBubble()
    local bubble = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    bubble:SetFrameStrata("TOOLTIP")
    bubble:SetClampedToScreen(true)
    bubble:EnableMouse(false)
    bubble:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    bubble:SetBackdropColor(0, 0, 0, 0.9)
    bubble:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)
    local body = bubble:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOP", bubble, "TOP", 0, -9)
    body:SetWordWrap(true)
    body:SetNonSpaceWrap(true)
    bubble.body = body
    return bubble
end

local function ShowChatBubble(plate, labels, category, mode, deadline)
    local frame, unit, guid = labels.frame, labels.unit, labels.chatGUID
    if not KnownPlayersSettings or not KnownPlayersSettings.showChatBadges
        or KnownPlayersSettings.chatBadgeMessageMode ~= mode
        or activeNameLabels[plate] ~= labels or IsProtected(plate) or plate.UnitFrame ~= frame
        or ns.SafeString(plate.unitToken) ~= unit or not labels.name:IsVisible()
        or not guid or ns.SafeUnitGUID(unit) ~= guid or not ns.GetRecentChatMessage then return end
    local record = ns.FindDirectRecord and ns.FindDirectRecord(nil, guid)
    if not ns.PlayerHasCategory(record, category) then return end
    local message, expires, sequence = ns.GetRecentChatMessage(guid, category)
    if not message then return end

    if mode ~= "visible" then
        expires = math.min(deadline or (time() + KnownPlayersSettings.chatBubbleSeconds), expires)
        if expires <= time() then return end
    end
    local bubble
    if mode == "visible" then
        labels.badgeBubble = labels.badgeBubble or CreateChatBubble()
        bubble = labels.badgeBubble
    else
        chatBubble = chatBubble or CreateChatBubble()
        bubble = chatBubble
    end

    -- Rebuild item links from their payload and render other markup as text.
    local plainText, richText, items = FormatBubbleMessage(message)
    if next(items) and type(SetItemRef) == "function" and bubble.messages == nil then
        bubble.messages = CreateBubbleMessages(bubble) or false
    end
    ClearBubbleMessages(bubble)
    local showLinks = bubble.messages and next(items) ~= nil and type(SetItemRef) == "function"
    local body = bubble.body
    bubble:ClearAllPoints()
    body:SetText(plainText)
    local width = math.max(44, math.min(280, body:GetUnboundedStringWidth()))
    body:SetWidth(width)
    bubble:SetSize(width + 20, math.ceil(body:GetStringHeight()) + 18)
    bubble.labels, bubble.guid, bubble.category, bubble.mode = labels, guid, category, mode
    if not pcall(bubble.SetPoint, bubble, "BOTTOM", labels.name, "TOP", 0, 8) then
        HideChatBubble(bubble)
        return
    end
    bubble.expires, bubble.sequence = expires, sequence or 0
    body:SetShown(not showLinks)
    if showLinks then
        bubble.items = items
        bubble.messages:AddMessage(richText)
        bubble.messages:Show()
    end
    bubble:Show()
    return bubble
end

local function LatestBadgeMessage(labels)
    local latest, sequence, expires
    for i = 1, labels.chatCount do
        local button = labels.chatButtons[i]
        if button:IsShown() then
            local message, expiration, order = ns.GetRecentChatMessage(labels.chatGUID, button.category)
            order = order or 0
            if message and (not latest or order > sequence) then
                latest, sequence, expires = button.category, order, expiration
            end
        end
    end
    return latest, sequence, expires
end

local function UpdateChatBubbles(plate, labels, visible)
    local mode = visible and KnownPlayersSettings.showChatBadges and KnownPlayersSettings.chatBadgeMessageMode
    if chatBubble and chatBubble.labels == labels then
        if mode ~= chatBubble.mode or chatBubble.guid ~= labels.chatGUID
            or (mode == "target" and ns.CompareUnits(labels.unit, "target") ~= true)
            or chatBubble.expires <= time() or ns.SafeUnitGUID(labels.unit) ~= chatBubble.guid
            or not ns.CategoryTrackingEnabled(chatBubble.category)
            or not ns.GetRecentChatMessage(chatBubble.guid, chatBubble.category) then HideChatBubble(chatBubble) end
    end

    local badgeBubble = labels.badgeBubble
    if mode == "visible" and labels.chatGUID and ns.GetRecentChatMessage then
        local category, sequence, expires = LatestBadgeMessage(labels)
        if category then
            if badgeBubble and badgeBubble.guid == labels.chatGUID and badgeBubble.category == category
                and badgeBubble.sequence == sequence and badgeBubble.expires == expires then return end
            HideChatBubble(badgeBubble)
            ShowChatBubble(plate, labels, category, mode)
        else
            HideChatBubble(badgeBubble)
        end
        return
    end
    HideChatBubble(badgeBubble)

    if mode ~= "target" or not labels.chatGUID or not ns.GetRecentChatMessage
        or ns.CompareUnits(labels.unit, "target") ~= true then return end
    if targetChat then
        -- The target's timer belongs to the selection, not its current plate.
        if targetChat.guid == labels.chatGUID and targetChat.expires > time()
            and (not chatBubble or chatBubble.labels ~= labels) then
            ShowChatBubble(plate, labels, targetChat.category, mode, targetChat.expires)
        end
    else
        local category = LatestBadgeMessage(labels)
        local bubble = category and ShowChatBubble(plate, labels, category, mode)
        if bubble then targetChat = {guid = bubble.guid, category = category, expires = bubble.expires} end
    end
end

local function OnChatBadgeClick(button)
    if button.labels then ShowChatBubble(button.plate, button.labels, button.category, "click") end
end

local function OnChatBadgeEnter(button)
    if button.labels then ShowChatBubble(button.plate, button.labels, button.category, "hover") end
end

local function SetChatBadges(plate, labels, chat)
    if not chat and not labels.chatButtons then return end
    labels.chatButtons = labels.chatButtons or {}
    labels.chatCount, labels.chatGUID = chat and math.max(2, #chat) or 0, chat and chat.guid
    local left, right = labels.name, labels.name
    for i = 1, labels.chatCount do
        -- Mirror the same badge when there is only one chat source.
        local badge = chat[i] or chat[1]
        local button = labels.chatButtons[i]
        if not button then
            -- Own the button outside the client nameplate's click-through bounds.
            button = CreateFrame("Button", nil, UIParent)
            button:SetFrameStrata("MEDIUM")
            button:RegisterForClicks("LeftButtonUp")
            button:SetScript("OnClick", OnChatBadgeClick)
            button:SetScript("OnEnter", OnChatBadgeEnter)
            labels.chatButtons[i] = button
        end
        button.plate, button.labels = plate, labels
        if button.category ~= badge.category then
            button.category = badge.category
            button:SetNormalTexture(badge.texture)
        end
        button:ClearAllPoints()
        if i % 2 == 1 then
            button.anchored = pcall(button.SetPoint, button, "RIGHT", left, "LEFT", -3, 0)
            if button.anchored then left = button end
        else
            button.anchored = pcall(button.SetPoint, button, "LEFT", right, "RIGHT", 3, 0)
            if button.anchored then right = button end
        end
        button.expires = chat.expires[badge.category]
    end
    for i = labels.chatCount + 1, #labels.chatButtons do ReleaseChatBadge(labels.chatButtons[i]) end
end

local function MirrorNativeNameFont(label, native, relativeSize)
    if type(native.GetFont) ~= "function" then return end
    local ok, font, size, flags = pcall(native.GetFont, native)
    if not ok or not ns.IsAccessibleValue(font) or not ns.IsAccessibleValue(size)
        or not ns.IsAccessibleValue(flags) then return end
    -- Forever can set the actual text height independently of the font asset.
    local height = ReadAppearanceValue(native.GetFontHeight, native, false)
    if type(height) == "number" and height > 0 then size = height end
    if font and type(size) == "number" and size > 0 then
        local desiredSize = size * (relativeSize or 1)
        local currentFont, currentSize, currentFlags = label:GetFont()
        if currentFont ~= font or currentSize ~= desiredSize or currentFlags ~= flags then
            pcall(label.SetFont, label, font, desiredSize, flags)
        end
    end
end

local function ApplyLabelAppearance(label, scale, textScale, alpha)
    if label.GetScale and label.SetScale and math.abs(label:GetScale() - scale) > 0.001 then
        label:SetScale(scale)
    end
    if label.GetTextScale and label.SetTextScale and math.abs(label:GetTextScale() - textScale) > 0.001 then
        label:SetTextScale(textScale)
    end
    if math.abs(label:GetAlpha() - alpha) > 0.001 then label:SetAlpha(alpha) end
end

local function GetNPCNameDrop(frame)
    local name = frame.name
    if type(name.GetPoint) ~= "function" then return end
    local ok, point, bar, relativePoint = pcall(name.GetPoint, name, 1)
    if not ok or not ns.IsAccessibleValue(bar) or not bar
        or (bar ~= frame.HealthBarsContainer and bar ~= frame.healthBar and bar ~= frame.HealthBar)
        or IsProtected(bar) then return end
    point, relativePoint = ns.SafeString(point), ns.SafeString(relativePoint)
    -- Only names anchored above the bar have space to reclaim.
    if not point or not point:match("^BOTTOM") or not relativePoint or not relativePoint:match("^TOP") then return end
    local height = ReadAppearanceValue(bar.GetHeight, bar)
    if type(height) ~= "number" or height <= 0 then return end
    local barScale = ReadAppearanceValue(bar.GetEffectiveScale, bar)
    local nameScale = ReadAppearanceValue(name.GetEffectiveScale, name)
    if type(barScale) == "number" and barScale > 0 and type(nameScale) == "number" and nameScale > 0 then
        return height * barScale / nameScale
    end
    return height
end

local function UpdateInteractionIcon(plate, labels, visible, scale, alpha)
    local icon = labels.interactionIcon
    local frame = labels.frame
    local softTarget = visible and labels.isNPC and not labels.replacesNativeName
        and not combatFades[frame] and frame.SoftTargetFrame
    local native = softTarget and not IsProtected(softTarget) and softTarget.Icon
    -- The native texture can be shown even while its UnitFrame has zero alpha.
    if IsProtected(native) or ReadAppearanceValue(native.IsShown, native) ~= true
        or type(SetUnitCursorTexture) ~= "function" then
        if icon then icon:Hide() end
        labels.interactionIconReady = nil
        return
    end

    if not icon then
        icon = plate:CreateTexture(nil, "OVERLAY")
        icon:SetPoint("RIGHT", labels.name, "LEFT", -4, 0)
        labels.interactionIcon = icon
    end
    if labels.interactionIconReady == nil then
        labels.interactionIconReady = ReadAppearanceValue(SetUnitCursorTexture, icon, labels.unit, nil, nil, true) == true
    end
    if labels.interactionIconScale ~= scale then
        icon:SetSize(20 * scale, 20 * scale)
        labels.interactionIconScale = scale
    end
    if icon:GetAlpha() ~= alpha then icon:SetAlpha(alpha) end
    icon:SetShown(labels.interactionIconReady)
end

local function UpdateNameLabelAppearance(plate, labels, delta)
    local frame = labels.frame
    local current = not IsProtected(plate) and plate.UnitFrame == frame
        and ns.SafeString(plate.unitToken) == labels.unit and not IsProtected(frame)
    local native = current and frame.name
    local visible = native and not labels.behindCamera
        and ReadAppearanceValue(frame.IsVisible, frame) ~= false
    if visible and delta and (labels.replacesNativeName or combatFades[frame]) and not SuppressNativeName(frame) then
        RestoreFrame(frame, true)
        HideNameLabels(plate, frame)
        return
    end
    if current and delta and not labels.replacesNativeName then
        local mode = labels.healthBarMode
        local fade = combatFades[frame]
        if fade and mode == "combat" and not HealthBarVisible(mode) then
            fade.elapsed = math.min(COMBAT_FADE_SECONDS, fade.elapsed + delta)
            local alpha = changedFrames[frame] * (1 - fade.elapsed / COMBAT_FADE_SECONDS)
            if IsCombatRestricted(frame) or not pcall(frame.SetAlpha, frame, alpha) then
                RestoreFrame(frame, true)
                HideNameLabels(plate, frame)
                return
            end
            fade.alpha = ReadAppearanceValue(frame.GetAlpha, frame) or alpha
            if labels.npcNameDrop then
                labels.name:ClearAllPoints()
                labels.name:SetPoint("CENTER", frame.name, "CENTER", 0,
                    -labels.npcNameDrop * fade.elapsed / COMBAT_FADE_SECONDS)
            end
            if fade.elapsed == COMBAT_FADE_SECONDS then
                combatFades[frame] = nil
                RestoreNativeNameAlpha(frame)
            end
        -- Blizzard can change the native alpha without rebinding the plate.
        elseif visible and not HealthBarVisible(mode) and not MakeTransparent(frame, mode == "never") then
            HideNameLabels(plate, frame)
            return
        end
    end
    labels.name:SetShown(visible == true)
    if labels.subtitle then labels.subtitle:SetShown(visible == true and labels.hasSubtitle) end
    if not visible then
        if labels.chatButtons then
            for i = 1, labels.chatCount do labels.chatButtons[i]:Hide() end
        end
        UpdateChatBubbles(plate, labels, false)
        UpdateInteractionIcon(plate, labels, false)
        return
    end

    -- The outer plate supplies the distance fade and scale. Match any extra
    -- scale or opacity that Blizzard applies to the UnitFrame or its name.
    local nativeScale = ReadAppearanceValue(native.GetEffectiveScale, native)
    local plateScale = ReadAppearanceValue(plate.GetEffectiveScale, plate)
    local scale = nativeScale and nativeScale > 0 and plateScale and plateScale > 0
        and nativeScale / plateScale or 1
    local textScale = ReadAppearanceValue(native.GetTextScale, native) or 1
    local frameAlpha = changedFrames[frame] or ReadAppearanceValue(frame.GetAlpha, frame) or 1
    local nameAlpha = originalNativeNameAlpha[native] or ReadAppearanceValue(native.GetAlpha, native) or 1
    local alpha = frameAlpha * nameAlpha
    ApplyLabelAppearance(labels.name, scale, textScale, alpha)
    if labels.hasSubtitle then ApplyLabelAppearance(labels.subtitle, scale, textScale, alpha) end
    if labels.chatCount and labels.chatCount > 0 then
        local uiScale = ReadAppearanceValue(UIParent.GetEffectiveScale, UIParent)
        local badgeScale = uiScale and uiScale > 0 and plateScale and plateScale > 0 and plateScale / uiScale or 1
        local plateAlpha = ReadAppearanceValue(plate.GetEffectiveAlpha, plate) or 1
        local uiAlpha = ReadAppearanceValue(UIParent.GetEffectiveAlpha, UIParent) or 1
        local badgeAlpha = uiAlpha > 0 and math.min(1, alpha * plateAlpha / uiAlpha) or 0
        local badgesVisible = badgeAlpha > 0.01 and ReadAppearanceValue(plate.IsVisible, plate) ~= false
        local badgeSize = KnownPlayersSettings.chatBadgeSize or ns.ChatBadgeSizeRange.default
        local size, now = 13 * scale * textScale * badgeSize / 100, time()
        for i = 1, labels.chatCount do
            local button = labels.chatButtons[i]
            local shown = badgesVisible and button.anchored
            if button.badgeScale ~= badgeScale then
                button:SetScale(badgeScale)
                button.badgeScale = badgeScale
            end
            if button.chatSize ~= size then
                button:SetSize(size, size)
                button.chatSize = size
            end
            if button:GetAlpha() ~= badgeAlpha then button:SetAlpha(badgeAlpha) end
            local inputMode = shown and button.expires and button.expires > now
                and KnownPlayersSettings.chatBadgeMessageMode or "off"
            if button.inputMode ~= inputMode then
                button:SetMouseClickEnabled(inputMode == "click")
                button:SetMouseMotionEnabled(inputMode == "hover")
                button.inputMode = inputMode
            end
            button:SetShown(shown)
        end
    end
    UpdateChatBubbles(plate, labels, true)
    UpdateInteractionIcon(plate, labels, true, scale, alpha)
end

local function GetNameSubtitle(unit, isNPC)
    if isNPC then
        if KnownPlayersSettings.showNPCTitle then return ns.GetNPCTitle(unit) end
    elseif KnownPlayersSettings.showGuildInNamesOnly then
        return ns.SafeString(ReadAppearanceValue(GetGuildInfo, unit))
    end
end

local function GetNativeHealthBar(frame)
    local container = frame.HealthBarsContainer
    return container and container.healthBar or frame.healthBar or frame.HealthBar or container
end

local function ShowNameOnly(plate, frame, unit, keepHealthBar, kind, mode, displayColor, fadeOnCombatEnd, chat)
    if not frame.name then return false end
    local isNPC, isMinion, isHostile = kind == "npc", kind == "minion", kind == "hostile"
    local firstName, subtitle
    if isNPC or (kind == "player" and KnownPlayersSettings.knownOnlyNameplates) then
        firstName = isNPC and KnownPlayersSettings.npcNameDisplayMode == "first"
            or not isNPC and KnownPlayersSettings.nameDisplayMode == "first"
        subtitle = GetNameSubtitle(unit, isNPC)
    end
    if keepHealthBar and not isHostile and not firstName and not subtitle and not chat then return false end

    -- Blizzard's original label can contain more of the character's
    -- display name than UnitName() on Forever. Read it before fading the frame.
    local name
    if type(frame.name.GetText) == "function" then
        local ok, text = pcall(frame.name.GetText, frame.name)
        if ok then name = ns.SafeString(text) end
    end
    if not name then
        local ok, unitName = pcall(UnitName, unit)
        if ok then name = ns.SafeString(unitName) end
    end
    if not name then return false end
    if firstName then name = name:match("^(%S+)") or name end
    if not keepHealthBar then
        if fadeOnCombatEnd and mode == "combat" and not combatFades[frame] then StartCombatFade(frame) end
        if not (mode == "combat" and combatFades[frame]) and not MakeTransparent(frame, mode == "never") then
            return false
        end
    else
        RestoreFrame(frame, mode == "combat")
    end
    if keepHealthBar or combatFades[frame] then
        if not SuppressNativeName(frame) then
            RestoreFrame(frame, true)
            return false
        end
    else
        RestoreNativeNameAlpha(frame)
    end
    -- The UnitFrame can move between outer plates. Keep the text outside the
    -- faded UnitFrame and allocate it once per outer plate.
    local labels = nameLabels[plate]
    if not labels then
        labels = {name = CreateNameLabel(plate, "GameFontNormal")}
        nameLabels[plate] = labels
    end
    local plateManager = C_NamePlateManager
    local behindCamera = ReadAppearanceValue(plateManager and plateManager.IsNamePlateUnitBehindCamera, unit)
    if behindCamera ~= nil or labels.unit ~= unit or labels.frame ~= frame then
        labels.behindCamera = behindCamera == true
    end
    labels.unit, labels.frame = unit, frame
    activeNameLabels[plate] = labels
    local label = labels.name
    MirrorNativeNameFont(label, frame.name)
    label:SetText(name)
    if (isNPC or isMinion or isHostile or kind == "enemy") and not displayColor and type(frame.name.GetTextColor) == "function" then
        local ok, r, g, b = pcall(frame.name.GetTextColor, frame.name)
        if ok and ns.IsAccessibleValue(r) and ns.IsAccessibleValue(g) and ns.IsAccessibleValue(b)
            and type(r) == "number" and type(g) == "number" and type(b) == "number" then displayColor = {r, g, b} end
    end
    displayColor = displayColor or {1, 1, 1}
    label:SetTextColor(displayColor[1], displayColor[2], displayColor[3], 1)
    local subtitleLabel = labels.subtitle
    labels.hasSubtitle = subtitle ~= nil
    label:ClearAllPoints()
    labels.npcNameDrop = isNPC and not keepHealthBar and GetNPCNameDrop(frame) or nil
    if isHostile then
        -- The native level badge spans both edges of this row. Use that
        -- row for the name and leave the bar below it and its art attached.
        local bar = GetNativeHealthBar(frame)
        local level = frame.LevelFrame
        local inset = not IsProtected(level) and ReadAppearanceValue(level.IsShown, level) == true and 15 or 3
        if IsProtected(bar) or not pcall(label.SetPoint, label, "LEFT", bar, "LEFT", 3, 0)
            or not pcall(label.SetPoint, label, "RIGHT", bar, "RIGHT", -inset, 0) then return false end
    elseif not (subtitle and keepHealthBar) then
        local fade = combatFades[frame]
        local drop = labels.npcNameDrop or 0
        if fade then drop = drop * fade.elapsed / COMBAT_FADE_SECONDS end
        label:SetPoint("CENTER", frame.name, "CENTER", 0, -drop)
    end
    if subtitle then
        if not subtitleLabel then
            subtitleLabel = CreateNameLabel(plate, "GameFontNormalSmall")
            labels.subtitle = subtitleLabel
        end
        -- Titles and guild lines inherit the current native name font
        -- at a slightly smaller relative size; no independent fixed font size.
        MirrorNativeNameFont(subtitleLabel, frame.name, 0.85)
        -- Keep the name and subtitle together, above the health bar.
        -- Anchoring the text (rather than moving the protected health bar) also
        -- preserves Blizzard's normal nameplate hit area.
        subtitleLabel:ClearAllPoints()
        if keepHealthBar then
            local healthBar = frame.healthBar or frame.HealthBar
            if healthBar and not IsProtected(healthBar)
                and type(healthBar.IsShown) == "function" and healthBar:IsShown() then
                subtitleLabel:SetPoint("BOTTOM", healthBar, "TOP", 0, 2)
            else
                -- Fallback if this client's bar isn't exposed on UnitFrame.
                subtitleLabel:SetPoint("BOTTOM", frame.name, "BOTTOM", 0, 2)
            end
            label:SetPoint("BOTTOM", subtitleLabel, "TOP", 0, 2)
        else
            subtitleLabel:SetPoint("TOP", label, "BOTTOM", 0, -2)
        end
        subtitleLabel:SetText("<" .. subtitle .. ">")
        subtitleLabel:SetTextColor(displayColor[1], displayColor[2], displayColor[3], 1)
    end
    labels.replacesNativeName = keepHealthBar
    labels.isNPC = isNPC
    labels.isMinion = isMinion
    labels.healthBarMode = mode
    labels.interactionIconReady = nil
    SetChatBadges(plate, labels, chat)
    UpdateNameLabelAppearance(plate, labels)
    return true
end

-- Recolor Blizzard's visible character name as well as our names-only label.
-- Preserve the original font color so disabling KnownPlayers restores it.
local function RestoreNameColor(frame)
    if IsProtected(frame) or IsCombatRestricted(frame) or not frame.name then return end
    local saved = originalNameColors[frame.name]
    if saved and pcall(frame.name.SetTextColor, frame.name, saved[1], saved[2], saved[3], saved[4]) then
        originalNameColors[frame.name] = nil
    end
    local vertex = originalVertexColors[frame.name]
    if vertex and pcall(frame.name.SetVertexColor, frame.name, vertex[1], vertex[2], vertex[3], vertex[4]) then
        originalVertexColors[frame.name] = nil
    end
end

local function SetNameColor(frame, color)
    if not frame or not frame.name or type(frame.name.SetTextColor) ~= "function" then return end
    local label = frame.name
    if not originalNameColors[label] and type(label.GetTextColor) == "function" then
        local ok, r, g, b, a = pcall(label.GetTextColor, label)
        if ok and ns.IsAccessibleValue(r) and ns.IsAccessibleValue(g) and ns.IsAccessibleValue(b)
            and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            originalNameColors[label] = {r, g, b, ns.IsAccessibleValue(a) and type(a) == "number" and a or 1}
        end
    end
    if not originalVertexColors[label] and type(label.GetVertexColor) == "function" then
        local ok, r, g, b, a = pcall(label.GetVertexColor, label)
        if ok and ns.IsAccessibleValue(r) and ns.IsAccessibleValue(g) and ns.IsAccessibleValue(b)
            and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            originalVertexColors[label] = {r, g, b, ns.IsAccessibleValue(a) and type(a) == "number" and a or 1}
        end
    end
    pcall(label.SetTextColor, label, color[1], color[2], color[3], 1)
    -- Blizzard may override vertex color on hover, independently of text color.
    if type(label.SetVertexColor) == "function" then
        pcall(label.SetVertexColor, label, color[1], color[2], color[3], 1)
    end
end

local function SetHostileRegionVisibility(frame, key, region, shown)
    if IsProtected(frame) or IsCombatRestricted(frame) then return end
    local regions = hostileRegions[frame]
    local previous = regions and regions[key]
    if previous and (shown == nil or previous.region ~= region) then
        local oldRegion = previous.region
        if IsProtected(oldRegion) or IsCombatRestricted(oldRegion) then return end
        local current = ReadAppearanceValue(oldRegion.IsShown, oldRegion)
        if type(current) ~= "boolean" then return end
        if current == previous.applied and not pcall(oldRegion.SetShown, oldRegion, previous.original) then return end
        regions[key], previous = nil, nil
        if not next(regions) then hostileRegions[frame] = nil end
    end
    if shown == nil or IsProtected(region) or IsCombatRestricted(region) then return end
    local current = ReadAppearanceValue(region.IsShown, region)
    if type(current) ~= "boolean" or current == shown or not pcall(region.SetShown, region, shown) then return end
    regions = regions or {}
    local original = current
    if previous and current == previous.applied then original = previous.original end
    regions[key] = {region = region, original = original, applied = shown}
    hostileRegions[frame] = regions
end

local function RestoreHostileRegions(frame)
    if not hostileRegions[frame] then return end
    SetHostileRegionVisibility(frame, "name")
    SetHostileRegionVisibility(frame, "health")
end

local function ReadIconAnchor(icon)
    if ReadAppearanceValue(icon.GetNumPoints, icon) ~= 1 or type(icon.GetPoint) ~= "function" then return end
    local ok, point, relative, relativePoint, x, y = pcall(icon.GetPoint, icon, 1)
    if ok and ns.IsAccessibleValue(relative) and ns.SafeString(point) and ns.SafeString(relativePoint)
        and ns.IsAccessibleValue(x) and ns.IsAccessibleValue(y) and type(x) == "number" and type(y) == "number" then
        return {point = point, relative = relative, relativePoint = relativePoint, x = x, y = y,
            parent = ReadAppearanceValue(icon.GetParent, icon)}
    end
end

local function MatchesIconAnchor(anchor, saved)
    return anchor and saved and anchor.point == saved.point and anchor.relative == saved.relative
        and anchor.relativePoint == saved.relativePoint and anchor.x == saved.x and anchor.y == saved.y
        and anchor.parent == saved.parent
end

local function RestoreHostileObjective(frame)
    local saved = hostileObjectiveAnchors[frame]
    if not saved or IsProtected(saved.icon) or IsCombatRestricted(saved.icon) then return end
    local icon, original = saved.icon, saved.original
    if MatchesIconAnchor(ReadIconAnchor(icon), saved.applied) then
        if not pcall(icon.SetPoint, icon, original.point, original.relative, original.relativePoint, original.x, original.y) then
            return
        end
    end
    hostileObjectiveAnchors[frame] = nil
end

local function AlignHostileObjective(plate, frame, bar)
    local saved = hostileObjectiveAnchors[frame]
    if saved then
        if not IsProtected(saved.icon) and ReadAppearanceValue(saved.icon.IsShown, saved.icon) == true
            and saved.applied.relative == bar and MatchesIconAnchor(ReadIconAnchor(saved.icon), saved.applied) then return end
        RestoreHostileObjective(frame)
        if hostileObjectiveAnchors[frame] then return end
    end
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if ns.ReadAccessibleFirstResult(isLoaded, "Questie") ~= true or type(plate.GetChildren) ~= "function" then return end
    local children = {pcall(plate.GetChildren, plate)}
    if not children[1] then return end
    -- Questie uses an unnamed child of the outer plate with an Icon texture
    -- and lastIcon. Its separate target portrait icon lives on the target frame.
    for index = 2, #children do
        local child = children[index]
        if ns.IsAccessibleValue(child) and not IsProtected(child) and not IsCombatRestricted(child) and child.Icon
            and ns.IsAccessibleValue(child.lastIcon) and (type(child.lastIcon) == "number" or ns.SafeString(child.lastIcon))
            and ReadAppearanceValue(child.IsShown, child) == true then
            local anchor = ReadIconAnchor(child)
            if anchor and anchor.point == "LEFT" and anchor.relativePoint == "LEFT"
                and anchor.parent == plate and (not anchor.relative or anchor.relative == plate) then
                local y = 0
                if pcall(child.SetPoint, child, "LEFT", bar, "LEFT", anchor.x, y) then
                    local applied = ReadIconAnchor(child) or {
                        point = "LEFT", relative = bar, relativePoint = "LEFT", x = anchor.x, y = y, parent = plate,
                    }
                    hostileObjectiveAnchors[frame] = {icon = child, original = anchor, applied = applied}
                end
                return
            end
        end
    end
end

local function StyleHostileCreature(plate, frame, unit)
    local settings = KnownPlayersSettings
    local showName, showBar
    local nameMode, healthMode = settings.hostileCreatureNameMode, settings.hostileCreatureHealthBarMode
    if nameMode == "show" or nameMode == "hide" then showName = nameMode == "show" end
    if ns.IsHealthBarMode(healthMode) then showBar = HealthBarVisible(healthMode) end
    SetHostileRegionVisibility(frame, "name", frame.name, showName)
    -- The cast bar is a sibling of the health bars on native plates.
    local health = frame.HealthBarsContainer or frame.healthBar or frame.HealthBar
    SetHostileRegionVisibility(frame, "health", health, showBar)
    local color = settings.hostileCreatureColorMode == "custom" and settings.hostileCreatureNameColor
    if color then SetNameColor(frame, color) else RestoreNameColor(frame) end
    local name = frame.name
    if showBar == false and not IsProtected(health) and ReadAppearanceValue(health.IsShown, health) == false
        and not IsProtected(name) and ReadAppearanceValue(name.IsShown, name) == true
        and ShowNameOnly(plate, frame, unit, true, "hostile", healthMode, color) then
        AlignHostileObjective(plate, frame, GetNativeHealthBar(frame))
    else
        HideNameLabels(plate, frame)
        RestoreHostileObjective(frame)
    end
end

local function EnemyPlayerColor(unit)
    local guid = ns.SafePlayerGUID(ns.SafeUnitGUID(unit))
    local category = guid and ns.GetNameplateCategory(nil, guid, true)
    return category and ns.GetNameplateCategoryColor(category)
end

local CHAT_BADGES = {
    {category = "generalChat", texture = "Interface\\Icons\\INV_Letter_15"},
    {category = "tradeChat", texture = "Interface\\Icons\\INV_Misc_Coin_01"},
    {category = "yell", texture = "Interface\\Icons\\Ability_Warrior_BattleShout"},
}

local function PlayerNameplateStyle(unit, chatOnly)
    if not ns.GetNameplateCategory then return nil end
    local trackChat = KnownPlayersSettings.showChatBadges and (KnownPlayersSettings.trackGeneralChat
        or KnownPlayersSettings.trackTradeChat or KnownPlayersSettings.trackYells)
    if chatOnly and not trackChat then return end
    local key = ns.PlayerKeyFromUnit(unit)
    if not key then return nil end
    local guid = ns.SafePlayerGUID(ns.SafeUnitGUID(unit))
    local chat
    if guid and trackChat and ns.FindDirectRecord then
        local record = ns.FindDirectRecord(key, guid)
        for _, badge in ipairs(CHAT_BADGES) do
            if ns.PlayerHasCategory(record, badge.category) and ns.CategoryTrackingEnabled(badge.category) then
                local _, expires
                if ns.GetRecentChatMessage then _, expires = ns.GetRecentChatMessage(guid, badge.category) end
                chat = chat or {guid = guid, expires = {}}
                chat[#chat + 1] = badge
                chat.expires[badge.category] = expires
            end
        end
    end
    if chatOnly and not chat then return end
    local category = ns.GetNameplateCategory(key, guid)
    return category and ns.GetNameplateCategoryColor(category), chat
end

local function RestoreAllNameColors()
    for label, color in pairs(originalNameColors) do
        if label and type(label.SetTextColor) == "function" then
            pcall(label.SetTextColor, label, color[1], color[2], color[3], color[4])
        end
        originalNameColors[label] = nil
    end
    for label, color in pairs(originalVertexColors) do
        if label and type(label.SetVertexColor) == "function" then
            pcall(label.SetVertexColor, label, color[1], color[2], color[3], color[4])
        end
        originalVertexColors[label] = nil
    end
end

-- Reapply styling after Blizzard redraws the native name.
local function ReapplyNormalNameColor(frame, unit)
    if not KnownPlayersSettings or not unit or IsProtected(frame) or IsCombatRestricted(frame)
        or not UnitExists(unit) then return end
    local player = ReadAppearanceValue(UnitIsPlayer, unit) == true
    local binding = plateUnits[unit]
    local plate = binding and binding.plate
    local labels = plate and activeNameLabels[plate]
    if binding and binding.frame == frame and not IsProtected(plate)
        and plate.UnitFrame == frame and ns.SafeString(plate.unitToken) == unit then
        if binding.hostileCreature then
            StyleHostileCreature(plate, frame, unit)
            return
        end
        if binding.hideSummonName or (labels and labels.frame == frame and labels.replacesNativeName) then
            SuppressNativeName(frame)
        end
    end
    if player and ns.IsHostileUnit(unit) then
        local color = EnemyPlayerColor(unit)
        if color then SetNameColor(frame, color) end
        return
    end
    if KnownPlayersSettings.knownOnlyNameplates and player and PlayerHealthBarVisible()
        and ns.CompareUnits(unit, "player") == false then
        local color = PlayerNameplateStyle(unit)
        if color then SetNameColor(frame, color) end
    end
end

local function GetPlateList()
    if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
        return C_NamePlate.GetNamePlates() or {}
    end
    return {}
end

local function PositionClickProxy(proxy, plate, original, clickable)
    proxy:ClearAllPoints()
    if clickable then
        for _, point in ipairs(original) do
            proxy:SetPoint(point.point, point.relativeTo, point.relativePoint, point.offsetX, point.offsetY)
        end
    else
        proxy:SetPoint("TOPLEFT", plate, "TOPLEFT", -1, 1)
        proxy:SetPoint("BOTTOMRIGHT", plate, "TOPLEFT", -1, 1)
    end
end

local function UsesClickProxy(points, proxy)
    local first = points[1]
    return ns.IsAccessibleValue(first) and type(first) == "table"
        and ns.IsAccessibleValue(first.relativeTo) and first.relativeTo == proxy
end

local function RestorePlateClicks(plate, state)
    if not state or not state.original or IsProtected(plate) then return end
    local points = ReadAppearanceValue(plate.GetHitTestPoints, plate)
    if type(points) ~= "table" then return end
    if not UsesClickProxy(points, state.proxy) then
        state.original, state.unit = nil, nil
    elseif ReadAppearanceValue(plate.CanChangeHitTestPoints, plate) == true
        and pcall(plate.SetHitTestPoints, plate, state.original) then
        state.original, state.unit = nil, nil
    elseif not state.clickable and pcall(PositionClickProxy, state.proxy, plate, state.original, true) then
        state.clickable = true
    end
end

local function NameplateClickGroup(unit)
    if ReadAppearanceValue(UnitExists, unit) ~= true then return end
    local friendly = ReadAppearanceValue(UnitIsFriend, "player", unit)
    -- The native enemy plate style also covers neutral units.
    if friendly == false then return "enemy" end
    if friendly ~= true then return end
    local player = ReadAppearanceValue(UnitIsPlayer, unit)
    if player == false then return "friendlyNPC" end
    if player == true and ns.CompareUnits(unit, "player") == false then return "friendlyPlayer" end
end

local function ApplyPlateClicks(plate, unit, clickableByGroup)
    local state = clickProxies[plate]
    local clickable = clickableByGroup[NameplateClickGroup(unit)]
    if clickable == nil then
        RestorePlateClicks(plate, state)
        return
    end

    local points = ReadAppearanceValue(plate.GetHitTestPoints, plate)
    if type(points) ~= "table" or #points == 0 then return end
    if state and state.original and UsesClickProxy(points, state.proxy) then
        state.unit = unit
        if state.clickable ~= clickable and pcall(PositionClickProxy, state.proxy, plate, state.original, clickable) then
            state.clickable = clickable
        end
        return
    end
    if ReadAppearanceValue(plate.CanChangeHitTestPoints, plate) ~= true then return end

    -- Bind the native click area when WoW allows it. Combat changes then only
    -- move our anchor frame, while the original points keep their visual offsets.
    if not state then
        local ok, proxy = pcall(CreateFrame, "Frame", nil, plate)
        if not ok then return end
        state = {proxy = proxy}
        clickProxies[plate] = state
    end
    if pcall(PositionClickProxy, state.proxy, plate, points, clickable)
        and pcall(plate.SetAllHitTestPoints, plate, state.proxy) then
        state.original, state.clickable, state.unit = points, clickable, unit
    end
end

local friendlyClickGroups = {"friendlyPlayer", "friendlyNPC"}

local function RefreshPlateClicks(platesByUnit, inCombat)
    local clickInCombat = clickCombat
    if clickInCombat == nil then clickInCombat = inCombat end
    local clickableByGroup = {}
    if not ns.UseGlobalFriendlyClickThrough() then
        for _, group in ipairs(friendlyClickGroups) do
            local clickable = ns.NameplatesClickable(group, clickInCombat)
            if not clickable or not ns.NameplatesClickable(group, not clickInCombat) then
                clickableByGroup[group] = clickable
            end
        end
    end
    local enemyClicks = ns.NameplatesClickable("enemy", clickInCombat)
    if enemyClicks ~= ns.NameplatesClickable("enemy", not clickInCombat) then
        clickableByGroup.enemy = enemyClicks
    end
    local usesPerPlateClicks = next(clickableByGroup) ~= nil
    for unit, plate in pairs(platesByUnit) do
        if usesPerPlateClicks or clickProxies[plate] then ApplyPlateClicks(plate, unit, clickableByGroup) end
    end
end

local function IsNPCUnit(unit)
    return unit and ReadAppearanceValue(UnitExists, unit) == true
        and ns.GetNPCFromUnit and ns.GetNPCFromUnit(unit) ~= nil
end

local function CanRefreshSelectedPlate()
    if ReadAppearanceValue(UnitExists, "target") ~= true then return false end
    if ReadAppearanceValue(UnitIsPlayer, "target") == true then
        local settings = KnownPlayersSettings
        return settings and (settings.knownOnlyNameplates or ns.IsHostileUnit("target")
            or (settings.showChatBadges and settings.chatBadgeMessageMode == "target"))
            and ns.CompareUnits("target", "player") == false
    end
    return IsNPCUnit("target")
end

local function GetSelectedPlate()
    local plate = ReadAppearanceValue(C_NamePlate and C_NamePlate.GetNamePlateForUnit, "target")
    local unit = not IsProtected(plate) and ns.SafeString(plate.unitToken)
    if unit and ns.CompareUnits(unit, "target") == true then return plate, unit end
end

local function GetUnlistedSelectedPlate(platesByUnit)
    -- Restoring an outer frame can leave it outside both client lookups.
    for plate, binding in pairs(unlistedOuterPlates) do
        local unit = not IsProtected(plate) and ns.SafeString(plate.unitToken)
        if unit == binding.unit and not platesByUnit[unit] and plate.UnitFrame == binding.frame
            and ReadAppearanceValue(plate.IsShown, plate) == true and ns.CompareUnits(unit, "target") == true then
            return plate, unit
        end
    end
end

local function AddSelectedPlate(platesByUnit)
    if not CanRefreshSelectedPlate() then return end
    local plate, unit = GetSelectedPlate()
    if not plate then plate, unit = GetUnlistedSelectedPlate(platesByUnit) end
    if unit and not platesByUnit[unit] then
        platesByUnit[unit] = plate
        return plate
    end
end

local function IsRecognized(unit)
    -- Leave the plate visible when the game can't identify the player.
    local key = ns.PlayerKeyFromUnit(unit)
    if not key then return true end
    local guid = ns.SafePlayerGUID(ns.SafeUnitGUID(unit))
    return ns.IsKnownOrAssociated(key, guid)
end

local function RestoreOuterPlate(plate)
    if IsProtected(plate) or IsCombatRestricted(plate) then return end
    if ReadAppearanceValue(plate.IsShown, plate) ~= true then pcall(plate.Show, plate) end
    if ReadAppearanceValue(plate.IsShown, plate) == true then hiddenOuterPlates[plate] = nil end
end

local function HideOuterPlate(plate, unit, frame)
    local unlisted = unlistedOuterPlates[plate]
    if unlisted and unlisted.unit == unit and unlisted.frame == frame then return end
    if ReadAppearanceValue(plate.IsShown, plate) ~= true
        or type(plate.Hide) ~= "function" or type(plate.Show) ~= "function" then
        return
    end
    pcall(plate.Hide, plate)
    if ReadAppearanceValue(plate.IsShown, plate) == false then
        hiddenOuterPlates[plate] = {unit = unit, frame = frame}
        unlistedOuterPlates[plate] = nil
    end
end

local function UpdateHiddenOuterPlates(platesByUnit)
    for plate, binding in pairs(hiddenOuterPlates) do
        local unit = not IsProtected(plate) and ns.SafeString(plate.unitToken)
        if unit and UnitExists(unit) then
            if platesByUnit[unit] == plate then
                if binding.released or unit ~= binding.unit or plate.UnitFrame ~= binding.frame
                    or IsProtected(plate.UnitFrame) then
                    RestoreOuterPlate(plate)
                end
            elseif unit == binding.unit and not binding.released and not platesByUnit[unit] then
                -- Leave only this binding visible if hiding it removed it from enumeration.
                if ReadAppearanceValue(plate.IsShown, plate) == false then unlistedOuterPlates[plate] = binding end
                RestoreOuterPlate(plate)
            end
        end
    end
end

local function IsRecognizedMinion(unit)
    if type(UnitOwnerGUID) ~= "function" then return true end
    local ok, guid = pcall(UnitOwnerGUID, unit)
    local owner = ok and ns.SafePlayerGUID(guid)
    if not owner or owner == ns.SafeUnitGUID("player") then return true end
    if ns.IsKnownOrAssociated(nil, owner) then return true end

    -- The owner may only be saved by name.
    if type(UnitNameFromGUID) ~= "function" then return false end
    local found, name, surname = pcall(UnitNameFromGUID, owner)
    local key = found and ns.PlayerKeyFromName(name, surname)
    return key and ns.IsKnownOrAssociated(key, owner) or false
end

local function IsNonAttackableNPC(unit)
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    return ok and ns.IsAccessibleValue(attackable) and attackable == false
end

local function RestorePlateAppearance(plate, frame)
    RestoreHostileRegions(frame)
    RestoreHostileObjective(frame)
    HideNameLabels(plate, frame)
    RestoreFrame(frame, true)
    RestoreNameColor(frame)
end

local function ReleasePlate(unit, binding)
    -- A recycled frame can carry our zero alpha into the next unit's binding.
    RestorePlateAppearance(binding.plate, binding.frame)
    plateUnits[unit] = nil
end

function ns.RefreshKnownNameplates(fadeOnCombatEnd, addedUnit)
    if not KnownPlayersSettings then return end
    local knownOnly = KnownPlayersSettings.knownOnlyNameplates
    local playerMode, npcMode = PlayerHealthBarMode(), NPCHealthBarMode()
    local minionMode = KnownPlayersSettings.minionHealthBarMode or "default"
    local totemMode = KnownPlayersSettings.totemHealthBarMode or "default"
    local showMinionName = KnownPlayersSettings.showMinionName ~= false
    local showTotemName = KnownPlayersSettings.showTotemName ~= false
    local settings = KnownPlayersSettings
    local customHostileAppearance = settings.hostileCreatureNameMode ~= "default"
        or settings.hostileCreatureHealthBarMode ~= "default" or settings.hostileCreatureColorMode == "custom"
    local namesOnly, npcShowBar = not HealthBarVisible(playerMode), HealthBarVisible(npcMode)
    local platesByUnit = {}
    for _, plate in ipairs(GetPlateList()) do
        local unit = not IsProtected(plate) and ns.SafeString(plate.unitToken)
        if unit then platesByUnit[unit] = plate end
    end
    if addedUnit and not platesByUnit[addedUnit] then
        local plate = ReadAppearanceValue(C_NamePlate and C_NamePlate.GetNamePlateForUnit, addedUnit)
        if not IsProtected(plate) then platesByUnit[addedUnit] = plate end
    end
    local inCombat = InCombatLockdown and InCombatLockdown()
    UpdateHiddenOuterPlates(platesByUnit)
    local selectedOnlyPlate = AddSelectedPlate(platesByUnit)
    RefreshPlateClicks(platesByUnit, inCombat)
    -- Clear stale bindings before rendering any newly assigned pooled frame.
    -- This also catches plates that disappear between the add/remove events.
    for unit, binding in pairs(plateUnits) do
        if platesByUnit[unit] ~= binding.plate or binding.plate.UnitFrame ~= binding.frame
            or not UnitExists(unit) then
            ReleasePlate(unit, binding)
        end
    end

    if inCombat and knownOnly and playerMode == "always" and npcMode == "always"
        and (minionMode == "always" or minionMode == "default")
        and (totemMode == "always" or totemMode == "default")
        and showMinionName and showTotemName
        and not customHostileAppearance and not settings.trackEnemyPlayers and not settings.trackRivals
        and not next(plateUnits) and not next(activeNameLabels) and not next(hiddenOuterPlates) then return end
    local showFriendlyMinions = knownOnly and ns.GetFriendlyMinionVisibility()
    local showFriendlyTotems = knownOnly and ns.GetFriendlyMinionVisibility(true)
    for unit, plate in pairs(platesByUnit) do
        local frame = plate.UnitFrame
        local accessible = not IsProtected(frame) and not IsCombatRestricted(frame)
        local exists = accessible and UnitExists(unit)
        local player = exists and ReadAppearanceValue(UnitIsPlayer, unit) == true
        local minion = exists and not player and ns.IsPlayerMinion(unit)
        local otherPlayer = player and ns.CompareUnits(unit, "player") == false
        local hostilePlayer = otherPlayer and ns.IsHostileUnit(unit)
        local npcID = exists and not player and not minion and ns.GetNPCFromUnit and ns.GetNPCFromUnit(unit)
        local hostileCreature
        if npcID and ReadAppearanceValue(UnitPlayerControlled, unit) ~= true then
            local reaction = ReadAppearanceValue(UnitReaction, unit, "player")
            if type(reaction) == "number" then
                hostileCreature = reaction > 0 and reaction < 4
            else
                hostileCreature = ns.IsHostileUnit(unit)
            end
        end
        if not hostileCreature then
            RestoreHostileRegions(frame)
            RestoreHostileObjective(frame)
        end
        local summonMode, hideSummonName
        if minion then
            local totem = ns.IsPlayerTotem(unit)
            -- When WoW withholds the creature type, don't apply a rule specific to the other type.
            if totem == nil then
                summonMode = minionMode == totemMode and minionMode or "always"
            else
                summonMode = totem and totemMode or minionMode
            end
            hideSummonName = (totem == true and not showTotemName)
                or (totem == false and not showMinionName) or (not showTotemName and not showMinionName)
            if summonMode == "default" then
                local shown = totem == true and showFriendlyTotems
                    or totem == false and showFriendlyMinions
                    or totem == nil and (showFriendlyMinions or showFriendlyTotems)
                summonMode = shown and ReadAppearanceValue(UnitIsFriend, "player", unit) == true
                    and playerMode or "always"
            end
        end
        local showSummonBar = summonMode and HealthBarVisible(summonMode)
        local binding = plateUnits[unit]
        local labels = activeNameLabels[plate]
        local restoreSummonAppearance = minion and binding and (binding.hideSummonName or changedFrames[frame]
            or (labels and labels.isMinion and labels.frame == frame))
        local allowCombat = exists and (hostilePlayer or hostileCreature or player and playerMode ~= "always"
            or summonMode and summonMode ~= "always" or hideSummonName or restoreSummonAppearance
            or not player and not minion and npcMode ~= "always")
        local canStyle = not inCombat or allowCombat
        local color, chatBadges
        if not knownOnly and otherPlayer and not hostilePlayer and (canStyle or labels) then
            color, chatBadges = PlayerNameplateStyle(unit, true)
        end
        if not knownOnly and ((player and not hostilePlayer and not chatBadges)
            or (summonMode == "always" and not hideSummonName)) then
            if hiddenOuterPlates[plate] then RestoreOuterPlate(plate) end
            RestorePlateAppearance(plate, frame)
            plateUnits[unit] = nil
        elseif exists and (canStyle or hiddenOuterPlates[plate]) then
            if not binding then
                binding = {plate = plate, frame = frame}
                plateUnits[unit] = binding
            end
            binding.hideSummonName = hideSummonName
            local filteredPlayer = otherPlayer and knownOnly and not hostilePlayer and not IsRecognized(unit)
            local filteredMinion = minion and knownOnly and not IsRecognizedMinion(unit)
            local category, classified, override
            if npcID then
                category, classified = ns.GetNPCNameplateCategory(npcID)
                override = ns.GetNPCVisibilityOverride and ns.GetNPCVisibilityOverride(npcID) or "auto"
            end
            local filteredNPC = npcID and (override == "hide"
                or (override ~= "show" and classified and not category and IsNonAttackableNPC(unit)))
            local filtered = filteredPlayer or filteredMinion or filteredNPC
            local hideSummonPlate = hideSummonName and not showSummonBar
            -- A target lookup alone cannot reliably track a hidden plate after deselection.
            local hideOuter = (filtered or hideSummonPlate) and plate ~= selectedOnlyPlate
            if not hideOuter and hiddenOuterPlates[plate] then RestoreOuterPlate(plate) end
            binding.hostileCreature = hostileCreature and not filtered

            if filtered then
                RestorePlateAppearance(plate, frame)
                if hideOuter and not inCombat then HideOuterPlate(plate, unit, frame) end
            elseif canStyle and hostilePlayer then
                RestoreFrame(frame, true)
                local enemyColor = EnemyPlayerColor(unit)
                if enemyColor then SetNameColor(frame, enemyColor) else RestoreNameColor(frame) end
                local _, enemyChat
                if settings.chatBadgeMessageMode == "target" and ns.CompareUnits(unit, "target") == true then
                    _, enemyChat = PlayerNameplateStyle(unit, true)
                end
                if not enemyChat or not ShowNameOnly(plate, frame, unit, true, "enemy", "always", enemyColor, nil, enemyChat) then
                    HideNameLabels(plate, frame)
                end
            elseif canStyle and hostileCreature then
                RestoreFrame(frame, true)
                StyleHostileCreature(plate, frame, unit)
            elseif canStyle and otherPlayer then
                if knownOnly then color, chatBadges = PlayerNameplateStyle(unit) end
                if knownOnly and namesOnly then
                    RestoreNameColor(frame)
                    if not ShowNameOnly(plate, frame, unit, false, "player", playerMode, color, fadeOnCombatEnd, chatBadges) then
                        -- Fail open if the name cannot be displayed.
                        HideNameLabels(plate, frame)
                        RestoreFrame(frame, allowCombat)
                    end
                else
                    -- Keep the normal health bar, but render the same custom
                    -- character/guild labels used by Names Only mode.
                    RestoreFrame(frame, allowCombat)
                    if color and knownOnly then SetNameColor(frame, color)
                    else RestoreNameColor(frame) end
                    -- Preserve Blizzard's actual font/scale/placement when
                    -- no replacement name, guild line, or badge is requested.
                    if not ShowNameOnly(plate, frame, unit, true, "player", playerMode, color, nil, chatBadges) then
                        HideNameLabels(plate, frame)
                    end
                end
            elseif canStyle and minion then
                RestoreNameColor(frame)
                if hideSummonName then
                    HideNameLabels(plate, frame, true)
                    SuppressNativeName(frame)
                    if showSummonBar then
                        RestoreFrame(frame, allowCombat)
                    else
                        if hideOuter and not inCombat then HideOuterPlate(plate, unit, frame) end
                        MakeTransparent(frame, true)
                    end
                elseif not (not showSummonBar
                    and ShowNameOnly(plate, frame, unit, false, "minion", summonMode, nil, fadeOnCombatEnd)) then
                    HideNameLabels(plate, frame)
                    RestoreFrame(frame, allowCombat)
                end
            elseif canStyle and not player then
                RestoreNameColor(frame)
                if npcID and (category or override == "show") then
                    local color = category and ns.GetNPCNameplateCategoryColor(category)
                    if not ShowNameOnly(plate, frame, unit, npcShowBar, "npc", npcMode, color, fadeOnCombatEnd) then
                        -- Standard text uses Blizzard's own label. Only name
                        -- color changes; original font and layout remain native.
                        HideNameLabels(plate, frame)
                        RestoreFrame(frame, allowCombat)
                        if color then SetNameColor(frame, color) end
                    end
                else
                    HideNameLabels(plate, frame)
                    RestoreFrame(frame, npcMode == "never")
                end
            elseif canStyle then
                HideNameLabels(plate, frame)
                RestoreFrame(frame)
                RestoreNameColor(frame) -- Unfiltered NPCs, pets, and other units.
            end
        end
    end
end

function ns.OnNameplateTargetChanged()
    targetChat = nil
    if chatBubble and chatBubble.mode == "target" then HideChatBubble(chatBubble) end
    local refreshTarget = CanRefreshSelectedPlate()
    plateRetryStep = refreshTarget and 1 or nil
    plateRetryElapsed = 0
    selectedPlateWait = refreshTarget and SELECTED_PLATE_WAIT or 0
    ns.RefreshKnownNameplates()
end

function ns.SetKnownOnlyNameplates(enabled)
    if not KnownPlayersSettings then return end
    KnownPlayersSettings.knownOnlyNameplates = enabled and true or false
    ns.SyncNativeOverheadNames()
    ns.RefreshKnownNameplates()
end

function ns.SetPlayerHealthBarMode(mode)
    if not KnownPlayersSettings or not ns.IsHealthBarMode(mode) then return end
    KnownPlayersSettings.playerHealthBarMode = mode
    KnownPlayersSettings.namesOnlyNameplates = mode == "never"
    ns.RefreshKnownNameplates()
end

function ns.SetNPCHealthBarMode(mode)
    if not KnownPlayersSettings or not ns.IsHealthBarMode(mode) then return end
    KnownPlayersSettings.npcHealthBarMode = mode
    KnownPlayersSettings.npcNamesOnlyNameplates = mode == "never"
    ns.RefreshKnownNameplates()
end

-- The client may redraw the native name after the category color is applied.
-- Hook the normal Blizzard update when it is available; leave a periodic
-- refresh as fallback for Forever-specific frame updates.
if type(hooksecurefunc) == "function" and type(CompactUnitFrame_UpdateName) == "function" then
    hooksecurefunc("CompactUnitFrame_UpdateName", function(updatedFrame)
        if not updatedFrame then return end
        local unit = updatedFrame.unit
        if not ns.SafeString(unit) or not unit:match("^nameplate") then return end
        ReapplyNormalNameColor(updatedFrame, unit)
    end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
frame:RegisterEvent("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
frame:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
frame:RegisterEvent("PLAYER_SOFT_FRIEND_CHANGED")
frame:RegisterEvent("PLAYER_SOFT_ENEMY_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("CVAR_UPDATE")
frame:SetScript("OnEvent", function(_, event, unit, isBehindCamera)
    if event == "ADDON_LOADED" then
        if unit == "QuestieDB" then
            ns.SyncNPCNameplateCVars()
            ns.RefreshKnownNameplates()
        end
        return
    end
    if event == "PLAYER_LOGOUT" then
        for plate in pairs(hiddenOuterPlates) do
            local token = not IsProtected(plate) and ns.SafeString(plate.unitToken)
            if token and UnitExists(token) then RestoreOuterPlate(plate) end
        end
        for plate, state in pairs(clickProxies) do RestorePlateClicks(plate, state) end
        ns.ShutdownNameplateCVars()
        for token, binding in pairs(plateUnits) do ReleasePlate(token, binding) end
        RestoreAll()
        RestoreAllNameColors()
        return
    end
    if event == "CVAR_UPDATE" then
        -- If the native names are turned back on in WoW's settings, keep the
        -- active filter consistent. Do not change unrelated CVars.
        ns.OnNameplateCVarUpdate(unit)
        return
    end
    if event == "PLAYER_SOFT_INTERACT_CHANGED" or event == "PLAYER_SOFT_FRIEND_CHANGED"
        or event == "PLAYER_SOFT_ENEMY_CHANGED" then
        -- The native driver also handles these events. Read its texture state
        -- on the next display update, after its event handler has run.
        for _, labels in pairs(activeNameLabels) do labels.interactionIconReady = nil end
        return
    end
    if event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        if not ns.IsAccessibleValue(isBehindCamera) or type(isBehindCamera) ~= "boolean" then return end
        unit = ns.SafeString(unit)
        local binding = plateUnits[unit]
        local plate = binding and binding.plate
        local labels = plate and activeNameLabels[plate]
        if labels then
            labels.behindCamera = isBehindCamera
            UpdateNameLabelAppearance(plate, labels)
        end
        -- The camera event can arrive before the client reattaches the plate.
        if not isBehindCamera and (IsNPCUnit(unit) or IsNPCUnit("target")) then
            plateRetryStep, plateRetryElapsed = 1, 0
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        -- Re-evaluate health-bar mode on combat transitions. Protected
        -- nameplates may require deferred updates until combat ends.
        clickCombat = event == "PLAYER_REGEN_DISABLED"
        if not clickCombat then
            ns.SyncNativeOverheadNames()
            ns.SyncNPCNameplateCVars()
            ns.SyncNameplateClicks()
        end
        ns.RefreshKnownNameplates(event == "PLAYER_REGEN_ENABLED")
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        clickCombat = nil
        ns.SyncNativeOverheadNames()
        ns.SyncNPCNameplateCVars()
        ns.SyncNameplateClicks()
    end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        -- Forever may clear the unit-to-nameplate mapping before this event.
        unit = ns.SafeString(unit)
        local binding = plateUnits[unit]
        local hidden = binding and hiddenOuterPlates[binding.plate]
        if hidden then hidden.released = true end
        for plate, unlisted in pairs(unlistedOuterPlates) do
            if unlisted.unit == unit then unlistedOuterPlates[plate] = nil end
        end
        for plate, state in pairs(clickProxies) do
            if state.unit == unit then RestorePlateClicks(plate, state) end
        end
        if binding then ReleasePlate(unit, binding) end
        return
    end
    if event == "NAME_PLATE_UNIT_ADDED" then
        ns.RefreshKnownNameplates(false, ns.SafeString(unit))
        return
    end
    ns.RefreshKnownNameplates()
end)
frame:SetScript("OnUpdate", function(_, delta)
    if not KnownPlayersSettings then return end
    for plate, labels in pairs(activeNameLabels) do UpdateNameLabelAppearance(plate, labels, delta) end
    nativeNameCheckElapsed = nativeNameCheckElapsed + delta
    if nativeNameCheckElapsed >= 5 then
        nativeNameCheckElapsed = 0
        ns.SyncNativeOverheadNames()
        ns.SyncNPCNameplateCVars()
    end
    elapsed = elapsed + delta
    local retryPlate = false
    if plateRetryStep then
        plateRetryElapsed = plateRetryElapsed + delta
        if plateRetryElapsed >= PLATE_RETRY_TIMES[plateRetryStep] then
            retryPlate = true
            local nextStep = plateRetryStep + 1
            plateRetryStep = PLATE_RETRY_TIMES[nextStep] and nextStep or nil
        end
    end
    if selectedPlateWait > 0 then
        selectedPlateWait = selectedPlateWait - delta
        -- Wait for this target's frame without scanning every other nameplate.
        local plate = GetSelectedPlate()
        local unitFrame = plate and plate.UnitFrame
        if not IsProtected(unitFrame) and not IsCombatRestricted(unitFrame) and not IsProtected(unitFrame.name)
            and ReadAppearanceValue(unitFrame.IsVisible, unitFrame) ~= false then
            selectedPlateWait = 0
            retryPlate = true
        end
    end
    if retryPlate or elapsed >= 0.75 then
        elapsed = 0
        ns.RefreshKnownNameplates()
    end
end)
