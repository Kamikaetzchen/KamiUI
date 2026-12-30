local UI = KamiUI
local Palette = UI.Palette
local Components = UI.Components
local Styles = UI.Styles
local FRAME_TINT = Palette.metallicTint.bank

local Module = UI:NewModule("Bank", "KamiUI_Bags")

local Layout = UI.Layout.Bank

local bankOpen = false
local bankInitialized = true
local pendingRefresh = false
local sortingBank = false
local bankLoadRetries = 0

local function HasInitializedBank()
    if not C_Bank
        or not C_Bank.FetchNumPurchasedBankTabs
        or not Enum
        or not Enum.BankType
    then
        return true
    end

    return C_Bank.FetchNumPurchasedBankTabs(
        Enum.BankType.Character
    ) > 0
end

local BANK_DATABASE_DEFAULTS = {
    characters = {},
    bankHiddenTabs = {},
    bankBagBarExpanded = false,
}

local function GetDatabase()
    return UI:GetDatabase("bags", BANK_DATABASE_DEFAULTS)
end

local BANK_TAB_FALLBACK_ICON = 5524917

local function GetBankTabIcon(data, info)
    if info and info.iconFileID then
        return info.iconFileID
    end

    local icon = data and data.icon

    if icon and icon ~= 134400 then
        return icon
    end

    return BANK_TAB_FALLBACK_ICON
end

local function GetCharacterBankBagIDs()
    local bags = {}

    if not Enum or not Enum.BagIndex then
        return bags
    end

    for index = 1, 9 do
        local bagID = Enum.BagIndex["CharacterBankTab_" .. index]

        if bagID then
            bags[#bags + 1] = {
                bagID = bagID,
                index = index,
            }
        end
    end

    return bags
end

local function GetBankTabs()
    local tabs = {}
    local tabData = {}

    if C_Bank
        and C_Bank.FetchPurchasedBankTabData
        and Enum
        and Enum.BankType
        and Enum.BankType.Character
    then
        tabData = C_Bank.FetchPurchasedBankTabData(
            Enum.BankType.Character
        ) or {}
    end

    local purchasedCount = #tabData
    local bankBagSlots = Enum
        and Enum.BagIndex
        and Enum.BagIndex.Characterbanktab

    for _, entry in ipairs(GetCharacterBankBagIDs()) do
        local bagID = entry.bagID
        local slotCount = UI:GetContainerNumSlots(bagID)
        local data = tabData[entry.index]
        local info

        if bankBagSlots and entry.index > 1 then
            info = UI:GetContainerItemInfo(bankBagSlots, entry.index)
        end

        local purchased = entry.index <= purchasedCount
            or slotCount > 0
            or info ~= nil

        if purchased then
            local _, family = UI:GetContainerNumFreeSlots(bagID)
            local emptyBagSlot = entry.index > 1
                and slotCount == 0
                and info == nil
            local icon = emptyBagSlot
                and "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
                or GetBankTabIcon(data, info)

            tabs[#tabs + 1] = {
                bagID = bagID,
                index = entry.index,
                name = emptyBagSlot
                    and "Empty Bank Bag Slot"
                    or (data and data.name)
                    or (entry.index == 1
                        and "Bank"
                        or "Bank Bag " .. entry.index - 1),
                icon = icon,
                family = family or 0,
                slotCount = slotCount,
                emptyBagSlot = emptyBagSlot,
            }
        end
    end

    return tabs
end

-- Equipment sets are per character. Capture itemID -> set names when
-- that character's bank is synchronized so cached alts retain their
-- own associations. Item IDs cannot distinguish identical copies
-- with different enchants; treat this as item-type membership.
local function ReadCurrentEquipmentSetItems()
    local api = C_EquipmentSet
    if not api or not api.GetEquipmentSetIDs
        or not api.GetEquipmentSetInfo or not api.GetItemIDs then
        return nil
    end

    local setIDs = UI:SafeCall(api.GetEquipmentSetIDs)
    if type(setIDs) ~= "table"
        or not UI:CanAccessValue(setIDs) then
        return nil
    end

    local matches = {}
    for _, setID in ipairs(setIDs) do
        if type(setID) == "number"
            and UI:CanAccessValue(setID) then
            local name = UI:SafeCall(api.GetEquipmentSetInfo, setID)
            local itemIDs = UI:SafeCall(api.GetItemIDs, setID)

            if type(name) == "string"
                and UI:CanAccessValue(name)
                and name ~= ""
                and type(itemIDs) == "table"
                and UI:CanAccessValue(itemIDs) then
                for _, itemID in pairs(itemIDs) do
                    if type(itemID) == "number" and itemID > 0
                        and UI:CanAccessValue(itemID) then
                        local names = matches[itemID]
                        if not names then
                            names = {}
                            matches[itemID] = names
                        end

                        local found = false
                        for _, existing in ipairs(names) do
                            if existing == name then found = true end
                        end
                        if not found then
                            names[#names + 1] = name
                        end
                    end
                end
            end
        end
    end

    for _, names in pairs(matches) do
        table.sort(names)
    end
    return matches
end

local function NotifyEquipmentSets()
    local characters = UI:GetModule("Characters")
    if characters and characters.RefreshSetBankState then
        characters:RefreshSetBankState()
    end
end

local function SaveCurrentBank()
    if not bankOpen then
        return
    end

    local db = GetDatabase()
    local key = UI:GetCurrentCharacterKey()
    local characters = UI:GetCharactersModule()

    if characters and characters.UpdateCurrentCharacter then
        characters:UpdateCurrentCharacter()
    end

    local tabs = GetBankTabs()
    -- Never replace a good saved bank with an empty/partially loaded
    -- snapshot. CharacterBankTab_1 is the mandatory 48-slot base tab.
    if #tabs == 0 or tabs[1].index ~= 1 or tabs[1].slotCount <= 0 then
        return false
    end

    local character = db.characters[key] or {}
    local bankItems = {}
    local setItems = ReadCurrentEquipmentSetItems()
    local snapshot = {
        tabs = {},
        equippedBags = {},
        -- Preserve older data if the equipment-set API is unavailable.
        equipmentSetItems = setItems
            or (character.bank and character.bank.equipmentSetItems),
        updated = time and time() or 0,
    }

    for _, tab in ipairs(tabs) do
        local savedTab = {
            bagID = tab.bagID,
            index = tab.index,
            name = tab.name,
            icon = tab.icon,
            family = tab.family,
            slotCount = tab.slotCount,
            emptyBagSlot = tab.emptyBagSlot,
            slots = {},
        }

        for slotID = 1, tab.slotCount do
            local info = UI:GetContainerItemInfo(tab.bagID, slotID)

            if info then
                local itemName

                if info.hyperlink and GetItemInfo then
                    itemName = GetItemInfo(info.hyperlink)
                end

                savedTab.slots[slotID] = {
                    itemID = info.itemID,
                    link = info.hyperlink,
                    icon = info.iconFileID,
                    count = info.stackCount or 1,
                    quality = info.quality,
                    isBound = UI:GetContainerItemBound(info),
                    name = itemName,
                }

                if info.itemID then
                    bankItems[info.itemID] =
                        (bankItems[info.itemID] or 0)
                        + (info.stackCount or 1)
                end
            end
        end

        -- Slot contents are authoritative. The free-slot API can return
        -- zero for bank containers on some clients even when empty slots
        -- exist, so don't reject a valid snapshot using that metadata.
        snapshot.tabs[#snapshot.tabs + 1] = savedTab
    end

    -- Bank bags live in the bank's bag slots, not inside their contents.
    -- Save them separately so account search includes them exactly once.
    local bankBagSlots = Enum
        and Enum.BagIndex
        and Enum.BagIndex.Characterbanktab

    if bankBagSlots then
        for _, tab in ipairs(snapshot.tabs) do
            if tab.index and tab.index > 1 then
                local info = UI:GetContainerItemInfo(bankBagSlots, tab.index)
                if info and info.itemID then
                    local name, quality
                    if GetItemInfo then
                        name, _, quality = GetItemInfo(
                            info.hyperlink or info.itemID
                        )
                    end
                    snapshot.equippedBags[#snapshot.equippedBags + 1] = {
                        bagID = tab.bagID,
                        itemID = info.itemID,
                        link = info.hyperlink,
                        name = name or info.itemName,
                        icon = info.iconFileID,
                        quality = info.quality or quality,
                        isBound = UI:GetContainerItemBound(info),
                        count = 1,
                    }
                end
            end
        end
    end

    -- Publish both indexes only once a coherent snapshot exists.
    character.bank = snapshot
    character.bankItems = bankItems
    db.characters[key] = character
    NotifyEquipmentSets()
    return true
end

local function GetViewedCharacter()
    return UI:GetViewedCharacterData(
        Module.viewCharacterKey,
        GetDatabase().characters
    )
end

-- Only expose live character-bank tabs while the current bank is open.
-- Hidden tabs remain eligible; cached bank contents are never equippable.
function Module:GetLiveBankBagIDs()
    if not bankOpen or not self.frame or not self.frame:IsShown()
        or not self.frame.liveBankAccess then
        return nil
    end

    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent then return nil end

    local bags = {}
    for _, tab in ipairs(GetBankTabs()) do
        if tab.slotCount > 0 then
            bags[#bags + 1] = tab.bagID
        end
    end
    return bags
end

local function GetSortedCharacters()
    return UI:GetSortedCharacterData(GetDatabase().characters)
end

local itemDragFrame = CreateFrame("Frame")
itemDragFrame:Hide()
itemDragFrame:SetScript("OnUpdate", function(self)
    if IsMouseButtonDown("LeftButton") then
        return
    end

    self:Hide()

    if not CursorHasItem or not CursorHasItem() then
        return
    end

    local frame = Module.frame

    if not frame or not frame:IsShown() then
        return
    end

    local _, _, isCurrent = GetViewedCharacter()

    if not isCurrent then
        return
    end

    local cursorX, cursorY = GetCursorPosition()

    for _, button in ipairs(frame.activeButtons or {}) do
        if button:IsShown() and button:GetParent():IsShown() then
            local scale = button:GetEffectiveScale()
            local x = cursorX / scale
            local y = cursorY / scale
            local left, bottom, width, height = button:GetRect()

            if left
                and bottom
                and x >= left
                and x <= left + width
                and y >= bottom
                and y <= bottom + height
            then
                local bagID = button.GetBagID
                    and button:GetBagID()
                    or button:GetParent():GetID()
                local slotID = button:GetID()

                C_Container.PickupContainerItem(bagID, slotID)
                return
            end
        end
    end

    local bagFrame = _G.KamiUIBagFrame

    if bagFrame
        and bagFrame:IsShown()
        and bagFrame.liveInventory
    then
        for _, button in ipairs(bagFrame.activeButtons or {}) do
            if button:IsShown() and button:GetParent():IsShown() then
                local scale = button:GetEffectiveScale()
                local x = cursorX / scale
                local y = cursorY / scale
                local left, bottom, width, height = button:GetRect()

                if left
                    and bottom
                    and x >= left
                    and x <= left + width
                    and y >= bottom
                    and y <= bottom + height
                then
                    local bagID = button.GetBagID
                        and button:GetBagID()
                        or button:GetParent():GetID()
                    local slotID = button:GetID()

                    C_Container.PickupContainerItem(bagID, slotID)
                    return
                end
            end
        end
    end
end)

local function UpdateItemButton(button, bagID, slotID, family, visualOnly)
    local search = Module.frame
        and Module.frame.search
        and Module.frame.search:GetText()
        or ""

    if not visualOnly
        and not Components:BindContainerSlot(button, bagID, slotID)
    then
        return
    end
    Components:RefreshContainerSlot(button, bagID, slotID, {
        borderColor = Palette:GetBagFamilyColor(family),
        search = search,
    })
end

local function GetBankStructureKey(tabs)
    local sections = {}
    for _, tab in ipairs(tabs) do
        sections[#sections + 1] = table.concat({
            tostring(tab.bagID),
            tostring(tab.slotCount),
            tostring(tab.family),
            tostring(tab.icon),
            tostring(tab.name),
            GetDatabase().bankHiddenTabs[tab.bagID] and "hidden" or "visible",
        }, ":")
    end
    return table.concat(sections, "|")
end

-- Cached bank slots have hyperlinks but no live ItemLocation.
-- Use the current character's live sets, or a cached set index that
-- belongs to the viewed alt; never mix equipment sets between chars.
local function AddCachedEquipmentSets(tooltip, itemID)
    if not itemID then return end

    local _, character, isCurrent = GetViewedCharacter()
    local setItems
    if isCurrent then
        setItems = ReadCurrentEquipmentSetItems()
    else
        setItems = character and character.bank
            and character.bank.equipmentSetItems
    end

    local names = setItems and setItems[itemID]
    if type(names) ~= "table" or #names == 0 then return end

    tooltip:AddLine(" ")
    for _, name in ipairs(names) do
        tooltip:AddLine("Equipment Set: " .. name, 0.83, 0.71, 0.35)
    end
end

local function ShowCachedBankItemTooltip(tooltip, button)
    local link = button.itemLink
    local itemID = button.itemID

    if link then
        tooltip:SetHyperlink(link)
        if not itemID then
            itemID = tonumber(link:match("item:(%d+)"))
        end
    elseif itemID then
        if tooltip.SetItemByID then
            tooltip:SetItemByID(itemID)
        else
            tooltip:SetHyperlink("item:" .. itemID)
        end
    else
        return false
    end

    AddCachedEquipmentSets(tooltip, itemID)
    return true
end

local function UpdateCachedItemButton(button, slot, tab)
    button.bagID = tab.bagID

    local borderColor = Palette:GetBagFamilyColor(tab.family)
    local search = Module.frame
        and Module.frame.search
        and Module.frame.search:GetText()
        or ""
    local alpha = 1

    if slot and search ~= ""
        and not Components:ItemMatchesSearch(
            slot.name,
            slot.link or slot.itemID,
            search
        )
    then
        alpha = Components.SEARCH_DIM_ALPHA
    end

    Components:SetItemSlotData(button, {
        link = slot and slot.link or nil,
        itemID = slot and slot.itemID or nil,
        tooltip = slot and ShowCachedBankItemTooltip or nil,
        icon = slot and slot.icon or nil,
        count = slot and slot.count or 0,
        quality = slot and slot.quality or nil,
        borderColor = borderColor,
        alpha = alpha,
    })
end

function Module:SetBagSlotHighlight(bagID, shown)
    self.highlightedBagID = shown and bagID or nil

    if self.frame then
        Components:SetContainerSlotHighlight(
            self.frame.activeButtons,
            bagID,
            shown
        )
    end
end

-- Forever's bank tabs have their own persistent deposit flags. Unlike
-- inventory bag flags, these are changed via C_Bank.UpdateBankTabSettings.
-- Only configure live, purchased character-bank tabs; cached tabs are read-only.
local bankTabContextMenu

local function GetBankTabData(button)
    if not button or button.isCached or not bankOpen
        or not button.bagID or not C_Bank
        or not C_Bank.FetchPurchasedBankTabData
        or not Enum or not Enum.BankType then
        return nil
    end

    local tabs = C_Bank.FetchPurchasedBankTabData(
        Enum.BankType.Character) or {}
    for _, data in ipairs(tabs) do
        if data.ID == button.bagID then
            return data
        end
    end
    -- Some Forever builds expose the tabs in order but omit the ID field.
    local data = tabs[button.tabIndex]
    if data and data.ID == nil then return data end
    return nil
end

local function BankTabHasFlag(button, flag)
    local data = GetBankTabData(button)
    if not data or not flag then return false end
    local flags = tonumber(data.depositFlags) or 0
    return math.floor(flags / flag) % 2 == 1
end

local function ToggleBankTabFlag(button, flag)
    if not flag or not C_Bank or not C_Bank.UpdateBankTabSettings
        or (InCombatLockdown and InCombatLockdown()) then
        return
    end

    local data = GetBankTabData(button)
    if not data then return end
    local current = tonumber(data.depositFlags) or 0
    local enabled = math.floor(current / flag) % 2 == 1
    -- Preserve every other bank-tab flag, including flags not exposed here.
    local updated = enabled and (current - flag) or (current + flag)
    local ok = pcall(C_Bank.UpdateBankTabSettings,
        Enum.BankType.Character, data.ID or button.bagID,
        data.name or button.tabName or "",
        data.icon or button.icon:GetTexture() or BANK_TAB_FALLBACK_ICON,
        updated)
    if not ok then
        UI:Print("Could not update bank tab settings.")
    end
end

local function ShowBankTabContextMenu(button)
    if not GetBankTabData(button) or not Enum or not Enum.BagSlotFlags
        or not C_Bank or not C_Bank.UpdateBankTabSettings then
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end

    if not bankTabContextMenu then
        local menu = Components:CreatePopupMenu(Module.frame, Module.frame, {
            width = 164,
            rowHeight = 18,
            inset = 4,
            textInset = 3,
            fontSize = 9,
            frameStrata = "DIALOG",
        })
        menu:SetScript("OnEvent", function(self, event)
            if event == "GLOBAL_MOUSE_DOWN"
                and not self:IsMouseOver()
                and not (self.anchor and self.anchor:IsMouseOver()) then
                self:Hide()
            end
        end)
        menu:HookScript("OnShow", function(self)
            if self.RegisterEvent then
                pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
            end
        end)
        menu:HookScript("OnHide", function(self)
            if self.UnregisterEvent then
                pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
            end
            self.anchor = nil
        end)
        bankTabContextMenu = menu
    end

    local menu = bankTabContextMenu
    if menu:IsShown() and menu.anchor == button then
        menu:Hide()
        return
    end
    menu:Hide()
    menu.anchor = button
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)

    local flags = Enum.BagSlotFlags
    local options = {
        {BAG_FILTER_EQUIPMENT or "Equipment", flags.ClassEquipment},
        {BAG_FILTER_CONSUMABLES or "Consumables", flags.ClassConsumables},
        {BAG_FILTER_PROFESSION_GOODS or "Profession Goods",
            flags.ClassProfessionGoods},
        {BAG_FILTER_JUNK or "Junk", flags.ClassJunk},
        {BAG_FILTER_QUEST_ITEMS or "Quest Items", flags.ClassQuestItems},
        {BAG_FILTER_REAGENTS or "Reagents", flags.ClassReagents},
    }
    local entries = {
        {kind = "title", text = BAG_FILTER_ASSIGN_TO or "Assign to Bank Tab"},
    }
    for _, option in ipairs(options) do
        if option[2] then
            entries[#entries + 1] = {
                kind = "check", text = option[1], flag = option[2],
            }
        end
    end
    if flags.DisableAutoSort then
        entries[#entries + 1] = {
            kind = "title", text = BAG_FILTER_IGNORE or "Ignore this tab",
        }
        entries[#entries + 1] = {
            kind = "check", text = BAG_FILTER_CLEANUP or "Cleanup",
            flag = flags.DisableAutoSort,
        }
    end

    for index, entry in ipairs(entries) do
        local row = Components:AcquirePopupMenuButton(
            menu, index, menu.KamiPopupOptions)
        if not row.KamiBankTabCheck then
            local check = CreateFrame("Frame", nil, row, "BackdropTemplate")
            check:SetSize(10, 10)
            check:SetPoint("LEFT", row, "LEFT", 2, 0)
            Styles:ApplyBackdrop(check,
                {0, 0, 0, 0.55}, Palette.emptyBorder)
            local fill = check:CreateTexture(nil, "ARTWORK")
            fill:SetSize(6, 6)
            fill:SetPoint("CENTER")
            Styles:SetColor(fill, Palette.highlight)
            check.fill = fill
            row.KamiBankTabCheck = check
        end

        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT",
            entry.kind == "check" and 16 or 3, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -3, 0)
        row.text:SetText(entry.text)
        row:SetScript("OnClick", nil)
        if entry.kind == "title" then
            row.KamiBankTabCheck:Hide()
            row:SetEnabled(false)
            Styles:SetTextColor(row.text, Palette.gold)
        else
            local flag = entry.flag
            row.KamiBankTabCheck:Show()
            row.KamiBankTabCheck.fill:SetShown(BankTabHasFlag(button, flag))
            row:SetEnabled(true)
            Styles:SetTextColor(row.text, Palette.text)
            row:SetScript("OnClick", function()
                ToggleBankTabFlag(button, flag)
                menu:Hide()
            end)
        end
        row:Show()
    end
    Components:FinishPopupMenu(menu, #entries, menu.KamiPopupOptions)
    menu:Show()
end

local function CreateBankBagButton(parent)
    local button = Components:CreateItemSlot(parent, {
        size = 32,
        metallic = true,
        frameColor = FRAME_TINT,
        count = true,
        countFontSize = 9,
        rarityGlow = false,
    })

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local function PickupBankBag(self)
        if self.isCached or self.tabIndex == 1 then
            return
        end

        local bankBagSlots = Enum
            and Enum.BagIndex
            and Enum.BagIndex.Characterbanktab

        if bankBagSlots then
            C_Container.PickupContainerItem(bankBagSlots, self.tabIndex)
        end
    end

    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            ShowBankTabContextMenu(self)
            return
        end
        if bankTabContextMenu then bankTabContextMenu:Hide() end
        if CursorHasItem and CursorHasItem() and not self.isCached then
            PickupBankBag(self)
            return
        end

        local db = GetDatabase()
        db.bankHiddenTabs[self.bagID] = not db.bankHiddenTabs[self.bagID]
        Module:Rebuild()
    end)

    button:SetScript("OnDragStart", PickupBankBag)
    button:SetScript("OnReceiveDrag", PickupBankBag)

    button:SetScript("OnEnter", function(self)
        Module:SetBagSlotHighlight(self.bagID, true)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")

        -- Show the equipped bank bag's native item tooltip (name, size,
        -- type) without extra interaction hints. Forever stores these items
        -- in Characterbanktab rather than regular inventory slots.
        local bankBagSlots = Enum and Enum.BagIndex
            and Enum.BagIndex.Characterbanktab
        local bagInfo = not self.isCached
            and not self.emptyBagSlot
            and self.tabIndex and self.tabIndex > 1
            and bankBagSlots
            and UI:GetContainerItemInfo(bankBagSlots, self.tabIndex)

        if bagInfo and bagInfo.itemID then
            GameTooltip:SetBagItem(bankBagSlots, self.tabIndex)
        elseif not (self.isCached and Components:ShowCachedBagTooltip(
            GameTooltip, self.cachedBagItem
        )) then
            GameTooltip:SetText(self.tabName or "Bank")
        end

        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        Module:SetBagSlotHighlight(self.bagID, false)
        GameTooltip:Hide()
    end)

    return button
end

local function CreateBankPurchaseButton(parent)
    local button = CreateFrame(
        "Button",
        nil,
        parent,
        "BankPanelPurchaseButtonScriptTemplate"
    )
    button:SetSize(32, 32)
    button:SetAttribute(
        "overrideBankType",
        Enum and Enum.BankType and Enum.BankType.Character
    )

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(unpack(Palette.slot))
    button.background = background

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetDesaturated(true)
    icon:SetAlpha(0.45)
    button.icon = icon

    local plus = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    plus:SetPoint("CENTER", 0, 0)
    plus:SetText("+")
    plus:SetTextColor(1, 0.82, 0, 0.95)
    button.plus = plus

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.12)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Buy Bank Slot")

        if C_Bank and C_Bank.FetchNextPurchasableBankTabData
            and Enum and Enum.BankType
        then
            local data = C_Bank.FetchNextPurchasableBankTabData(
                Enum.BankType.Character
            )

            if data and data.tabCost ~= nil then
                local cost = data.tabCost == 0
                    and (FREE or "Free")
                    or UI:FormatMoney(data.tabCost)

                GameTooltip:AddLine(
                    "Cost: " .. cost,
                    1,
                    1,
                    1
                )
            end
        end

        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return button
end

function Module:UpdateBagBar()
    local frame = self.frame

    if not frame then
        return
    end

    local _, character, isCurrent = GetViewedCharacter()
    local tabs = {}
    local equipped = {}

    if isCurrent and bankOpen then
        tabs = GetBankTabs()
    elseif character and character.bank then
        tabs = character.bank.tabs or {}
        equipped = Components:GetCachedBagItems(
            character.bank.equippedBags, tabs
        )
    end

    for index, tab in ipairs(tabs) do
        local button = frame.bagBarButtons[index]

        if not button then
            button = CreateBankBagButton(frame.bagBar)
            frame.bagBarButtons[index] = button
        end

        button.bagID = tab.bagID
        button.tabIndex = tab.index or index
        button.tabName = tab.name
        button.isCached = not (isCurrent and bankOpen)
        button.emptyBagSlot = tab.emptyBagSlot == true
        button.cachedBagItem = button.isCached and button.tabIndex > 1
            and not button.emptyBagSlot and equipped[tab.bagID] or nil
        button.icon:SetTexture(tab.icon)

        local free

        if isCurrent and bankOpen then
            free = UI:CountContainerFreeSlots(tab.bagID)
        else
            local used = 0

            for slotID = 1, tab.slotCount or 0 do
                if tab.slots and tab.slots[slotID] then
                    used = used + 1
                end
            end

            free = math.max(0, (tab.slotCount or 0) - used)
        end

        button.count:SetText(tab.emptyBagSlot and "" or free)

        local hidden = GetDatabase().bankHiddenTabs[tab.bagID] == true
        button.icon:SetAlpha(hidden and 0.30 or 1.00)
        button.count:SetAlpha(hidden and 0.30 or 1.00)
        button.background:SetAlpha(hidden and 0.35 or 1.00)

        button:ClearAllPoints()
        button:SetPoint(
            "LEFT",
            frame.bagBar,
            "LEFT",
            (index - 1) * (32 + Layout.SLOT_SPACING),
            0
        )
        button:Show()
    end

    for index = #tabs + 1, #frame.bagBarButtons do
        frame.bagBarButtons[index]:Hide()
    end

    frame.purchaseButtons = frame.purchaseButtons or {}

    local purchaseCount = 0

    if isCurrent
        and bankOpen
        and C_Bank
        and C_Bank.FetchMaxNumBankTabs
        and C_Bank.FetchPurchasedBankTabData
        and Enum
        and Enum.BankType
    then
        local maxTabs = C_Bank.FetchMaxNumBankTabs(
            Enum.BankType.Character
        ) or 0
        local purchased = C_Bank.FetchPurchasedBankTabData(
            Enum.BankType.Character
        ) or {}
        local purchasedCount = #purchased
        local canPurchase = maxTabs > purchasedCount
            and (
                not C_Bank.CanPurchaseBankTab
                or C_Bank.CanPurchaseBankTab(Enum.BankType.Character)
            )

        if canPurchase then
            purchaseCount = 1

            local button = frame.purchaseButtons[1]

            if not button then
                button = CreateBankPurchaseButton(frame.bagBar)
                frame.purchaseButtons[1] = button
            end

            button:ClearAllPoints()
            button:SetPoint(
                "LEFT",
                frame.bagBar,
                "LEFT",
                #tabs * (32 + Layout.SLOT_SPACING),
                0
            )
            button:Show()
        end
    end

    for index = purchaseCount + 1, #frame.purchaseButtons do
        frame.purchaseButtons[index]:Hide()
    end
end

function Module:UpdateTitle()
    if not self.frame or not self.frame.title then
        return
    end

    local key, character, isCurrent = GetViewedCharacter()
    local profile = UI:GetCharacterProfile(key, character)
    local name = Components:FormatCharacterLabel(
        profile,
        { showRealm = false }
    )

    self.frame.title:SetText(name .. "'s Bank")
    self.frame.header:SetCached(not (isCurrent and bankOpen))
end

function Module:Layout()
    local frame = self.frame

    if not frame then
        return
    end

    local buttons = frame.activeButtons or {}
    local bagBarOffset = GetDatabase().bankBagBarExpanded
        and Layout.BAG_BAR_HEIGHT
        or 0
    local contentTop = Layout.HEADER_HEIGHT + 1
        + Styles.Metrics.windowContentGap + bagBarOffset

    frame.content:ClearAllPoints()
    frame.content:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        Layout.FRAME_PADDING,
        -contentTop
    )

    local gridWidth, gridHeight = Components:LayoutItemGrid(
        buttons,
        frame.content,
        {
            columns = Layout.COLUMNS,
            slotSize = Layout.SLOT_SIZE,
            spacing = Layout.SLOT_SPACING,
        }
    )

    Components:ResizeTopWindow(
        frame,
        gridWidth + Layout.FRAME_PADDING * 2,
        contentTop + gridHeight + Layout.FOOTER_HEIGHT + Layout.FRAME_PADDING,
        GetDatabase(),
        "bankPosition"
    )
    frame.content:SetSize(gridWidth, gridHeight)
end

function Module:UpdateBagBarVisibility()
    local frame = self.frame

    if not frame then
        return
    end

    local expanded = GetDatabase().bankBagBarExpanded

    frame.bagBar:SetShown(expanded)
    Components:StyleExpandButton(frame.bagBarToggle, expanded, true)

    self:Layout()
end

function Module:SetViewedCharacter(key)
    local currentKey = UI:GetCurrentCharacterKey()

    self.viewCharacterKey = key == currentKey and nil or key

    if self.frame and self.frame.characterMenu then
        self.frame.characterMenu:Hide()
    end

    self:Rebuild()
end

function Module:Rebuild()
    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("bank.rebuild", function()
            Module:Rebuild()
        end)
        return
    end

    UI:CancelOutOfCombat("bank.rebuild")
    local frame = self.frame
    if not frame or not frame:IsShown() then return end

    -- Includes slots that were hidden by switching characters or bank tabs.
    for _, button in ipairs(frame.allItemButtons) do
        button:Hide()
    end

    for _, button in ipairs(frame.cachedButtons) do
        button:Hide()
    end

    local _, character, isCurrent = GetViewedCharacter()
    local active = {}
    local index = 0

    if not isCurrent or not bankOpen then
        frame.liveBankAccess = false
        frame.bankStructureKey = nil
        local tabs = character
            and character.bank
            and character.bank.tabs
            or {}

        for _, tab in ipairs(tabs) do
            if not GetDatabase().bankHiddenTabs[tab.bagID] then
                for slotID = 1, tab.slotCount or 0 do
                    index = index + 1

                    local button = frame.cachedButtons[index]

                    if not button then
                        button = Components:CreateItemDisplayButton(frame.content, {
                size = Layout.SLOT_SIZE,
                metallic = true,
                frameColor = FRAME_TINT,
                bagFamilyTint = true,
            })
                        frame.cachedButtons[index] = button
                    end

                    button.KamiCachedSlot = tab.slots and tab.slots[slotID]
                    button.KamiCachedTab = tab
                    UpdateCachedItemButton(button, button.KamiCachedSlot, tab)
                    button:Show()
                    active[#active + 1] = button
                end
            end
        end

        frame.activeButtons = active
        frame.liveBankAccess = false
        NotifyEquipmentSets()
        if frame.emptyMessage then
            frame.emptyMessage:SetShown(#tabs == 0)
        end

        if self.highlightedBagID then
            self:SetBagSlotHighlight(self.highlightedBagID, true)
        end
        frame.sort:Hide()
        frame.bagBarToggle:Show()
        self:UpdateBagBar()
        self:UpdateTitle()
        self:UpdateBagBarVisibility()
        return
    end

    frame.liveBankAccess = true
    NotifyEquipmentSets()
    if frame.emptyMessage then frame.emptyMessage:Hide() end
    local tabs = GetBankTabs()

    for _, tab in ipairs(tabs) do
        if not GetDatabase().bankHiddenTabs[tab.bagID] then
            local carrier = frame.carriers[tab.bagID]
            if not carrier then
                carrier = Components:CreateCarrier(frame.content, tab.bagID)
                frame.carriers[tab.bagID] = carrier
            end
            carrier:SetID(tab.bagID)

            -- Stable native frame for each actual bank tab and slot.
            local bySlot = frame.itemButtonsByBag[tab.bagID]
            if not bySlot then
                bySlot = {}
                frame.itemButtonsByBag[tab.bagID] = bySlot
            end

            for slotID = 1, tab.slotCount do
                local button = bySlot[slotID]
                if not button then
                    button = Components:CreateContainerItemButton(
                        carrier, {
                            size = Layout.SLOT_SIZE,
                            metallic = true,
                            frameColor = FRAME_TINT,
                            bagFamilyTint = true,
                            onDragStart = function()
                                itemDragFrame:Show()
                            end,
                        }
                    )
                    bySlot[slotID] = button
                    frame.allItemButtons[#frame.allItemButtons + 1] = button
                end

                UpdateItemButton(button, tab.bagID, slotID, tab.family)
                button.KamiBagID = tab.bagID
                button.KamiSlotID = slotID
                button.KamiBankFamily = tab.family
                button:Show()
                active[#active + 1] = button
            end
        end
    end

    frame.itemButtons = active
    frame.activeButtons = active
    frame.bankStructureKey = GetBankStructureKey(tabs)

    if self.highlightedBagID then
        self:SetBagSlotHighlight(self.highlightedBagID, true)
    end
    frame.sort:Show()
    frame.bagBarToggle:Show()
    self:UpdateBagBar()
    self:UpdateTitle()
    self:UpdateBagBarVisibility()
end

-- A content-only bank update never hides or rebinds protected buttons.
-- Rebuild the grid only if purchased tabs, visibility or slot counts change.
function Module:Refresh()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end

    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent or not bankOpen then
        if frame.liveBankAccess then
            self:Rebuild()
            return true
        end
        for _, button in ipairs(frame.activeButtons or {}) do
            UpdateCachedItemButton(
                button, button.KamiCachedSlot, button.KamiCachedTab
            )
        end
        return
    end

    if not frame.liveBankAccess then
        self:Rebuild()
        return true
    end

    local tabs = GetBankTabs()
    if frame.bankStructureKey ~= GetBankStructureKey(tabs) then
        self:Rebuild()
        if not (InCombatLockdown and InCombatLockdown()) then
            return true
        end
    end

    for _, button in ipairs(frame.activeButtons or {}) do
        UpdateItemButton(
            button, button.KamiBagID, button.KamiSlotID,
            button.KamiBankFamily, true
        )
    end

    for _, button in ipairs(frame.bagBarButtons or {}) do
        if not button.isCached and not button.emptyBagSlot and button.count then
            local free = UI:SafeCall(
                UI.GetContainerNumFreeSlots, UI, button.bagID
            )
            if UI:CanAccessValue(free) and type(free) == "number" then
                button.count:SetText(free)
            end
        end
    end
end

local function ScheduleRefresh()
    if pendingRefresh then
        return
    end

    pendingRefresh = true

    C_Timer.After(0.10, function()
        pendingRefresh = false

        if not bankOpen or sortingBank then
            return
        end

        -- Retry transient first-tab loading instead of erasing the cache.
        local saved = SaveCurrentBank()
        Module:Refresh()
        if saved then
            bankLoadRetries = 0
        elseif bankLoadRetries < 16 then
            bankLoadRetries = bankLoadRetries + 1
            C_Timer.After(0.25, ScheduleRefresh)
        end
    end)
end

local function CreateFrameUI()
    local frame, header = Components:CreateWindow("KamiUIBankFrame", {
        metallic = true,
        backgroundColor = Palette.window.bank,
        borderColor = Palette.windowBorder.bank,
        onDragStop = function(target)
            Components:SaveTopWindowPosition(target, GetDatabase(), "bankPosition")
        end,
        header = {
            height = Layout.HEADER_HEIGHT,
            title = UI:GetCurrentCharacterName() .. "'s Bank",
        },
    })

    local title = header.Title
    frame.title = title

    local searchControl = Components:AttachHeaderSearch(frame, header, {
        metallic = true,
        frameColor = FRAME_TINT,
        onTextChanged = function()
            Components:ClearNativeContainerSearch()
            Module:Refresh()
        end,
        onEscape = function()
            Module:Refresh()
        end,
    })

    local close = Components:CreateHeaderCloseButton(header, {
        metallic = true,
        frameColor = FRAME_TINT,
        clicks = { "LeftButtonUp" },
        onClick = function()
            Module:Hide()
        end,
    })
    frame.close = close
    Components:CreateHeaderCachedIndicator(header, close)

    local characterDropdown =
        Components:CreateCharacterDropdown(
            frame,
            {
                buttonParent = header,
                buttonWidth = header.ActionSize,
                buttonHeight = header.ActionSize,
                styleButton = false,
                metallicIcon = true,
                frameColor = FRAME_TINT,
                direction = "down",
                align = "left",
                menuParent = frame,
                backgroundColor = { 0.02, 0.08, 0.02, 0.95 },
                borderColor = Palette.windowBorder.bank,
                fontSize = 9,
                heightPadding = 6,
                minHeight = 26,
                getEntries = GetSortedCharacters,
                getCharacter = function(entry)
                    return entry.profile
                end,
                filter = function(entry)
                    return entry.character
                        and entry.character.bank ~= nil
                end,
                selectedKey = function()
                    return select(1, GetViewedCharacter())
                end,
                onSelect = function(key)
                    Module:SetViewedCharacter(key)
                end,
            }
        )

    local characterButton = characterDropdown.button
    header:PlaceAction(characterButton, "left")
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

    local bagBarToggle = CreateFrame("Button", nil, header)
    header:PlaceAction(bagBarToggle, "left", characterButton, 52)
    bagBarToggle:SetNormalFontObject("GameFontNormalSmall")
    bagBarToggle:SetHighlightFontObject("GameFontHighlightSmall")
    bagBarToggle:SetText("Bags")
    Components:StyleButton(bagBarToggle, {
        metallic = true,
        frameColor = FRAME_TINT,
    })
    Components:StyleExpandButton(bagBarToggle, false, true)
    bagBarToggle:SetScript("OnClick", function()
        local db = GetDatabase()
        db.bankBagBarExpanded = not db.bankBagBarExpanded
        Module:UpdateBagBarVisibility()
    end)
    frame.bagBarToggle = bagBarToggle

    local bagBar = CreateFrame("Frame", nil, frame)
    bagBar:SetHeight(32)
    bagBar:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        Layout.FRAME_PADDING,
        -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap
    )
    bagBar:SetPoint(
        "TOPRIGHT",
        frame,
        "TOPRIGHT",
        -Layout.FRAME_PADDING,
        -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap
    )
    frame.bagBar = bagBar
    frame.bagBarButtons = {}

    local content = CreateFrame("Frame", nil, frame)
    frame.content = content
    frame.itemButtons = {}
    frame.itemButtonsByBag = {}
    frame.allItemButtons = {}
    frame.cachedButtons = {}
    frame.activeButtons = {}
    frame.carriers = {}

    local emptyMessage = content:CreateFontString(
        nil, "OVERLAY", "GameFontNormal")
    emptyMessage:SetPoint("CENTER", content, "CENTER", 0, 0)
    emptyMessage:SetText("No cached bank data yet. Open the bank to sync.")
    emptyMessage:SetTextColor(0.65, 0.75, 0.65)
    emptyMessage:Hide()
    frame.emptyMessage = emptyMessage

    local sort = CreateFrame("Button", nil, frame)
    sort:SetSize(34, 18)
    sort:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT",
        Layout.FRAME_PADDING, Layout.FRAME_PADDING)
    sort:SetNormalFontObject("GameFontNormalSmall")
    sort:SetHighlightFontObject("GameFontHighlightSmall")
    sort:SetText("Sort")
    Components:StyleButton(sort, {
        metallic = true,
        frameColor = FRAME_TINT,
    })
    sort:SetScript("OnClick", function()
        if sortingBank then
            return
        end

        sortingBank = true
        _G.KamiUIBankSortInProgress = true
        sort:Disable()

        if C_Container and C_Container.SortBank
            and Enum and Enum.BankType
        then
            C_Container.SortBank(Enum.BankType.Character)
        elseif C_Container and C_Container.SortBankBags then
            C_Container.SortBankBags()
        elseif SortBankBags then
            SortBankBags()
        end

        C_Timer.After(0.75, function()
            sortingBank = false
            _G.KamiUIBankSortInProgress = false
            sort:Enable()

            if bankOpen then
                SaveCurrentBank()
                Module:Refresh()
            end
        end)
    end)
    frame.sort = sort


    frame:SetScript("OnHide", function()
        NotifyEquipmentSets()
        if bankTabContextMenu then bankTabContextMenu:Hide() end
        if bankOpen then
            SaveCurrentBank()
        end

        Module.viewCharacterKey = nil
        GameTooltip:Hide()

        if bankOpen
            and C_Bank
            and C_Bank.CloseBankFrame
        then
            C_Bank.CloseBankFrame()
        end
    end)

    Components:RegisterEscapeClose(frame)

    Components:ApplyTopWindowPosition(
        frame, GetDatabase(), "bankPosition", -280, 0
    )

    return frame
end

function Module:Show()
    if not self.frame then
        return
    end

    self.viewCharacterKey = nil
    self.frame:Show()
    SaveCurrentBank()
    self:Rebuild()
end

function Module:Hide()
    if self.frame and self.frame:IsShown() then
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

function Module:ResetPosition()
    GetDatabase().bankPosition = nil

    if self.frame then
        Components:ApplyTopWindowPosition(
            self.frame, GetDatabase(), "bankPosition", -280, 0
        )
        Components:SaveTopWindowPosition(self.frame, GetDatabase(), "bankPosition")
    end

    UI:Print("Bank position reset")
end

UI:RegisterCommand(
    "bank",
    "reset",
    function()
        Module:ResetPosition()
    end,
    "Reset bank position"
)

local function ShowOpenBank()
    Module:Show()

    local bagsModule = UI.GetModule and UI:GetModule("Bags")

    if bagsModule
        and bagsModule.frame
        and not bagsModule.frame:IsShown()
    then
        bagsModule:Show()
    elseif _G.KamiUIBagFrame and not _G.KamiUIBagFrame:IsShown() then
        if OpenAllBags then
            OpenAllBags()
        end
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("BANKFRAME_CLOSED")
eventFrame:RegisterEvent("BAG_UPDATE")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
eventFrame:RegisterEvent("BANK_TABS_CHANGED")
eventFrame:RegisterEvent("BANK_TAB_SETTINGS_UPDATED")
eventFrame:RegisterEvent("BAG_CONTAINER_UPDATE")

eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        bankInitialized = HasInitializedBank()
        return
    end

    if event == "BANKFRAME_OPENED" then
        bankOpen = true

        if not bankInitialized then
            -- Forever grants CharacterBankTab_1 from Blizzard's normal
            -- BankFrame:SetTab() -> PurchaseFirstSlot() path. Keep that
            -- lifecycle alive, but make the native window invisible.
            UI:SuppressFrame(BankFrame)
            return
        end

        -- Keep Blizzard's bank lifecycle fully intact even after the
        -- initial free tab has been granted. Reparenting BankFrame to a
        -- hidden parent can change effective visibility and trigger its
        -- OnHide path, so the bank always stays visually suppressed only.
        UI:SuppressFrame(BankFrame)
        ShowOpenBank()
        bankLoadRetries = 0
        ScheduleRefresh()
        return
    end

    if event == "BANKFRAME_CLOSED" then
        -- Attempt a final snapshot while the bank is still flagged open.
        -- The guarded save keeps the older cache if the client already
        -- released its live containers.
        SaveCurrentBank()
        bankOpen = false
        bankLoadRetries = 0
        Module.viewCharacterKey = nil

        if Module.frame then
            Module.frame:Hide()
        end

        return
    end

    if event == "BANK_TABS_CHANGED" and not bankInitialized then
        local bankType = ...

        if bankType == Enum.BankType.Character
            and HasInitializedBank()
        then
            bankInitialized = true

            -- BANK_TABS_CHANGED is synchronous with PurchaseFirstSlot().
            -- Leave BankFrame visually suppressed; never reparent it away
            -- from UIParent because Blizzard's bank lifecycle depends on
            -- its effective visibility.
            if bankOpen then
                ShowOpenBank()
                bankLoadRetries = 0
                ScheduleRefresh()
            end

            return
        end
    end

    if bankOpen and not sortingBank then
        ScheduleRefresh()
    end
end)

function Module:Initialize()
    GetDatabase()
    self.frame = CreateFrameUI()

    local hotkeyButton = CreateFrame("Button", "KamiUIBankHotkeyButton", UIParent)
    hotkeyButton:SetScript("OnClick", function()
        Module:Toggle()
    end)
    self.hotkeyButton = hotkeyButton

    if SetOverrideBindingClick then
        SetOverrideBindingClick(
            hotkeyButton,
            true,
            "SHIFT-B",
            "KamiUIBankHotkeyButton",
            "LeftButton"
        )
    end
end

Module:Initialize()
