local UI = KamiUI
local Module = UI:GetModule("Characters")
local Components = UI.Components
local Palette = UI.Palette
local Styles = UI.Styles

-- Slot flyouts use the same palette, popup rows and item rarity colors as
-- the rest of KamiUI. Only carried equipment is offered (not cached alts).
local WIDTH = 218
local ROW_HEIGHT = 30
local MAX_ITEMS = 7
local OPTIONS = {
    width = WIDTH,
    rowHeight = ROW_HEIGHT,
    inset = 4,
    fontSize = 10,
    textColor = Palette.text,
    backgroundColor = { 0.005, 0.008, 0.015, 0.94 },
    borderColor = Palette.border,
    frameStrata = "DIALOG",
}
local EQUIP_LOCS = {
    HeadSlot = { INVTYPE_HEAD = true },
    NeckSlot = { INVTYPE_NECK = true },
    ShoulderSlot = { INVTYPE_SHOULDER = true },
    BackSlot = { INVTYPE_CLOAK = true },
    ChestSlot = { INVTYPE_CHEST = true, INVTYPE_ROBE = true },
    ShirtSlot = { INVTYPE_BODY = true },
    TabardSlot = { INVTYPE_TABARD = true },
    WristSlot = { INVTYPE_WRIST = true },
    HandsSlot = { INVTYPE_HAND = true },
    WaistSlot = { INVTYPE_WAIST = true },
    LegsSlot = { INVTYPE_LEGS = true },
    FeetSlot = { INVTYPE_FEET = true },
    Finger0Slot = { INVTYPE_FINGER = true },
    Finger1Slot = { INVTYPE_FINGER = true },
    Trinket0Slot = { INVTYPE_TRINKET = true },
    Trinket1Slot = { INVTYPE_TRINKET = true },
    MainHandSlot = {
        INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true,
        INVTYPE_2HWEAPON = true,
    },
    SecondaryHandSlot = {
        INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true,
        INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true,
    },
    RangedSlot = {
        INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true,
        INVTYPE_THROWN = true, INVTYPE_RELIC = true,
    },
    AmmoSlot = { INVTYPE_AMMO = true },
}

local menu
local activeSlot
local offset = 0
local sourcePickedUp = false
local entries = {}

local function Locked()
    return InCombatLockdown and InCombatLockdown()
end

local function CursorHasItem()
    if not GetCursorInfo then return false end
    local kind = UI:SafeCall(GetCursorInfo)
    return UI:CanAccessValue(kind) and kind == "item"
end

local function ItemLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return UI:SafeCall(C_Container.GetContainerItemLink, bag, slot)
    end
    if GetContainerItemLink then
        return UI:SafeCall(GetContainerItemLink, bag, slot)
    end
end

local function ItemInfo(link, id)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local getInstant = (C_Item and C_Item.GetItemInfoInstant)
        or GetItemInfoInstant

    local name, quality, level, loc, icon
    if getInfo then
        local n, _, q, ilvl, _, _, _, _, equipLoc, texture =
            UI:SafeCall(getInfo, link or id)
        name, quality, level, loc, icon =
            n, q, ilvl, equipLoc, texture
    end

    if getInstant then
        local _, _, _, instantLoc, instantIcon =
            UI:SafeCall(getInstant, link or id)
        loc = loc or instantLoc
        icon = icon or instantIcon
    end

    if not name and C_Item and C_Item.RequestLoadItemDataByID then
        UI:SafeCall(C_Item.RequestLoadItemDataByID, id)
    end

    return name, quality, level, loc, icon
end

local function ScanContainer(found, accepted, bag, isBank)
    for slot = 1, UI:GetContainerNumSlots(bag) do
        local info = UI:GetContainerItemInfo(bag, slot)
        local id = info and info.itemID
        if not id and C_Container and C_Container.GetContainerItemID then
            id = UI:SafeCall(C_Container.GetContainerItemID, bag, slot)
        end
        if UI:CanAccessValue(id) and id then
            local link = ItemLink(bag, slot)
            if UI:CanAccessValue(link) and link then
                local name, quality, level, loc, icon =
                    ItemInfo(link, id)
                if UI:CanAccessValue(loc)
                    and UI:CanAccessValue(name)
                    and UI:CanAccessValue(level)
                    and UI:CanAccessValue(quality)
                    and accepted[loc] and name then
                    found[#found + 1] = {
                        bag = bag,
                        slot = slot,
                        isBank = isBank,
                        id = id,
                        link = link,
                        name = name,
                        icon = icon,
                        quality = quality or 1,
                        level = level or 0,
                    }
                end
            end
        end
    end
end

local function GetLiveBankBagIDs()
    local bank = UI:GetModule("Bank")
    return bank and bank.GetLiveBankBagIDs
        and bank:GetLiveBankBagIDs()
end

local function ScanSlot(slotKey, carriedOnly)
    local accepted = EQUIP_LOCS[slotKey]
    local found = {}
    if not accepted then return found end

    for bag = 0, (NUM_BAG_SLOTS or 4) do
        ScanContainer(found, accepted, bag, false)
    end

    -- Bank tabs are valid sources only while the character bank is open.
    if not carriedOnly then
        for _, bag in ipairs(GetLiveBankBagIDs() or {}) do
            ScanContainer(found, accepted, bag, true)
        end
    end

    table.sort(found, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.quality ~= b.quality then return a.quality > b.quality end
        if a.name ~= b.name then return a.name < b.name end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return found
end

local function GetEmptyBagSlot()
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local free, bagFamily
        if C_Container and C_Container.GetContainerNumFreeSlots then
            free, bagFamily = UI:SafeCall(
                C_Container.GetContainerNumFreeSlots, bag)
        elseif GetContainerNumFreeSlots then
            free, bagFamily = UI:SafeCall(GetContainerNumFreeSlots, bag)
        end
        -- Specialty bags may refuse gear. Use backpack or normal bags.
        local freeAccessible = UI:CanAccessValue(free)
        local familyAccessible = UI:CanAccessValue(bagFamily)
        if (bag == 0 or (familyAccessible and bagFamily == 0))
            and (not freeAccessible or free == nil or free > 0)
        then
            for slot = 1, UI:GetContainerNumSlots(bag) do
                local info = UI:GetContainerItemInfo(bag, slot)
                if not info then
                    local id
                    if C_Container and C_Container.GetContainerItemID then
                        id = UI:SafeCall(C_Container.GetContainerItemID,
                            bag, slot)
                    end
                    if UI:CanAccessValue(id) and not id then
                        return bag, slot
                    end
                end
            end
        end
    end
end

local function PlaceCursorInBag(bag, slot)
    if C_Container and C_Container.PickupContainerItem then
        C_Container.PickupContainerItem(bag, slot)
    elseif PickupContainerItem then
        PickupContainerItem(bag, slot)
    end
end

local function Close()
    if menu then menu:Hide() end
    activeSlot = nil
    sourcePickedUp = false
end

local function FinishSelection()
    Close()
    if Module.Refresh then
        C_Timer.After(0, function()
            if Module.frame and Module.frame:IsShown() then
                Module:Refresh()
            end
        end)
    end
end

local function SelectItem(entry)
    if Locked() or not activeSlot then return end
    local slot = activeSlot
    -- Left-clicking an equipped item picks it up as before. Put that
    -- specific item back first, then use Blizzard's equipment swap API;
    -- it returns the replaced item to a free bag location itself.
    if sourcePickedUp and CursorHasItem() and PickupInventoryItem then
        PickupInventoryItem(slot.slotID)
    end
    if CursorHasItem() then
        UI:Print("Place the item on your cursor first.")
        return
    end

    if entry.isBank then
        local accessible = false
        for _, bagID in ipairs(GetLiveBankBagIDs() or {}) do
            if bagID == entry.bag then
                accessible = true
                break
            end
        end
        if not accessible then
            UI:Print("Open your bank to equip that item.")
            Module:RefreshEquipmentFlyout()
            return
        end
        -- The selected source matters: don't accidentally equip a matching
        -- item from the bags while leaving the bank item untouched.
        if ItemLink(entry.bag, entry.slot) ~= entry.link then
            UI:Print("Bank item changed; select it again.")
            Module:RefreshEquipmentFlyout()
            return
        end

        local bag, bagSlot = GetEmptyBagSlot()
        if not bag then
            UI:Print("No empty bag slot to retrieve bank equipment.")
            return
        end

        PlaceCursorInBag(entry.bag, entry.slot)
        if not CursorHasItem() then
            UI:Print("Could not pick up the bank item.")
            return
        end
        PlaceCursorInBag(bag, bagSlot)
        if CursorHasItem() then
            -- Return the item to its bank slot if the transfer failed.
            PlaceCursorInBag(entry.bag, entry.slot)
            UI:Print("Could not move the bank item to your bags.")
            return
        end
    end

    local equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if not equip then
        UI:Print("Equipment swapping is unavailable.")
        return
    end
    local ok, err = pcall(equip, entry.link, slot.slotID)
    if not ok then
        UI:Print("Could not equip item:", tostring(err))
        return
    end
    FinishSelection()
end

local function Unequip()
    if Locked() or not activeSlot then return end
    local slot = activeSlot
    if not sourcePickedUp and not CursorHasItem()
        and not GetInventoryItemLink("player", slot.slotID) then
        FinishSelection()
        return
    end
    local bag, bagSlot = GetEmptyBagSlot()
    if not bag then
        UI:Print("No empty bag slot to unequip this item.")
        return
    end

    if not sourcePickedUp then
        if CursorHasItem() then
            UI:Print("Place the item on your cursor first.")
            return
        end
        if not GetInventoryItemLink("player", slot.slotID) then
            FinishSelection()
            return
        end
        PickupInventoryItem(slot.slotID)
    end

    if not CursorHasItem() then
        FinishSelection()
        return
    end
    PlaceCursorInBag(bag, bagSlot)
    if CursorHasItem() then
        UI:Print("Could not move the item into that bag slot.")
        return
    end
    FinishSelection()
end

local function EnsureRow(index)
    local row = Components:AcquirePopupMenuButton(menu, index, OPTIONS)
    if row.KamiEquipmentFlyoutStyled then return row end
    row.KamiEquipmentFlyoutStyled = true

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(25, 25)
    row.icon:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row, "LEFT", 34, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -38, 0)

    row.itemLevel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.itemLevel:SetPoint("RIGHT", row, "RIGHT", -3, 0)
    row.itemLevel:SetWidth(32)
    row.itemLevel:SetJustifyH("RIGHT")
    Styles:ApplyText(row.itemLevel, 9, Palette.muted)

    row:SetScript("OnEnter", function(self)
        if self.itemEntry and self.itemEntry.link then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
            GameTooltip:SetHyperlink(self.itemEntry.link)
            if self.itemEntry.isBank then
                GameTooltip:AddLine("In bank", 0.45, 0.8, 1)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return row
end

local function RowItem(row, entry)
    row.icon:SetTexture(entry.icon)
    row.text:SetText(entry.name)
    local color = ITEM_QUALITY_COLORS
        and ITEM_QUALITY_COLORS[entry.quality]
    if color then
        row.text:SetTextColor(color.r, color.g, color.b)
    else
        Styles:SetTextColor(row.text, Palette.text)
    end
    row.itemLevel:SetText(entry.isBank and "Bank" or tostring(entry.level))
    row.itemEntry = entry
    row:SetScript("OnClick", function()
        SelectItem(entry)
    end)
    row:Show()
end

local function Render()
    if not menu or not activeSlot then return end
    local paged = #entries > MAX_ITEMS
    local first = paged and 2 or 1
    local rowIndex = 0

    if paged then
        local nav = EnsureRow(1)
        nav:RegisterForClicks("AnyUp")
        nav.icon:SetTexture(nil)
        nav.itemEntry = nil
        nav.text:SetText(string.format("   \226\150\178  %d-%d / %d   \226\150\188",
            offset + 1, math.min(offset + MAX_ITEMS, #entries), #entries))
        Styles:SetTextColor(nav.text, Palette.gold)
        nav.itemLevel:SetText("")
        nav:SetScript("OnClick", function(_, mouseButton)
            if mouseButton == "RightButton" then
                offset = math.max(0, offset - MAX_ITEMS)
            else
                offset = math.min(
                    math.max(0, #entries - MAX_ITEMS), offset + MAX_ITEMS)
            end
            Render()
        end)
        nav:Show()
        rowIndex = 1
    end

    for i = 1, math.min(MAX_ITEMS, #entries - offset) do
        rowIndex = rowIndex + 1
        RowItem(EnsureRow(first + i - 1), entries[offset + i])
    end

    -- Always the last button, even when the list is scrolled.
    rowIndex = rowIndex + 1
    local empty = EnsureRow(rowIndex)
    empty.itemEntry = nil
    empty.icon:SetTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-LeaveItem-Transparent")
    empty.text:SetText("Unequip / Empty slot")
    Styles:SetTextColor(empty.text, Palette.muted)
    empty.itemLevel:SetText("")
    empty:SetScript("OnClick", Unequip)
    empty:Show()

    Components:FinishPopupMenu(menu, rowIndex, OPTIONS)
end

local function EnsureMenu(anchor)
    if menu then return menu end
    menu = Components:CreatePopupMenu(UIParent, anchor, OPTIONS)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(200)
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta)
        if #entries <= MAX_ITEMS then return end
        offset = math.max(0, math.min(#entries - MAX_ITEMS, offset - delta))
        Render()
    end)
    return menu
end

function Module:CloseEquipmentFlyout()
    Close()
end

function Module:ToggleEquipmentFlyout(button, pickedUp)
    if not button or not button.slotID or Locked() then return end
    local _, _, isCurrent = self:GetViewedCharacter()
    if not isCurrent or not self.frame or not self.frame:IsShown()
        or self.frame.page ~= "character" then
        return
    end
    if menu and menu:IsShown() and activeSlot == button then
        Close()
        return
    end
    Close()

    activeSlot = button
    sourcePickedUp = pickedUp == true
    offset = 0
    entries = ScanSlot(button.slotKey)
    local popup = EnsureMenu(button)

    popup:ClearAllPoints()
    local side = button.KamiEquipmentSide
    if side == "LEFT" then
        popup:SetPoint("TOPLEFT", button, "TOPRIGHT", 3, 0)
    elseif side == "RIGHT" then
        popup:SetPoint("TOPRIGHT", button, "TOPLEFT", -3, 0)
    else
        popup:SetPoint("BOTTOM", button, "TOP", 0, 4)
    end
    Render()
    popup:Show()
end

function Module:RefreshEquipmentFlyout()
    if not activeSlot or not menu or not menu:IsShown() then return end
    if Locked() then Close() return end
    entries = ScanSlot(activeSlot.slotKey)
    offset = math.min(offset, math.max(0, #entries - MAX_ITEMS))
    Render()
end


-- Combat equipment switching must not make the movable character sheet
-- protected. This independent secure strip is anchored only to UIParent.
-- All candidates and actions are prepared outside combat; the secure
-- visibility driver and hardware clicks own all in-combat visibility.
local COMBAT_SLOTS = {
    { id = 16, key = "MainHandSlot", label = "Main Hand" },
    { id = 17, key = "SecondaryHandSlot", label = "Off Hand" },
    { id = 18, key = "RangedSlot", label = "Ranged / Relic" },
}
local COMBAT_ICON_SIZE = 30
local COMBAT_ICON_GAP = 3
local COMBAT_COLUMNS = 8
local COMBAT_INSET = 5
local COMBAT_TAB_WIDTH = 74
local combatStrip
local combatRefreshPending = false

local function CombatCandidates(definition)
    local accepted = EQUIP_LOCS[definition.key]
    local found = ScanSlot(definition.key, true)

    -- An equipped item may move into the bags after the first swap.
    -- Include it in the frozen catalog so a later click can swap back.
    for _, source in ipairs(COMBAT_SLOTS) do
        local link = UI:SafeCall(GetInventoryItemLink, "player", source.id)
        if UI:CanAccessValue(link) and type(link) == "string" then
            local id = tonumber(link:match("item:(%d+)"))
            if id then
                local name, quality, level, loc, icon = ItemInfo(link, id)
                if UI:CanAccessValue(loc)
                    and UI:CanAccessValue(name)
                    and UI:CanAccessValue(icon)
                    and UI:CanAccessValue(quality)
                    and type(name) == "string" and accepted[loc] then
                    found[#found + 1] = {
                        id = id, link = link, name = name,
                        icon = icon, quality = quality or 1,
                        level = UI:CanAccessValue(level) and level or 0,
                    }
                end
            end
        end
    end

    local unique, seen = {}, {}
    local current = UI:SafeCall(GetInventoryItemID, "player", definition.id)
    if not UI:CanAccessValue(current) then return {}, false end
    local hasAlternative = false
    for _, entry in ipairs(found) do
        local id = entry.id
        if UI:CanAccessValue(id) and type(id) == "number"
            and id > 0 and id == math.floor(id) and not seen[id] then
            seen[id] = true
            unique[#unique + 1] = entry
            if id ~= current then hasAlternative = true end
        end
    end
    return unique, hasAlternative
end

local function CreateCombatStrip()
    local root = CreateFrame("Frame", nil, UIParent,
        "SecureHandlerBaseTemplate")
    root:SetSize(COMBAT_TAB_WIDTH, 22)
    root:SetPoint("RIGHT", UIParent, "RIGHT", -24, 80)
    root:SetFrameStrata("DIALOG")
    root:Hide()
    root.tabs, root.panels = {}, {}

    for index, definition in ipairs(COMBAT_SLOTS) do
        local tab = CreateFrame("Button", nil, root,
            "SecureHandlerClickTemplate")
        tab:SetSize(COMBAT_TAB_WIDTH, 22)
        tab:RegisterForClicks("LeftButtonUp")
        Components:StyleButton(tab, {
            metallic = true, text = definition.label,
        })

        local panel = CreateFrame("Frame", nil, root,
            "SecureHandlerBaseTemplate,BackdropTemplate")
        panel:SetSize(1, 1)
        panel:SetPoint("RIGHT", root, "LEFT", -5, 0)
        panel:SetClampedToScreen(true)
        panel:SetFrameLevel(root:GetFrameLevel() + 5)
        Styles:ApplyBackdrop(panel, OPTIONS.backgroundColor,
            OPTIONS.borderColor)
        panel.buttons = {}
        panel:Hide()
        root:SetFrameRef("panel" .. index, panel)
        tab:SetFrameRef("root", root)
        tab:SetFrameRef("panel", panel)
        tab:SetAttribute("_onclick", [[
            local root = self:GetFrameRef("root")
            local panel = self:GetFrameRef("panel")
            local wasShown = panel:IsShown()
            for i = 1, 3 do
                root:GetFrameRef("panel" .. i):Hide()
            end
            if not wasShown then panel:Show() end
        ]])
        root.tabs[index], root.panels[index] = tab, panel
        tab:Hide()
    end

    root:WrapScript(root, "OnHide", [[
        for i = 1, 3 do
            control:GetFrameRef("panel" .. i):Hide()
        end
    ]])
    RegisterStateDriver(root, "visibility", "hide")
    return root
end

local function CreateCombatItem(panel)
    local button = Components:CreateItemSlot(panel, {
        template = "SecureActionButtonTemplate",
        metallic = true,
        size = COMBAT_ICON_SIZE,
    })
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("OnEnter", function(self)
        if not self.itemLink then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetHyperlink(self.itemLink)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    panel:WrapScript(button, "OnClick", [[return nil, "clicked"]], [[
        if button == "LeftButton" and not down then control:Hide() end
    ]])
    button:Hide()
    return button
end

local function RefreshCombatStrip()
    if Locked() then
        -- A frozen action targets an item ID, not a mutable bag slot.
        -- Never rebind protected buttons or resize their panels in combat.
        return
    end
    if not RegisterStateDriver then return end
    if not combatStrip then combatStrip = CreateCombatStrip() end
    local root = combatStrip
    local visible = 0

    for index, definition in ipairs(COMBAT_SLOTS) do
        local candidates, hasAlternative = CombatCandidates(definition)
        local panel, tab = root.panels[index], root.tabs[index]
        panel:Hide()
        local count = hasAlternative and #candidates or 0
        local columns = math.max(1, math.min(COMBAT_COLUMNS, count))
        local rows = math.max(1, math.ceil(count / columns))
        local step = COMBAT_ICON_SIZE + COMBAT_ICON_GAP
        panel:SetSize(
            COMBAT_INSET * 2 + columns * step - COMBAT_ICON_GAP,
            COMBAT_INSET * 2 + rows * step - COMBAT_ICON_GAP
        )
        for i = 1, count do
            local button = panel.buttons[i]
            if not button then
                button = CreateCombatItem(panel)
                panel.buttons[i] = button
            end
            local entry = candidates[i]
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", panel, "TOPLEFT",
                COMBAT_INSET + ((i - 1) % columns) * step,
                -COMBAT_INSET - math.floor((i - 1) / columns) * step)
            Components:SetItemSlotData(button, {
                itemID = entry.id, link = entry.link,
                icon = entry.icon, quality = entry.quality,
            })
            -- Use a native slot-specific macro, not a Lua equip call.
            -- One action per click; the client decides if it is allowed.
            button:SetAttribute("type1", "macro")
            button:SetAttribute("macrotext1", string.format(
                "/equipslot %d item:%d", definition.id, entry.id))
            button:Show()
        end
        for i = count + 1, #panel.buttons do
            local button = panel.buttons[i]
            button:SetAttribute("type1", nil)
            button:SetAttribute("macrotext1", nil)
            button:Hide()
        end
        tab:SetShown(count > 0)
        if count > 0 then
            tab:ClearAllPoints()
            tab:SetPoint("TOP", root, "TOP", 0, -visible * 24)
            visible = visible + 1
        end
    end
    root:SetHeight(math.max(22, visible * 24 - 2))
    local condition = visible > 0 and "[combat] show; hide" or "hide"
    if root.visibilityCondition ~= condition then
        RegisterStateDriver(root, "visibility", condition)
        root.visibilityCondition = condition
    end
end

local function QueueCombatStripRefresh()
    if Locked() or combatRefreshPending then return end
    combatRefreshPending = true
    C_Timer.After(0, function()
        combatRefreshPending = false
        RefreshCombatStrip()
    end)
end

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
    "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED",
    "PLAYER_REGEN_ENABLED",
}) do
    UI:RegisterEvent(event, QueueCombatStripRefresh)
end
QueueCombatStripRefresh()

-- Gear flyouts must not outlive the character sheet or an instance combat
-- lockdown. Refresh only while visible, including changes to an open bank.
UI:RegisterEvent("PLAYER_REGEN_DISABLED", Close)
UI:RegisterEvent("BAG_UPDATE_DELAYED", function()
    Module:RefreshEquipmentFlyout()
end)
UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
    Module:RefreshEquipmentFlyout()
end)
for _, event in ipairs({
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "BANK_TABS_CHANGED",
}) do
    UI:RegisterEvent(event, function()
        Module:RefreshEquipmentFlyout()
    end)
end
if Module.frame then
    Module.frame:HookScript("OnHide", Close)
end
