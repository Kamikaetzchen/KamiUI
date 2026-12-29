local _, addon = ...
local PetPane = addon.PetPane
local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components

local Module = UI:NewModule("Characters", "KamiUI_Characters")


local Layout = UI.Layout.Characters
local CONTENT_INSET = Styles.Metrics.windowContentInset
local CONTENT_GAP = Styles.Metrics.windowContentGap
local LIST_PANE_WIDTH = Layout.LEFT_PANE_WIDTH - Layout.BORDER_INSET
    - CONTENT_INSET
local SIDEBAR_WIDTH = Layout.RIGHT_PANE_WIDTH + Layout.BORDER_INSET
    - CONTENT_INSET

local CHARACTER_DATABASE_DEFAULTS = {
    data = {},
}

local function GetDatabase()
    return UI:GetDatabase("characters", CHARACTER_DATABASE_DEFAULTS)
end

local function ImportLegacyBagCharacters()
    local bagCharacters = KamiUIDB
        and KamiUIDB.bags
        and KamiUIDB.bags.characters

    if type(bagCharacters) ~= "table" then
        return
    end

    local characters = GetDatabase().data

    for key, legacy in pairs(bagCharacters) do
        if type(legacy) == "table" then
            local character = characters[key] or {}

            if character.name == nil then
                character.name = legacy.name
            end

            if character.firstName == nil then
                character.firstName = legacy.firstName
            end

            if character.surname == nil then
                character.surname = legacy.surname
            end

            if character.classFile == nil then
                character.classFile = legacy.classFile
            end

            if character.realm == nil then
                character.realm = legacy.realm
            end

            if character.money == nil then
                character.money = legacy.money
            end

            if character.updated == nil then
                character.updated = legacy.updated
            end

            if character.name then
                characters[key] = character
            end
        end
    end
end

local function UpdateCurrentCharacter()
    local db = GetDatabase()
    local key = UI:GetCurrentCharacterKey()
    local firstName, surname, fullName = UI:GetCurrentCharacterNames()
    local className, classFile = UnitClass("player")
    local character = db.data[key] or {}

    character.name = fullName
    character.firstName = firstName
    character.surname = surname
    character.className = className
    character.classFile = classFile
    character.level = UnitLevel and UnitLevel("player") or character.level or 0
    local realm = GetRealmName and GetRealmName() or ""
    if type(realm) == "string" and realm ~= "" then
        character.realm = realm
    end
    character.money = GetMoney and GetMoney() or character.money or 0

    -- Store live progress for the account roster. A capped-level character
    -- has no XP-to-next-level value, so the dashboard displays a dash.
    if UnitXP and UnitXPMax then
        local xp = UnitXP("player")
        local xpMax = UnitXPMax("player")
        if UI:CanAccessValue(xp) and UI:CanAccessValue(xpMax)
            and type(xp) == "number" and type(xpMax) == "number"
        then
            character.xp = xp
            character.xpMax = xpMax
        end
    end
    character.updated = time and time() or 0

    db.data[key] = character

    return key, character
end

function Module:GetCurrentCharacterKey()
    return UI:GetCurrentCharacterKey()
end

function Module:GetCurrentCharacter()
    local key = UI:GetCurrentCharacterKey()

    return key, GetDatabase().data[key]
end

-- Per-character Auto Equip defaults to enabled.
local function AutoEquipEnabled(character)
    return not character or character.autoEquipEnabled ~= false
end

function Module:IsAutoEquipEnabled()
    local _, character = self:GetCurrentCharacter()
    return AutoEquipEnabled(character)
end

function Module:SetAutoEquipEnabled(enabled)
    local _, character = self:GetCurrentCharacter()
    if not character then return end
    character.autoEquipEnabled = enabled == true
    if self.RefreshAutoEquipment then
        self:RefreshAutoEquipment()
    end
end

function Module:GetCharacter(key)
    return key and GetDatabase().data[key] or nil
end

function Module:GetCharacters()
    return GetDatabase().data
end

function Module:GetSortedCharacters()
    local characters = {}

    for key, character in pairs(GetDatabase().data) do
        characters[#characters + 1] = {
            key = key,
            character = character,
        }
    end

    return UI:SortCharacterEntries(characters)
end

function Module:UpdateCurrentCharacter()
    return UpdateCurrentCharacter()
end

function Module:GetViewedCharacter()
    local currentKey = UI:GetCurrentCharacterKey()
    local key = self.viewCharacterKey or currentKey

    return key, GetDatabase().data[key], key == currentKey
end

function Module:SetViewedCharacter(key)
    local currentKey = UI:GetCurrentCharacterKey()

    self.viewCharacterKey = key == currentKey and nil or key

    if self.frame then
        if self.CloseEquipmentFlyout then
            self:CloseEquipmentFlyout()
        end
        self.frame.page = "character"

        if self.frame.characterMenu then
            self.frame.characterMenu:Hide()
        end

        self:Refresh()
    end
end

local SLOT_LAYOUT = {
    -- left column
    { key = "HeadSlot",          label = "Head",      side = "LEFT",  row = 1 },
    { key = "NeckSlot",          label = "Neck",      side = "LEFT",  row = 2 },
    { key = "ShoulderSlot",      label = "Shoulder",  side = "LEFT",  row = 3 },
    { key = "BackSlot",          label = "Back",      side = "LEFT",  row = 4 },
    { key = "ChestSlot",         label = "Chest",     side = "LEFT",  row = 5 },
    { key = "ShirtSlot",         label = "Shirt",     side = "LEFT",  row = 6 },
    { key = "TabardSlot",        label = "Tabard",    side = "LEFT",  row = 7 },
    { key = "WristSlot",         label = "Wrist",     side = "LEFT",  row = 8 },

    -- right column
    { key = "HandsSlot",         label = "Hands",     side = "RIGHT", row = 1 },
    { key = "WaistSlot",         label = "Waist",     side = "RIGHT", row = 2 },
    { key = "LegsSlot",          label = "Legs",      side = "RIGHT", row = 3 },
    { key = "FeetSlot",          label = "Feet",      side = "RIGHT", row = 4 },
    { key = "Finger0Slot",       label = "Ring",      side = "RIGHT", row = 5 },
    { key = "Finger1Slot",       label = "Ring",      side = "RIGHT", row = 6 },
    { key = "Trinket0Slot",      label = "Trinket",   side = "RIGHT", row = 7 },
    { key = "Trinket1Slot",      label = "Trinket",   side = "RIGHT", row = 8 },

    -- bottom row
    { key = "MainHandSlot",      label = "Main Hand", side = "BOTTOM", column = 1 },
    { key = "SecondaryHandSlot", label = "Off Hand",  side = "BOTTOM", column = 2 },
    { key = "RangedSlot",        label = "Ranged",    side = "BOTTOM", column = 3 },
    { key = "AmmoSlot",          label = "Ammo",      side = "BOTTOM", column = 4, size = 24 },
}

local function GetFullPlayerName()
    local _, _, fullName = UI:GetCurrentCharacterNames()

    return fullName
end

local function GetSlotID(slotKey)
    if not GetInventorySlotInfo then
        return nil
    end

    return GetInventorySlotInfo(slotKey)
end

function Module:GetLiveEquippedItemLevel()
    local _, equipped = UI:SafeCall(GetAverageItemLevel)
    if not UI:CanAccessValue(equipped) or type(equipped) ~= "number"
        or equipped ~= equipped or equipped < 0
        or equipped == math.huge then return nil end
    return equipped
end

local function CaptureItemLevels()
    local _, character = Module:GetCurrentCharacter()
    if not character then return end

    local equipped = Module:GetLiveEquippedItemLevel()
    if equipped == nil then return end
    character.equippedItemLevel = equipped

    -- Build a fresh roster only if the full native enumeration is readable.
    -- This keeps deleted sets out of the cache without losing known values
    -- when the client temporarily restricts access to equipment data.
    if not C_EquipmentSet or not C_EquipmentSet.GetEquipmentSetIDs
        or not C_EquipmentSet.GetEquipmentSetInfo then return end
    local ids = UI:SafeCall(C_EquipmentSet.GetEquipmentSetIDs)
    if not UI:CanAccessValue(ids) or type(ids) ~= "table" then return end

    local previous = character.equipmentSetItemLevels or {}
    local sets = {}
    for _, id in ipairs(ids) do
        if not UI:CanAccessValue(id) or type(id) ~= "number" then return end
        local name, _, _, isEquipped = UI:SafeCall(
            C_EquipmentSet.GetEquipmentSetInfo, id)
        if not UI:CanAccessValue(name) or type(name) ~= "string"
            or name == "" then return end

        if name:match("^%s*(.-)%s*$"):lower() ~= "naked" then
            if not UI:CanAccessValue(isEquipped)
                or type(isEquipped) ~= "boolean" then return end
            local old = previous[id]
            sets[id] = {
                name = name,
                itemLevel = isEquipped and equipped
                    or (old and old.itemLevel),
                isEquipped = isEquipped,
            }
        end
    end
    character.equipmentSetItemLevels = sets
    addon.EquipmentSets.Capture(character, ids)
end

-- Equipment swaps can emit several slot events before the native set state
-- settles. Coalesce them and read the actual current state outside combat.
local itemLevelCaptureGeneration = 0
local function QueueItemLevelCapture()
    itemLevelCaptureGeneration = itemLevelCaptureGeneration + 1
    local generation = itemLevelCaptureGeneration
    local function CaptureSettled()
        if generation ~= itemLevelCaptureGeneration then return end
        UI:RunOutOfCombat("characters.itemLevels", function()
            if generation ~= itemLevelCaptureGeneration then return end
            CaptureItemLevels()
            Module:RefreshSetBankState()
            local account = UI:GetModule("Account")
            if account and account.RefreshCharacterRows then
                account:RefreshCharacterRows()
            end
        end)
    end

    -- Some clients update the derived item level after the slot event.
    C_Timer.After(0.1, CaptureSettled)
    C_Timer.After(0.5, CaptureSettled)
end

local function SaveCurrentEquipmentSnapshot()
    local _, character = UpdateCurrentCharacter()

    if not character then
        return
    end

    QueueItemLevelCapture()
    character.equipment = character.equipment or {}

    for _, definition in ipairs(SLOT_LAYOUT) do
        local slotID = GetSlotID(definition.key)
        local texture = slotID
            and GetInventoryItemTexture
            and GetInventoryItemTexture("player", slotID)
        local link = slotID
            and GetInventoryItemLink
            and GetInventoryItemLink("player", slotID)
        local quality = slotID
            and GetInventoryItemQuality
            and GetInventoryItemQuality("player", slotID)

        if texture or link then
            character.equipment[definition.key] = {
                icon = texture,
                link = link,
                quality = quality,
                isBound = UI:GetEquipmentItemBound(slotID),
            }
        else
            character.equipment[definition.key] = nil
        end
    end
end

local function TrimTitleLabel(title)
    if not title or title == "" then
        return "No Title"
    end

    local label = string.gsub(title, "%%s", "")
    label = string.gsub(label, "^%s+", "")
    label = string.gsub(label, "%s+$", "")
    label = string.gsub(label, "^,%s*", "")
    label = string.gsub(label, "%s*,%s*$", "")

    return label ~= "" and label or "No Title"
end

local function GetKnownTitles()
    local titles = {
        {
            id = -1,
            label = "No Title",
        },
    }

    if not GetNumTitles or not IsTitleKnown or not GetTitleName then
        return titles
    end

    for id = 1, GetNumTitles() do
        if IsTitleKnown(id) then
            titles[#titles + 1] = {
                id = id,
                label = TrimTitleLabel(GetTitleName(id)),
            }
        end
    end

    table.sort(titles, function(a, b)
        if a.id == -1 then
            return true
        elseif b.id == -1 then
            return false
        end

        return a.label < b.label
    end)

    return titles
end

local function GetTitledPlayerName()
    local name = GetFullPlayerName()
    local current = GetCurrentTitle and GetCurrentTitle() or -1

    if current and current > 0 and GetTitleName then
        local title = GetTitleName(current)

        if title and string.find(title, "%%s") then
            local ok, formatted = pcall(string.format, title, name)

            if ok and formatted then
                return formatted
            end
        end
    end

    return name
end

local UpdateEquipmentIgnoreOverlays
local LoadEquipmentIgnoreState
local ApplyEquipmentIgnoreState

-- Limit confirmation to a Shift-click that targets a live equipped
-- item with an active enchanting spell. No saved permission or timer.
local ENCHANT_REPLACEMENT_POPUPS = {
    "REPLACE_ENCHANT",
    "REPLACE_TRADESKILL_ENCHANT",
}

local function IsEquipmentSpellTargeting()
    local targeting = UI:SafeCall(SpellIsTargeting)
    if not UI:CanAccessValue(targeting) or not targeting then return false end
    local enchanting = C_Spell
        and UI:SafeCall(C_Spell.TargetSpellIsEnchanting)
    if UI:CanAccessValue(enchanting) and enchanting == true then
        return true
    end
    local itemTarget = UI:SafeCall(SpellCanTargetItem)
    return UI:CanAccessValue(itemTarget)
        and (itemTarget == true or itemTarget == 1)
end

local function ShiftEnchantEquipmentSlot(slotID)
    if not IsShiftKeyDown or not IsShiftKeyDown()
        or (IsAltKeyDown and IsAltKeyDown())
        or (IsControlKeyDown and IsControlKeyDown())
        or (InCombatLockdown and InCombatLockdown())
        or not C_Spell or not C_Spell.TargetSpellIsEnchanting then
        return false
    end

    local enchanting = UI:SafeCall(C_Spell.TargetSpellIsEnchanting)
    if not UI:CanAccessValue(enchanting) or enchanting ~= true then
        return false
    end

    local link = GetInventoryItemLink("player", slotID)
    if not UI:CanAccessValue(link) or not link then
        return false
    end

    -- Only accept a popup created by this exact pickup call. Never
    -- confirm an already-open dialog or another type of popup.
    local canConfirm = type(StaticPopup_FindVisible) == "function"
        and type(StaticPopup_OnClick) == "function"
    if canConfirm then
        for _, which in ipairs(ENCHANT_REPLACEMENT_POPUPS) do
            if StaticPopup_FindVisible(which) then return true end
        end
    end

    PickupInventoryItem(slotID)

    if canConfirm then
        for _, which in ipairs(ENCHANT_REPLACEMENT_POPUPS) do
            local dialog = StaticPopup_FindVisible(which)
            if dialog and dialog:IsShown() then
                -- Use Blizzard's existing handler, not a synthetic click
                -- or a replacement of the native dialog definition.
                StaticPopup_OnClick(dialog, 1)
                break
            end
        end
    end
    return true
end

local function CreateEquipmentSlot(parent, definition)
    local slotSize = definition.size or Layout.SLOT_SIZE
    local button = Components:CreateItemSlot(parent, {
        -- Uses Blizzard's protected item action handler outside combat,
        -- without making the entire movable character window protected.
        template = "InsecureActionButtonTemplate",
        metallic = true,
        size = slotSize,
        borderColor = Palette.emptyBorder,
        label = definition.label,
        labelFontSize = 8,
        labelColor = { 0.45, 0.45, 0.48, 1 },
        highlight = false,
    })

    button:RegisterForClicks(
        "LeftButtonUp",
        "RightButtonUp",
        "MiddleButtonUp"
    )
    button:RegisterForDrag("LeftButton")
    -- The native action handler uses the equipment-slot number on right click.
    -- The left/middle buttons remain our usual pickup/equipment-set controls.
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("item2", tostring(GetSlotID(definition.key) or 0))

    local ignoreOverlay = button:CreateTexture(nil, "OVERLAY", nil, 3)
    ignoreOverlay:SetPoint("CENTER")
    ignoreOverlay:SetSize(
        math.max(16, math.floor(slotSize * 0.62)),
        math.max(16, math.floor(slotSize * 0.62))
    )
    ignoreOverlay:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    ignoreOverlay:SetAlpha(0.95)
    ignoreOverlay:Hide()
    button.KamiIgnoreOverlay = ignoreOverlay

    button.slotKey = definition.key
    button.slotID = GetSlotID(definition.key)
    button.KamiEquipmentSide = definition.side
    -- Keep the secure template's own OnClick handler intact. The PostClick
    -- script manages only our custom left/middle interactions.
    button:SetAttribute("type2", "item")

    local cooldown = CreateFrame("Cooldown", nil, button,
        "CooldownFrameTemplate")
    cooldown:SetAllPoints(button.icon or button)
    cooldown:SetFrameLevel(button:GetFrameLevel() + 1)
    cooldown:EnableMouse(false)
    cooldown:SetDrawSwipe(true)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    if cooldown.SetSwipeColor then
        cooldown:SetSwipeColor(0, 0, 0, 0.65)
    end
    if cooldown.GetCountdownFontString then
        local countdown = cooldown:GetCountdownFontString()
        if countdown then
            local font, _, flags = GameFontNormalSmall:GetFont()
            if font then
                countdown:SetFont(font, 11, flags)
            end
        end
    end
    button.KamiCooldown = cooldown

    button:SetScript("OnEnter", function(self)
        if not self.slotID then
            return
        end

        local _, _, isCurrent = Module:GetViewedCharacter()

        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")

        if isCurrent then
            if GameTooltip:SetInventoryItem("player", self.slotID) then
                GameTooltip:Show()
            else
                GameTooltip:SetText(self.slotKey)
                GameTooltip:Show()
            end
        elseif self.cachedLink then
            GameTooltip:SetHyperlink(self.cachedLink)
            GameTooltip:Show()
        else
            GameTooltip:SetText(self.slotKey)
            GameTooltip:Show()
        end
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    button:HookScript("PostClick", function(self, mouseButton)
        local _, _, isCurrent = Module:GetViewedCharacter()

        if not self.slotID then return end
        if mouseButton == "LeftButton" then
            if isCurrent and ShiftEnchantEquipmentSlot(self.slotID) then
                return
            end
            -- Target enchants/oils/stones/kits on a live equipped item
            -- without opening the equipment flyout. Normal clicks leave
            -- native overwrite confirmations intact.
            if isCurrent and IsEquipmentSpellTargeting()
                and not IsModifiedClick() and not IsShiftKeyDown()
                and not IsControlKeyDown() and not IsAltKeyDown() then
                if not InCombatLockdown() then
                    local link = UI:SafeCall(GetInventoryItemLink,
                        "player", self.slotID)
                    if UI:CanAccessValue(link) and link then
                        PickupInventoryItem(self.slotID)
                    end
                end
                return
            end
            if UI:CanAuctionItemSearch(mouseButton) then
                local link = self.cachedLink
                if isCurrent then
                    link = UI:SafeCall(GetInventoryItemLink,
                        "player", self.slotID)
                end
                if UI:TryAuctionItemSearch(mouseButton, link) then return end
            end
        end
        if not isCurrent then return end

        if mouseButton == "LeftButton" then

            -- Let Blizzard/addons (e.g. ItemDB Alt+Click) handle modified
            -- item clicks before the normal pickup/equipment flyout path.
            -- A modifier must never pick the equipped item up.
            local modified = (IsAltKeyDown and IsAltKeyDown())
                or (IsShiftKeyDown and IsShiftKeyDown())
                or (IsControlKeyDown and IsControlKeyDown())
            if modified then
                local link = GetInventoryItemLink("player", self.slotID)
                if link and UI:CanAccessValue(link)
                    and HandleModifiedItemClick then
                    HandleModifiedItemClick(link)
                end
                return
            end

            -- PickupInventoryItem is #nocombat, even though weapons can
            -- be swapped by Blizzard's secure actions during combat.
            if InCombatLockdown and InCombatLockdown() then return end
            local cursorType = GetCursorInfo and UI:SafeCall(GetCursorInfo)
            local equippedLink = GetInventoryItemLink("player", self.slotID)
            local hadItem = UI:CanAccessValue(cursorType)
                and not cursorType and UI:CanAccessValue(equippedLink)
                and equippedLink ~= nil
            PickupInventoryItem(self.slotID)
            if Module.ToggleEquipmentFlyout then
                Module:ToggleEquipmentFlyout(self, hadItem)
            end
        elseif mouseButton == "MiddleButton" then
            local frame = self:GetParent()
                and self:GetParent():GetParent()

            if not frame
                or not frame.sidebar
                or frame.sidebar.mode ~= "equipment"
                or not C_EquipmentSet
                or not C_EquipmentSet.IsSlotIgnoredForSave
            then
                return
            end

            local ignored = self.KamiIgnoreForSave

            if ignored == nil then
                ignored = UI:SafeCall(
                    C_EquipmentSet.IsSlotIgnoredForSave,
                    self.slotID
                ) == true
            end

            self.KamiIgnoreForSave = not ignored

            if frame.sidebar and frame.sidebar.equipmentPane then
                frame.sidebar.equipmentPane.ignoreDirty = true
            end

            if self.KamiIgnoreForSave then
                if C_EquipmentSet.IgnoreSlotForSave then
                    UI:SafeCall(
                        C_EquipmentSet.IgnoreSlotForSave,
                        self.slotID
                    )
                end
            elseif C_EquipmentSet.UnignoreSlotForSave then
                UI:SafeCall(
                    C_EquipmentSet.UnignoreSlotForSave,
                    self.slotID
                )
            end

            if UpdateEquipmentIgnoreOverlays then
                UpdateEquipmentIgnoreOverlays(frame)
            end
        end
    end)

    button:SetScript("OnDragStart", function(self)
        local _, _, isCurrent = Module:GetViewedCharacter()

        if isCurrent and self.slotID
            and not (InCombatLockdown and InCombatLockdown()) then
            local cursorType = GetCursorInfo and UI:SafeCall(GetCursorInfo)
            local equippedLink = GetInventoryItemLink("player", self.slotID)
            local hadItem = UI:CanAccessValue(cursorType)
                and not cursorType and UI:CanAccessValue(equippedLink)
                and equippedLink ~= nil
            PickupInventoryItem(self.slotID)
            if Module.ToggleEquipmentFlyout then
                Module:ToggleEquipmentFlyout(self, hadItem)
            end
        end
    end)

    button:SetScript("OnReceiveDrag", function(self)
        local _, _, isCurrent = Module:GetViewedCharacter()

        if isCurrent and self.slotID
            and not (InCombatLockdown and InCombatLockdown()) then
            PickupInventoryItem(self.slotID)
            if Module.CloseEquipmentFlyout then
                Module:CloseEquipmentFlyout()
            end
        end
    end)

    return button
end

ApplyEquipmentIgnoreState = function(frame)
    if not frame or not C_EquipmentSet then
        return
    end

    if C_EquipmentSet.ClearIgnoredSlotsForSave then
        UI:SafeCall(C_EquipmentSet.ClearIgnoredSlotsForSave)
    end

    for _, button in ipairs(frame.equipmentSlots or {}) do
        if button.slotID then
            if button.KamiIgnoreForSave then
                if C_EquipmentSet.IgnoreSlotForSave then
                    UI:SafeCall(
                        C_EquipmentSet.IgnoreSlotForSave,
                        button.slotID
                    )
                end
            elseif C_EquipmentSet.UnignoreSlotForSave then
                UI:SafeCall(
                    C_EquipmentSet.UnignoreSlotForSave,
                    button.slotID
                )
            end
        end
    end
end

LoadEquipmentIgnoreState = function(frame, setID)
    if not frame then
        return
    end

    local ignoredSlots = {}

    if setID
        and C_EquipmentSet
        and C_EquipmentSet.GetIgnoredSlots
    then
        local saved = UI:SafeCall(C_EquipmentSet.GetIgnoredSlots, setID)

        if type(saved) == "table" then
            ignoredSlots = saved
        end
    end

    for _, button in ipairs(frame.equipmentSlots or {}) do
        button.KamiIgnoreForSave =
            button.slotID and ignoredSlots[button.slotID] == true or false
    end

    if frame.sidebar and frame.sidebar.equipmentPane then
        frame.sidebar.equipmentPane.loadedIgnoreSetID = setID
        frame.sidebar.equipmentPane.ignoreDirty = false
    end

    ApplyEquipmentIgnoreState(frame)
    UpdateEquipmentIgnoreOverlays(frame)
end

UpdateEquipmentIgnoreOverlays = function(frame)
    if not frame then
        return
    end

    local _, _, isCurrent = Module:GetViewedCharacter()
    local show = isCurrent
        and frame.sidebar
        and frame.sidebar.mode == "equipment"
        and C_EquipmentSet
        and C_EquipmentSet.IsSlotIgnoredForSave

    for _, button in ipairs(frame.equipmentSlots or {}) do
        local ignored = false

        if show and button.slotID then
            if button.KamiIgnoreForSave ~= nil then
                ignored = button.KamiIgnoreForSave == true
            else
                ignored = UI:SafeCall(
                    C_EquipmentSet.IsSlotIgnoredForSave,
                    button.slotID
                ) == true
            end
        end

        if button.KamiIgnoreOverlay then
            button.KamiIgnoreOverlay:SetShown(ignored)
        end
    end
end

local BOTTOM_SLOT_X = {
    MainHandSlot = -60,
    SecondaryHandSlot = -21,
    RangedSlot = 18,
    AmmoSlot = 61,
}

local function LayoutEquipmentSlot(button, definition, frame)
    local pane = frame.characterPane or frame
    local top = -Layout.HEADER_HEIGHT - CONTENT_GAP + Layout.BORDER_INSET
    local inset = CONTENT_INSET - Layout.BORDER_INSET

    button:ClearAllPoints()

    if definition.side == "LEFT" then
        button:SetPoint(
            "TOPLEFT",
            pane,
            "TOPLEFT",
            inset,
            top - (definition.row - 1) * (Layout.SLOT_SIZE + Layout.SLOT_GAP)
        )
    elseif definition.side == "RIGHT" then
        button:SetPoint(
            "TOPRIGHT",
            pane,
            "TOPRIGHT",
            -inset,
            top - (definition.row - 1) * (Layout.SLOT_SIZE + Layout.SLOT_GAP)
        )
    else
        button:SetPoint(
            "BOTTOM",
            pane,
            "BOTTOM",
            BOTTOM_SLOT_X[definition.key] or 0,
            definition.key == "AmmoSlot" and 20 or 14
        )
    end
end

local function UpdateEquipmentSlotCooldown(button)
    local cooldown, slotID = button.KamiCooldown, button.slotID
    if not cooldown then return end

    local _, _, isCurrent = Module:GetViewedCharacter()
    if not isCurrent or not slotID or not GetInventoryItemCooldown then
        cooldown:Clear()
        return
    end

    local start, duration, enabled =
        GetInventoryItemCooldown("player", slotID)

    -- On Forever, combat can protect the timing values. Leave the last
    -- native countdown running until a readable update is available.
    if not UI:CanAccessValue(start)
        or not UI:CanAccessValue(duration)
        or not UI:CanAccessValue(enabled) then
        return
    end

    if type(start) ~= "number"
        or type(duration) ~= "number"
        or duration <= 0 or start <= 0 or enabled == 0 then
        cooldown:Clear()
        return
    end

    if C_DurationUtil and C_DurationUtil.CreateDuration
        and cooldown.SetCooldownFromDurationObject then
        local timer = C_DurationUtil.CreateDuration()
        timer:SetTimeFromStart(start, duration, 1)
        cooldown:SetCooldownFromDurationObject(timer, true)
    else
        cooldown:SetCooldown(start, duration)
    end
end

local function UpdateEquipmentSlot(button)
    local slotID = button.slotID

    if not slotID then
        button.cachedLink = nil
        Components:SetItemSlotData(button, {
            borderColor = Palette.emptyBorder,
        })
        UpdateEquipmentSlotCooldown(button)
        return
    end

    local _, character, isCurrent = Module:GetViewedCharacter()
    -- Do not use this character's equipped item while browsing an alt.
    -- Attribute changes are skipped under combat lockdown.
    if not (InCombatLockdown and InCombatLockdown()) then
        local action = isCurrent and "item" or nil
        if button:GetAttribute("type2") ~= action then
            button:SetAttribute("type2", action)
        end
    end
    local texture
    local link
    local quality

    if isCurrent then
        texture = GetInventoryItemTexture("player", slotID)
        link = GetInventoryItemLink("player", slotID)
        quality = GetInventoryItemQuality
            and GetInventoryItemQuality("player", slotID)
    else
        local item = character
            and character.equipment
            and character.equipment[button.slotKey]

        if item then
            texture = item.icon
            link = item.link
            quality = item.quality
        end
    end

    -- A few inventory APIs return secret values in restricted contexts.
    -- Do not branch on or cache those values in addon-owned UI state.
    if not UI:CanAccessValue(texture)
        or not UI:CanAccessValue(link)
        or not UI:CanAccessValue(quality)
    then
        return
    end

    if quality == nil and link and GetItemInfo then
        local _, _, loadedQuality = UI:SafeCall(GetItemInfo, link)
        if UI:CanAccessValue(loadedQuality) then
            quality = loadedQuality
        end
    end

    button.cachedLink = link
    Components:SetItemSlotData(button, {
        icon = texture,
        link = link,
        quality = quality,
        borderColor = Palette.emptyBorder,
    })
    UpdateEquipmentSlotCooldown(button)
end

function Module:UpdateEquipmentCooldowns()
    if not self.frame then return end
    for _, button in ipairs(self.frame.equipmentSlots or {}) do
        UpdateEquipmentSlotCooldown(button)
    end
end

function Module:QueueEquipmentCooldowns()
    if self.cooldownRefreshQueued then return end
    self.cooldownRefreshQueued = true
    C_Timer.After(0, function()
        self.cooldownRefreshQueued = false
        self:UpdateEquipmentCooldowns()
    end)
end

local SetSidebarMode
local SetOuterPage

local function UpdatePlayerInfo(frame)
    local _, character, isCurrent = Module:GetViewedCharacter()
    if frame.autoEquipCheckbox then
        -- Cached characters show their saved preference read-only.
        Components:SetToggleState(
            frame.autoEquipCheckbox, AutoEquipEnabled(character),
            isCurrent
        )
    end
    local name
    local level
    local className
    local classFile

    if isCurrent then
        name = GetTitledPlayerName()
        level = UnitLevel("player") or 0
        className, classFile = UnitClass("player")
    else
        name = character and character.name or "Unknown"
        level = character and character.level or 0
        className = character and character.className or ""
        classFile = character and character.classFile
    end

    local classColor = Palette:GetClassColor(classFile)

    Styles:SetTextColor(frame.name, classColor or Palette.white)

    local tint = Palette:GetClassTint(classFile)
    frame.KamiClassTint = tint
    frame.KamiMetallicPanel:SetFrameColor(tint)
    if frame.modelPanel then
        frame.modelPanel.KamiMetallicPanel:SetFrameColor(tint)
    end
    if frame.petPane then
        frame.petPane.modelPanel.KamiMetallicPanel:SetFrameColor(tint)
    end
    for _, button in ipairs(frame.equipmentSlots or {}) do
        Components:SetItemSlotFrameColor(button, tint)
    end
    for _, tab in ipairs(frame.tabs or {}) do
        Components:SetTabFrameColor(tab, tint)
    end
    if frame.sidebar then
        Components:SetTabFrameColor(frame.sidebar.statsTab, tint)
        Components:SetTabFrameColor(frame.sidebar.equipmentTab, tint)
    end
    for _, button in ipairs(frame.KamiMetallicButtons or {}) do
        Components:SetButtonFrameColor(button, tint)
    end
    Components:SetButtonFrameColor(frame.KamiItemRatingButton, tint)
    Components:SetButtonFrameColor(frame.close, tint)
    Components:SetItemSlotFrameColor(frame.characterButton, tint)

    frame.name:SetText(name)
    frame.header:SetCached(not isCurrent)
    if frame.WoWDBExportButton then
        frame.WoWDBExportButton:SetShown(isCurrent)
        Components:SetButtonFrameColor(frame.WoWDBExportButton, tint)
    end

    local classLabel = className

    if not classLabel or classLabel == "" then
        classLabel = classFile or ""
    end

    local levelLabel = level and level > 0 and tostring(level) or "?"

    frame.details:SetText(
        string.format(
            "Level %s %s",
            levelLabel,
            classLabel
        )
    )

    if frame.model then
        if isCurrent and frame.model.SetUnit then
            frame.model:Show()
            frame.model:SetUnit("player")

            if frame.offlineLabel then
                frame.offlineLabel:Hide()
            end
        else
            if frame.model.ClearModel then
                frame.model:ClearModel()
            end

            frame.model:Hide()

            if frame.offlineLabel then
                frame.offlineLabel:SetText("Cached character")
                frame.offlineLabel:Show()
            end
        end
    end
end

-- Equipment textures and quality are regular item-slot visuals, independent
-- of native PaperDoll stat proxies and window/page layout.
function Module:RefreshEquipment()
    if not self.frame then return end

    if InCombatLockdown and InCombatLockdown() then
        -- The saved snapshot contains inventory links, which may be secret
        -- in restricted contexts. Persist only after combat.
        UI:RunOutOfCombat("characters.equipmentSnapshot", function()
            SaveCurrentEquipmentSnapshot()
        end)
    else
        UI:CancelOutOfCombat("characters.equipmentSnapshot")
        SaveCurrentEquipmentSnapshot()
    end

    for _, button in ipairs(self.frame.equipmentSlots or {}) do
        UpdateEquipmentSlot(button)
    end
    if self.RefreshEquipmentFlyout then
        self:RefreshEquipmentFlyout()
    end
end

-- Full page refresh is for navigation and structural changes, not stat
-- events. Combat still permits live equipment icons via the path above.
function Module:Refresh()
    if not self.frame then return end

    self:RefreshEquipment()
    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("characters.fullRefresh", function()
            Module:Refresh()
        end)
        return
    end
    UI:CancelOutOfCombat("characters.fullRefresh")

    UpdatePlayerInfo(self.frame)
    if self.frame.sidebar then
        SetSidebarMode(self.frame, self.frame.sidebar.mode or "stats")
    end
    if SetOuterPage then
        SetOuterPage(self.frame, self.frame.page or "character")
    end
end

function Module:SaveCurrentEquipmentSnapshot()
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    SaveCurrentEquipmentSnapshot()
end

function Module:Show()
    if not self.frame then
        return
    end

    self.viewCharacterKey = nil
    self.frame.page = "character"
    self:Refresh()
    self.frame:Show()
end

function Module:Hide()
    if self.frame then
        if self.CloseEquipmentFlyout then
            self:CloseEquipmentFlyout()
        end
        self.frame:Hide()
    end
end

function Module:Toggle()
    if not self.frame then
        return
    end

    if self.frame:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

-- Open a specific tab from its hotkey, or close the window if that
-- tab is already active. Switching tabs keeps the window open.
function Module:TogglePage(page)
    if not self.frame then
        return
    end

    if self.frame:IsShown() and self.frame.page == page then
        self:Hide()
        return
    end

    if not self.frame:IsShown() then
        self:Show()
    end

    -- Reputation and PvP are live-character pages, even when the
    -- roster was previously showing a cached/offline character.
    self.viewCharacterKey = nil
    SetOuterPage(self.frame, page)
end

local function GetFactionData(index)
    if not C_Reputation or not C_Reputation.GetFactionDataByIndex then
        return nil
    end

    local data = UI:SafeCall(C_Reputation.GetFactionDataByIndex, index)

    if type(data) ~= "table" then
        return nil
    end

    return data
end

local function GetFactionStandingLabel(reaction)
    if type(reaction) ~= "number" then
        return ""
    end

    local globalLabel = _G["FACTION_STANDING_LABEL" .. reaction]

    if type(globalLabel) == "string" then
        return globalLabel
    end

    if GetText then
        local label = UI:SafeCall(
            GetText,
            "FACTION_STANDING_LABEL" .. reaction,
            UnitSex and UnitSex("player") or 2
        )

        if type(label) == "string" then
            return label
        end
    end

    return ""
end

local function GetFactionBarColor(reaction)
    local color = FACTION_BAR_COLORS
        and FACTION_BAR_COLORS[reaction or 4]

    if color then
        return color.r or color[1] or 0.18,
            color.g or color[2] or 0.55,
            color.b or color[3] or 0.18
    end

    return 0.18, 0.55, 0.18
end

local function SetReputationOptionState(option, checked, enabled)
    Components:SetToggleState(
        option,
        checked,
        enabled
    )
end

local ShowStatTooltip

local function CreateSidebarRow(parent, y)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, y)
    row:SetHeight(18)
    row:EnableMouse(true)

    local label = row:CreateFontString(nil, "OVERLAY")
    label:SetPoint("LEFT", 0, 0)
    label:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    label:SetTextColor(0.92, 0.92, 0.94)
    row.label = label

    local value = row:CreateFontString(nil, "OVERLAY")
    value:SetPoint("RIGHT", 0, 0)
    value:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    value:SetTextColor(0.90, 0.90, 0.92)
    row.value = value

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.04)

    row:SetScript("OnEnter", function(self)
        if ShowStatTooltip then
            ShowStatTooltip(self)
        end
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return row
end

local function CreateSidebarHeader(parent, y, text)
    local header = Components:CreateSection(parent, {
        text = text,
        collapsible = true,
        expanded = true,
    })

    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)

    return header
end

-- Declared here because sidebar construction follows the native stat logic.
local UpdateStatsPane

-- Use the same CharacterStatFrameTemplate, stat update functions and
-- OnEnter handler as Blizzard's character screen. The native client owns
-- all calculations, strings and their formatting; do not reconstruct them.
local statProxies = {}
local reportedStatErrors = {}

local function StatsLocked()
    return InCombatLockdown and InCombatLockdown()
end

-- In group instances, UnitStat() can supply secret buff values even when
-- InCombatLockdown() is false. Blizzard's native PaperDoll functions compare
-- these values internally, which is forbidden in our addon-owned stat proxies.
local function NativeStatValuesRestricted()
    if StatsLocked() then return true end
    if not UnitStat then return false end

    for index = 1, 4 do
        local ok, base, effective, positive, negative =
            pcall(UnitStat, "player", index)
        if not ok
            or not UI:CanAccessValue(base)
            or not UI:CanAccessValue(effective)
            or not UI:CanAccessValue(positive)
            or not UI:CanAccessValue(negative)
        then
            return true
        end
    end

    return false
end

local function QueueNativeStatRefresh()
    if Module.nativeStatRefreshScheduled
        or not C_Timer or not C_Timer.After then
        return
    end

    Module.nativeStatRefreshScheduled = true
    C_Timer.After(1, function()
        Module.nativeStatRefreshScheduled = false
        if not Module.nativeStatsPending
            or not Module.frame or not Module.frame:IsShown() then
            return
        end
        if NativeStatValuesRestricted() then
            QueueNativeStatRefresh()
        else
            Module:RefreshStats()
        end
    end)
end

local function IsSecretStatError(message)
    return type(message) == "string"
        and string.find(string.lower(message), "secret", 1, true) ~= nil
end

-- Blizzard's MOVESPEED stat installs MovementSpeed_OnUpdate on its frame.
-- That handler performs arithmetic on values which become secret in combat,
-- and cannot run in an addon-created (tainted) stat proxy.
-- Keep this one row independent from CharacterStatFrameTemplate.
local function UpdateMovementSpeedRow(row, isCurrent)
    row.label:SetText(_G.STAT_MOVEMENT_SPEED or "Movement Speed")

    if StatsLocked() then
        row.value:SetText("-")
        return
    end

    if not isCurrent or not GetUnitSpeed then
        row.value:SetText("-")
        return
    end

    local currentSpeed, runSpeed = GetUnitSpeed("player")
    local speed

    if UI:CanAccessValue(runSpeed) and type(runSpeed) == "number" then
        speed = runSpeed
    elseif UI:CanAccessValue(currentSpeed)
        and type(currentSpeed) == "number"
    then
        speed = currentSpeed
    end

    local baseSpeed = BASE_MOVEMENT_SPEED or 7
    if speed and baseSpeed > 0 then
        row.value:SetText(string.format("%.0f%%", speed / baseSpeed * 100))
    else
        -- No arithmetic on combat-secret values.
        row.value:SetText("-")
    end
end

local function RefreshMovementSpeedRow()
    local pane = Module.frame
        and Module.frame.sidebar
        and Module.frame.sidebar.statsPane
    if not pane or not pane.rowWidgets then
        return
    end

    local _, _, isCurrent = Module:GetViewedCharacter()
    for _, row in pairs(pane.rowWidgets) do
        if row.statData and row.statData.statKey == "MOVESPEED" then
            UpdateMovementSpeedRow(row, isCurrent)
            return
        end
    end
end

local function ReportNativeStatError(key, reason)
    if reportedStatErrors[key] then
        return
    end

    reportedStatErrors[key] = true
    -- Raise diagnostics as genuine Lua errors so BugGrabber/BugSack records
    -- the failure and its stack trace instead of printing a chat-only line.
    error(
        "KamiUI_Characters Blizzard stat " .. tostring(key)
            .. ": " .. tostring(reason),
        2
    )
end

local function GetStatProxy(row)
    local proxy = statProxies[row.statID]

    if proxy then
        return proxy
    end

    if not CharacterStatFrameMixin then
        return nil, "CharacterStatFrameTemplate not loaded"
    end

    local name = "KamiUICharacterStatProxy"
        .. row.statID:gsub("[^%w]", "")
    -- Do not swallow native template errors: they should reach BugSack.
    proxy = CreateFrame("Frame", name, row, "CharacterStatFrameTemplate")
    proxy:SetAllPoints(row)
    proxy:EnableMouse(false)
    proxy:SetAlpha(0)

    statProxies[row.statID] = proxy
    return proxy
end

-- At login UnitAttackSpeed may still report 0. Blizzard's native
-- PaperDollFrame_GetDamage divides by weapon speed without guarding zero.
-- Defer only these rows until actual equipment/attack speed data arrives.
local function WeaponDamageSpeedReady(data)
    local key = data.statKey
    if key == "MAINHAND_DAMAGE" or key == "OFFHAND_DAMAGE" then
        if not UnitAttackSpeed then return false end
        local mainHandSpeed, offHandSpeed = UnitAttackSpeed("player")
        local speed = key == "MAINHAND_DAMAGE"
            and mainHandSpeed or offHandSpeed
        return UI:CanAccessValue(speed)
            and type(speed) == "number" and speed > 0
    elseif key == "RANGED_DAMAGE" then
        if not UnitRangedDamage then return false end
        local speed = UnitRangedDamage("player")
        return UI:CanAccessValue(speed)
            and type(speed) == "number" and speed > 0
    end
    return true
end

local function UpdateNativeStat(proxy, data)
    -- All stat text and values come from Blizzard's own update functions.
    proxy.tooltip = nil
    proxy.tooltip2 = nil
    proxy.tooltip3 = nil
    proxy.tooltip4 = nil
    proxy.tooltipSubtext = nil
    proxy.onEnterFunc = nil
    proxy.UpdateTooltip = nil
    proxy.lineWrap = nil
    proxy.numericValue = nil

    if data.damageClass then
        -- Blizzard builds its resistance rows separately from
        -- PAPERDOLL_STATCATEGORIES. The underlying helpers are still native.
        if not UnitResistance or not PaperDollFrame_SetResistanceTooltips then
            return false, "native resistance functions unavailable"
        end

        local _base, effective = UnitResistance("player", data.damageClass)
        if not UI:CanAccessValue(effective) then
            return nil, "secret"
        end
        if type(effective) ~= "number" then
            return false, "UnitResistance unavailable"
        end

        local ok, err = pcall(PaperDollFrame_SetResistanceTooltips,
            proxy, data.resistanceLabel, effective,
            "player", data.damageClass)
        if not ok then
            if IsSecretStatError(err) then return nil, "secret" end
            error(err, 0)
        end

        proxy.Label:SetText(data.resistanceLabel)
        proxy.Value:SetText(
            BreakUpLargeNumbers and BreakUpLargeNumbers(effective)
                or tostring(effective)
        )
        proxy.numericValue = effective
        return true, effective
    end

    local info = PAPERDOLL_STATINFO
        and PAPERDOLL_STATINFO[data.statKey]

    if not info or type(info.updateFunc) ~= "function" then
        return false, "PAPERDOLL_STATINFO[" .. tostring(data.statKey)
            .. "] unavailable"
    end

    -- A native provider may encounter a secret stat the preflight could not
    -- observe (e.g. a combat rating). Defer only those cases; propagate
    -- unrelated Blizzard errors rather than quietly masking them.
    local ok, value = pcall(info.updateFunc,
        proxy, "player", data.nativeID)
    if not ok then
        if IsSecretStatError(value) then
            return nil, "secret"
        end
        error(value, 0)
    end
    return true, value
end

local function IsStatVisibleForPlayer(stat, spec, role, primaryStat)
    if stat.unit and stat.unit ~= "player" then
        return false
    end

    if spec and stat.primary and stat.primary ~= primaryStat then
        return false
    end

    if stat.roles then
        local found = false

        for _, allowedRole in ipairs(stat.roles) do
            if allowedRole == role then
                found = true
                break
            end
        end

        if not found then
            return false
        end
    end

    if stat.showFunc and UI:SafeCall(stat.showFunc) ~= true then
        return false
    end

    return true
end

-- Native spell school indices (not Enum.Damageclass), as used by
-- PaperDollFrame_SetSpellPower and CharacterSpellBonusDamage_OnEnter.
local SPELL_DAMAGE_SCHOOLS = {
    { id = 2, name = "Holy", color = { 1, 0.90, 0.50 } },
    { id = 3, name = "Fire", color = { 1, 0.50, 0.19 } },
    { id = 4, name = "Nature", color = { 0.30, 0.86, 0.30 } },
    { id = 5, name = "Frost", color = { 0.50, 0.81, 1 } },
    { id = 6, name = "Shadow", color = { 0.69, 0.50, 1 } },
    { id = 7, name = "Arcane", color = { 1, 0.50, 0.84 } },
}

local function GetNativeStatLayout()
    if type(PAPERDOLL_STATCATEGORIES) ~= "table"
        or type(PAPERDOLL_STATINFO) ~= "table"
    then
        ReportNativeStatError(
            "categories", "PAPERDOLL_STATCATEGORIES unavailable"
        )
        return {}
    end

    local definitions = {}
    local spec = C_SpecializationInfo
        and UI:SafeCall(C_SpecializationInfo.GetSpecialization)
        or nil
    local role = spec and GetSpecializationRoleEnum
        and UI:SafeCall(GetSpecializationRoleEnum, spec)
        or nil
    local primaryStat = spec
        and C_SpecializationInfo
        and select(6, UI:SafeCall(
            C_SpecializationInfo.GetSpecializationInfo,
            spec, false, false, nil, UnitSex("player")
        ))
        or nil

    for categoryIndex, category in ipairs(PAPERDOLL_STATCATEGORIES) do
        if (not category.unit or category.unit == "player")
            and type(category.stats) == "table"
        then
            local rows = {}

            for statIndex, stat in ipairs(category.stats) do
                if type(stat.stat) == "string"
                    and PAPERDOLL_STATINFO[stat.stat]
                    and IsStatVisibleForPlayer(stat, spec, role, primaryStat)
                then
                    rows[#rows + 1] = {
                        statID = "native_" .. categoryIndex
                            .. "_" .. statIndex,
                        statKey = stat.stat,
                        nativeID = stat.id,
                        -- Keep zero-valued stats such as Haste, Expertise,
                        -- Hit and Parry visible so players can see them.
                        -- Only hide unused weapon slots: Blizzard returns
                        -- zero for an unequipped offhand/ranged weapon.
                        hideAt = (
                            stat.stat == "OFFHAND_DAMAGE"
                            or stat.stat == "RANGED_DAMAGE"
                        ) and stat.hideAt or nil,
                    }
                    if stat.stat == "SPELLPOWER"
                        and category.categoryName == STAT_CATEGORY_MODIFIERS
                    then
                        for _, school in ipairs(SPELL_DAMAGE_SCHOOLS) do
                            rows[#rows + 1] = {
                                statID = "spell_school_" .. school.id,
                                spellSchool = school,
                            }
                        end
                    end
                end
            end

            if #rows > 0 then
                definitions[#definitions + 1] = {
                    header = category.categoryName,
                    statID = "category_" .. categoryIndex
                        .. "_" .. tostring(category.categoryName),
                }
                for _, row in ipairs(rows) do
                    definitions[#definitions + 1] = row
                end
            end
        end
    end

    -- The client's resistance category is built separately using a local
    -- RESISTANCE_STAT_ENTRIES table, which Blizzard does not expose.
    -- Use the very same enum IDs, localized DAMAGE_SCHOOL names, and native
    -- resistance tooltip formatter rather than hardcoded descriptions.
    if Enum and Enum.Damageclass then
        local resistanceSchools = {
            { 7, Enum.Damageclass.Arcane },
            { 3, Enum.Damageclass.Fire },
            { 5, Enum.Damageclass.Frost },
            { 4, Enum.Damageclass.Nature },
            { 6, Enum.Damageclass.Shadow },
        }

        definitions[#definitions + 1] = {
            header = _G.STAT_CATEGORY_RESISTANCE,
            statID = "category_resistances",
        }

        for _, school in ipairs(resistanceSchools) do
            if school[2] then
                definitions[#definitions + 1] = {
                    statID = "resistance_" .. school[1],
                    damageClass = school[2],
                    resistanceLabel = _G["DAMAGE_SCHOOL" .. school[1]],
                }
            end
        end
    end

    return definitions
end

UpdateStatsPane = function(frame)
    local pane = frame.sidebar and frame.sidebar.statsPane

    if not pane or not pane.RenderStatLayout then
        return
    end

    -- The native functions are unsafe whenever *their inputs* are secret,
    -- not only when this character is in combat.
    if NativeStatValuesRestricted() then
        Module.nativeStatsPending = true
        QueueNativeStatRefresh()
        return
    end

    Module.nativeStatsPending = nil
    local _, _, isCurrent = Module:GetViewedCharacter()
    -- Snapshot the successful native Spell Damage row in this render only.
    -- Never use player school bonuses for a cached character.
    local schoolDamage, minimumDamage

    pane:RenderStatLayout(GetNativeStatLayout(), function(row, data)
        row.statData = data

        if data.spellSchool then
            row.spellSchoolValue = nil
            row.spellSchoolBonus = nil
            local school = data.spellSchool
            local amount = schoolDamage and schoolDamage[school.id]
            if not isCurrent or not UI:CanAccessValue(amount)
                or type(amount) ~= "number" or amount == minimumDamage then
                return false
            end
            local name = _G["DAMAGE_SCHOOL" .. school.id] or school.name
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", 8, 0)
            row.label:SetText(name .. " Damage")
            Styles:SetTextColor(row.label, school.color)
            Styles:SetTextColor(row.value, school.color)
            row.value:SetText(BreakUpLargeNumbers
                and BreakUpLargeNumbers(amount) or tostring(amount))
            row.spellSchoolValue = amount
            row.spellSchoolBonus = amount - minimumDamage
            return true
        end

        if data.statKey == "MOVESPEED" then
            -- Only this row needs live polling. The timer runs while visible
            -- and never queries protected speed values in combat.
            if not row.KamiSpeedTicker then
                row.KamiSpeedTicker = 0
                row:SetScript("OnUpdate", function(self, elapsed)
                    if StatsLocked() then
                        return
                    end
                    self.KamiSpeedTicker = self.KamiSpeedTicker + elapsed
                    if self.KamiSpeedTicker < 0.25 then
                        return
                    end
                    self.KamiSpeedTicker = 0
                    local _, _, current = Module:GetViewedCharacter()
                    UpdateMovementSpeedRow(self, current)
                end)
            end
            UpdateMovementSpeedRow(row, isCurrent)
            return true
        end

        if not WeaponDamageSpeedReady(data) then
            return false
        end

        local proxy, reason = GetStatProxy(row)

        if not proxy then
            ReportNativeStatError(data.statID, reason)
            return false
        end

        local ok, value = UpdateNativeStat(proxy, data)

        if ok == nil then
            Module.nativeStatsPending = true
            QueueNativeStatRefresh()
            return false
        elseif not ok then
            ReportNativeStatError(data.statID, value)
            return false
        end

        -- Some native stat providers deliberately hide rows that do not
        -- apply to the player's class or equipment without setting Label.
        -- Honor Blizzard's visibility decision instead of treating the
        -- absent label as a Lua error.
        if not proxy:IsShown() then
            return false
        end

        local numeric = proxy.numericValue
        if numeric == nil then
            numeric = value
        end

        if data.hideAt ~= nil
            and numeric == data.hideAt
        then
            return false
        end

        local label = proxy.Label and proxy.Label:GetText()
        local display = proxy.Value and proxy.Value:GetText()

        if type(label) ~= "string" or label == "" then
            -- A successfully executed Blizzard stat provider may leave
            -- its label empty (e.g. SPELLPENETRATION). This is not a Lua
            -- exception. Preserve a real value when a localized fallback
            -- exists; otherwise omit the incomplete row.
            if data.statKey == "SPELLPENETRATION"
                and type(display) == "string"
                and display ~= ""
                and type(SPELL_PENETRATION) == "string"
                and SPELL_PENETRATION ~= ""
            then
                label = SPELL_PENETRATION
            else
                return false
            end
        end

        row.label:SetText(label:gsub(":%s*$", ""))

        if isCurrent and data.statKey == "SPELLPOWER" then
            local minimum = proxy.minModifier
            local bonuses = proxy.bonusDamage
            if UI:CanAccessValue(minimum) and type(minimum) == "number"
                and UI:CanAccessValue(bonuses) and type(bonuses) == "table"
            then
                -- The native provider has already computed the effective
                -- values. Reject an incomplete or restricted school set.
                local values = {}
                local valid = true
                for _, school in ipairs(SPELL_DAMAGE_SCHOOLS) do
                    local amount = bonuses[school.id]
                    if not UI:CanAccessValue(amount)
                        or type(amount) ~= "number" then
                        valid = false
                        break
                    end
                    values[school.id] = amount
                end
                if valid then
                    schoolDamage, minimumDamage = values, minimum
                end
            end
        end

        if isCurrent then
            row.value:SetText(
                type(display) == "string" and display or "-"
            )
        else
            row.value:SetText("-")
        end

        return true
    end)
end

-- Native stat functions can compare secret inputs and create stat proxies;
-- do not invoke them during combat. Queue only this part of the sheet.
function Module:RefreshStats()
    local frame = self.frame
    if not frame or not frame:IsShown()
        or frame.page ~= "character"
        or not frame.sidebar
        or frame.sidebar.mode ~= "stats" then
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("characters.stats", function()
            Module:RefreshStats()
        end)
        return
    end
    UI:CancelOutOfCombat("characters.stats")
    UpdateStatsPane(frame)
end

function Module:QueueStatsRefresh()
    if self.statsEventScheduled then return end
    self.statsEventScheduled = true
    C_Timer.After(0, function()
        Module.statsEventScheduled = false
        Module:RefreshStats()
    end)
end

ShowStatTooltip = function(row)
    local data = row.statData

    if not data then
        return
    end

    -- Native OnEnter routines can also compare secret buff values, even
    -- while outside the local player's combat lockdown.
    if NativeStatValuesRestricted() then
        GameTooltip:Hide()
        return
    end

    local _, _, isCurrent = Module:GetViewedCharacter()

    if not isCurrent then
        return
    end

    if data.spellSchool then
        if row.spellSchoolValue == nil then return end
        GameTooltip:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
        local r, g, b = Styles:GetColorChannels(data.spellSchool.color)
        GameTooltip:SetText(row.label:GetText(), r, g, b)
        GameTooltip:AddLine("Total bonus damage: "
            .. tostring(row.spellSchoolValue), 1, 1, 1)
        GameTooltip:AddLine("Above Spell Damage: +"
            .. tostring(row.spellSchoolBonus), 0.7, 0.7, 0.7)
        GameTooltip:Show()
        return
    end

    if data.statKey == "MOVESPEED" then
        GameTooltip:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(_G.STAT_MOVEMENT_SPEED or "Movement Speed")
        GameTooltip:AddLine(
            "Relative to base running speed (100%).",
            0.7, 0.7, 0.7, true
        )
        GameTooltip:Show()
        return
    end

    if not WeaponDamageSpeedReady(data) then
        return
    end

    local proxy, reason = GetStatProxy(row)

    if not proxy then
        ReportNativeStatError(data.statID, reason)
        return
    end

    local ok, errorMessage = UpdateNativeStat(proxy, data)

    if ok == nil then
        Module.nativeStatsPending = true
        QueueNativeStatRefresh()
        GameTooltip:Hide()
        return
    elseif not ok then
        ReportNativeStatError(data.statID, errorMessage)
        return
    end

    if type(proxy.OnEnter) ~= "function" then
        ReportNativeStatError(
            data.statID, "native CharacterStatFrameMixin:OnEnter unavailable"
        )
        return
    end

    GameTooltip:Hide()
    -- Blizzard's native hover code can itself compare secret values.
    -- Suppress only secret-value failures, preserving other diagnostics.
    local success, err = pcall(proxy.OnEnter, proxy)
    if not success then
        if IsSecretStatError(err) then
            Module.nativeStatsPending = true
            QueueNativeStatRefresh()
            GameTooltip:Hide()
            return
        end
        error(err, 0)
    end

    if not GameTooltip:IsShown()
        or (GameTooltip.GetOwner and GameTooltip:GetOwner() ~= proxy)
    then
        ReportNativeStatError(
            data.statID, "native OnEnter did not show a tooltip"
        )
        return
    end

    reportedStatErrors[data.statID] = nil

    if GameTooltip.SetAnchorType and Styles.Tooltip then
        GameTooltip:SetAnchorType(Styles.Tooltip.anchor, 14, 12)
    end
end

local function OpenEquipmentSetPopup(frame, setID, setName)
    if not GearManagerPopupFrame
        or not IconSelectorPopupFrameModes
    then
        return false
    end

    GearManagerPopupFrame:SetParent(frame)
    GearManagerPopupFrame:SetFrameStrata("DIALOG")
    GearManagerPopupFrame:SetFrameLevel(frame:GetFrameLevel() + 40)
    GearManagerPopupFrame:SetClampedToScreen(true)
    GearManagerPopupFrame:ClearAllPoints()
    GearManagerPopupFrame:SetPoint(
        "TOPLEFT",
        frame,
        "TOPRIGHT",
        4,
        0
    )

    if setID then
        GearManagerPopupFrame.mode =
            IconSelectorPopupFrameModes.Edit
        GearManagerPopupFrame.setID = setID
        GearManagerPopupFrame.origName = setName or ""
    else
        GearManagerPopupFrame.mode =
            IconSelectorPopupFrameModes.New
        GearManagerPopupFrame.setID = nil
        GearManagerPopupFrame.origName = ""
    end

    GearManagerPopupFrame:Show()

    return true
end

local function UpdateEquipmentPane(frame)
    local pane = frame.sidebar and frame.sidebar.equipmentPane

    if not pane then
        return
    end

    local ids = C_EquipmentSet
        and C_EquipmentSet.GetEquipmentSetIDs
        and UI:SafeCall(C_EquipmentSet.GetEquipmentSetIDs)
        or {}

    if type(ids) ~= "table" then
        ids = {}
    end

    pane.setIDs = ids
    local state = addon.EquipmentSets.State()

    if pane.pendingSetName
        and C_EquipmentSet
        and C_EquipmentSet.GetEquipmentSetID
    then
        local pendingID = UI:SafeCall(
            C_EquipmentSet.GetEquipmentSetID,
            pane.pendingSetName
        )

        if pendingID then
            pane.selectedSetID = pendingID
            pane.pendingSetName = nil

            if LoadEquipmentIgnoreState then
                LoadEquipmentIgnoreState(frame, pendingID)
            end
        end
    end

    for index = 1, math.max(#ids, #pane.rows) do
        local row = pane.rows[index]

        if not row and index <= 10 then
            row = CreateFrame("Button", nil, pane)
            row:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -(34 + (index - 1) * 28))
            row:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -6, -(34 + (index - 1) * 28))
            row:SetHeight(26)
            row:RegisterForDrag("LeftButton")

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(1, 1, 1, 0.04)
            row.background = bg

            local icon = row:CreateTexture(nil, "ARTWORK")
            icon:SetSize(22, 22)
            icon:SetPoint("LEFT", 2, 0)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            row.icon = icon

            local edit = CreateFrame("Button", nil, row)
            edit:SetSize(16, 16)
            edit:SetPoint("RIGHT", row, "RIGHT", -19, 0)

            local editTexture = edit:CreateTexture(nil, "ARTWORK")
            editTexture:SetAllPoints()
            editTexture:SetTexture("Interface\\WorldMap\\GEAR_64GREY")
            editTexture:SetAlpha(0.55)
            edit.texture = editTexture
            row.edit = edit

            edit:SetScript("OnEnter", function(self)
                self.texture:SetAlpha(1)
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
                GameTooltip:SetText(
                    EQUIPMENT_SET_SETTINGS or "Edit equipment set"
                )
                GameTooltip:Show()
            end)

            edit:SetScript("OnLeave", function(self)
                self.texture:SetAlpha(0.55)
                GameTooltip:Hide()
            end)

            edit:SetScript("OnClick", function(self)
                local owner = self:GetParent()

                if owner.setID then
                    OpenEquipmentSetPopup(
                        frame,
                        owner.setID,
                        owner.setName
                    )
                end
            end)

            local delete = CreateFrame("Button", nil, row)
            delete:SetSize(14, 14)
            delete:SetPoint("RIGHT", row, "RIGHT", -2, 0)

            local deleteTexture = delete:CreateTexture(nil, "ARTWORK")
            deleteTexture:SetAllPoints()
            deleteTexture:SetTexture(
                "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
            )
            deleteTexture:SetAlpha(0.55)
            delete.texture = deleteTexture
            row.delete = delete

            delete:SetScript("OnEnter", function(self)
                self.texture:SetAlpha(1)
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
                GameTooltip:SetText(DELETE or "Delete")
                GameTooltip:Show()
            end)

            delete:SetScript("OnLeave", function(self)
                self.texture:SetAlpha(0.55)
                GameTooltip:Hide()
            end)

            delete:SetScript("OnClick", function(self)
                local owner = self:GetParent()

                if not owner.setID or not StaticPopup_Show then
                    return
                end

                local dialog = StaticPopup_Show(
                    "CONFIRM_DELETE_EQUIPMENT_SET",
                    owner.setName or "",
                    nil,
                    owner.setID
                )

                if not dialog and UIErrorsFrame then
                    UIErrorsFrame:AddMessage(
                        ERR_CLIENT_LOCKED_OUT or "Unable to delete set",
                        1.0,
                        0.1,
                        0.1,
                        1.0
                    )
                end
            end)

            local name = row:CreateFontString(nil, "OVERLAY")
            name:SetPoint("LEFT", icon, "RIGHT", 5, 0)
            addon.EquipmentSets.CreateButtons(row)
            name:SetJustifyH("LEFT")
            name:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            row.name = name

            local selected = row:CreateTexture(nil, "BORDER")
            selected:SetAllPoints()
            selected:SetColorTexture(1.0, 0.82, 0.0, 0.10)
            selected:Hide()
            row.selected = selected

            row:SetScript("OnClick", function(self)
                pane.selectedSetID = self.setID

                if LoadEquipmentIgnoreState then
                    LoadEquipmentIgnoreState(frame, self.setID)
                end

                UpdateEquipmentPane(frame)
            end)

            row:SetScript("OnDoubleClick", function(self)
                if C_EquipmentSet and C_EquipmentSet.UseEquipmentSet then
                    UI:SafeCall(C_EquipmentSet.UseEquipmentSet, self.setID)
                elseif EquipmentManager_EquipSet then
                    UI:SafeCall(EquipmentManager_EquipSet, self.setID)
                end
            end)

            row:SetScript("OnDragStart", function(self)
                if self.setID
                    and C_EquipmentSet
                    and C_EquipmentSet.PickupEquipmentSet
                then
                    C_EquipmentSet.PickupEquipmentSet(self.setID)
                end
            end)

            row:SetScript("OnEnter", function(self)
                if not self.setID then
                    return
                end

                GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")

                if GameTooltip.SetEquipmentSet then
                    GameTooltip:SetEquipmentSet(self.setID)
                    GameTooltip:Show()
                end
            end)

            row:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            pane.rows[index] = row
        end

        if row then
            local setID = ids[index]

            if setID then
                local name, icon, actualID, isEquipped,
                    _, _, _, numLost =
                    UI:SafeCall(C_EquipmentSet.GetEquipmentSetInfo, setID)

                row.setID = actualID or setID
                row.setName = name or "Set"
                row.icon:SetTexture(icon)
                row.name:SetText(row.setName)

                addon.EquipmentSets.Update(row, state, numLost)

                local isSelected = pane.selectedSetID == row.setID

                if isEquipped then
                    if isSelected then
                        row.background:SetColorTexture(0.14, 0.64, 0.24, 0.38)
                    else
                        row.background:SetColorTexture(0.10, 0.52, 0.18, 0.26)
                    end
                else
                    row.background:SetColorTexture(1, 1, 1, 0.04)
                end

                row.selected:SetShown(isSelected and not isEquipped)
                row.isEquipped = isEquipped == true
                row:Show()
            else
                row.setID = nil
                row.setName = nil
                row:Hide()
            end
        end
    end

    local hasSelection = pane.selectedSetID ~= nil
    local selectedEquipped = false

    if hasSelection and C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo then
        local _, _, _, isEquipped =
            UI:SafeCall(C_EquipmentSet.GetEquipmentSetInfo, pane.selectedSetID)
        selectedEquipped = isEquipped == true
    end

    local equipEnabled = hasSelection and not selectedEquipped
    local saveEnabled = hasSelection
        and (not selectedEquipped or pane.ignoreDirty == true)

    pane.equip:SetEnabled(equipEnabled)
    pane.save:SetEnabled(saveEnabled)
end

SetSidebarMode = function(frame, mode)
    local sidebar = frame.sidebar

    if not sidebar then
        return
    end

    local _, _, isCurrent = Module:GetViewedCharacter()

    if not isCurrent and mode == "equipment" then
        mode = "stats"
    end

    sidebar.mode = mode
    sidebar.statsPane:SetShown(mode == "stats")
    sidebar.equipmentPane:SetShown(mode == "equipment")

    Components:SetTabState(
        sidebar.statsTab,
        mode == "stats",
        true
    )
    Components:SetTabState(
        sidebar.equipmentTab,
        mode == "equipment",
        isCurrent
    )

    if mode == "stats" then
        UpdateStatsPane(frame)
    else
        UpdateEquipmentPane(frame)

        local pane = sidebar.equipmentPane

        if pane
            and pane.selectedSetID
            and pane.loadedIgnoreSetID ~= pane.selectedSetID
            and LoadEquipmentIgnoreState
        then
            LoadEquipmentIgnoreState(frame, pane.selectedSetID)
        end
    end

    if UpdateEquipmentIgnoreOverlays then
        UpdateEquipmentIgnoreOverlays(frame)
    end
end


local function CreateReputationOption(parent, labelText, y)
    local button = Components:CreateCheckbox(
        parent,
        {
            size = 14,
            height = 20,
            label = labelText,
            labelGap = 7,
            textColor = Palette.gold,
        }
    )
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, y)

    return button
end

local function UpdateReputationDetails(frame, index)
    local pane = frame.reputationPane

    if not pane then
        return
    end

    local data = index and GetFactionData(index)

    if not data or (data.isHeader and not data.isHeaderWithRep) then
        pane.selectedIndex = nil
        pane.detailName:SetText("Select a faction")
        pane.detailStanding:SetText("")
        pane.detailDescription:SetText("")
        pane.detailBar:SetMinMaxValues(0, 1)
        pane.detailBar:SetValue(0)
        pane.detailValue:SetText("")
        SetReputationOptionState(pane.atWarOption, false, false)
        SetReputationOptionState(pane.inactiveOption, false, false)
        SetReputationOptionState(pane.watchedOption, false, false)
        return
    end

    pane.selectedIndex = index
    pane.selectedFactionID = data.factionID

    local reaction = tonumber(data.reaction) or 4
    local lower = tonumber(data.currentReactionThreshold) or 0
    local upper = tonumber(data.nextReactionThreshold) or lower
    local standing = tonumber(data.currentStanding) or lower
    local current = math.max(0, standing - lower)
    local maximum = math.max(1, upper - lower)
    local r, g, b = GetFactionBarColor(reaction)

    pane.detailName:SetText(data.name or "Faction")
    pane.detailStanding:SetText(GetFactionStandingLabel(reaction))
    pane.detailDescription:SetText(data.description or "")
    pane.detailBar:SetMinMaxValues(0, maximum)
    pane.detailBar:SetValue(math.min(maximum, current))
    pane.detailBar:SetStatusBarColor(r, g, b, 0.85)
    pane.detailValue:SetText(
        string.format("%d / %d", current, maximum)
    )

    local isActive = true

    if C_Reputation and C_Reputation.IsFactionActive then
        local active = UI:SafeCall(C_Reputation.IsFactionActive, index)

        if type(active) == "boolean" then
            isActive = active
        end
    end

    SetReputationOptionState(
        pane.atWarOption,
        data.atWarWith == true,
        data.canToggleAtWar == true
    )
    SetReputationOptionState(
        pane.inactiveOption,
        not isActive,
        data.canSetInactive == true
    )
    SetReputationOptionState(
        pane.watchedOption,
        data.isWatched == true,
        data.factionID ~= nil
    )
end

local function UpdateReputationPane(frame)
    local pane = frame.reputationPane

    if not pane or not C_Reputation or not C_Reputation.GetNumFactions then
        return
    end

    local numFactions = tonumber(
        UI:SafeCall(C_Reputation.GetNumFactions)
    ) or 0
    local y = -4
    local selectedIndex

    for index = 1, math.max(numFactions, #pane.rows) do
        local row = pane.rows[index]

        if not row and index <= numFactions then
            row = CreateFrame("Button", nil, pane.listContent)

            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(0, 0, 0, 0)
            row.background = background

            local name = row:CreateFontString(nil, "OVERLAY")
            name:SetJustifyH("LEFT")
            name:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            row.name = name

            local bar = CreateFrame("StatusBar", nil, row)
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            row.bar = bar

            local barBackground = bar:CreateTexture(nil, "BACKGROUND")
            barBackground:SetAllPoints()
            barBackground:SetColorTexture(0, 0, 0, 0.50)

            local rank = bar:CreateFontString(nil, "OVERLAY")
            rank:SetPoint("CENTER", 0, 0)
            rank:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            rank:SetTextColor(0.92, 0.92, 0.94)
            row.rank = rank

            local selected = row:CreateTexture(nil, "BORDER")
            selected:SetAllPoints()
            selected:SetColorTexture(1, 1, 1, 0.09)
            selected:Hide()
            row.selected = selected

            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(1, 1, 1, 0.06)

            pane.rows[index] = row
        end

        if row then
            local data = index <= numFactions and GetFactionData(index)

            if data then
                row.index = index
                row.factionID = data.factionID
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", pane.listContent, "TOPLEFT", 4, y)
                row:SetPoint("TOPRIGHT", pane.listContent, "TOPRIGHT", -4, y)

                if data.isHeader then
                    row:SetHeight(22)
                    row.background:SetColorTexture(1, 1, 1, 0.055)
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", 6, 0)
                    row.name:SetPoint("RIGHT", -6, 0)
                    row.name:SetTextColor(0.88, 0.72, 0.16)
                    row.name:SetText(data.name or "Group")
                    Components:SetHeaderExpandIcon(
                        row, row.name, not data.isCollapsed, 6
                    )
                    row.bar:Hide()
                    row.selected:Hide()
                    row:SetScript("OnClick", function(self)
                        local headerData = GetFactionData(self.index)

                        if not headerData then
                            return
                        end

                        if headerData.isCollapsed then
                            if C_Reputation.ExpandFactionHeader then
                                UI:SafeCall(
                                    C_Reputation.ExpandFactionHeader,
                                    self.index
                                )
                            end
                        elseif C_Reputation.CollapseFactionHeader then
                            UI:SafeCall(
                                C_Reputation.CollapseFactionHeader,
                                self.index
                            )
                        end

                        UpdateReputationPane(frame)
                    end)

                    y = y - 24
                else
                    Components:HideHeaderExpandIcon(row)
                    local reaction = tonumber(data.reaction) or 4
                    local lower = tonumber(data.currentReactionThreshold) or 0
                    local upper = tonumber(data.nextReactionThreshold) or lower
                    local standing = tonumber(data.currentStanding) or lower
                    local current = math.max(0, standing - lower)
                    local maximum = math.max(1, upper - lower)
                    local r, g, b = GetFactionBarColor(reaction)

                    row:SetHeight(30)
                    row.background:SetColorTexture(0, 0, 0, 0)
                    row.name:ClearAllPoints()
                    row.name:SetPoint(
                        "TOPLEFT",
                        data.isChild and 18 or 8,
                        -3
                    )
                    row.name:SetPoint("TOPRIGHT", -8, -3)
                    row.name:SetTextColor(0.92, 0.92, 0.94)
                    row.name:SetText(data.name or "Faction")

                    row.bar:ClearAllPoints()
                    row.bar:SetPoint("BOTTOMLEFT", 8, 3)
                    row.bar:SetPoint("BOTTOMRIGHT", -8, 3)
                    row.bar:SetHeight(10)
                    row.bar:SetMinMaxValues(0, maximum)
                    row.bar:SetValue(math.min(maximum, current))
                    row.bar:SetStatusBarColor(r, g, b, 0.82)
                    row.bar:Show()
                    row.rank:SetText(GetFactionStandingLabel(reaction))

                    local isSelected =
                        pane.selectedFactionID ~= nil
                        and pane.selectedFactionID == data.factionID
                    row.selected:SetShown(isSelected)

                    if isSelected then
                        selectedIndex = index
                    end

                    row:SetScript("OnClick", function(self)
                        pane.selectedFactionID = self.factionID
                        pane.selectedIndex = self.index

                        if C_Reputation.SetSelectedFaction then
                            UI:SafeCall(
                                C_Reputation.SetSelectedFaction,
                                self.index
                            )
                        end

                        UpdateReputationPane(frame)
                    end)

                    y = y - 32
                end

                row:Show()
            else
                row:Hide()
            end
        end
    end

    pane.listContent:SetHeight(math.max(1, -y + 4))
    pane.UpdateScrollRange()

    if not selectedIndex then
        for index = 1, numFactions do
            local data = GetFactionData(index)

            if data and not data.isHeader then
                pane.selectedFactionID = data.factionID
                selectedIndex = index
                break
            end
        end
    end

    UpdateReputationDetails(frame, selectedIndex)
end

local function CreateReputationPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT",
        CONTENT_INSET, -Layout.HEADER_HEIGHT - CONTENT_GAP)
    pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT",
        -CONTENT_INSET, CONTENT_INSET)
    pane:Hide()
    pane.rows = {}
    frame.reputationPane = pane

    local listPanel = CreateFrame("Frame", nil, pane)
    listPanel:SetPoint("TOPLEFT", 0, 0)
    listPanel:SetPoint("BOTTOMLEFT", 0, 0)
    listPanel:SetWidth((LIST_PANE_WIDTH))

    local list = CreateFrame("ScrollFrame", nil, listPanel)
    list:SetPoint("TOPLEFT", 1, -1)
    list:SetPoint("BOTTOMRIGHT", -1, 1)
    list:EnableMouseWheel(true)
    pane.list = list

    local content = CreateFrame("Frame", nil, list)
    content:SetWidth(LIST_PANE_WIDTH - Layout.LIST_CONTENT_INSET)
    content:SetHeight(1)
    list:SetScrollChild(content)
    pane.listContent = content

    local scrollbar = CreateFrame("Slider", nil, listPanel)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPRIGHT", listPanel, "TOPRIGHT", -3, -4)
    scrollbar:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)
    scrollbar:SetMinMaxValues(0, 0)
    scrollbar:SetValueStep(20)
    local _, thumb = Components:StyleScrollBar(scrollbar)

    scrollbar:SetScript("OnValueChanged", function(_, value)
        list:SetVerticalScroll(value or 0)
    end)
    scrollbar:Hide()
    pane.scrollbar = scrollbar

    pane.UpdateScrollRange = function()
        local viewportHeight = list:GetHeight() or 0
        local contentHeight = content:GetHeight() or 0
        local maxScroll = math.max(0, contentHeight - viewportHeight)

        scrollbar:SetMinMaxValues(0, maxScroll)

        if maxScroll > 0 then
            local current = math.min(
                scrollbar:GetValue() or 0,
                maxScroll
            )
            scrollbar:SetValue(current)
            list:SetVerticalScroll(current)

            if thumb then
                local trackHeight = math.max(
                    1,
                    scrollbar:GetHeight() or 1
                )
                local thumbHeight = math.max(
                    20,
                    trackHeight
                        * viewportHeight
                        / math.max(contentHeight, 1)
                )
                thumb:SetHeight(
                    math.min(trackHeight, thumbHeight)
                )
            end

            scrollbar:Show()
        else
            scrollbar:SetValue(0)
            list:SetVerticalScroll(0)
            scrollbar:Hide()
        end
    end

    list:SetScript("OnMouseWheel", function(_, delta)
        local _, maxScroll = scrollbar:GetMinMaxValues()

        if not maxScroll or maxScroll <= 0 then
            return
        end

        scrollbar:SetValue(
            math.max(
                0,
                math.min(
                    maxScroll,
                    (scrollbar:GetValue() or 0) - delta * 32
                )
            )
        )
    end)

    list:SetScript("OnSizeChanged", function()
        pane.UpdateScrollRange()
    end)

    local detail = CreateFrame("Frame", nil, pane)
    detail:SetPoint("TOPLEFT", listPanel, "TOPRIGHT", 0, 0)
    detail:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.detail = detail

    local splitDivider = pane:CreateTexture(nil, "OVERLAY")
    splitDivider:SetPoint(
        "TOPLEFT",
        pane,
        "TOPLEFT",
        (LIST_PANE_WIDTH),
        0
    )
    splitDivider:SetPoint(
        "BOTTOMLEFT",
        pane,
        "BOTTOMLEFT",
        (LIST_PANE_WIDTH),
        0
    )
    splitDivider:SetWidth(1)
    splitDivider:SetColorTexture(unpack(Palette.border))

    local name = detail:CreateFontString(nil, "OVERLAY")
    name:SetPoint("TOPLEFT", 10, -12)
    name:SetPoint("TOPRIGHT", -10, -12)
    name:SetJustifyH("CENTER")
    name:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    name:SetTextColor(0.94, 0.94, 0.96)
    pane.detailName = name

    local standing = detail:CreateFontString(nil, "OVERLAY")
    standing:SetPoint("TOP", name, "BOTTOM", 0, -2)
    standing:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    standing:SetTextColor(0.82, 0.72, 0.22)
    pane.detailStanding = standing

    local bar = CreateFrame("StatusBar", nil, detail)
    bar:SetPoint("TOPLEFT", 14, -58)
    bar:SetPoint("TOPRIGHT", -14, -58)
    bar:SetHeight(15)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    Styles:CreateBorder(bar, Palette.border)
    pane.detailBar = bar

    local barBackground = bar:CreateTexture(nil, "BACKGROUND")
    barBackground:SetAllPoints()
    barBackground:SetColorTexture(0, 0, 0, 0.60)

    local value = bar:CreateFontString(nil, "OVERLAY")
    value:SetPoint("CENTER", 0, 0)
    value:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    value:SetTextColor(0.95, 0.95, 0.97)
    pane.detailValue = value

    local description = detail:CreateFontString(nil, "OVERLAY")
    description:SetPoint("TOPLEFT", 12, -86)
    description:SetPoint("TOPRIGHT", -12, -86)
    description:SetJustifyH("LEFT")
    description:SetJustifyV("TOP")
    description:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    description:SetTextColor(0.86, 0.86, 0.88)
    description:SetWordWrap(true)
    pane.detailDescription = description

    pane.atWarOption = CreateReputationOption(
        detail,
        "At War",
        -285
    )
    pane.inactiveOption = CreateReputationOption(
        detail,
        "Move to Inactive",
        -310
    )
    pane.watchedOption = CreateReputationOption(
        detail,
        "Show as Experience Bar",
        -335
    )

    pane.atWarOption:SetScript("OnClick", function()
        if pane.selectedIndex
            and C_Reputation
            and C_Reputation.ToggleFactionAtWar
        then
            UI:SafeCall(
                C_Reputation.ToggleFactionAtWar,
                pane.selectedIndex
            )
            UpdateReputationPane(frame)
        end
    end)

    pane.inactiveOption:SetScript("OnClick", function()
        if not pane.selectedIndex
            or not C_Reputation
            or not C_Reputation.SetFactionActive
        then
            return
        end

        local isActive = true

        if C_Reputation.IsFactionActive then
            local active = UI:SafeCall(
                C_Reputation.IsFactionActive,
                pane.selectedIndex
            )

            if type(active) == "boolean" then
                isActive = active
            end
        end

        UI:SafeCall(
            C_Reputation.SetFactionActive,
            pane.selectedIndex,
            not isActive
        )
        UpdateReputationPane(frame)
    end)

    pane.watchedOption:SetScript("OnClick", function()
        if not pane.selectedIndex or not C_Reputation then
            return
        end

        local data = GetFactionData(pane.selectedIndex)
        local isWatched = data and data.isWatched == true

        if isWatched then
            if C_Reputation.SetWatchedFactionByID then
                UI:SafeCall(
                    C_Reputation.SetWatchedFactionByID,
                    0
                )
            elseif C_Reputation.SetWatchedFactionByIndex then
                UI:SafeCall(
                    C_Reputation.SetWatchedFactionByIndex,
                    0
                )
            end
        elseif pane.selectedFactionID
            and C_Reputation.SetWatchedFactionByID
        then
            UI:SafeCall(
                C_Reputation.SetWatchedFactionByID,
                pane.selectedFactionID
            )
        elseif C_Reputation.SetWatchedFactionByIndex then
            UI:SafeCall(
                C_Reputation.SetWatchedFactionByIndex,
                pane.selectedIndex
            )
        end

        UpdateReputationPane(frame)

        local xpBar = UI.GetModule
            and UI:GetModule("XPBar")

        if xpBar and xpBar.Refresh then
            xpBar:Refresh()
        end
    end)

    SetReputationOptionState(pane.atWarOption, false, false)
    SetReputationOptionState(pane.inactiveOption, false, false)
    SetReputationOptionState(pane.watchedOption, false, false)
end


local function GetSkillLineData(index)
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfo then
        local data = UI:SafeCall(C_SkillInfo.GetSkillLineInfo, index)

        if type(data) == "table" then
            return data
        end
    end

    if not GetSkillLineInfo then
        return nil
    end

    local ok,
        name,
        isHeader,
        isExpanded,
        rank,
        tempPoints,
        modifier,
        maxRank,
        isAbandonable,
        stepCost,
        rankCost,
        minLevel,
        costType,
        description =
        pcall(GetSkillLineInfo, index)

    if not ok or not name then
        return nil
    end

    return {
        name = name,
        isHeader = isHeader and true or false,
        isCollapsed = isHeader and not isExpanded or false,
        rank = rank,
        tempPoints = tempPoints,
        modifier = modifier,
        maxRank = maxRank,
        isAbandonable = isAbandonable and true or false,
        stepCost = stepCost,
        rankCost = rankCost,
        minLevel = minLevel,
        costType = costType,
        description = description,
    }
end

local function ShouldShowSkillLineData(data)
    if not data then
        return false
    end

    if (tonumber(data.parentSkillLineID) or 0) ~= 0 then
        return false
    end

    if data.isHeader then
        return tonumber(data.skillID) ~= 7
    end

    return tonumber(data.skillLineCategoryID) ~= 7
end

local function GetNumSkillLinesValue()
    if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
        return tonumber(
            UI:SafeCall(C_SkillInfo.GetNumSkillLines)
        ) or 0
    end

    if GetNumSkillLines then
        return tonumber(UI:SafeCall(GetNumSkillLines)) or 0
    end

    return 0
end

local function SetSelectedSkillValue(index)
    if C_SkillInfo and C_SkillInfo.SetSelectedSkill then
        UI:SafeCall(C_SkillInfo.SetSelectedSkill, index)
    elseif SetSelectedSkill then
        UI:SafeCall(SetSelectedSkill, index)
    end
end

local function ExpandSkillHeaderValue(index)
    if C_SkillInfo and C_SkillInfo.ExpandSkillHeader then
        UI:SafeCall(C_SkillInfo.ExpandSkillHeader, index)
    elseif ExpandSkillHeader then
        UI:SafeCall(ExpandSkillHeader, index)
    end
end

local function CollapseSkillHeaderValue(index)
    if C_SkillInfo and C_SkillInfo.CollapseSkillHeader then
        UI:SafeCall(C_SkillInfo.CollapseSkillHeader, index)
    elseif CollapseSkillHeader then
        UI:SafeCall(CollapseSkillHeader, index)
    end
end

local function FormatSkillProgress(data)
    if not data then
        return ""
    end

    local rank = tonumber(data.rank) or 0
    local maximum = math.max(0, tonumber(data.maxRank) or 0)
    local bonus =
        (tonumber(data.tempPoints) or 0)
        + (tonumber(data.modifier) or 0)

    if bonus > 0 then
        return string.format(
            "%d |cff00ff00(+%d)|r / %d",
            rank,
            bonus,
            maximum
        )
    elseif bonus < 0 then
        return string.format(
            "%d |cffff4040(%d)|r / %d",
            rank,
            bonus,
            maximum
        )
    end

    return string.format("%d / %d", rank, maximum)
end

local function UpdateSkillsDetails(frame, index)
    local pane = frame.skillsPane

    if not pane then
        return
    end

    local data = index and GetSkillLineData(index)

    if not data or data.isHeader then
        pane.selectedIndex = nil
        pane.detailName:SetText("Select a skill")
        pane.detailDescription:SetText("")
        pane.detailBar:SetMinMaxValues(0, 1)
        pane.detailBar:SetValue(0)
        pane.detailValue:SetText("")
        return
    end

    pane.selectedIndex = index
    pane.selectedSkillID = data.skillID

    local rank = math.max(0, tonumber(data.rank) or 0)
    local maximum = math.max(1, tonumber(data.maxRank) or 1)

    pane.detailName:SetText(data.name or "Skill")
    pane.detailDescription:SetText(data.description or "")
    pane.detailBar:SetMinMaxValues(0, maximum)
    pane.detailBar:SetValue(math.min(maximum, rank))
    pane.detailBar:SetStatusBarColor(0.07, 0.37, 0.72, 0.90)
    pane.detailValue:SetText(FormatSkillProgress(data))
end

local function UpdateSkillsPane(frame)
    local pane = frame.skillsPane

    if not pane then
        return
    end

    local numSkills = GetNumSkillLinesValue()
    local y = -4
    local selectedIndex

    for index = 1, math.max(numSkills, #pane.rows) do
        local row = pane.rows[index]

        if not row and index <= numSkills then
            row = CreateFrame("Button", nil, pane.listContent)

            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(0, 0, 0, 0)
            row.background = background

            local name = row:CreateFontString(nil, "OVERLAY")
            name:SetJustifyH("LEFT")
            name:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            row.name = name

            local bar = CreateFrame("StatusBar", nil, row)
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            row.bar = bar

            local barBackground = bar:CreateTexture(nil, "BACKGROUND")
            barBackground:SetAllPoints()
            barBackground:SetColorTexture(0, 0, 0, 0.50)

            local value = bar:CreateFontString(nil, "OVERLAY")
            value:SetPoint("CENTER", 0, 0)
            value:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            value:SetTextColor(0.94, 0.94, 0.96)
            row.value = value

            local selected = row:CreateTexture(nil, "BORDER")
            selected:SetAllPoints()
            selected:SetColorTexture(1, 1, 1, 0.09)
            selected:Hide()
            row.selected = selected

            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(1, 1, 1, 0.06)

            pane.rows[index] = row
        end

        if row then
            local data = index <= numSkills
                and GetSkillLineData(index)

            if data and ShouldShowSkillLineData(data) then
                row.index = index
                row.skillID = data.skillID
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", pane.listContent, "TOPLEFT", 4, y)
                row:SetPoint("TOPRIGHT", pane.listContent, "TOPRIGHT", -4, y)

                if data.isHeader then
                    row:SetHeight(22)
                    row.background:SetColorTexture(1, 1, 1, 0.055)
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", 6, 0)
                    row.name:SetPoint("RIGHT", -6, 0)
                    row.name:SetTextColor(0.88, 0.72, 0.16)
                    row.name:SetText(data.name or "Group")
                    Components:SetHeaderExpandIcon(
                        row, row.name, not data.isCollapsed, 6
                    )
                    row.bar:Hide()
                    row.selected:Hide()
                    row:SetScript("OnClick", function(self)
                        local headerData =
                            GetSkillLineData(self.index)

                        if not headerData then
                            return
                        end

                        if headerData.isCollapsed then
                            ExpandSkillHeaderValue(self.index)
                        else
                            CollapseSkillHeaderValue(self.index)
                        end

                        UpdateSkillsPane(frame)
                    end)

                    y = y - 24
                else
                    Components:HideHeaderExpandIcon(row)
                    local rank = math.max(
                        0,
                        tonumber(data.rank) or 0
                    )
                    local maximum = math.max(
                        1,
                        tonumber(data.maxRank) or 1
                    )

                    row:SetHeight(30)
                    row.background:SetColorTexture(0, 0, 0, 0)
                    row.name:ClearAllPoints()
                    row.name:SetPoint("TOPLEFT", 8, -3)
                    row.name:SetPoint("TOPRIGHT", -8, -3)
                    row.name:SetTextColor(0.92, 0.92, 0.94)
                    row.name:SetText(data.name or "Skill")

                    row.bar:ClearAllPoints()
                    row.bar:SetPoint("BOTTOMLEFT", 8, 3)
                    row.bar:SetPoint("BOTTOMRIGHT", -8, 3)
                    row.bar:SetHeight(10)
                    row.bar:SetMinMaxValues(0, maximum)
                    row.bar:SetValue(math.min(maximum, rank))
                    row.bar:SetStatusBarColor(
                        0.07,
                        0.37,
                        0.72,
                        0.86
                    )
                    row.bar:Show()
                    row.value:SetText(FormatSkillProgress(data))

                    local isSelected =
                        pane.selectedSkillID ~= nil
                        and data.skillID ~= nil
                        and pane.selectedSkillID == data.skillID

                    if not pane.selectedSkillID then
                        isSelected =
                            pane.selectedIndex == index
                    end

                    row.selected:SetShown(isSelected)

                    if isSelected then
                        selectedIndex = index
                    end

                    row:SetScript("OnClick", function(self)
                        pane.selectedIndex = self.index
                        pane.selectedSkillID = self.skillID
                        SetSelectedSkillValue(self.index)
                        UpdateSkillsPane(frame)
                    end)

                    y = y - 32
                end

                row:Show()
            else
                row:Hide()
            end
        end
    end

    pane.listContent:SetHeight(math.max(1, -y + 4))
    pane.UpdateScrollRange()

    if not selectedIndex then
        local selectedFromAPI

        if C_SkillInfo and C_SkillInfo.GetSelectedSkill then
            selectedFromAPI = tonumber(
                UI:SafeCall(C_SkillInfo.GetSelectedSkill)
            )
        elseif GetSelectedSkill then
            selectedFromAPI = tonumber(
                UI:SafeCall(GetSelectedSkill)
            )
        end

        if selectedFromAPI
            and selectedFromAPI > 0
            and selectedFromAPI <= numSkills
        then
            local data = GetSkillLineData(selectedFromAPI)

            if data
                and not data.isHeader
                and ShouldShowSkillLineData(data)
            then
                pane.selectedIndex = selectedFromAPI
                pane.selectedSkillID = data.skillID
                selectedIndex = selectedFromAPI
            end
        end
    end

    if not selectedIndex then
        for index = 1, numSkills do
            local data = GetSkillLineData(index)

            if data
                and not data.isHeader
                and ShouldShowSkillLineData(data)
            then
                pane.selectedIndex = index
                pane.selectedSkillID = data.skillID
                selectedIndex = index
                break
            end
        end
    end

    UpdateSkillsDetails(frame, selectedIndex)
end

local function CreateSkillsPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT",
        CONTENT_INSET, -Layout.HEADER_HEIGHT - CONTENT_GAP)
    pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT",
        -CONTENT_INSET, CONTENT_INSET)
    pane:Hide()
    pane.rows = {}
    pane.elapsed = 0
    frame.skillsPane = pane

    local listPanel = CreateFrame("Frame", nil, pane)
    listPanel:SetPoint("TOPLEFT", 0, 0)
    listPanel:SetPoint("BOTTOMLEFT", 0, 0)
    listPanel:SetWidth((LIST_PANE_WIDTH))

    local list = CreateFrame("ScrollFrame", nil, listPanel)
    list:SetPoint("TOPLEFT", 1, -1)
    list:SetPoint("BOTTOMRIGHT", -1, 1)
    list:EnableMouseWheel(true)
    pane.list = list

    local content = CreateFrame("Frame", nil, list)
    content:SetWidth(LIST_PANE_WIDTH - Layout.LIST_CONTENT_INSET)
    content:SetHeight(1)
    list:SetScrollChild(content)
    pane.listContent = content

    local scrollbar = CreateFrame("Slider", nil, listPanel)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPRIGHT", listPanel, "TOPRIGHT", -3, -4)
    scrollbar:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -3, 4)
    scrollbar:SetMinMaxValues(0, 0)
    scrollbar:SetValueStep(20)
    local _, thumb = Components:StyleScrollBar(scrollbar)

    scrollbar:SetScript("OnValueChanged", function(_, value)
        list:SetVerticalScroll(value or 0)
    end)
    scrollbar:Hide()
    pane.scrollbar = scrollbar

    pane.UpdateScrollRange = function()
        local viewportHeight = list:GetHeight() or 0
        local contentHeight = content:GetHeight() or 0
        local maxScroll = math.max(
            0,
            contentHeight - viewportHeight
        )

        scrollbar:SetMinMaxValues(0, maxScroll)

        if maxScroll > 0 then
            local current = math.min(
                scrollbar:GetValue() or 0,
                maxScroll
            )
            scrollbar:SetValue(current)
            list:SetVerticalScroll(current)

            if thumb then
                local trackHeight = math.max(
                    1,
                    scrollbar:GetHeight() or 1
                )
                local thumbHeight = math.max(
                    20,
                    trackHeight
                        * viewportHeight
                        / math.max(contentHeight, 1)
                )
                thumb:SetHeight(
                    math.min(trackHeight, thumbHeight)
                )
            end

            scrollbar:Show()
        else
            scrollbar:SetValue(0)
            list:SetVerticalScroll(0)
            scrollbar:Hide()
        end
    end

    list:SetScript("OnMouseWheel", function(_, delta)
        local _, maxScroll = scrollbar:GetMinMaxValues()

        if not maxScroll or maxScroll <= 0 then
            return
        end

        scrollbar:SetValue(
            math.max(
                0,
                math.min(
                    maxScroll,
                    (scrollbar:GetValue() or 0) - delta * 32
                )
            )
        )
    end)

    list:SetScript("OnSizeChanged", function()
        pane.UpdateScrollRange()
    end)

    local detail = CreateFrame("Frame", nil, pane)
    detail:SetPoint("TOPLEFT", listPanel, "TOPRIGHT", 0, 0)
    detail:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.detail = detail

    local splitDivider = pane:CreateTexture(nil, "OVERLAY")
    splitDivider:SetPoint(
        "TOPLEFT",
        pane,
        "TOPLEFT",
        (LIST_PANE_WIDTH),
        0
    )
    splitDivider:SetPoint(
        "BOTTOMLEFT",
        pane,
        "BOTTOMLEFT",
        (LIST_PANE_WIDTH),
        0
    )
    splitDivider:SetWidth(1)
    splitDivider:SetColorTexture(unpack(Palette.border))

    local name = detail:CreateFontString(nil, "OVERLAY")
    name:SetPoint("TOPLEFT", 10, -14)
    name:SetPoint("TOPRIGHT", -10, -14)
    name:SetJustifyH("CENTER")
    name:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    name:SetTextColor(0.94, 0.94, 0.96)
    pane.detailName = name

    local bar = CreateFrame("StatusBar", nil, detail)
    bar:SetPoint("TOPLEFT", 14, -58)
    bar:SetPoint("TOPRIGHT", -14, -58)
    bar:SetHeight(15)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    Styles:CreateBorder(bar, Palette.border)
    pane.detailBar = bar

    local barBackground = bar:CreateTexture(nil, "BACKGROUND")
    barBackground:SetAllPoints()
    barBackground:SetColorTexture(0, 0, 0, 0.60)

    local value = bar:CreateFontString(nil, "OVERLAY")
    value:SetPoint("CENTER", 0, 0)
    value:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    value:SetTextColor(0.95, 0.95, 0.97)
    pane.detailValue = value

    local description = detail:CreateFontString(nil, "OVERLAY")
    description:SetPoint("TOPLEFT", 12, -86)
    description:SetPoint("TOPRIGHT", -12, -86)
    description:SetJustifyH("LEFT")
    description:SetJustifyV("TOP")
    description:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    description:SetTextColor(0.86, 0.86, 0.88)
    description:SetWordWrap(true)
    pane.detailDescription = description

    pane:SetScript("OnShow", function()
        pane.elapsed = 0
        UpdateSkillsPane(frame)
    end)

    pane:SetScript("OnUpdate", function(_, elapsed)
        pane.elapsed = (pane.elapsed or 0) + elapsed

        if pane.elapsed < 0.5 then
            return
        end

        pane.elapsed = 0
        UpdateSkillsPane(frame)
    end)
end

local nativeCharacterPages = {
    pvp = {
        frameName = "PVPRankFrame",
        title = "Player vs. Player",
    },
    currency = {
        addon = "Blizzard_TokenUI",
        frameName = "TokenFrame",
        title = "Currency",
    },
    statistics = {
        addon = "Blizzard_Statistics",
        frameName = "StatisticsFrame",
        title = "Statistics",
    },
}

local function LoadNativePageAddon(config)
    if not config or not config.addon or _G[config.frameName] then
        return
    end

    if C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, config.addon)
    elseif LoadAddOn then
        pcall(LoadAddOn, config.addon)
    end
end

local function LayoutNativeCharacterPage(frame, page, nativeFrame)
    local leftPane = frame.nativeLeftPane
    local rightPane = frame.nativeRightPane

    nativeFrame:ClearAllPoints()
    nativeFrame:SetAllPoints(frame.nativePane)

    if page == "pvp" then
        if nativeFrame.SeasonTimerField then
            nativeFrame.SeasonTimerField:ClearAllPoints()
            nativeFrame.SeasonTimerField:SetPoint(
                "TOPRIGHT",
                leftPane,
                "TOPRIGHT",
                -8,
                -8
            )
        end

        if nativeFrame.MainInfoFrame then
            nativeFrame.MainInfoFrame:ClearAllPoints()
            nativeFrame.MainInfoFrame:SetPoint(
                "TOPLEFT",
                leftPane,
                "TOPLEFT",
                0,
                -18
            )
            nativeFrame.MainInfoFrame:SetPoint(
                "BOTTOMRIGHT",
                leftPane,
                "BOTTOMRIGHT",
                0,
                0
            )
        end

        if nativeFrame.DetailFrame then
            nativeFrame.DetailFrame:ClearAllPoints()
            nativeFrame.DetailFrame:SetPoint(
                "TOPLEFT",
                rightPane,
                "TOPLEFT",
                7,
                -8
            )
            nativeFrame.DetailFrame:SetPoint(
                "BOTTOMRIGHT",
                rightPane,
                "BOTTOMRIGHT",
                -7,
                8
            )
        end
    elseif page == "currency" then
        if nativeFrame.ScrollBox then
            nativeFrame.ScrollBox:ClearAllPoints()
            nativeFrame.ScrollBox:SetPoint(
                "TOPLEFT",
                leftPane,
                "TOPLEFT",
                8,
                -8
            )
            nativeFrame.ScrollBox:SetPoint(
                "BOTTOMRIGHT",
                leftPane,
                "BOTTOMRIGHT",
                -22,
                8
            )
        end

        if nativeFrame.ScrollBar and nativeFrame.ScrollBox then
            nativeFrame.ScrollBar:ClearAllPoints()
            nativeFrame.ScrollBar:SetPoint(
                "TOPLEFT",
                nativeFrame.ScrollBox,
                "TOPRIGHT",
                4,
                -2
            )
            nativeFrame.ScrollBar:SetPoint(
                "BOTTOMLEFT",
                nativeFrame.ScrollBox,
                "BOTTOMRIGHT",
                4,
                4
            )
        end

        if nativeFrame.LoadingSpinner then
            nativeFrame.LoadingSpinner:ClearAllPoints()
            nativeFrame.LoadingSpinner:SetPoint("CENTER", leftPane)
        end

        if nativeFrame.DetailFrame then
            nativeFrame.DetailFrame:ClearAllPoints()
            nativeFrame.DetailFrame:SetPoint(
                "TOPLEFT",
                rightPane,
                "TOPLEFT",
                7,
                -8
            )
            nativeFrame.DetailFrame:SetPoint(
                "BOTTOMRIGHT",
                rightPane,
                "BOTTOMRIGHT",
                -7,
                8
            )
        end
    elseif page == "statistics" then
        if nativeFrame.ScrollBox then
            nativeFrame.ScrollBox:ClearAllPoints()
            nativeFrame.ScrollBox:SetPoint(
                "TOPLEFT",
                leftPane,
                "TOPLEFT",
                8,
                -8
            )
            nativeFrame.ScrollBox:SetPoint(
                "BOTTOMRIGHT",
                leftPane,
                "BOTTOMRIGHT",
                -22,
                8
            )
        end

        if nativeFrame.ScrollBar and nativeFrame.ScrollBox then
            nativeFrame.ScrollBar:ClearAllPoints()
            nativeFrame.ScrollBar:SetPoint(
                "TOPLEFT",
                nativeFrame.ScrollBox,
                "TOPRIGHT",
                4,
                -2
            )
            nativeFrame.ScrollBar:SetPoint(
                "BOTTOMLEFT",
                nativeFrame.ScrollBox,
                "BOTTOMRIGHT",
                4,
                4
            )
        end
    end

    if (page == "currency" or page == "statistics")
        and nativeFrame.ScrollBar
    then
        Components:StyleScrollBar(nativeFrame.ScrollBar)
    end
end

local function HideNativeHeaderTextures(row, keepTexture)
    if row.KamiHeaderTexturesHidden then
        return
    end

    row.KamiHeaderTexturesHidden = true

    for index = 1, select("#", row:GetRegions()) do
        local region = select(index, row:GetRegions())

        if region
            and region.IsObjectType
            and region:IsObjectType("Texture")
            and region ~= keepTexture
        then
            region:SetAlpha(0)
        end
    end
end

local function HideNativeToggleTextures(button)
    if not button then
        return
    end

    local normal = button:GetNormalTexture()
    local pushed = button:GetPushedTexture()
    local highlight = button:GetHighlightTexture()

    if normal then
        normal:SetAlpha(0)
    end

    if pushed then
        pushed:SetAlpha(0)
    end

    if highlight then
        highlight:SetAlpha(0)
    end
end

local function EnsureNativeHeaderBackground(row)
    if row.KamiHeaderBackground then
        return row.KamiHeaderBackground
    end

    local background = row:CreateTexture(nil, "BACKGROUND", nil, 7)
    background:SetAllPoints()
    background:SetColorTexture(1, 1, 1, 0.055)
    row.KamiHeaderBackground = background

    return background
end

local function StyleNativeHeader(
    row,
    label,
    text,
    collapsed,
    indent,
    refresh
)
    if not row or not label then
        return
    end

    HideNativeHeaderTextures(row, row.StateIcon)
    EnsureNativeHeaderBackground(row)

    if row.StateIcon then
        row.StateIcon:SetAlpha(0)
    end

    if row.ToggleCollapseButton then
        HideNativeToggleTextures(row.ToggleCollapseButton)
    end

    label:ClearAllPoints()
    label:SetPoint("LEFT", row, "LEFT", indent or 6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    label:SetJustifyH("LEFT")
    label:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    label:SetTextColor(0.88, 0.72, 0.16)
    label:SetText(text or "")
    Components:SetHeaderExpandIcon(row, label, not collapsed, indent or 6)

    if refresh
        and row.IsObjectType
        and row:IsObjectType("Button")
        and not row.KamiHeaderClickHooked
    then
        row.KamiHeaderClickHooked = true
        row:HookScript("OnClick", function()
            C_Timer.After(0, refresh)
        end)
    end

    if refresh
        and row.ToggleCollapseButton
        and not row.ToggleCollapseButton.KamiHeaderClickHooked
    then
        row.ToggleCollapseButton.KamiHeaderClickHooked = true
        row.ToggleCollapseButton:HookScript("OnClick", function()
            C_Timer.After(0, refresh)
        end)
    end
end

local function StyleNativeEntry(row, name, value)
    if not row then
        return
    end

    Components:HideHeaderExpandIcon(row)
    if name then
        name:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        name:SetTextColor(0.92, 0.92, 0.94)
    end

    if value then
        value:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        value:SetTextColor(0.90, 0.90, 0.92)
    end

    local highlight = row.Content
        and row.Content.BackgroundHighlight

    if highlight and highlight.TextureRegions then
        for _, texture in ipairs(highlight.TextureRegions) do
            texture:SetVertexColor(1, 1, 1)
        end
    end
end

local function StyleNativeCharacterPageList(frame, page, nativeFrame)
    local scrollBox = nativeFrame and nativeFrame.ScrollBox

    if not scrollBox or not scrollBox.ForEachFrame then
        return
    end

    local function Refresh()
        if nativeFrame:IsShown() then
            StyleNativeCharacterPageList(frame, page, nativeFrame)
        end
    end

    scrollBox:ForEachFrame(function(row)
        local data = row.elementData

        if page == "currency" then
            if data and data.isHeader then
                local collapsed = not data.isHeaderExpanded

                if row.Name then
                    StyleNativeHeader(
                        row,
                        row.Name,
                        data.name,
                        collapsed,
                        6,
                        Refresh
                    )
                elseif row.Text then
                    StyleNativeHeader(
                        row,
                        row.Text,
                        data.name,
                        collapsed,
                        14,
                        Refresh
                    )
                end
            elseif row.Content then
                StyleNativeEntry(
                    row,
                    row.Content.Name,
                    row.Content.Count
                )
            end
        elseif page == "statistics" then
            if data and data.isCategory then
                local collapsed = row.treeNode
                    and row.treeNode.IsCollapsed
                    and row.treeNode:IsCollapsed()

                if row.Name then
                    StyleNativeHeader(
                        row,
                        row.Name,
                        data.name,
                        collapsed == true,
                        6,
                        Refresh
                    )
                elseif row.Content and row.Content.Name then
                    StyleNativeHeader(
                        row,
                        row.Content.Name,
                        data.name,
                        collapsed == true,
                        14,
                        Refresh
                    )
                end
            elseif row.Content then
                StyleNativeEntry(
                    row,
                    row.Content.Name,
                    row.Content.Value
                )
            end
        end
    end)
end

local function EnsureNativeCharacterPage(frame, page)
    local config = nativeCharacterPages[page]

    if not config then
        return nil
    end

    LoadNativePageAddon(config)

    local nativeFrame = _G[config.frameName]

    if not nativeFrame then
        return nil
    end

    if nativeFrame:GetParent() ~= frame.nativePane then
        nativeFrame:SetParent(frame.nativePane)
        nativeFrame:SetFrameStrata(frame:GetFrameStrata())
        nativeFrame:SetFrameLevel(frame.nativePane:GetFrameLevel() + 1)
    end

    LayoutNativeCharacterPage(frame, page, nativeFrame)
    frame.nativePages[page] = nativeFrame

    if (page == "currency" or page == "statistics")
        and not nativeFrame.KamiListStyleHooked
        and hooksecurefunc
        and nativeFrame.Update
    then
        nativeFrame.KamiListStyleHooked = true

        hooksecurefunc(nativeFrame, "Update", function(self)
            C_Timer.After(0, function()
                if self:IsShown() then
                    StyleNativeCharacterPageList(
                        frame,
                        page,
                        self
                    )
                end
            end)
        end)
    end

    if page == "currency" or page == "statistics" then
        C_Timer.After(0, function()
            if nativeFrame:IsShown() then
                StyleNativeCharacterPageList(
                    frame,
                    page,
                    nativeFrame
                )
            end
        end)
    end

    return nativeFrame
end

local function HideNativeCharacterPages(frame, exceptPage)
    for page, nativeFrame in pairs(frame.nativePages or {}) do
        if page ~= exceptPage and nativeFrame then
            nativeFrame:Hide()
        end
    end
end

local function LayoutOuterTabs(frame, hasPet)
    local tabWidth = hasPet and 74 or 76
    local index = 0

    for _, tab in ipairs(frame.tabs or {}) do
        local visible = tab.page ~= "pet" or hasPet
        tab:SetShown(visible)
        if visible then
            tab:SetWidth(tabWidth)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT",
                CONTENT_INSET + index * tabWidth, 1)
            index = index + 1
        end
    end
    frame.hasPetTab = hasPet
end

SetOuterPage = function(frame, page)
    if page ~= "character" and Module.CloseEquipmentFlyout then
        Module:CloseEquipmentFlyout()
    end
    local _, _, isCurrent = Module:GetViewedCharacter()
    local hasPet = isCurrent and PetPane.Available() or false
    local validPages = {
        character = true,
        pet = hasPet,
        reputation = true,
        skills = true,
        pvp = true,
        currency = true,
        statistics = true,
    }

    if not isCurrent or not validPages[page] then
        page = "character"
    end

    local nativePage = nativeCharacterPages[page]
    local nativeFrame

    if nativePage then
        nativeFrame = EnsureNativeCharacterPage(frame, page)

        if not nativeFrame then
            UI:Print("Blizzard " .. page .. " page is unavailable")
            page = "character"
            nativePage = nil
        end
    end

    local previousPage = frame.page
    frame.page = page
    LayoutOuterTabs(frame, hasPet)
    HideNativeCharacterPages(frame, nativePage and page or nil)

    if frame.characterPane then
        frame.characterPane:SetShown(page == "character")
    end

    if frame.sidebar then
        frame.sidebar:SetShown(page == "character")
    end

    if frame.petPane then
        frame.petPane:SetShown(page == "pet")
    end

    if frame.reputationPane then
        frame.reputationPane:SetShown(page == "reputation")
    end

    if frame.skillsPane then
        frame.skillsPane:SetShown(page == "skills")
    end

    if frame.nativePane then
        frame.nativePane:SetShown(nativePage ~= nil)
    end

    if nativeFrame then
        nativeFrame:Show()
    end

    if page == "character" then
        UpdatePlayerInfo(frame)
        frame.details:Show()
        frame.titleButton:SetShown(isCurrent)
        frame.titleArrow:SetShown(isCurrent)
    elseif page == "pet" then
        frame.titleButton:Hide()
        frame.titleArrow:Hide()
        frame.titleMenu:Hide()
        frame.details:Show()
        PetPane.Refresh(frame, previousPage ~= "pet")
    elseif page == "reputation" then
        frame.name:SetText("Reputation")
        frame.name:SetTextColor(0.88, 0.72, 0.16)
        frame.details:Hide()
        frame.titleButton:Hide()
        frame.titleArrow:Hide()
        UpdateReputationPane(frame)
    elseif page == "skills" then
        frame.name:SetText("Skills")
        frame.name:SetTextColor(0.88, 0.72, 0.16)
        frame.details:Hide()
        frame.titleButton:Hide()
        frame.titleArrow:Hide()
        UpdateSkillsPane(frame)
    elseif nativePage then
        frame.name:SetText(nativePage.title)
        frame.name:SetTextColor(0.88, 0.72, 0.16)
        frame.details:Hide()
        frame.titleButton:Hide()
        frame.titleArrow:Hide()
    end

    for _, tab in ipairs(frame.tabs or {}) do
        local active = tab.page == page
        local available = tab.enabled
            and (isCurrent or tab.page == "character")

        tab:SetEnabled(available)

        Components:SetTabState(tab, active, available)
    end
end

local function CreateSidebar(frame)
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint(
        "TOPRIGHT",
        frame,
        "TOPRIGHT",
        -CONTENT_INSET,
        -Layout.HEADER_HEIGHT - CONTENT_GAP
    )
    sidebar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT",
        -CONTENT_INSET, CONTENT_INSET)
    sidebar:SetWidth(SIDEBAR_WIDTH)
    frame.sidebar = sidebar

    local divider = sidebar:CreateTexture(nil, "OVERLAY")
    divider:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, -25)
    divider:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 0, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(unpack(Palette.border))
    sidebar.divider = divider

    local statsTab = CreateFrame("Button", nil, sidebar)
    statsTab:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 1, -1)
    statsTab:SetPoint("TOPRIGHT", sidebar, "TOP", 0, -1)
    statsTab:SetHeight(24)
    Components:StyleTab(statsTab, {
        metallic = true,
        height = 24,
        orientation = "top",
        text = "Stats",
        active = true,
    })

    statsTab:SetScript("OnClick", function()
        SetSidebarMode(frame, "stats")
    end)
    sidebar.statsTab = statsTab

    local equipmentTab = CreateFrame("Button", nil, sidebar)
    equipmentTab:SetPoint("TOPLEFT", sidebar, "TOP", 0, -1)
    equipmentTab:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -1, -1)
    equipmentTab:SetHeight(24)
    Components:StyleTab(equipmentTab, {
        metallic = true,
        height = 24,
        orientation = "top",
        text = "Equipment",
        joinLeft = true,
    })

    equipmentTab:SetScript("OnClick", function()
        SetSidebarMode(frame, "equipment")
    end)
    sidebar.equipmentTab = equipmentTab

    local statsPane = CreateFrame("ScrollFrame", nil, sidebar)
    statsPane:SetPoint("TOPLEFT", 1, -25)
    statsPane:SetPoint("BOTTOMRIGHT", -1, 1)
    statsPane:EnableMouseWheel(true)
    sidebar.statsPane = statsPane

    local statsContent = CreateFrame("Frame", nil, statsPane)
    statsContent:SetWidth(SIDEBAR_WIDTH - 12)
    statsContent:SetHeight(1)
    statsPane:SetScrollChild(statsContent)
    statsPane.content = statsContent

    -- Use explicit top-down pointer geometry instead of a native
    -- Slider's ambiguous vertical direction. The content offset and
    -- thumb position now share exactly the same coordinate system.
    local statsScrollbar = CreateFrame("Frame", nil, statsPane)
    statsScrollbar:SetPoint("TOPRIGHT", statsPane, "TOPRIGHT", -3, -3)
    statsScrollbar:SetPoint("BOTTOMRIGHT", statsPane, "BOTTOMRIGHT", -3, 3)
    statsScrollbar:SetWidth(Palette.scrollbar.width)
    statsScrollbar:EnableMouse(true)
    statsScrollbar:EnableMouseWheel(true)
    local padding = Palette.scrollbar.hitPadding or 2
    statsScrollbar:SetHitRectInsets(-padding, -padding, 0, 0)
    local track = statsScrollbar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    Styles:SetColor(track, Palette.scrollbar.track)
    local scrollThumb = statsScrollbar:CreateTexture(nil, "ARTWORK")
    scrollThumb:SetWidth(Palette.scrollbar.width)
    statsScrollbar.KamiStyledScrollThumb = scrollThumb
    Components:RefreshScrollBarTint(statsScrollbar)
    statsScrollbar:Hide()
    statsPane.scrollbar = statsScrollbar
    local maxScroll = 0

    local function ThumbTravel()
        return math.max(0, statsScrollbar:GetHeight() - scrollThumb:GetHeight())
    end

    local function SetStatsScroll(value)
        value = math.max(0, math.min(maxScroll, value or 0))
        statsPane:SetVerticalScroll(value)
        scrollThumb:ClearAllPoints()
        scrollThumb:SetPoint("TOP", statsScrollbar, "TOP", 0,
            maxScroll > 0 and -ThumbTravel() * value / maxScroll or 0)
    end

    local function PointerOffset()
        local _, y = GetCursorPosition()
        local top = statsScrollbar:GetTop()
        if not top then return end
        return top - y / statsScrollbar:GetEffectiveScale()
    end

    local function DragStatsThumb()
        local pointer = PointerOffset()
        local travel = ThumbTravel()
        if pointer and travel > 0 then
            SetStatsScroll((pointer - statsScrollbar.grabOffset)
                / travel * maxScroll)
        end
    end

    local function StopStatsDrag()
        statsScrollbar.grabOffset = nil
        statsScrollbar:SetScript("OnUpdate", nil)
    end

    statsScrollbar:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or maxScroll <= 0 then return end
        local pointer = PointerOffset()
        if not pointer then return end
        local top = ThumbTravel() * statsPane:GetVerticalScroll() / maxScroll
        local height = scrollThumb:GetHeight()
        statsScrollbar.grabOffset = pointer >= top and pointer <= top + height
            and pointer - top or height / 2
        DragStatsThumb()
        statsScrollbar:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then StopStatsDrag(); return end
            DragStatsThumb()
        end)
    end)
    statsScrollbar:SetScript("OnMouseUp", StopStatsDrag)
    statsScrollbar:SetScript("OnHide", StopStatsDrag)
    statsScrollbar:SetScript("OnShow", function()
        Components:RefreshScrollBarTint(statsScrollbar)
    end)

    local function UpdateStatsScrollRange()
        local viewportHeight = statsPane:GetHeight() or 0
        local contentHeight = statsContent:GetHeight() or 0
        local previousScroll = statsPane:GetVerticalScroll() or 0
        maxScroll = math.max(0, contentHeight - viewportHeight)
        local paneWidth = statsPane:GetWidth() or 0
        if maxScroll > 0 then
            statsContent:SetWidth(math.max(1, paneWidth - 11))
            local trackHeight = math.max(1, statsScrollbar:GetHeight() or 1)
            scrollThumb:SetHeight(math.min(trackHeight, math.max(20,
                trackHeight * viewportHeight / math.max(contentHeight, 1))))
            SetStatsScroll(previousScroll)
            statsScrollbar:Show()
        else
            statsContent:SetWidth(math.max(1, paneWidth))
            SetStatsScroll(0)
            statsScrollbar:Hide()
        end
    end

    local function StatsWheel(_, delta)
        SetStatsScroll((statsPane:GetVerticalScroll() or 0) - delta * 28)
    end
    statsPane:SetScript("OnMouseWheel", StatsWheel)
    statsScrollbar:SetScript("OnMouseWheel", StatsWheel)

    statsPane:SetScript("OnSizeChanged", function()
        UpdateStatsScrollRange()
    end)

    local LayoutStatsContent

    statsPane.rowWidgets = {}
    statsPane.headerWidgets = {}

    LayoutStatsContent = function()
        local y = -4
        local collapsed = false

        for _, widget in pairs(statsPane.rowWidgets) do
            widget:Hide()
        end
        for _, widget in pairs(statsPane.headerWidgets) do
            widget:Hide()
        end

        for _, section in ipairs(statsPane.sections or {}) do
            local header = section.header

            header:ClearAllPoints()
            header:SetPoint(
                "TOPLEFT", statsContent, "TOPLEFT", 0, y
            )
            header:SetPoint(
                "TOPRIGHT", statsContent, "TOPRIGHT", 0, y
            )
            header:Show()
            collapsed = header.collapsed == true
            header:SetExpanded(not collapsed)
            y = y - 18

            if not collapsed then
                for _, row in ipairs(section.rows) do
                    row:ClearAllPoints()
                    row:SetPoint(
                        "TOPLEFT", statsContent, "TOPLEFT", 8, y
                    )
                    row:SetPoint(
                        "TOPRIGHT", statsContent, "TOPRIGHT", -8, y
                    )
                    row:Show()
                    y = y - 14
                end
            end
        end

        statsContent:SetHeight(math.max(1, -y + 4))
        UpdateStatsScrollRange()
    end

    statsPane.RenderStatLayout = function(self, definitions, updateRow)
        local sections = {}
        local section

        for _, data in ipairs(definitions) do
            if data.header then
                section = {
                    data = data,
                    rows = {},
                }
                sections[#sections + 1] = section
            elseif section then
                local row = self.rowWidgets[data.statID]

                if not row then
                    row = CreateSidebarRow(statsContent, -4)
                    row:SetHeight(13)
                    row.statID = data.statID
                    self.rowWidgets[data.statID] = row
                end

                if updateRow(row, data) then
                    section.rows[#section.rows + 1] = row
                end
            end
        end

        self.sections = {}

        for _, candidate in ipairs(sections) do
            if #candidate.rows > 0 then
                local data = candidate.data
                local header = self.headerWidgets[data.statID]

                if not header then
                    header = CreateSidebarHeader(
                        statsContent, -4, data.header
                    )
                    header.collapsed = false
                    header:SetScript("OnClick", function(self)
                        self.collapsed = not self.collapsed
                        self:SetExpanded(not self.collapsed)
                        LayoutStatsContent()
                    end)
                    self.headerWidgets[data.statID] = header
                end

                self.sections[#self.sections + 1] = {
                    header = header,
                    rows = candidate.rows,
                }
            end
        end

        LayoutStatsContent()
    end

    LayoutStatsContent()

    local equipmentPane = CreateFrame("Frame", nil, sidebar)
    equipmentPane:SetPoint("TOPLEFT", 1, -25)
    equipmentPane:SetPoint("BOTTOMRIGHT", -1, 1)
    equipmentPane.rows = {}
    equipmentPane:Hide()
    sidebar.equipmentPane = equipmentPane

    local empty = equipmentPane:CreateFontString(nil, "OVERLAY")
    empty:SetPoint("TOPLEFT", equipmentPane, "TOPLEFT", 8, -10)
    empty:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    empty:SetTextColor(0.55, 0.55, 0.58)
    empty:SetText("Equipment Sets")
    equipmentPane.empty = empty

    local newSet = CreateFrame("Button", nil, equipmentPane)
    newSet:SetSize(44, 18)
    newSet:SetPoint("TOPRIGHT", equipmentPane, "TOPRIGHT", -6, -5)
    Components:StyleButton(newSet, { metallic = true, text = "New" })
    equipmentPane.newSet = newSet

    local createDialog = CreateFrame(
        "Frame",
        nil,
        equipmentPane,
        "BackdropTemplate"
    )
    createDialog:SetSize(145, 78)
    createDialog:SetPoint("CENTER", equipmentPane, "CENTER", 0, 12)
    createDialog:SetFrameLevel(equipmentPane:GetFrameLevel() + 20)
    createDialog:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    createDialog:SetBackdropColor(0, 0, 0, 0.96)
    createDialog:SetBackdropBorderColor(unpack(Palette.border))
    createDialog:Hide()
    equipmentPane.createDialog = createDialog

    local dialogTitle = createDialog:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    dialogTitle:SetPoint("TOP", 0, -7)
    dialogTitle:SetText("New Equipment Set")

    local nameInput = CreateFrame(
        "EditBox",
        nil,
        createDialog,
        "InputBoxTemplate"
    )
    nameInput:SetSize(125, 20)
    nameInput:SetPoint("TOP", dialogTitle, "BOTTOM", 0, -6)
    nameInput:SetAutoFocus(false)
    nameInput:SetMaxLetters(31)
    createDialog.nameInput = nameInput

    local createButton = CreateFrame("Button", nil, createDialog)
    createButton:SetSize(56, 18)
    createButton:SetPoint("BOTTOMLEFT", createDialog, "BOTTOMLEFT", 9, 7)
    Components:StyleButton(createButton, { metallic = true, text = "Create" })

    local cancelButton = CreateFrame("Button", nil, createDialog)
    cancelButton:SetSize(56, 18)
    cancelButton:SetPoint("BOTTOMRIGHT", createDialog, "BOTTOMRIGHT", -9, 7)
    Components:StyleButton(cancelButton, { metallic = true, text = "Cancel" })

    local function CloseCreateDialog()
        nameInput:ClearFocus()
        createDialog:Hide()
    end

    local function CreateEquipmentSet()
        local name = nameInput:GetText() or ""

        if strtrim then
            name = strtrim(name)
        else
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
        end

        if name == ""
            or not C_EquipmentSet
            or not C_EquipmentSet.CreateEquipmentSet
        then
            return
        end

        equipmentPane.pendingSetName = name
        UI:SafeCall(C_EquipmentSet.CreateEquipmentSet, name)
        CloseCreateDialog()

        C_Timer.After(0, function()
            UpdateEquipmentPane(frame)
        end)
    end

    newSet:SetScript("OnClick", function()
        if OpenEquipmentSetPopup(frame) then
            return
        end

        nameInput:SetText("")
        createDialog:Show()
        nameInput:SetFocus()
    end)

    createButton:SetScript("OnClick", CreateEquipmentSet)
    cancelButton:SetScript("OnClick", CloseCreateDialog)
    nameInput:SetScript("OnEnterPressed", CreateEquipmentSet)
    nameInput:SetScript("OnEscapePressed", CloseCreateDialog)

    equipmentPane:SetScript("OnHide", function()
        CloseCreateDialog()
    end)

    local equip = CreateFrame("Button", nil, equipmentPane)
    equip:SetSize(66, 20)
    equip:SetPoint("BOTTOMRIGHT", equipmentPane, "BOTTOM", -3, 8)
    Components:StyleButton(equip, { metallic = true, text = "Equip" })

    equip:SetScript("OnClick", function()
        local setID = equipmentPane.selectedSetID

        if not setID then
            return
        end

        if C_EquipmentSet and C_EquipmentSet.UseEquipmentSet then
            UI:SafeCall(C_EquipmentSet.UseEquipmentSet, setID)
        elseif EquipmentManager_EquipSet then
            UI:SafeCall(EquipmentManager_EquipSet, setID)
        end
    end)
    equipmentPane.equip = equip

    local save = CreateFrame("Button", nil, equipmentPane)
    save:SetSize(66, 20)
    save:SetPoint("BOTTOMLEFT", equipmentPane, "BOTTOM", 3, 8)
    Components:StyleButton(save, { metallic = true, text = "Save" })

    save:SetScript("OnClick", function()
        local setID = equipmentPane.selectedSetID

        if setID
            and C_EquipmentSet
            and C_EquipmentSet.SaveEquipmentSet
        then
            if ApplyEquipmentIgnoreState then
                ApplyEquipmentIgnoreState(frame)
            end

            UI:SafeCall(C_EquipmentSet.SaveEquipmentSet, setID)
            local _, character = Module:GetCurrentCharacter()
            if character and character.equipmentSetLinks then
                character.equipmentSetLinks[setID] = nil
            end
            equipmentPane.ignoreDirty = false

            C_Timer.After(0, function()
                if LoadEquipmentIgnoreState then
                    LoadEquipmentIgnoreState(frame, setID)
                end
            end)
        end
    end)
    equipmentPane.save = save
    frame.KamiMetallicButtons = { newSet, createButton, cancelButton, equip, save }

    SetSidebarMode(frame, "stats")
end

local function CreateFrameUI()
    local frame, header = Components:CreateWindow("KamiUICharacterFrame", {
        metallic = true,
        width = (Layout.LEFT_PANE_WIDTH + Layout.RIGHT_PANE_WIDTH),
        height = Layout.FRAME_HEIGHT,
        backgroundColor = Palette.window.neutral,
        borderColor = Palette.border,
        onDragStop = function(target)
            UI:SaveFramePosition(target, GetDatabase())
        end,
        header = {
            height = Layout.HEADER_HEIGHT - 1,
            hasSubtitle = true,
        },
    })

    local characterPane = CreateFrame("Frame", nil, frame)
    characterPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    characterPane:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    characterPane:SetWidth(Layout.LEFT_PANE_WIDTH - Layout.BORDER_INSET)
    frame.characterPane = characterPane

    local nativePane = CreateFrame("Frame", nil, frame)
    nativePane:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        CONTENT_INSET,
        -Layout.HEADER_HEIGHT - CONTENT_GAP
    )
    nativePane:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -CONTENT_INSET,
        CONTENT_INSET
    )
    nativePane:SetFrameLevel(frame:GetFrameLevel() + 1)
    nativePane:Hide()
    frame.nativePane = nativePane
    frame.nativePages = {}

    local nativeLeftPane = CreateFrame("Frame", nil, nativePane)
    nativeLeftPane:SetPoint("TOPLEFT")
    nativeLeftPane:SetPoint("BOTTOMLEFT")
    nativeLeftPane:SetWidth(LIST_PANE_WIDTH)
    frame.nativeLeftPane = nativeLeftPane

    local nativeRightPane = CreateFrame("Frame", nil, nativePane)
    nativeRightPane:SetPoint(
        "TOPLEFT",
        nativeLeftPane,
        "TOPRIGHT",
        1,
        0
    )
    nativeRightPane:SetPoint("BOTTOMRIGHT")
    frame.nativeRightPane = nativeRightPane

    local nativeDivider = nativePane:CreateTexture(nil, "OVERLAY")
    nativeDivider:SetPoint(
        "TOPLEFT",
        nativeLeftPane,
        "TOPRIGHT",
        0,
        0
    )
    nativeDivider:SetPoint(
        "BOTTOMLEFT",
        nativeLeftPane,
        "BOTTOMRIGHT",
        0,
        0
    )
    nativeDivider:SetWidth(1)
    nativeDivider:SetColorTexture(unpack(Palette.border))

    local characterDropdown =
        Components:CreateCharacterDropdown(
            frame,
            {
                buttonParent = header,
                buttonWidth = header.ActionSize,
                buttonHeight = header.ActionSize,
                styleButton = false,
                iconTexCoord = { 0.07, 0.93, 0.07, 0.93 },
                direction = "down",
                align = "left",
                anchor = header,
                menuX = 3,
                menuY = -2,
                menuFrameLevel = frame:GetFrameLevel() + 30,
                backgroundColor = { 0, 0, 0, 0.94 },
                borderColor = Palette.border,
                fontSize = 9,
                getEntries = function()
                    return Module:GetSortedCharacters()
                end,
                selectedKey = function()
                    return select(
                        1,
                        Module:GetViewedCharacter()
                    )
                end,
                onSelect = function(key)
                    Module:SetViewedCharacter(key)
                end,
            }
        )

    local characterButton = characterDropdown.button
    local icon = characterButton.icon
    local inset = characterButton:GetWidth()
        * Styles.DarkMetallic.slotFallbackInsetRatio
    if icon and characterButton.CreateMaskTexture and icon.AddMaskTexture then
        local mask = characterButton:CreateMaskTexture()
        mask:SetTexture(
            UI.Media:GetDarkMetallicTexture(UI.Media.DarkMetallic.itemMask),
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE"
        )
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
        characterButton.KamiItemMask = mask
        inset = characterButton:GetWidth()
            * Styles.DarkMetallic.slotInsetRatio
    end
    if icon then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", characterButton, "TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", characterButton, "BOTTOMRIGHT",
            -inset, inset)
    end
    characterButton.KamiMetallicSlot =
        Components:CreateMetallicIconFrame(characterButton)
    header:PlaceAction(characterButton, "left")
    characterButton:SetFrameLevel(header:GetFrameLevel() + 10)
    frame.characterButton = characterButton
    frame.characterMenu = characterDropdown.menu
    frame.characterDropdown = characterDropdown

    characterButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Characters")
        GameTooltip:Show()
    end)

    characterButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local name = header.Title
    frame.name = name

    local details = header.Subtitle
    frame.details = details

    local titleButton = CreateFrame("Button", nil, header)
    titleButton:SetPoint("TOPLEFT", header, "TOPLEFT", 70, -1)
    titleButton:SetPoint("TOPRIGHT", header, "TOPRIGHT", -70, -1)
    titleButton:SetHeight(20)
    frame.titleButton = titleButton

    local titleArrow = titleButton:CreateFontString(nil, "OVERLAY")
    titleArrow:SetPoint("LEFT", name, "RIGHT", 4, 0)
    titleArrow:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
    titleArrow:SetTextColor(0.65, 0.65, 0.68)
    titleArrow:SetText("v")
    frame.titleArrow = titleArrow

    local titleMenu = CreateFrame(
        "Frame",
        nil,
        frame,
        "BackdropTemplate"
    )
    titleMenu:SetPoint("TOP", header, "BOTTOM", 0, -2)
    titleMenu:SetWidth(220)
    titleMenu:SetFrameLevel(frame:GetFrameLevel() + 30)
    titleMenu:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    titleMenu:SetBackdropColor(0, 0, 0, 0.94)
    titleMenu:SetBackdropBorderColor(unpack(Palette.border))
    titleMenu:EnableMouse(true)
    titleMenu:EnableMouseWheel(true)
    titleMenu.buttons = {}
    titleMenu.offset = 0
    titleMenu:Hide()
    frame.titleMenu = titleMenu

    local function RebuildTitleMenu()
        local titles = GetKnownTitles()
        local maxVisible = 12
        local maxOffset = math.max(0, #titles - maxVisible)

        titleMenu.offset = math.max(
            0,
            math.min(titleMenu.offset or 0, maxOffset)
        )

        local visibleCount = math.min(maxVisible, #titles)

        for row = 1, maxVisible do
            local button = titleMenu.buttons[row]

            if not button then
                button = CreateFrame("Button", nil, titleMenu)
                button:SetHeight(19)
                button:SetPoint(
                    "TOPLEFT",
                    titleMenu,
                    "TOPLEFT",
                    4,
                    -(4 + (row - 1) * 19)
                )
                button:SetPoint(
                    "TOPRIGHT",
                    titleMenu,
                    "TOPRIGHT",
                    -4,
                    -(4 + (row - 1) * 19)
                )

                local text = button:CreateFontString(
                    nil,
                    "OVERLAY",
                    "GameFontNormalSmall"
                )
                text:SetPoint("LEFT", 3, 0)
                text:SetPoint("RIGHT", -3, 0)
                text:SetJustifyH("LEFT")
                button.text = text

                local highlight = button:CreateTexture(nil, "HIGHLIGHT")
                highlight:SetAllPoints()
                highlight:SetColorTexture(1, 1, 1, 0.08)

                titleMenu.buttons[row] = button
            end

            local entry = titles[(titleMenu.offset or 0) + row]

            if entry then
                button.titleID = entry.id
                button.text:SetText(entry.label)
                button:SetScript("OnClick", function(self)
                    if SetCurrentTitle then
                        SetCurrentTitle(self.titleID)
                    end

                    titleMenu:Hide()
                    Module:Refresh()
                end)
                button:Show()
            else
                button:Hide()
            end
        end

        titleMenu:SetHeight(math.max(27, visibleCount * 19 + 8))
    end

    titleMenu:SetScript("OnMouseWheel", function(_, delta)
        local titles = GetKnownTitles()
        local maxOffset = math.max(0, #titles - 12)

        titleMenu.offset = math.max(
            0,
            math.min((titleMenu.offset or 0) - delta, maxOffset)
        )

        RebuildTitleMenu()
    end)

    titleButton:RegisterForDrag("LeftButton")
    titleButton:SetScript("OnDragStart", function(self)
        self.dragging = true
        titleMenu:Hide()
        frame:StartMoving()
    end)
    titleButton:SetScript("OnDragStop", function(self)
        frame:StopMovingOrSizing()
        UI:SaveFramePosition(frame, GetDatabase())

        C_Timer.After(0, function()
            self.dragging = false
        end)
    end)
    titleButton:SetScript("OnClick", function(self)
        if self.dragging then
            return
        end

        if titleMenu:IsShown() then
            titleMenu:Hide()
            return
        end

        titleMenu.offset = 0
        RebuildTitleMenu()
        titleMenu:Show()
    end)

    local close = Components:CreateHeaderCloseButton(header, {
        metallic = true,
        frameLevelOffset = 10,
        clicks = { "LeftButtonUp" },
        onClick = function()
            Module:Hide()
        end,
    })
    frame.close = close
    Components:CreateHeaderCachedIndicator(header, close)

    local export = CreateFrame("Button", nil, header)
    Components:StyleButton(export, { metallic = true, text = "Export" })
    header:PlaceAction(export, "right", close, 60)
    export:SetFrameLevel(close:GetFrameLevel() + 1)
    export:SetScript("OnClick", function()
        local _, _, isCurrent = Module:GetViewedCharacter()
        if isCurrent then addon.ShowWoWDBExport(frame) end
    end)
    export:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Export to WoWDB")
        GameTooltip:Show()
    end)
    export:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.WoWDBExportButton = export

    local modelPanel = CreateFrame("Frame", nil, characterPane, "BackdropTemplate")
    modelPanel:SetPoint("TOP", characterPane, "TOP", 0,
        -Layout.HEADER_HEIGHT - CONTENT_GAP + Layout.BORDER_INSET)
    modelPanel:SetPoint("BOTTOM", characterPane, "BOTTOM", 0, 58)
    modelPanel:SetWidth(230)
    modelPanel.KamiMetallicPanel = Components:ApplyMetallicPanel(modelPanel, {
        sliceSize = Styles.DarkMetallic.modelSlice,
    })

    local model = CreateFrame("PlayerModel", nil, modelPanel)
    -- Leave the metallic bevel visible around the existing model panel.
    local modelInset = math.ceil(Styles.DarkMetallic.modelSlice / 2)
    model:SetPoint("TOPLEFT", modelInset, -modelInset)
    model:SetPoint("BOTTOMRIGHT", -modelInset, modelInset)
    model:SetUnit("player")

    if model.SetPortraitZoom then
        model:SetPortraitZoom(0)
    end

    if model.SetPosition then
        model:SetPosition(0, 0, 0)
    end

    frame.model = model
    frame.modelPanel = modelPanel

    local offlineLabel = modelPanel:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    offlineLabel:SetPoint("CENTER", modelPanel, "CENTER", 0, 0)
    offlineLabel:SetTextColor(0.60, 0.60, 0.64)
    offlineLabel:SetText("Cached character")
    offlineLabel:Hide()
    frame.offlineLabel = offlineLabel

    frame.equipmentSlots = {}
    frame.equipmentByKey = {}

    for _, definition in ipairs(SLOT_LAYOUT) do
        local button = CreateEquipmentSlot(characterPane, definition)
        LayoutEquipmentSlot(button, definition, frame)
        frame.equipmentSlots[#frame.equipmentSlots + 1] = button
        frame.equipmentByKey[definition.key] = button
    end

    -- Symmetric with Item Rating's bottom-right button: 6 px from both
    -- edges, immediately left of the main-hand slot.
    local autoEquip = Components:CreateCheckbox(characterPane, {
        size = 14,
        width = 85,
        height = 20,
        label = "Auto Equip",
        labelGap = 5,
    })
    autoEquip:SetPoint(
        "BOTTOMLEFT", characterPane, "BOTTOMLEFT",
        CONTENT_INSET - Layout.BORDER_INSET,
        CONTENT_INSET - Layout.BORDER_INSET
    )
    autoEquip:SetFrameLevel(
        frame.equipmentByKey.WristSlot:GetFrameLevel() + 2
    )
    autoEquip:HookScript("OnClick", function(self)
        local _, _, isCurrent = Module:GetViewedCharacter()
        if not isCurrent then return end
        Module:SetAutoEquipEnabled(self:GetChecked())
    end)
    autoEquip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Auto Equip")
        GameTooltip:AddLine(
            "Equips riding gear while mounted, or an Argent Dawn"
                .. " trinket in the Plaguelands, Stratholme and"
                .. " Scholomance. Carrot takes priority on mounts.",
            0.75, 0.75, 0.75, true
        )
        GameTooltip:AddLine(
            "Restores the previous equipment when the condition ends."
                .. " Never swaps equipment in combat.",
            0.75, 0.75, 0.75, true
        )
        GameTooltip:Show()
    end)
    autoEquip:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    frame.autoEquipCheckbox = autoEquip

    local tabs = {
        { label = "Character", page = "character", enabled = true },
        { label = "Pet", page = "pet", enabled = true },
        { label = "Reputation", page = "reputation", enabled = true },
        { label = "Skills", page = "skills", enabled = true },
        { label = "PvP", page = "pvp", enabled = true },
        {
            label = "Currency",
            page = "currency",
            enabled = true,
        },
        {
            label = "Statistics",
            page = "statistics",
            enabled = true,
        },
    }

    frame.tabs = {}

    for index, definition in ipairs(tabs) do
        local tab = CreateFrame("Button", nil, frame)
        tab:SetSize(76, 22)
        tab:SetFrameLevel(frame:GetFrameLevel() + 2)
        tab:SetNormalFontObject("GameFontNormalSmall")
        tab:SetHighlightFontObject("GameFontHighlightSmall")
        tab:SetText(definition.label)

        Components:StyleTab(tab, {
            metallic = true,
            height = 22,
            orientation = "bottom",
            joinLeft = index > 1,
            enabled = definition.enabled == true,
        })

        tab.page = definition.page
        tab.enabled = definition.enabled == true

        if definition.enabled then
            tab:SetScript("OnClick", function(self)
                SetOuterPage(frame, self.page)
            end)
        else
            tab:SetAlpha(0.45)
            tab:Disable()
        end

        frame.tabs[#frame.tabs + 1] = tab
    end

    CreateSidebar(frame)
    CreateReputationPane(frame)
    CreateSkillsPane(frame)
    PetPane.Create(frame)
    SetOuterPage(frame, "character")

    frame:SetScript("OnShow", function()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
        Module:Refresh()
    end)

    frame:SetScript("OnHide", function()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
        GameTooltip:Hide()

        if frame.titleMenu then
            frame.titleMenu:Hide()
        end

        if frame.characterMenu then
            frame.characterMenu:Hide()
        end
    end)

    Components:RegisterEscapeClose(frame)

    UI:ApplyFramePosition(frame, GetDatabase(), "position", 0, 10)

    return frame
end

-- Only reroute a native character window that actually opens during
-- equipment targeting. Wait for the native panel-manager call to finish.
-- Never suppress the native window globally or change its event scripts.
local function InstallEquipmentTargetRedirect()
    local native = CharacterFrame
    if not native or Module.equipmentTargetHook == native then return end
    Module.equipmentTargetHook = native
    local queued = false
    local disabled = false
    local function QueueRedirect()
        if disabled or queued or InCombatLockdown() then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            if disabled or InCombatLockdown() or not native:IsShown()
                or not IsEquipmentSpellTargeting() then return end
            -- Hide through Blizzard's own manager. If the client rejects
            -- the hide, keep its original usable targeting panel.
            if not HideUIPanel then return end
            UI:SafeCall(HideUIPanel, native)
            if native:IsShown() then return end
            if not IsEquipmentSpellTargeting() then
                -- Some clients cancel targeting on panel hide. Restore
                -- the native workflow for the remainder of this session.
                disabled = true
                if ShowUIPanel then UI:SafeCall(ShowUIPanel, native) end
                return
            end
            if Module.CloseEquipmentFlyout then Module:CloseEquipmentFlyout() end
            Module:Show()
        end)
    end
    native:HookScript("OnShow", QueueRedirect)
    UI:RegisterEvent("ENCHANT_SPELL_SELECTED", QueueRedirect)
end

function Module:Initialize()
    addon.EquipmentSets.Initialize(self)
    GetDatabase()
    ImportLegacyBagCharacters()
    UpdateCurrentCharacter()
    self.frame = CreateFrameUI()
    self:Refresh()
    InstallEquipmentTargetRedirect()
    UI:RegisterEvent("ADDON_LOADED", InstallEquipmentTargetRedirect)

    local function RegisterHotkey(name, key, action)
        local button = CreateFrame("Button", name, UIParent)
        button:SetScript("OnClick", action)

        if SetOverrideBindingClick then
            SetOverrideBindingClick(
                button, true, key, name, "LeftButton"
            )
        end

        return button
    end

    self.hotkeyButton = RegisterHotkey(
        "KamiUICharactersHotkeyButton", "C",
        function() Module:Toggle() end
    )
    self.reputationHotkeyButton = RegisterHotkey(
        "KamiUICharactersReputationHotkeyButton", "U",
        function() Module:TogglePage("reputation") end
    )
    self.pvpHotkeyButton = RegisterHotkey(
        "KamiUICharactersPvPHotkeyButton", "H",
        function() Module:TogglePage("pvp") end
    )

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        UpdateCurrentCharacter()
        Module:Refresh()
    end)

    UI:RegisterEvent("PLAYER_MONEY", function()
        UpdateCurrentCharacter()
    end)

    UI:RegisterEvent("PLAYER_LOGOUT", function()
        if not InCombatLockdown or not InCombatLockdown() then
            CaptureItemLevels()
        end
    end)

    UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function()
        Module:RefreshEquipment()
        Module:QueueStatsRefresh()
    end)
    -- Item-use, equip-triggered, and shared trinket cooldowns can change
    -- independently of the equipment texture/item link.
    for _, event in ipairs({
        "BAG_UPDATE_COOLDOWN",
        "ACTIONBAR_UPDATE_COOLDOWN",
        "SPELL_UPDATE_COOLDOWN",
    }) do
        UI:RegisterEvent(event, function()
            Module:QueueEquipmentCooldowns()
        end)
    end

    UI:RegisterEvent("UNIT_MODEL_CHANGED", function(_, unit)
        if unit == "player" then
            Module:Refresh()
        end
    end)

    local function RefreshPetPage(updateModel)
        local frame = Module.frame
        if not frame or not frame:IsShown() then return end
        local _, _, current = Module:GetViewedCharacter()
        local hasPet = current and PetPane.Available() or false
        if hasPet ~= frame.hasPetTab then
            LayoutOuterTabs(frame, hasPet)
            if frame.page == "pet" and not hasPet then
                SetOuterPage(frame, "character")
                return
            end
        end
        if frame.page == "pet" and hasPet then
            PetPane.Refresh(frame, updateModel)
        end
    end

    UI:RegisterEvent("UNIT_PET", function(_, unit)
        if UI:CanAccessValue(unit) and unit == "player" then
            RefreshPetPage(true)
        end
    end)

    UI:RegisterEvent("UNIT_MODEL_CHANGED", function(_, unit)
        if UI:CanAccessValue(unit) and unit == "pet" then
            RefreshPetPage(true)
        end
    end)

    for _, event in ipairs({
        "UNIT_PET_EXPERIENCE",
        "UNIT_HAPPINESS",
        "UNIT_PET_TRAINING_POINTS",
        "PET_STATS_UPDATE",
        "UNIT_LEVEL",
        "UNIT_NAME_UPDATE",
        "UNIT_STATS",
        "UNIT_RESISTANCES",
        "UNIT_MAXHEALTH",
        "UNIT_MAXPOWER",
        "UNIT_ATTACK_SPEED",
        "UNIT_AURA",
        "PLAYER_REGEN_ENABLED",
    }) do
        -- Register only events supported by the client when it exposes
        -- the event validation API (some Forever events differ).
        local valid = not C_EventUtils or not C_EventUtils.IsEventValid
            or UI:SafeCall(C_EventUtils.IsEventValid, event) == true
        if valid then
            UI:RegisterEvent(event, function(_, unit)
                if UI:CanAccessValue(unit)
                    and (not unit or unit == "pet" or unit == "player") then
                    RefreshPetPage(false)
                end
            end)
        end
    end

    UI:RegisterEvent("PLAYER_LEVEL_UP", function()
        UpdateCurrentCharacter()
        Module:Refresh()
    end)

    UI:RegisterEvent("PLAYER_XP_UPDATE", function(_, unit)
        if unit == "player" then
            UpdateCurrentCharacter()
        end
    end)

    -- UNIT_SPEED is absent on Forever. Never compute secret movement
    -- values in combat; native stats have their own deferred update.
    UI:RegisterEvent("PLAYER_REGEN_DISABLED", RefreshMovementSpeedRow)
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        RefreshMovementSpeedRow()
        Module:QueueEquipmentCooldowns()
    end)

    UI:RegisterEvent("KNOWN_TITLES_UPDATE", function()
        Module:Refresh()

        if Module.frame
            and Module.frame.titleMenu
            and Module.frame.titleMenu:IsShown()
        then
            Module.frame.titleMenu:Hide()
        end
    end)

    UI:RegisterEvent("EQUIPMENT_SETS_CHANGED", function()
        addon.EquipmentSets.Cancel("Equipment sets changed.")
        Module:Refresh()
    end)

    UI:RegisterEvent("EQUIPMENT_SWAP_FINISHED", function()
        Module:RefreshEquipment()
        Module:QueueStatsRefresh()
    end)

    UI:RegisterEvent("UPDATE_FACTION", function()
        if Module.frame
            and Module.frame.page == "reputation"
        then
            UpdateReputationPane(Module.frame)
        end
    end)

    UI:RegisterEvent("SKILL_LINES_CHANGED", function()
        if Module.frame
            and Module.frame.page == "skills"
        then
            UpdateSkillsPane(Module.frame)
        end
    end)

    for _, event in ipairs({
        "UNIT_STATS",
        "UNIT_ATTACK_SPEED",
        "UNIT_MAXHEALTH",
        "UNIT_POWER_UPDATE",
        "UNIT_RESISTANCES",
        "UNIT_AURA",
        "UPDATE_SHAPESHIFT_FORM",
        "COMBAT_RATING_UPDATE",
        "PLAYER_DAMAGE_DONE_MODS",
    }) do
        UI:RegisterEvent(event, function(_, unit)
            if not unit or unit == "player" then
                Module:QueueStatsRefresh()
            end
        end)
    end
end

Module:Initialize()
