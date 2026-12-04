local _, ns = ...

local Read = ns.ReadAccessibleFirstResult

local emptyZoneLines = {{text = "No players currently shown in this zone."}}

function ns.CreateZoneRoster()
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
