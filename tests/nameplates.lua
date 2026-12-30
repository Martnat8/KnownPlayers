-- Run from the repository root with Lua 5.1.
local function Approx(actual, expected, message)
    assert(math.abs(actual - expected) < 0.001, message .. " (" .. actual .. ")")
end

local units, behind, plates = {}, {}, {}
local scripts, registered = {}, {}
local combat = false
local inaccessible = {}
function canaccessvalue(value) return value ~= inaccessible end
function InCombatLockdown() return combat end
function UnitExists(unit) return units[unit] ~= nil end
function UnitName(unit) return units[unit] and units[unit].name end
function UnitIsPlayer(unit) return units[unit].player == true end
function UnitIsUnit(first, second) return first == second end
function UnitFullName(unit)
    local name = UnitName(unit)
    if name then return name:match("^(%S+) (%S+)$") end
end
function UnitCanAttack(_, unit) return units[unit].attackable == true end
function UnitGUID(unit) return units[unit] and units[unit].guid end
function GetGuildInfo(unit) return units[unit].subtitle end
function SetUnitCursorTexture(texture, unit)
    texture.cursor = units[unit] and units[unit].cursor
    return texture.cursor ~= nil
end
C_TooltipInfo = {GetUnit = function(unit)
    return {lines = {{leftText = UnitName(unit)}, {leftText = units[unit].subtitle}}}
end}
C_NamePlate = {GetNamePlates = function() return plates end}
C_NamePlateManager = {IsNamePlateUnitBehindCamera = function(unit)
    return behind[unit] == true
end}
function CreateFrame()
    return {
        RegisterEvent = function(_, event) registered[event] = true end,
        SetScript = function(_, script, fn) scripts[script] = fn end,
    }
end

local function Label()
    local label = {alpha = 1, scale = 1, textScale = 1, shown = true,
        color = {0.3, 0.4, 0.5, 1}, font = "mock.ttf", size = 12, flags = "OUTLINE"}
    function label:GetAlpha() return self.alpha end
    function label:SetAlpha(value)
        assert(not self.forbidden and not (combat and self.protected), "restricted alpha write")
        self.alpha = value
    end
    function label:GetScale() return self.scale end
    function label:SetScale(value) self.scale = value end
    function label:GetTextScale() return self.textScale end
    function label:SetTextScale(value) self.textScale = value end
    function label:GetEffectiveScale() return self.engineScale or self.scale end
    function label:GetFont() return self.font, self.size, self.flags end
    function label:SetFont(font, size, flags) self.font, self.size, self.flags = font, size, flags end
    function label:GetFontHeight() return self.height or self.size end
    function label:GetHeight() return self.height end
    function label:SetHeight(height) self.height = height end
    function label:SetSmoothScaling(enabled) self.smoothScaling = enabled end
    function label:GetText() return self.text end
    function label:SetText(text) self.text = text end
    function label:SetJustifyH() end
    function label:Hide() self.shown = false end
    function label:IsShown() return self.shown end
    function label:IsVisible() return self.shown end
    function label:SetShown(shown) self.shown = shown end
    function label:SetPoint(position, anchor, relativePoint, x, y)
        self.point, self.anchor, self.relativePoint, self.x, self.y = position, anchor, relativePoint, x, y
    end
    function label:GetPoint() return self.point, self.anchor, self.relativePoint, self.x, self.y end
    function label:SetSize(width, height) self.width, self.textureHeight = width, height end
    function label:ClearAllPoints() self.point, self.anchor = nil, nil end
    function label:SetTextColor(...) self.color = {...} end
    function label:GetTextColor() return unpack(self.color) end
    function label:IsForbidden() return self.forbidden == true end
    function label:IsProtected() return self.protected == true end
    function label:HookScript(script, fn) self[script] = fn end
    return label
end

local function UnitFrame()
    local frame = Label()
    frame.name, frame.healthBar = Label(), Label()
    return frame
end
local function Plate()
    local plate = Label()
    plate.labels = {}
    function plate:Show()
        assert(not self.forbidden and not (combat and self.protected), "restricted outer-frame restore")
        self.shown = true
    end
    function plate:CreateFontString()
        local label = Label()
        label.owner = self
        self.labels[#self.labels + 1] = label
        return label
    end
    function plate:CreateTexture()
        assert(not self.interactionIcon, "interaction texture should be reused")
        self.interactionIcon = Label()
        return self.interactionIcon
    end
    return plate
end
local function Bind(plate, unitFrame, token, info)
    plate.UnitFrame, plate.unitToken = unitFrame, token
    unitFrame.unit, unitFrame.name.text = token, info.name
    units[token] = info
end

local redrawName
function CompactUnitFrame_UpdateName() end
function hooksecurefunc(functionName, callback)
    assert(functionName == "CompactUnitFrame_UpdateName")
    redrawName = callback
end

local ns = {
    IsKnownOrAssociated = function(key) return key == "Familiar-Player" end,
    GetNameplateCategory = function(key) return key == "Familiar-Player" and "guild" or nil end,
    GetNameplateCategoryColor = function() return {0.2, 0.7, 0.8} end,
    GetNPCNameplateCategoryColor = function() return {0.8, 0.4, 0.2} end,
    IsQuestieDBConnected = function() return true end,
}
assert(loadfile("KnownPlayers/Safety.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Categories.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Database.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/NPC.lua"))("KnownPlayers", ns)
ns.GetNPCFromUnit = function(unit) return units[unit].npc and unit end
ns.GetNPCNameplateCategory = function(unit) return units[unit].category, units[unit].classified end
ns.GetNPCVisibilityOverride = function(unit) return units[unit].override or "auto" end
assert(loadfile("KnownPlayers/NameplateCVars.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Nameplates.lua"))("KnownPlayers", ns)
assert(type(redrawName) == "function", "the native name-redraw hook must remain active")
local function Event(event, ...) assert(registered[event], "unregistered event: " .. event); scripts.OnEvent(nil, event, ...) end
local function Tick(delta) scripts.OnUpdate(nil, delta or 0.016) end

KnownPlayersSettings = {npcHealthBarMode = "never", npcNameDisplayMode = "first",
    showNPCTitle = true, playerHealthBarMode = "never", knownOnlyNameplates = true}
local pooled = UnitFrame()
pooled.alpha, pooled.name.alpha = 0.8, 0.5
pooled.name.height = 18
pooled.HealthBarsContainer = Label()
pooled.HealthBarsContainer:SetHeight(14)
pooled.name:SetPoint("BOTTOMLEFT", pooled.HealthBarsContainer, "TOPLEFT", 4, 2)
local nativeIcon = Label()
pooled.SoftTargetFrame = {Icon = nativeIcon}
local first, second = Plate(), Plate()
local one = {name = "First Auctioneer", npc = true, category = "auctioneer", classified = true,
    subtitle = "Auctioneer", cursor = "loot"}
local two = {name = "Second Banker", npc = true, category = "banker", classified = true}
Bind(first, pooled, "nameplate1", one)
plates = {first}
Event("NAME_PLATE_UNIT_ADDED", "nameplate1")
local firstName, firstTitle = unpack(first.labels)
assert(firstName.text == "First" and firstTitle.text == "<Auctioneer>")
assert(firstName.shown and firstTitle.shown and firstName.smoothScaling and firstTitle.smoothScaling)
assert(firstName.owner == first and firstName.anchor == pooled.name)
Approx(firstName.y, -14, "NPC name fills the hidden bar's space")
assert(firstTitle.anchor == firstName and firstTitle.relativePoint == "BOTTOM")
assert(pooled.alpha == 0)
local interactionIcon = assert(first.interactionIcon, "hidden health bar lost the NPC's interaction icon")
assert(interactionIcon.shown and interactionIcon.cursor == "loot" and nativeIcon.shown)
assert(interactionIcon.anchor == firstName and interactionIcon.point == "RIGHT"
    and interactionIcon.relativePoint == "LEFT" and interactionIcon.x < 0 and interactionIcon.y == 0)
nativeIcon:Hide()
Tick()
assert(not interactionIcon.shown)
nativeIcon:SetShown(true)
Tick()
assert(interactionIcon.shown and interactionIcon.cursor == "loot")
one.cursor = "talk"
Event("PLAYER_SOFT_INTERACT_CHANGED")
Tick()
assert(interactionIcon.shown and interactionIcon.cursor == "talk")
Approx(firstName.size, 18, "native font height")
Approx(firstTitle.size, 15.3, "title font height")
Approx(firstName.alpha, 0.4, "native local fade while bar is suppressed")
first.engineScale, pooled.name.engineScale, pooled.name.textScale = 0.7, 0.56, 0.9
Tick()
Approx(firstName.scale, 0.8, "effective scale updated during the display frame")
Approx(interactionIcon.width, 16, "interaction icon follows the nameplate scale")
Approx(interactionIcon.alpha, firstName.alpha, "interaction icon follows the name opacity")
Approx(firstTitle.scale, 0.8, "title scale updated during the display frame")
Approx(firstTitle.textScale, 0.9, "text scale updated during the display frame")
pooled.HealthBarsContainer.engineScale = 0.7
ns.RefreshKnownNameplates()
Approx(firstName.y, -17.5, "bar height is converted to the name's scale")
pooled.HealthBarsContainer:SetHeight(inaccessible)
ns.RefreshKnownNameplates()
Approx(firstName.y, 0, "unreadable bar height keeps the native name position")
pooled.HealthBarsContainer:SetHeight(14)
pooled.name.engineScale = inaccessible
Tick()
Approx(firstName.scale, 1, "unreadable scale falls back safely")
pooled.name.engineScale = 0.56
behind.nameplate1 = true
Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "nameplate1", true)
assert(not firstName.shown and not firstTitle.shown and not interactionIcon.shown and pooled.alpha == 0)
ns.RefreshKnownNameplates()
assert(not firstName.shown)
behind.nameplate1 = false
Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "nameplate1", false)
assert(firstName.shown and firstTitle.shown and interactionIcon.shown)
pooled.shown = false
Tick()
assert(not firstName.shown)
pooled.shown = true

-- A removal notification can arrive before the client clears the binding.
Event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(not firstName.shown and not firstTitle.shown and firstName.anchor == nil and not interactionIcon.shown)
Approx(pooled.alpha, 0.8, "native frame restored on removal")
first.unitToken, first.UnitFrame = nil, nil
nativeIcon:Hide()
Bind(second, pooled, "nameplate2", two)
plates = {second}
Event("NAME_PLATE_UNIT_ADDED", "nameplate2")
local secondName = second.labels[1]
assert(secondName.owner == second and secondName.shown and secondName.text == "Second")
assert(not firstName.shown and #second.labels == 1 and not second.interactionIcon)
pooled.name:SetPoint("LEFT", pooled.HealthBarsContainer, "LEFT", 4, 0)
ns.RefreshKnownNameplates()
Approx(secondName.y, 0, "an NPC name already inside the bar does not drop")

-- Moving straight to a new outer plate without remove also restores and rebinds.
second.unitToken, second.UnitFrame = nil, nil
pooled.name:SetPoint("BOTTOMLEFT", pooled.HealthBarsContainer, "TOPLEFT", 4, 2)
Bind(first, pooled, "nameplate3", one)
nativeIcon:SetShown(true)
plates = {first}
Tick()
assert(not secondName.shown)
ns.RefreshKnownNameplates()
assert(firstName.shown and firstTitle.shown and firstName.anchor == pooled.name and #first.labels == 2)
assert(secondName.anchor == nil)

-- A title requests custom text with bars, but missing title falls back to native.
KnownPlayersSettings.npcHealthBarMode = "always"
KnownPlayersSettings.npcNameDisplayMode = "full"
ns.RefreshKnownNameplates()
assert(firstName.shown and firstName.text == one.name and pooled.name.alpha == 0)
assert(not interactionIcon.shown and nativeIcon.shown, "native icon stays in place with bars visible")
assert(firstTitle.anchor == pooled.healthBar)
assert(not first.OnEnter and not pooled.OnEnter, "NPC plates must use Blizzard's native hover handling")
pooled.name.alpha = 0.5
redrawName(pooled)
assert(pooled.name.alpha == 0 and firstTitle.shown, "the redraw hook preserves the replacement NPC text")
Approx(pooled.alpha, 0.8, "health bar still at native opacity")
pooled.alpha = 0.6
Tick()
Approx(firstTitle.alpha, 0.3, "live UnitFrame opacity is mirrored with a visible bar")
one.subtitle = nil
ns.RefreshKnownNameplates()
assert(not firstName.shown and not firstTitle.shown)
Approx(pooled.name.alpha, 0.5, "normal name alpha restored")
Approx(pooled.name.color[1], 0.8, "native label retains NPC category color")
one.subtitle = "Auctioneer"
ns.RefreshKnownNameplates()
assert(firstName.shown and pooled.name.alpha == 0)

-- A disappearance without an event also prunes overlay state under lockdown.
combat, pooled.protected, pooled.name.protected = true, true, true
plates = {}
ns.RefreshKnownNameplates()
assert(not firstName.shown and firstName.anchor == nil and pooled.name.alpha == 0)
combat, pooled.protected, pooled.name.protected = false, false, false
local unknown = {name = "Unclassified NPC", npc = true}
Bind(second, pooled, "nameplate4", unknown)
plates = {second}
Event("PLAYER_REGEN_ENABLED")
assert(not secondName.shown)
Approx(pooled.name.alpha, 0.5, "pending native label restoration is retried on pooled reuse")

-- Classified hide, attackable fail-open, explicit overrides, and player filtering.
unknown.classified = true
ns.RefreshKnownNameplates()
assert(not second.shown and pooled.alpha == 0.6 and not secondName.shown)
unknown.attackable = true
ns.RefreshKnownNameplates()
Approx(pooled.alpha, 0.6, "unselected attackable NPC stays native")
assert(second.shown)
unknown.override = "show"
KnownPlayersSettings.npcHealthBarMode = "never"
ns.RefreshKnownNameplates()
assert(secondName.shown and pooled.alpha == 0)
unknown.override = "hide"
ns.RefreshKnownNameplates()
assert(not second.shown and not secondName.shown and pooled.alpha == 0.6)

local playerPlate = Plate()
local playerFrame = UnitFrame()
local player = {name = "Familiar Player", player = true, guid = "Player-1-ABC", subtitle = "Example Guild"}
Bind(playerPlate, playerFrame, "nameplate5", player)
KnownPlayersSettings.showGuildInNamesOnly = true
plates = {playerPlate}
Event("NAME_PLATE_UNIT_ADDED", "nameplate5")
assert(playerPlate.labels[1].shown and playerPlate.labels[2].text == "<Example Guild>" and playerFrame.alpha == 0)
ns.SetPlayerHealthBarMode("always")
assert(playerFrame.alpha == 1 and playerFrame.name.alpha == 0 and playerFrame.name.color[1] == 0.2)
assert(not playerFrame.OnEnter and not playerPlate.OnEnter, "player plates must use Blizzard's native hover handling")
playerFrame.name.alpha = 1
playerFrame.name:SetTextColor(0.3, 0.4, 0.5, 1)
redrawName(playerFrame)
assert(playerFrame.name.alpha == 0 and playerFrame.name.color[1] == 0.2, "the redraw hook restores player styling")
ns.SetKnownOnlyNameplates(false)
assert(playerFrame.alpha == 1 and playerFrame.name.alpha == 1 and playerFrame.name.color[1] == 0.3)
assert(not playerPlate.labels[1].shown and not playerPlate.labels[2].shown)
redrawName(playerFrame)
assert(playerFrame.name.alpha == 1 and playerFrame.name.color[1] == 0.3, "redraw must preserve native styling while filtering is off")
ns.SetPlayerHealthBarMode("never")
assert(playerFrame.alpha == 1 and not playerPlate.labels[1].shown, "appearance settings take effect only while filtering")
ns.SetKnownOnlyNameplates(true)
assert(playerFrame.alpha == 0 and playerPlate.labels[1].shown and playerPlate.labels[2].shown)

player.name = "Unknown Player"
playerFrame.name.text = player.name
ns.RefreshKnownNameplates()
assert(not playerPlate.shown and not playerPlate.labels[1].shown and playerFrame.alpha == 1)
ns.SetKnownOnlyNameplates(false)
assert(playerPlate.shown and playerFrame.alpha == 1 and not playerPlate.labels[1].shown)
player.name, playerFrame.name.text = "Familiar Player", "Familiar Player"
ns.SetKnownOnlyNameplates(true)
assert(playerPlate.labels[1].shown)
playerPlate.forbidden = true
Tick()
assert(not playerPlate.labels[1].shown)

-- A same-token replacement updates native anchors without reallocating the text.
playerPlate.forbidden = false
local replacement = UnitFrame()
replacement.name.height = 22
Bind(playerPlate, replacement, "nameplate5", player)
ns.RefreshKnownNameplates()
assert(playerPlate.labels[1].anchor == replacement.name and #playerPlate.labels == 2)
Approx(playerFrame.alpha, 1, "previous UnitFrame alpha restored before replacement")
Approx(playerPlate.labels[1].size, 22, "replacement native font height")
replacement.alpha = 0.45 -- Blizzard changed alpha before its removal event.
Event("NAME_PLATE_UNIT_REMOVED", "nameplate5")
Approx(replacement.alpha, 0.45, "removal respects freshly assigned game alpha")
assert(not playerPlate.labels[1].shown and playerPlate.labels[1].anchor == nil)


-- A comparison restriction on one player must not prevent processing NPC plates.
local restrictedPlate = Plate()
local restrictedFrame = UnitFrame()
Bind(restrictedPlate, restrictedFrame, "nameplate6", {name = "Restricted", player = true})
local normalComparison = UnitIsUnit
UnitIsUnit = function(first, second)
    if first == "nameplate6" then error("unit comparison restricted") end
    return normalComparison(first, second)
end
unknown.override = "show"
plates = {restrictedPlate, second}
ns.RefreshKnownNameplates()
assert(not restrictedPlate.labels[1] and secondName.shown)

-- A filtered outer frame must become visible when reused for a known player.
local recycledPlate, recycledFrame = Plate(), UnitFrame()
plates = {recycledPlate}
KnownPlayersSettings.knownOnlyNameplates = true
KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.npcHealthBarMode = "always", "always"
for _, protected in ipairs({false, true}) do
    Bind(recycledPlate, recycledFrame, "nameplate7", {name = "Unrecognized Player", player = true})
    Event("NAME_PLATE_UNIT_ADDED", "nameplate7")
    assert(not recycledPlate.shown and recycledFrame.alpha == 1)
    combat, recycledPlate.protected = true, protected
    Event("NAME_PLATE_UNIT_REMOVED", "nameplate7")
    Bind(recycledPlate, recycledFrame, "nameplate8", {name = "Familiar Player", player = true})
    Event("NAME_PLATE_UNIT_ADDED", "nameplate8")
    assert(recycledPlate.shown == not protected and recycledFrame.alpha == 1)
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    assert(recycledPlate.shown and recycledFrame.alpha == 1)
    Event("NAME_PLATE_UNIT_REMOVED", "nameplate8")
    recycledPlate.protected = false
end

-- Never applies to new and recycled plates during combat when WoW permits alpha writes.
KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.npcHealthBarMode = "never", "never"
combat = true
local combatPlayer, combatNPC, protectedNPC, rejectedNPC = Plate(), Plate(), Plate(), Plate()
local playerFrame, npcFrame, protectedFrame, rejectedFrame = UnitFrame(), UnitFrame(), UnitFrame(), UnitFrame()
protectedFrame.protected = true
local setRejectedAlpha = rejectedFrame.SetAlpha
function rejectedFrame:SetAlpha(alpha)
    if combat then error("synthetic client alpha rejection") end
    setRejectedAlpha(self, alpha)
end
Bind(combatPlayer, playerFrame, "nameplate9", {name = "Familiar Player", player = true})
Bind(combatNPC, npcFrame, "nameplate10", one)
Bind(protectedNPC, protectedFrame, "nameplate11", one)
Bind(rejectedNPC, rejectedFrame, "nameplate12", one)
plates = {combatPlayer, combatNPC, protectedNPC, rejectedNPC}
Event("NAME_PLATE_UNIT_ADDED", "nameplate9")
assert(playerFrame.alpha == 0 and combatPlayer.labels[1].shown, "Never missed a new player plate during combat")
assert(npcFrame.alpha == 0 and combatNPC.labels[1].shown, "Never missed a new NPC plate during combat")
assert(protectedFrame.alpha == 1 and not protectedNPC.labels[1])
assert(rejectedFrame.alpha == 1 and not rejectedNPC.labels[1])
-- Blizzard can restore the alpha on a plate without changing its unit binding.
playerFrame.alpha, npcFrame.alpha = 0.55, 0.8
Tick()
assert(playerFrame.alpha == 0 and npcFrame.alpha == 0, "A native combat alpha reset showed a health bar until the next refresh")
Approx(combatPlayer.labels[1].alpha, 0.55, "player label follows the updated fade")
Approx(combatNPC.labels[1].alpha, 0.8, "NPC label follows the updated fade")
Event("NAME_PLATE_UNIT_REMOVED", "nameplate10")
assert(npcFrame.alpha == 0.8 and not combatNPC.labels[1].shown)
Bind(combatNPC, npcFrame, "nameplate13", two)
Event("NAME_PLATE_UNIT_ADDED", "nameplate13")
assert(npcFrame.alpha == 0 and combatNPC.labels[1].shown and combatNPC.labels[1].text == two.name)
npcFrame.protected, npcFrame.alpha = true, 0.7
Tick()
assert(npcFrame.alpha == 0.7 and not combatNPC.labels[1].shown)
combat = false
Event("PLAYER_REGEN_ENABLED")
assert(protectedFrame.alpha == 0 and rejectedFrame.alpha == 0 and npcFrame.alpha == 0)
-- A native redraw can arrive after the combat-end event and its refresh.
playerFrame.alpha, npcFrame.alpha = 0.65, 0.9
Tick()
assert(playerFrame.alpha == 0 and npcFrame.alpha == 0, "Never missed a native alpha reset after combat ended")
Approx(combatPlayer.labels[1].alpha, 0.65, "player label follows the post-combat fade")
Approx(combatNPC.labels[1].alpha, 0.9, "NPC label follows the post-combat fade")

-- In Combat eases the bars out without fading the names or leaking alpha on reuse.
KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.npcHealthBarMode = "combat", "combat"
npcFrame.protected = false
npcFrame.healthBar:SetHeight(10)
npcFrame.name:SetPoint("BOTTOM", npcFrame.healthBar, "TOP", 0, 2)
npcFrame.SoftTargetFrame = {Icon = Label()}
two.cursor = "loot"
plates = {combatPlayer, combatNPC}
units.nameplate9.subtitle = "Example Guild"
combat = true
Event("PLAYER_REGEN_DISABLED")
Approx(playerFrame.alpha, 0.65, "player bar visible at the start of combat")
Approx(npcFrame.alpha, 0.9, "NPC bar visible at the start of combat")
assert(not combatNPC.interactionIcon, "visible bars keep the native interaction icon")
assert(playerFrame.name.alpha == 0 and combatPlayer.labels[2].shown)
playerFrame.name.alpha = 0.8
Tick()
assert(playerFrame.name.alpha == 0 and combatPlayer.labels[2].shown, "Native name returned over the guild line")
assert(combatPlayer.labels[2].text == "<Example Guild>")
playerFrame.name.protected, playerFrame.name.alpha = true, 0.8
Tick()
assert(playerFrame.name.alpha == 0.8 and not combatPlayer.labels[2].shown)
playerFrame.name.protected = false
Event("NAME_PLATE_UNIT_ADDED", "nameplate9")
assert(playerFrame.name.alpha == 0 and combatPlayer.labels[2].shown)
combat = false
Event("PLAYER_REGEN_ENABLED")
Approx(playerFrame.alpha, 0.65, "bar does not jump to transparent on combat exit")
playerFrame.name.alpha = 1
Tick(0.125)
assert(playerFrame.name.alpha == 0 and combatPlayer.labels[2].shown)
Approx(playerFrame.alpha, 0.325, "player bar halfway through the fade")
Approx(npcFrame.alpha, 0.45, "NPC bar halfway through the fade")
Approx(combatPlayer.labels[1].alpha, 0.65, "player name stays visible through the fade")
Approx(combatNPC.labels[1].alpha, 0.9, "NPC name stays visible through the fade")
Approx(combatNPC.labels[1].y, -5, "NPC name lowers as the bar fades")
assert(not combatNPC.interactionIcon, "the interaction icon stays native while the bar fades")
Tick(0.125)
assert(playerFrame.alpha == 0 and npcFrame.alpha == 0)
Approx(combatNPC.labels[1].y, -10, "NPC name reaches the lowered position")
assert(combatNPC.interactionIcon.shown and combatNPC.interactionIcon.cursor == "loot")

combat = true
Event("PLAYER_REGEN_DISABLED")
assert(not combatNPC.interactionIcon.shown, "combat restores the native interaction icon with the bar")
combat = false
Event("PLAYER_REGEN_ENABLED")
Tick(0.125)
Event("NAME_PLATE_UNIT_REMOVED", "nameplate13")
Approx(npcFrame.alpha, 0.9, "releasing a fading plate restores native alpha")
assert(not combatNPC.labels[1].shown)
combat = true
Event("PLAYER_REGEN_DISABLED")
Approx(playerFrame.alpha, 0.65, "reentering combat cancels the fade")
combat = false

-- The default keeps enabled friendly minions on the player health-bar mode.
do
    local originalIsMinion, originalIsFriend, originalCVars = UnitIsMinion, UnitIsFriend, C_CVar
    local originalCreatureType = UnitCreatureType
    local minionCVars = {nameplateShowFriendlyPlayerMinions = "1", nameplateShowFriendlyPlayerTotems = "0",
        UnitNameFriendlyMinionName = "1", UnitNameFriendlyTotemName = "0"}
    C_CVar = {
        GetCVar = function(name) return minionCVars[name] end,
        SetCVar = function(name, value) minionCVars[name] = value end,
    }
    UnitIsMinion = function(unit) return units[unit].minion == true end
    UnitIsFriend = function(_, unit) return units[unit].friendly == true end
    UnitCreatureType = function(unit) return "Synthetic localized type", units[unit].creatureType end
    local friendlyPlate, hostilePlate = Plate(), Plate()
    local friendlyFrame, hostileFrame = UnitFrame(), UnitFrame()
    local totemPlate, totemFrame = Plate(), UnitFrame()
    Bind(friendlyPlate, friendlyFrame, "nameplateFriendlyPet",
        {name = "Synthetic Pet", minion = true, friendly = true, creatureType = 1})
    Bind(hostilePlate, hostileFrame, "nameplateHostilePet", {name = "Hostile Pet", minion = true, creatureType = 1})
    local totem = {name = "Synthetic Totem", minion = true, friendly = true, creatureType = 11}
    Bind(totemPlate, totemFrame, "nameplateFriendlyTotem", totem)
    plates = {friendlyPlate, hostilePlate, totemPlate}
    KnownPlayersSettings.nameDisplayMode = "first"
    ns.SetPlayerHealthBarMode("never")
    assert(friendlyFrame.alpha == 0 and friendlyPlate.labels[1].shown
        and friendlyPlate.labels[1].text == "Synthetic Pet" and not friendlyPlate.labels[2],
        "Never kept a health bar on an enabled friendly minion")
    assert(hostileFrame.alpha == 1 and not hostilePlate.labels[1])
    assert(totemFrame.alpha == 1 and not totemPlate.labels[1], "disabled totems do not inherit the pet rule")
    assert(ns.SetFriendlyMinionVisibility(true, true))
    assert(ns.GetFriendlyMinionVisibility(true) and ns.GetFriendlyMinionVisibility())
    assert(ns.SetFriendlyMinionVisibility(false))
    assert(ns.GetFriendlyMinionVisibility(true) and not ns.GetFriendlyMinionVisibility())
    assert(ns.SetFriendlyMinionVisibility(true))
    assert(ns.SetFriendlyMinionVisibility(false, true))
    assert(not ns.GetFriendlyMinionVisibility(true) and ns.GetFriendlyMinionVisibility())
    ns.SetKnownOnlyNameplates(false)
    assert(friendlyFrame.alpha == 1 and not friendlyPlate.labels[1].shown)
    ns.SetKnownOnlyNameplates(true)
    assert(friendlyFrame.alpha == 0 and friendlyPlate.labels[1].shown)
    ns.SetPlayerHealthBarMode("always")
    assert(friendlyFrame.alpha == 1 and not friendlyPlate.labels[1].shown)
    combat = true
    ns.SetPlayerHealthBarMode("combat")
    assert(friendlyFrame.alpha == 1)
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    Tick(0.125)
    Approx(friendlyFrame.alpha, 0.5, "minion health bar fades on combat exit")
    Tick(0.125)
    assert(friendlyFrame.alpha == 0 and friendlyPlate.labels[1].shown)
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(friendlyFrame.alpha == 1 and not friendlyPlate.labels[1].shown)
    ns.SetPlayerHealthBarMode("never")
    assert(friendlyFrame.alpha == 0 and friendlyPlate.labels[1].shown)
    ns.SetNPCHealthBarMode("always")
    ns.SetPlayerHealthBarMode("always")
    assert(friendlyFrame.alpha == 1 and not friendlyPlate.labels[1].shown,
        "Always did not restore a friendly minion health bar during combat")
    ns.SetPlayerHealthBarMode("never")
    combat = false
    minionCVars.nameplateShowFriendlyPlayerMinions = "0"
    ns.RefreshKnownNameplates()
    assert(friendlyFrame.alpha == 1 and not friendlyPlate.labels[1].shown)

    -- Explicit rules apply independently even with player filtering disabled.
    ns.SetKnownOnlyNameplates(false)
    assert(ns.SetFriendlyMinionVisibility(true, true))
    assert(minionCVars.nameplateShowFriendlyPlayerMinions == "0" and minionCVars.UnitNameFriendlyTotemName == "1")
    KnownPlayersSettings.minionHealthBarMode, KnownPlayersSettings.totemHealthBarMode = "never", "combat"
    KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.npcHealthBarMode = "always", "always"
    ns.RefreshKnownNameplates()
    assert(friendlyFrame.alpha == 0 and hostileFrame.alpha == 0 and totemFrame.alpha == 0)
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(friendlyFrame.alpha == 0 and hostileFrame.alpha == 0 and totemFrame.alpha == 1)
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    Tick(0.125)
    Approx(totemFrame.alpha, 0.5, "totem-only combat mode fades the bar")
    assert(friendlyFrame.alpha == 0 and hostileFrame.alpha == 0)
    Tick(0.125)
    assert(totemFrame.alpha == 0 and totemPlate.labels[1].shown)
    totem.creatureType = inaccessible
    ns.RefreshKnownNameplates()
    assert(totemFrame.alpha == 1 and not totemPlate.labels[1].shown, "unknown type keeps the native bar")

    totem.creatureType = 11
    KnownPlayersSettings.minionHealthBarMode, KnownPlayersSettings.totemHealthBarMode = "always", "never"
    KnownPlayersSettings.showMinionName = false
    ns.RefreshKnownNameplates()
    assert(friendlyPlate.shown and friendlyFrame.alpha == 1 and friendlyFrame.name.alpha == 0)
    assert(hostilePlate.shown and hostileFrame.alpha == 1 and hostileFrame.name.alpha == 0)
    assert(totemFrame.alpha == 0 and totemPlate.labels[1].shown, "minion name changes leave totems alone")
    friendlyFrame.name.alpha = 1
    redrawName(friendlyFrame)
    assert(friendlyFrame.name.alpha == 0 and friendlyFrame.alpha == 1)
    KnownPlayersSettings.showTotemName = false
    ns.RefreshKnownNameplates()
    assert(not totemPlate.shown and not totemPlate.labels[1].shown, "a totem with no name or bar is hidden")
    KnownPlayersSettings.totemHealthBarMode = "combat"
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(totemPlate.shown and totemFrame.alpha == 1 and totemFrame.name.alpha == 0)
    KnownPlayersSettings.showMinionName = true
    ns.RefreshKnownNameplates()
    assert(friendlyFrame.name.alpha == 1 and hostileFrame.name.alpha == 1)
    combat = false
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateFriendlyTotem")
    assert(totemFrame.name.alpha == 1, "a released totem frame restores the original name alpha")
    KnownPlayersSettings.showTotemName = true
    KnownPlayersSettings.totemHealthBarMode = "always"
    ns.SetKnownOnlyNameplates(true)
    KnownPlayersSettings.showMinionName = false
    ns.RefreshKnownNameplates()
    assert(friendlyFrame.name.alpha == 0)
    combat = true
    KnownPlayersSettings.showMinionName = true
    ns.RefreshKnownNameplates()
    assert(friendlyFrame.name.alpha == 1, "Always restores the name in combat")
    combat = false
    ns.SetKnownOnlyNameplates(false)
    KnownPlayersSettings.showTotemName, KnownPlayersSettings.showMinionName = nil, nil
    KnownPlayersSettings.minionHealthBarMode, KnownPlayersSettings.totemHealthBarMode = nil, nil
    ns.RefreshKnownNameplates()
    KnownPlayersSettings.nameDisplayMode = nil
    UnitIsMinion, UnitIsFriend, C_CVar = originalIsMinion, originalIsFriend, originalCVars
    UnitCreatureType = originalCreatureType
end

-- Reset settings while WoW refuses CVar writes. Retry the saved values afterward.
local cvars = {UnitNameFriendlyPlayerName = "1", UnitNameNPC = "1"}
local reject = false
C_CVar = {
    GetCVar = function(name) return cvars[name] end,
    SetCVar = function(name, value)
        if reject then return false end
        cvars[name] = value
        return true
    end,
}
StaticPopupDialogs = {}
KnownPlayersDB = {}
time = function() return 1000000 end
assert(loadfile("KnownPlayers/Backups.lua"))("KnownPlayers", ns)
assert(loadfile("KnownPlayers/Settings.lua"))("KnownPlayers", ns)
ns.RefreshMinimapButton = function() end
ns.InitializeDatabase()
KnownPlayersSettings.knownOnlyNameplates = true
KnownPlayersSettings.filterNPCNameplates = true
ns.SyncNativeOverheadNames()
ns.SyncNPCNameplateCVars()
assert(cvars.UnitNameFriendlyPlayerName == "0" and cvars.UnitNameNPC == "0")
reject = true
StaticPopupDialogs.KNOWNPLAYERS_RESET_SETTINGS.OnAccept()
assert(KnownPlayersSettings.overheadNameCVarsBackup.UnitNameFriendlyPlayerName == "1")
assert(KnownPlayersSettings.npcCVarBackup.UnitNameNPC == "1")
reject = false
Event("PLAYER_REGEN_ENABLED")
assert(cvars.UnitNameFriendlyPlayerName == "1" and cvars.UnitNameNPC == "1")
assert(not KnownPlayersSettings.overheadNameCVarsBackup and not KnownPlayersSettings.npcCVarBackup)
-- A partially successful restore must forget resolved keys before later retries.
for _, config in ipairs({
    {"knownOnlyNameplates", "overheadNameCVarsBackup", ns.SyncNativeOverheadNames,
        "UnitNameFriendlyPlayerName", "UnitNameEnemyPlayerName"},
    {"filterNPCNameplates", "npcCVarBackup", ns.SyncNPCNameplateCVars,
        "UnitNameNPC", "UnitNameInteractiveNPC"},
}) do
    local toggle, backupKey, sync, first, second = unpack(config)
    cvars[first], cvars[second] = "1", "1"
    KnownPlayersSettings[toggle] = true
    sync()
    assert(cvars[first] == "0" and cvars[second] == "0")
    C_CVar.SetCVar = function(name, value)
        if name == second then return false end
        cvars[name] = value
        return true
    end
    KnownPlayersSettings[toggle] = false
    sync()
    local pending = KnownPlayersSettings[backupKey]
    assert(cvars[first] == "1" and cvars[second] == "0" and not pending[first] and pending[second] == "1")
    cvars[first] = "0"
    C_CVar.SetCVar = function(name, value) cvars[name] = value; return true end
    Event("PLAYER_REGEN_ENABLED")
    assert(cvars[first] == "0" and cvars[second] == "1" and not KnownPlayersSettings[backupKey])
end

-- Warn only when a WoW Names option is turned back off by an active filter.
do
    local originalCVars, originalPrint = C_CVar, print
    local values = {UnitNameEnemyPlayerName = "1", UnitNameEnemyMinionName = "0", UnitNameNPC = "0"}
    local messages = {}
    print = function(message) messages[#messages + 1] = message end
    C_CVar = {
        GetCVar = function(name) return values[name] end,
        SetCVar = function(name, value)
            values[name] = value
            Event("CVAR_UPDATE", name)
            return true
        end,
    }

    KnownPlayersSettings.knownOnlyNameplates = true
    ns.SyncNativeOverheadNames()
    assert(values.UnitNameEnemyPlayerName == "0" and #messages == 0)
    C_CVar.SetCVar("UnitNameEnemyPlayerName", "1")
    assert(values.UnitNameEnemyPlayerName == "0" and #messages == 1)
    assert(messages[1]:find("Filter player nameplates", 1, true))
    C_CVar.SetCVar("UnitNameEnemyMinionName", "1")
    assert(values.UnitNameEnemyMinionName == "0" and #messages == 2)

    KnownPlayersSettings.filterNPCNameplates = true
    ns.SyncNPCNameplateCVars()
    C_CVar.SetCVar("UnitNameNPC", "1")
    assert(values.UnitNameNPC == "0" and #messages == 3)
    assert(messages[3]:find("Filter NPC nameplates", 1, true))

    KnownPlayersSettings.knownOnlyNameplates = false
    KnownPlayersSettings.filterNPCNameplates = false
    ns.SyncNativeOverheadNames()
    ns.SyncNPCNameplateCVars()
    C_CVar.SetCVar("UnitNameEnemyMinionName", "1")
    assert(values.UnitNameEnemyMinionName == "1" and #messages == 3)
    C_CVar, print = originalCVars, originalPrint
end

-- A selected NPC can get a new frame after the camera event, before it is listed.
do
    local originalUnitIsUnit = UnitIsUnit
    local originalGetNamePlates = C_NamePlate.GetNamePlates
    local npc = {name = "Example Auctioneer", npc = true, category = "auctioneer", classified = true}
    local initial, rebound, stale = Plate(), Plate(), Plate()
    local targetPlate, scans = nil, 0
    C_NamePlate.GetNamePlates = function() scans = scans + 1; return originalGetNamePlates() end
    C_NamePlate.GetNamePlateForUnit = function(unit) assert(unit == "target"); return targetPlate end
    function UnitIsUnit(first, second) return first == second or (units[first] ~= nil and units[first] == units[second]) end
    Bind(initial, UnitFrame(), "nameplateInitial", npc)
    Bind(rebound, UnitFrame(), "nameplateRebound", npc)
    Bind(stale, UnitFrame(), "nameplateStale", {name = "Different NPC", npc = true, category = "vendor"})
    KnownPlayersSettings.npcHealthBarMode, KnownPlayersSettings.npcNameDisplayMode = "never", "first"
    units.target, plates = npc, {}
    ns.OnNameplateTargetChanged()
    Tick()
    local scansWhileWaiting = scans
    Tick()
    assert(scans == scansWhileWaiting and not initial.labels[1])
    targetPlate = initial
    initial.UnitFrame.shown = false
    Tick()
    assert(scans == scansWhileWaiting, "waiting for the target should not rescan other plates")
    initial.UnitFrame.shown = true
    Tick()
    assert(scans == scansWhileWaiting + 1 and initial.labels[1].shown,
        "the first visible frame must be styled before the scheduled retry")

    behind.nameplateInitial = true
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "nameplateInitial", true)
    assert(not initial.labels[1].shown)
    targetPlate, plates, units.nameplateInitial = nil, {}, nil
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateInitial")
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", "target", false)
    Tick()
    assert(not rebound.labels[1])
    targetPlate = stale
    Tick(0.1)
    assert(not stale.labels[1], "a stale target lookup must not style a different NPC")
    targetPlate = rebound
    Tick(0.25)
    assert(rebound.labels[1].shown and rebound.labels[1].text == "Example" and rebound.UnitFrame.alpha == 0)
    Tick(0.75)
    assert(rebound.labels[1].shown, "the regular refresh must retain a directly available target frame")

    units.target = nil
    ns.OnNameplateTargetChanged()
    assert(not rebound.labels[1].shown and rebound.UnitFrame.alpha == 1)
    C_NamePlate.GetNamePlateForUnit, UnitIsUnit = nil, originalUnitIsUnit
    C_NamePlate.GetNamePlates = originalGetNamePlates
end

-- Selection gets a short retry when the player's plate arrives after the event.
do
    local originalUnitIsUnit = UnitIsUnit
    local familiar = {name = "Familiar Player", player = true}
    local unfamiliar = {name = "Unfamiliar Player", player = true}
    local knownPlate, unknownPlate = Plate(), Plate()
    local knownFrame, unknownFrame = UnitFrame(), UnitFrame()
    Bind(knownPlate, knownFrame, "nameplateSelectedKnown", familiar)
    Bind(unknownPlate, unknownFrame, "nameplateSelectedUnknown", unfamiliar)
    function UnitIsUnit(first, second) return first == second or (units[first] ~= nil and units[first] == units[second]) end
    KnownPlayersSettings.knownOnlyNameplates = true
    KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.nameDisplayMode = "never", "first"

    units.target, plates = familiar, {}
    ns.OnNameplateTargetChanged()
    assert(not knownPlate.labels[1])
    plates = {knownPlate}
    Tick()
    assert(knownPlate.labels[1].shown and knownPlate.labels[1].text == "Familiar" and knownFrame.alpha == 0)

    local targetPlate
    C_NamePlate.GetNamePlateForUnit = function() return targetPlate end
    local latePlate, lateFrame = Plate(), UnitFrame()
    Bind(latePlate, lateFrame, "nameplateSelectedLate", familiar)
    plates = {}
    ns.OnNameplateTargetChanged()
    Tick()
    Tick(0.12)
    targetPlate = latePlate
    lateFrame.shown = false
    Tick()
    assert(not latePlate.labels[1], "wait until the late player frame can be seen")
    lateFrame.shown = true
    Tick()
    assert(latePlate.labels[1] and latePlate.labels[1].shown and lateFrame.alpha == 0,
        "style the first visible player frame before the next scheduled refresh")
    targetPlate = nil

    units.target, plates = unfamiliar, {}
    ns.OnNameplateTargetChanged()
    Tick()
    assert(unknownFrame.alpha == 1)
    targetPlate = unknownPlate
    Tick(0.1)
    assert(unknownPlate.shown and unknownFrame.alpha == 1 and not unknownPlate.labels[1],
        "a target frame outside the general list must stay visible until it can be tracked safely")
    plates = {unknownPlate}
    Tick(0.25)
    assert(not unknownPlate.shown and unknownFrame.alpha == 1, "the plate is hidden once enumerated")

    units.target, plates = nil, {}
    ns.OnNameplateTargetChanged()
    assert(unknownPlate.shown and unknownFrame.alpha == 1)
    C_NamePlate.GetNamePlateForUnit, UnitIsUnit = nil, originalUnitIsUnit
end

-- Both filters hide outer frames, even when enabled separately.
do
    local selected, nearby, npc, pet = Plate(), Plate(), Plate(), Plate()
    local selectedFrame, nearbyFrame, npcFrame, petFrame = UnitFrame(), UnitFrame(), UnitFrame(), UnitFrame()
    local unfamiliar = {name = "Unfamiliar Player", player = true, friendly = true}
    local familiar = {name = "Familiar Player", player = true, friendly = true}
    Bind(selected, selectedFrame, "nameplateTest", unfamiliar)
    Bind(nearby, nearbyFrame, "nameplateNearby", unfamiliar)
    local npcInfo = {name = "Example Creature", npc = true, classified = true}
    Bind(npc, npcFrame, "nameplateExampleNPC", npcInfo)
    Bind(pet, petFrame, "nameplateExamplePet", {name = "Example Pet", minion = true, friendly = true})
    plates = {selected, nearby, npc, pet}
    function UnitIsFriend(_, unit) return units[unit].friendly == true end
    function UnitIsMinion(unit) return units[unit].minion == true end
    function UnitOwnerGUID() return "Player-Test-Unknown" end
    function ns.GetNPCNameplateCategory(unit)
        return units[unit].category, KnownPlayersSettings.filterNPCNameplates and units[unit].classified
    end
    KnownPlayersSettings.knownOnlyNameplates = true
    KnownPlayersSettings.filterNPCNameplates = true
    ns.FillKnownPlayersSettingsDefaults(KnownPlayersSettings)
    KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.npcHealthBarMode = "always", "always"

    ns.RefreshKnownNameplates()
    assert(not selected.shown and not nearby.shown and selectedFrame.alpha == 1 and nearbyFrame.alpha == 1)
    assert(not npc.shown and npcFrame.alpha == 1 and not pet.shown and petFrame.alpha == 1)
    ns.SetKnownOnlyNameplates(false)
    assert(selected.shown and nearby.shown and selectedFrame.alpha == 1 and nearbyFrame.alpha == 1)
    assert(not npc.shown and pet.shown and petFrame.alpha == 1)
    npcInfo.override = "show"
    ns.RefreshKnownNameplates()
    assert(npc.shown and npcFrame.alpha == 1)
    npcInfo.override = "hide"
    ns.RefreshKnownNameplates()
    assert(not npc.shown and npcFrame.alpha == 1)
    npcInfo.override = nil
    KnownPlayersSettings.filterNPCNameplates = false
    ns.RefreshKnownNameplates()
    assert(npc.shown and npcFrame.alpha == 1)
    ns.SetKnownOnlyNameplates(true)
    assert(not selected.shown and not nearby.shown)

    local originalIsKnown = ns.IsKnownOrAssociated
    ns.IsKnownOrAssociated = function() return true end
    ns.RefreshKnownNameplates()
    assert(selected.shown and nearby.shown and selectedFrame.alpha == 1 and nearbyFrame.alpha == 1)
    ns.IsKnownOrAssociated = originalIsKnown
    ns.RefreshKnownNameplates()
    assert(not selected.shown and not nearby.shown)

    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(not selected.shown and selectedFrame.alpha == 1)
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    assert(not selected.shown)

    selected.unitToken, units.nameplateTest = nil, nil
    plates = {nearby, npc, pet}
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateTest")
    ns.RefreshKnownNameplates()
    assert(not selected.shown, "an unbound frame must stay under the client's control")
    Bind(selected, selectedFrame, "nameplateReused", familiar)
    plates = {selected, nearby, npc, pet}
    Event("NAME_PLATE_UNIT_ADDED", "nameplateReused")
    assert(selected.shown and selectedFrame.alpha == 1, "a recognized player must not inherit the outer hide")

    Bind(selected, selectedFrame, "nameplateReused", unfamiliar)
    local hide = selected.Hide
    selected.Hide = function() error("Restricted mock frame") end
    ns.RefreshKnownNameplates()
    assert(selected.shown and selectedFrame.alpha == 1, "a refused hide leaves the plate visible")

    plates = {selected, npc, pet} -- One still-bound hidden plate drops out of enumeration.
    ns.RefreshKnownNameplates()
    assert(nearby.shown and nearbyFrame.alpha == 1, "a frame that disappears from enumeration is restored")
    plates = {selected, nearby, npc, pet}
    selected.Hide = hide
    ns.RefreshKnownNameplates()
    assert(nearby.shown and not selected.shown and not pet.shown, "only the unlisted binding remains visible")
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateNearby")
    Event("NAME_PLATE_UNIT_ADDED", "nameplateNearby")
    assert(not nearby.shown and nearbyFrame.alpha == 1, "a fresh binding can be hidden again")
end

-- Model an outer frame whose binding survives a gap in both client lookups.
do
    local originalCompare = UnitIsUnit
    local originalIsKnown = ns.IsKnownOrAssociated
    local player = {name = "Example Newcomer", player = true}
    local selected, nearby = Plate(), Plate()
    local selectedFrame, nearbyFrame = UnitFrame(), UnitFrame()
    local token = "nameplateNewcomer"
    Bind(selected, selectedFrame, token, player)
    Bind(nearby, nearbyFrame, "nameplateBystander", {name = "Example Bystander", player = true})
    local saved = false
    ns.IsKnownOrAssociated = function(key) return saved and key == "Example-Newcomer" end
    function UnitIsUnit(first, second) return first == second or (units[first] ~= nil and units[first] == units[second]) end
    KnownPlayersSettings.knownOnlyNameplates = true
    KnownPlayersSettings.playerHealthBarMode, KnownPlayersSettings.nameDisplayMode = "never", "first"
    plates = {selected, nearby}
    ns.RefreshKnownNameplates()
    assert(not selected.shown and not nearby.shown)

    units.target, plates = player, {nearby}
    saved = true
    ns.OnNameplateTargetChanged()
    assert(selected.shown and selected.labels[1] and selected.labels[1].shown and selectedFrame.alpha == 0,
        "style the newly saved target from its retained binding while the client omits it")
    assert(not nearby.shown and nearbyFrame.alpha == 1, "keep the unrelated player filtered")
    Tick(0.75)
    assert(selected.labels[1].shown, "keep the restored style until a normal plate is available")

    units.target = nil
    ns.OnNameplateTargetChanged()
    assert(not selected.labels[1].shown and selectedFrame.alpha == 1)
    local reused = UnitFrame()
    Bind(selected, reused, token, player)
    units.target = player
    ns.OnNameplateTargetChanged()
    assert(not selected.labels[1].shown and reused.alpha == 1, "reject a replaced UnitFrame")
    units.target = nil
    UnitIsUnit, ns.IsKnownOrAssociated = originalCompare, originalIsKnown
end

-- Chat badges use both sides and open a local bubble only for the bound speaker.
do
    local plate, frame = Plate(), UnitFrame()
    local speaker = {name = "Familiar Player", player = true, guid = "Player-Chat-1"}
    local record = {categories = {generalChat = true, tradeChat = true, yell = true}}
    local unit = "nameplateSpeaker"
    Bind(plate, frame, unit, speaker)
    plates = {plate}
    local buttons, bubbles, bubble, linkMessages = {}, {}, nil, nil
    local originalCreateFrame, originalTime, originalUIParent = CreateFrame, time, UIParent
    local originalSetItemRef, opened = SetItemRef, {}
    SetItemRef = function(link, text, button)
        opened[#opened + 1] = {link = link, text = text, button = button}
    end
    local now, expires = 100, 130
    time = function() return now end
    UIParent = Label()
    CreateFrame = function(kind, _, parent)
        local widget = Label()
        widget.parent = parent
        function widget:SetFrameStrata() end
        function widget:RegisterForClicks() end
        function widget:EnableMouse(enabled) self.mouseEnabled = enabled end
        function widget:SetMouseClickEnabled(enabled) self.mouseEnabled = enabled end
        function widget:SetMouseMotionEnabled(enabled) self.motionEnabled = enabled end
        function widget:SetNormalTexture(texture) self.texture = texture end
        function widget:SetScript(script, callback) self[script] = callback end
        function widget:Show() self.shown = true end
        if kind == "Button" then
            buttons[#buttons + 1] = widget
        elseif kind == "ScrollingMessageFrame" then
            assert(parent == bubble)
            linkMessages = widget
            function widget:SetFontObject() end
            function widget:SetFading() end
            function widget:SetInsertMode() end
            function widget:SetHyperlinksEnabled(enabled) self.hyperlinksEnabled = enabled end
            function widget:AddMessage(message) self.text = message end
            function widget:Clear() self.text = nil end
        else
            bubble = widget
            bubbles[#bubbles + 1] = widget
            function widget:SetClampedToScreen() end
            function widget:SetBackdrop() end
            function widget:SetBackdropColor() end
            function widget:SetBackdropBorderColor() end
            function widget:CreateFontString()
                local body = Label()
                function body:SetWordWrap() end
                function body:SetNonSpaceWrap() end
                function body:GetStringHeight() return 12 end
                function body:GetUnboundedStringWidth() return 96 end
                function body:SetWidth(width) self.width = width end
                return body
            end
        end
        return widget
    end
    local tradeText = "Trade |cnIQ2:|Hitem:1:0::-5|h[Sample]|h|r and |Hitem:2|h|cffa335ee[Another]|r|h"
    local generalText = "General line"
    local generalOrder = 1
    ns.GetRecentChatMessage = function(guid, category)
        if guid ~= speaker.guid or now >= expires then return end
        if category == "tradeChat" then return tradeText, expires, 2 end
        if category == "generalChat" then return generalText, expires, generalOrder end
    end
    ns.FindDirectRecord = function(_, guid)
        if guid == speaker.guid then return record end
    end
    KnownPlayersSettings.knownOnlyNameplates = false
    KnownPlayersSettings.friendlyPlayerClicksOutOfCombat = false
    KnownPlayersSettings.chatBadgeMessageMode = "click"
    KnownPlayersSettings.trackGeneralChat, KnownPlayersSettings.trackTradeChat, KnownPlayersSettings.trackYells = true, true, true
    ns.RefreshKnownNameplates()
    local label = assert(plate.labels[1])
    assert(label.shown and label.text == speaker.name)
    local general, trade, yell = unpack(buttons)
    assert(general.parent == UIParent and trade.parent == UIParent and yell.parent == UIParent)
    assert(general.texture:find("INV_Letter_15", 1, true) and general.relativePoint == "LEFT" and general.anchor == label)
    assert(trade.texture:find("INV_Misc_Coin_01", 1, true) and trade.relativePoint == "RIGHT" and trade.anchor == label)
    assert(yell.texture:find("Ability_Warrior_BattleShout", 1, true) and yell.relativePoint == "LEFT" and yell.anchor == general)
    assert(general.mouseEnabled and trade.mouseEnabled and not yell.mouseEnabled)
    plate.engineScale, frame.name.engineScale = 0.8, 0.6
    function plate:GetEffectiveAlpha() return 0.5 end
    Tick()
    Approx(general.scale, 0.8, "root badge follows the plate scale")
    Approx(general.alpha, 0.5, "root badge follows the plate fade")
    local defaultSize = general.width
    KnownPlayersSettings.chatBadgeSize = 150
    ns.RefreshKnownNameplates()
    Approx(general.width, defaultSize * 1.5, "badge size scales the icon and its click area")
    Approx(trade.width, general.width, "the size applies to every badge")
    KnownPlayersSettings.chatBadgeSize = 100
    ns.RefreshKnownNameplates()
    Approx(general.width, defaultSize, "100 percent restores the standard relative size")
    trade:OnClick()
    assert(bubble.shown and bubble.anchor == label and bubble.body.text == "Trade [Sample] and [Another]")
    assert(not bubble.mouseEnabled and not bubble.body.shown and linkMessages.shown and linkMessages.hyperlinksEnabled)
    assert(linkMessages.text == "Trade |cnIQ2:|Hitem:1:0::-5|h[Sample]|h|r and |cffa335ee|Hitem:2|h[Another]|h|r")
    linkMessages:OnHyperlinkClick("item:1:0::-5", "ignored", "LeftButton")
    assert(#opened == 1 and opened[1].link == "item:1:0::-5" and opened[1].text == "|cnIQ2:|Hitem:1:0::-5|h[Sample]|h|r")
    linkMessages:OnHyperlinkClick("item:3", "", "LeftButton")
    linkMessages:OnHyperlinkClick("spell:1", "", "LeftButton")
    assert(#opened == 1, "Only displayed items may open a tooltip")

    local inspect = SetItemRef
    SetItemRef = nil
    trade:OnClick()
    assert(bubble.body.shown and not linkMessages.shown and bubble.body.text == "Trade [Sample] and [Another]")
    SetItemRef = inspect
    generalText = "General |Hspell:5|h[Spell]|h ||Hitem:6||h[Literal]||h |cnIQ2:[Label]|r"
    general:OnClick()
    assert(bubble.body.shown and bubble.body.text == "General [Spell] ||Hitem:6||h[Literal]||h [Label]")
    assert(not linkMessages.shown and not linkMessages.text)
    linkMessages:OnHyperlinkClick("item:1:0::-5", "", "LeftButton")
    assert(#opened == 1, "A reused bubble must discard its previous item links")
    generalText = "General line"
    now = 105
    Tick()
    assert(not bubble.shown and bubble.body.text == "")
    general:OnClick()
    assert(bubble.shown and bubble.body.text == "General line")
    behind[unit] = true
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, true)
    assert(not bubble.shown and not general.shown and not trade.shown)
    behind[unit] = false
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, false)
    assert(frame.alpha == 1 and frame.name.alpha == 0)
    frame.name.alpha = 1
    redrawName(frame)
    assert(frame.name.alpha == 0 and label.shown)

    KnownPlayersSettings.knownOnlyNameplates = true
    KnownPlayersSettings.trackGeneralChat = false
    KnownPlayersSettings.trackTradeChat = false
    ns.RefreshKnownNameplates()
    assert(frame.alpha == 0 and label.shown and label.text == "Familiar")
    assert(general.shown and trade.shown and general.category == "yell" and trade.category == "yell" and not yell.shown)
    assert(general.relativePoint == "LEFT" and trade.relativePoint == "RIGHT")

    KnownPlayersSettings.trackGeneralChat = true
    KnownPlayersSettings.friendlyPlayerClicksOutOfCombat = true
    KnownPlayersSettings.chatBadgeMessageMode = "off"
    ns.RefreshKnownNameplates()
    assert(general.shown and not general.mouseEnabled)
    general:OnClick()
    assert(not bubble.shown)
    KnownPlayersSettings.chatBadgeMessageMode = "hover"
    KnownPlayersSettings.chatBubbleSeconds = 10
    KnownPlayersSettings.friendlyPlayerClicksOutOfCombat = false
    ns.RefreshKnownNameplates()
    assert(not general.mouseEnabled and general.motionEnabled)
    general:OnClick()
    assert(not bubble.shown)
    general:OnEnter()
    assert(bubble.shown and bubble.body.text == "General line")
    now = 114
    Tick()
    assert(bubble.shown)
    now = 115
    Tick()
    assert(not bubble.shown)
    now = 129
    general:OnEnter()
    assert(bubble.shown)
    now = 130
    Tick()
    assert(not bubble.shown, "A bubble must close when the remembered message expires")
    expires = 160
    ns.RefreshKnownNameplates()
    general:OnEnter()
    assert(bubble.shown)
    KnownPlayersSettings.showChatBadges = false
    ns.RefreshKnownNameplates()
    assert(label.shown and not general.shown and not trade.shown and not bubble.shown)
    assert(KnownPlayersSettings.trackGeneralChat and KnownPlayersSettings.trackYells)
    KnownPlayersSettings.showChatBadges = true
    KnownPlayersSettings.chatBubbleSeconds = 5

    local originalIsUnit, originalGetSelected = UnitIsUnit, C_NamePlate.GetNamePlateForUnit
    local originalTarget, selectedPlate = units.target, nil
    UnitIsUnit = function(a, b) return a == b or (units[a] ~= nil and units[a] == units[b]) end
    C_NamePlate.GetNamePlateForUnit = function() return selectedPlate end
    KnownPlayersSettings.chatBadgeMessageMode = "target"
    KnownPlayersSettings.knownOnlyNameplates = false
    KnownPlayersSettings.trackTradeChat = true
    plates = {}
    units.target = speaker
    ns.OnNameplateTargetChanged()
    assert(not bubble.shown, "Wait for the selected player's nameplate")
    selectedPlate = plate
    Tick(0.1)
    assert(bubble.shown and bubble.body.text == "Trade [Sample] and [Another]")
    assert(not general.mouseEnabled and not general.motionEnabled and linkMessages.shown)
    linkMessages:OnHyperlinkClick("item:1:0::-5", "ignored", "LeftButton")
    assert(#opened == 2, "Item links work in a target bubble")
    now = 132
    behind[unit] = true
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, true)
    assert(not bubble.shown, "Hide the selected player's bubble when their nameplate goes behind the camera")
    behind[unit] = false
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, false)
    assert(bubble.shown, "Show the bubble again for the same target")
    selectedPlate = nil
    Event("NAME_PLATE_UNIT_REMOVED", unit)
    assert(not bubble.shown)
    now, selectedPlate = 134, plate
    Event("NAME_PLATE_UNIT_ADDED", unit)
    assert(bubble.shown, "The timer also survives a nameplate being removed and added again")
    now = 135
    Tick()
    ns.RefreshKnownNameplates()
    assert(not bubble.shown, "A target bubble expires without reopening on refresh")
    units.target = nil
    ns.OnNameplateTargetChanged()
    generalOrder = 3
    units.target = speaker
    ns.OnNameplateTargetChanged()
    assert(bubble.shown and bubble.body.text == "General line", "Reselecting shows the latest message")
    units.target = {name = "Different Player", player = true, guid = "Player-Chat-2"}
    ns.OnNameplateTargetChanged()
    assert(not bubble.shown, "Changing targets closes the previous bubble")
    UnitIsUnit, C_NamePlate.GetNamePlateForUnit, units.target = originalIsUnit, originalGetSelected, originalTarget
    plates = {plate}
    KnownPlayersSettings.chatBadgeMessageMode = "click"
    KnownPlayersSettings.knownOnlyNameplates = true
    KnownPlayersSettings.trackTradeChat = false

    local originalIsKnown = ns.IsKnownOrAssociated
    KnownPlayersSettings.trackYells = false
    ns.RefreshKnownNameplates()
    assert(label.shown and general.mouseEnabled and trade.mouseEnabled
        and general.category == "generalChat" and trade.category == "generalChat")
    trade:OnClick()
    assert(bubble.shown and bubble.body.text == "General line")
    ns.IsKnownOrAssociated = function() return false end
    record.categories = {}
    ns.RefreshKnownNameplates()
    assert(not general.shown and not trade.shown and not bubble.shown)
    ns.IsKnownOrAssociated = originalIsKnown

    local otherPlate, otherFrame = Plate(), UnitFrame()
    local other = {name = "Another Speaker", player = true, guid = "Player-Chat-Other"}
    Bind(otherPlate, otherFrame, "nameplateOtherSpeaker", other)
    plates = {plate, otherPlate}
    KnownPlayersSettings.knownOnlyNameplates = false
    KnownPlayersSettings.trackTradeChat = true
    KnownPlayersSettings.chatBadgeMessageMode = "visible"
    record.categories = {generalChat = true, tradeChat = true}
    local otherRecord = {categories = {generalChat = true}}
    ns.FindDirectRecord = function(_, guid) return guid == speaker.guid and record or otherRecord end
    ns.GetRecentChatMessage = function(guid, category)
        if guid == speaker.guid and category == "tradeChat" and now < 149 then return "Newest line", 149, 10 end
        if guid == speaker.guid and category == "generalChat" and now < 150 then return "Older line", 150, 9 end
        if guid == other.guid and category == "generalChat" and now < 152 then return "Other line", 152, 11 end
    end
    ns.RefreshKnownNameplates()
    local speakerBubble, otherBubble
    for _, shownBubble in ipairs(bubbles) do
        if shownBubble.anchor == label then speakerBubble = shownBubble end
        if shownBubble.anchor == otherPlate.labels[1] then otherBubble = shownBubble end
    end
    assert(speakerBubble and speakerBubble.shown and speakerBubble.body.text == "Newest line")
    assert(otherBubble and otherBubble.shown and otherBubble.body.text == "Other line")
    behind[unit] = true
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, true)
    assert(not speakerBubble.shown and otherBubble.shown)
    now, behind[unit] = 148, false
    Event("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", unit, false)
    assert(speakerBubble.shown and speakerBubble.body.text == "Newest line", "Visible bubbles outlast Bubble duration")
    now = 149
    Tick()
    assert(speakerBubble.shown and speakerBubble.body.text == "Older line")
    now = 150
    Tick()
    assert(not speakerBubble.shown and otherBubble.shown)
    now = 152
    Tick()
    assert(not otherBubble.shown)
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateOtherSpeaker")
    plates = {plate}

    Bind(plate, frame, unit, {name = "Unmarked Player", player = true})
    KnownPlayersSettings.knownOnlyNameplates = false
    ns.RefreshKnownNameplates()
    assert(not label.shown and not bubble.shown and frame.alpha == 1 and frame.name.alpha == 1)
    KnownPlayersSettings.trackGeneralChat, KnownPlayersSettings.trackYells, KnownPlayersSettings.trackTradeChat = false, false, false
    ns.FindDirectRecord, ns.GetRecentChatMessage = nil, nil
    CreateFrame, time, UIParent = originalCreateFrame, originalTime, originalUIParent
    SetItemRef = originalSetItemRef
end

-- Hostile creature settings change native regions without hiding the cast bar.
do
    local originalReaction, originalEnemy = UnitReaction, UnitIsEnemy
    local originalCategory, originalColor = ns.GetNameplateCategory, ns.GetNameplateCategoryColor
    local originalAddOns = C_AddOns
    local mobPlate, neutralPlate, enemyPlate = Plate(), Plate(), Plate()
    local mobFrame, neutralFrame, enemyFrame = UnitFrame(), UnitFrame(), UnitFrame()
    mobFrame.CastBarsContainer, mobFrame.castBar = Label(), Label()
    mobFrame.castBar:SetPoint("TOPLEFT", mobFrame.CastBarsContainer, "TOPLEFT", 0, 0)
    mobFrame.castBar.Text = Label()
    mobFrame.castBar.Text:SetPoint("TOP", mobFrame.castBar, "BOTTOM", 0, 0)
    local function AnchoredIcon(parent, point, relative, relativePoint, x, y)
        local icon = Label()
        function icon:GetParent() return parent end
        function icon:GetNumPoints() return 1 end
        icon:SetPoint(point, relative, relativePoint, x, y)
        return icon
    end
    function mobFrame.name:GetCenter() error("screen coordinates are unavailable") end
    local level = AnchoredIcon(mobFrame, "CENTER", mobFrame.healthBar, "RIGHT", -11, 0)
    local difficulty = AnchoredIcon(mobFrame, "LEFT", mobFrame.healthBar, "RIGHT", 2, 3)
    local quest = AnchoredIcon(mobPlate, "LEFT", mobPlate, "LEFT", 8, -4)
    local unrelated = AnchoredIcon(mobPlate, "LEFT", mobPlate, "LEFT", 8, -9)
    quest.Icon, quest.lastIcon, quest.engineScale = Label(), "QuestieLoot", 0.75
    mobFrame.LevelFrame, mobFrame.PlayerLevelDiffFrame = level, difficulty
    function difficulty:GetNumPoints() return 2 end
    function mobPlate:GetChildren() return unrelated, quest end
    C_AddOns = {IsAddOnLoaded = function(name) return name == "Questie" end}
    Bind(mobPlate, mobFrame, "nameplateHostile", {name = "Synthetic Wolf", npc = true, reaction = 2})
    Bind(neutralPlate, neutralFrame, "nameplateNeutral", {name = "Synthetic Elk", npc = true, reaction = 4})
    Bind(enemyPlate, enemyFrame, "nameplateEnemy", {name = "Enemy Player", player = true, reaction = 2,
        guid = "Player-Synthetic-Enemy"})
    UnitReaction = function(unit) return units[unit] and units[unit].reaction end
    UnitIsEnemy = function(_, unit) return units[unit] and units[unit].reaction == 2 end
    local enemyCategory
    ns.GetNameplateCategory = function(_, guid, enemyOnly)
        if guid == "Player-Synthetic-Enemy" and enemyOnly then return enemyCategory end
    end
    ns.GetNameplateCategoryColor = function() return {1, 0.5, 0.2} end
    plates = {mobPlate, neutralPlate, enemyPlate}

    local settings = KnownPlayersSettings
    settings.knownOnlyNameplates = true
    settings.hostileCreatureNameMode, settings.hostileCreatureHealthBarMode = "default", "default"
    ns.RefreshKnownNameplates()
    assert(enemyPlate:IsShown() and enemyFrame:GetAlpha() == 1 and enemyFrame.name.color[1] == 0.3)
    assert(mobFrame.name:IsShown() and mobFrame.healthBar:IsShown())
    assert(level.y == 0 and difficulty.y == 3 and quest.y == -4)
    enemyCategory = "rival"
    ns.RefreshKnownNameplates()
    assert(enemyPlate:IsShown() and enemyFrame.name.color[1] == 1)
    settings.knownOnlyNameplates = false
    ns.RefreshKnownNameplates()
    assert(enemyFrame.name.color[1] == 1)

    settings.hostileCreatureNameMode, settings.hostileCreatureHealthBarMode = "hide", "combat"
    settings.hostileCreatureColorMode, settings.hostileCreatureNameColor = "custom", {0.9, 0.5, 0.1}
    ns.RefreshKnownNameplates()
    assert(not mobFrame.name:IsShown() and not mobFrame.healthBar:IsShown() and mobFrame.castBar:IsShown())
    assert(mobFrame.name.color[1] == 0.9 and neutralFrame.name:IsShown() and neutralFrame.healthBar:IsShown())
    assert(level.y == 0 and difficulty.y == 3 and quest.y == -4, "a hidden name has no icon alignment")
    settings.hostileCreatureNameMode = "show"
    ns.RefreshKnownNameplates()
    local compactName = assert(mobPlate.labels[1])
    assert(compactName:IsShown() and compactName.anchor == mobFrame.healthBar and compactName.y == 0)
    assert(mobFrame.name:GetAlpha() == 0 and level.y == 0 and difficulty.y == 3)
    assert(quest.anchor == mobFrame.healthBar and quest.y == 0 and quest.x == 8 and unrelated.y == -9)
    assert(mobFrame.castBar:IsShown() and mobFrame.castBar.anchor == mobFrame.CastBarsContainer)
    assert(mobFrame.castBar.Text:IsShown() and mobFrame.castBar.Text.anchor == mobFrame.castBar)
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(mobFrame.healthBar:IsShown() and mobFrame.name:IsShown())
    assert(not compactName:IsShown() and mobFrame.name:GetAlpha() == 1)
    assert(level.y == 0 and difficulty.y == 3 and quest.anchor == mobPlate and quest.y == -4)
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    assert(not mobFrame.healthBar:IsShown())
    quest:SetPoint("LEFT", mobPlate, "LEFT", 5, -7)
    ns.RefreshKnownNameplates()
    assert(quest.anchor == mobFrame.healthBar and quest.y == 0 and quest.x == 5,
        "align a Questie icon after its profile moves it")
    Event("NAME_PLATE_UNIT_REMOVED", "nameplateHostile")
    assert(mobFrame.healthBar:IsShown() and mobFrame.name:IsShown() and mobFrame.name.color[1] == 0.3)
    assert(level.y == 0 and difficulty.y == 3 and quest.anchor == mobPlate and quest.x == 5 and quest.y == -7)

    mobFrame.healthBar:Hide()
    mobFrame.name:Hide()
    settings.hostileCreatureNameMode, settings.hostileCreatureHealthBarMode = "show", "always"
    ns.RefreshKnownNameplates()
    assert(mobFrame.healthBar:IsShown() and mobFrame.name:IsShown())
    settings.hostileCreatureNameMode, settings.hostileCreatureHealthBarMode = "default", "default"
    settings.hostileCreatureColorMode = "default"
    ns.RefreshKnownNameplates()
    assert(not mobFrame.healthBar:IsShown() and not mobFrame.name:IsShown())
    plates = {}
    ns.RefreshKnownNameplates()
    UnitReaction, UnitIsEnemy = originalReaction, originalEnemy
    ns.GetNameplateCategory, ns.GetNameplateCategoryColor = originalCategory, originalColor
    C_AddOns = originalAddOns
end

-- Accept the client's float round-trip while rolling back significant changes.
do
    Enum = {NamePlateType = {Friendly = 0, Enemy = 1}}
    local hitTestInsets = {[0] = {1, 2, 3, 4}, [1] = {5, 6, 7, 8}}
    local roundedInset = 999.99993896484
    local clampEnemy, writes = true, 0
    function C_NamePlateManager.GetNamePlateHitTestInsets(plateType) return unpack(hitTestInsets[plateType]) end
    function C_NamePlateManager.SetNamePlateHitTestInsets(plateType, ...)
        local insets = {...}
        for side = 1, 4 do
            if insets[side] == 1000 then insets[side] = roundedInset end
        end
        if clampEnemy and plateType == 1 and insets[1] > 100 then insets[1] = 50 end
        hitTestInsets[plateType] = insets
        writes = writes + 1
    end
    KnownPlayersSettings.friendlyNPCClicksOutOfCombat, KnownPlayersSettings.friendlyNPCClicksInCombat = true, true
    KnownPlayersSettings.enemyClicksOutOfCombat, KnownPlayersSettings.enemyClicksInCombat = true, true
    KnownPlayersSettings.friendlyPlayerClicksOutOfCombat = true
    KnownPlayersSettings.friendlyPlayerClicksInCombat = true
    assert(ns.SetNameplatesClickable("enemy", false, false))
    assert(not ns.SetNameplatesClickable("enemy", true, false) and KnownPlayersSettings.enemyClicksInCombat)
    assert(hitTestInsets[0][1] == 1 and hitTestInsets[1][1] == 5 and not KnownPlayersSettings.nameplateClickInsetsBackup)

    clampEnemy, combat = false, true
    local beforeCombat = writes
    assert(not ns.SetNameplatesClickable("friendlyNPC", false, false) and writes == beforeCombat
        and KnownPlayersSettings.friendlyNPCClicksOutOfCombat)
    combat = false
    assert(ns.SetNameplatesClickable("friendlyPlayer", false, false))
    assert(ns.SetNameplatesClickable("friendlyPlayer", true, false))
    assert(hitTestInsets[0][1] == 1, "player-only click-through must leave the global friendly inset untouched")
    assert(ns.SetNameplatesClickable("friendlyNPC", false, false))
    assert(hitTestInsets[0][1] == 1, "mixed friendly NPC preferences use per-plate clicks")
    assert(ns.SetNameplatesClickable("friendlyNPC", true, false))
    assert(not KnownPlayersSettings.friendlyNPCClicksInCombat and KnownPlayersSettings.enemyClicksInCombat)
    assert(hitTestInsets[0][1] == roundedInset and hitTestInsets[1][4] == 8)
    assert(ns.SetNameplatesClickable("enemy", true, false))
    assert(hitTestInsets[0][1] == roundedInset and hitTestInsets[1][4] == roundedInset)
    hitTestInsets[0] = {11, 12, 13, 14}
    assert(ns.SetNameplatesClickable("friendlyNPC", true, true) and hitTestInsets[1][4] == roundedInset)
    assert(ns.SetNameplatesClickable("enemy", true, true))
    assert(hitTestInsets[0][1] == 11 and hitTestInsets[1][4] == 8, "preserve an externally changed hit area")

    plates = {}
    KnownPlayersSettings.friendlyNPCClicksOutOfCombat, KnownPlayersSettings.friendlyNPCClicksInCombat = false, false
    KnownPlayersSettings.enemyClicksOutOfCombat, KnownPlayersSettings.enemyClicksInCombat = false, false
    Event("PLAYER_ENTERING_WORLD")
    assert(hitTestInsets[0][1] > 100 and hitTestInsets[1][4] > 100)
    Event("PLAYER_LOGOUT")
    assert(hitTestInsets[0][1] == 11 and hitTestInsets[1][4] == 8)
    assert(not KnownPlayersSettings.friendlyNPCClicksInCombat and not KnownPlayersSettings.enemyClicksInCombat
        and not KnownPlayersSettings.nameplateClickInsetsBackup)
end

-- Combat changes the addon-owned click area without writing to a locked plate.
do
    local createFrame, isFriend = CreateFrame, UnitIsFriend
    local settings = KnownPlayersSettings
    settings.friendlyNPCClicksOutOfCombat, settings.friendlyNPCClicksInCombat = true, true
    settings.enemyClicksOutOfCombat, settings.enemyClicksInCombat = true, true
    settings.friendlyPlayerClicksOutOfCombat, settings.friendlyPlayerClicksInCombat = true, false

    CreateFrame = function(_, _, parent)
        local proxy = {parent = parent}
        function proxy:ClearAllPoints() self.points = {} end
        function proxy:SetPoint(point, relativeTo, relativePoint, offsetX, offsetY)
            self.points[point] = {relativeTo, relativePoint, offsetX, offsetY}
        end
        return proxy
    end
    UnitIsFriend = function(_, unit) return units[unit].friendly == true end

    local function ClickPlate(unit, isPlayer, friendly)
        local plate, frame = Plate(), UnitFrame()
        local native = {
            {point = "TOPLEFT", relativeTo = frame.name, relativePoint = "TOPLEFT", offsetX = -5, offsetY = 2},
            {point = "BOTTOMRIGHT", relativeTo = frame.healthBar, relativePoint = "BOTTOMRIGHT", offsetX = 4, offsetY = -2},
        }
        plate.hitPoints = native
        function plate:CanChangeHitTestPoints() return not combat or self.justAssigned == true end
        function plate:GetHitTestPoints() return self.hitPoints end
        function plate:SetHitTestPoints(points)
            assert(self:CanChangeHitTestPoints(), "protected hit-test write during combat")
            self.hitPoints = points
        end
        function plate:SetAllHitTestPoints(proxy) self:SetHitTestPoints({{relativeTo = proxy}}) end
        Bind(plate, frame, unit, {name = "Test Plate", player = isPlayer, friendly = friendly})
        return plate, native
    end

    local player, original = ClickPlate("nameplate91", true, true)
    local npc, npcPoints = ClickPlate("nameplate92", false, true)
    local enemy, enemyPoints = ClickPlate("nameplate93", true, false)
    plates = {player, npc, enemy}
    Event("PLAYER_ENTERING_WORLD")
    local proxy = player.hitPoints[1].relativeTo
    assert(proxy.parent == player and proxy.points.TOPLEFT[1] == original[1].relativeTo)

    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(player.hitPoints[1].relativeTo == proxy and proxy.points.TOPLEFT[1] == player
        and proxy.points.BOTTOMRIGHT[2] == "TOPLEFT", "prebound click area should collapse in combat")
    assert(npc.hitPoints == npcPoints and enemy.hitPoints == enemyPoints)

    local fresh, freshPoints = ClickPlate("nameplate94", true, true)
    local getPlate = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(unit) if unit == "nameplate94" then return fresh end end
    fresh.justAssigned = true
    Event("NAME_PLATE_UNIT_ADDED", "nameplate94")
    fresh.justAssigned = false
    C_NamePlate.GetNamePlateForUnit = getPlate
    assert(fresh.hitPoints[1].relativeTo.points.TOPLEFT[1] == fresh, "apply click-through to a newly assigned combat plate")

    combat = false
    Event("PLAYER_REGEN_ENABLED")
    Event("NAME_PLATE_UNIT_REMOVED", "nameplate94")
    assert(fresh.hitPoints == freshPoints, "restore the native area when a plate is released")
    assert(proxy.points.TOPLEFT[1] == original[1].relativeTo and proxy.points.BOTTOMRIGHT[3] == 4)
    local enemyNPC, enemyNPCPoints = ClickPlate("nameplate95", false, false)
    plates[#plates + 1] = enemyNPC
    assert(ns.SetNameplatesClickable("enemy", true, false))
    local enemyProxy = enemy.hitPoints[1].relativeTo
    local enemyNPCProxy = enemyNPC.hitPoints[1].relativeTo
    assert(enemyProxy.points.TOPLEFT[1] == enemyPoints[1].relativeTo
        and enemyNPCProxy.points.TOPLEFT[1] == enemyNPCPoints[1].relativeTo)
    assert(ns.SetNameplatesClickable("friendlyNPC", true, false))
    local npcProxy = npc.hitPoints[1].relativeTo
    assert(npcProxy.points.TOPLEFT[1] == npcPoints[1].relativeTo)
    assert(ns.SetNameplatesClickable("friendlyPlayer", false, false) and proxy.points.TOPLEFT[1] == player)
    assert(ns.SetNameplatesClickable("friendlyPlayer", true, true))
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    assert(proxy.points.BOTTOMRIGHT[1] == original[2].relativeTo, "combat can also restore clicks")
    assert(enemyProxy.points.TOPLEFT[1] == enemy and enemyNPCProxy.points.TOPLEFT[1] == enemyNPC
        and npcProxy.points.TOPLEFT[1] == npc, "friendly NPC and enemy clicks can switch independently of friendly players")
    combat = false
    Event("PLAYER_REGEN_ENABLED")
    assert(enemyProxy.points.TOPLEFT[1] == enemyPoints[1].relativeTo
        and enemyNPCProxy.points.TOPLEFT[1] == enemyNPCPoints[1].relativeTo
        and npcProxy.points.TOPLEFT[1] == npcPoints[1].relativeTo)
    assert(ns.SetNameplatesClickable("friendlyPlayer", false, true) and player.hitPoints == original)
    assert(ns.SetNameplatesClickable("friendlyNPC", true, true) and npc.hitPoints == npcPoints)
    assert(ns.SetNameplatesClickable("enemy", true, true)
        and enemy.hitPoints == enemyPoints and enemyNPC.hitPoints == enemyNPCPoints)

    plates = {}
    ns.RefreshKnownNameplates()
    CreateFrame, UnitIsFriend = createFrame, isFriend
end

print("Nameplate lifecycle, frame hiding, scaling, click areas, and settings restoration checks passed.")
