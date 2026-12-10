local UI = KamiUI
local Palette = UI.Palette
local Components = UI.Components
local Styles = UI.Styles
local FRAME_TINT = Palette.metallicTint.inventory

local Module = UI:NewModule("Bags", "KamiUI_Bags")

local Layout = UI.Layout.Bags

local sortingBags = false
local pendingEventRefresh = false
local pendingEventSnapshot = false
local sortGeneration = 0

-- Sorting can emit BAG_UPDATE_DELAYED/ITEM_LOCK_CHANGED long after the
-- SortBags() call returns. Do not resume full inventory rebuilds on a
-- fixed 0.25-second timer while those events are still arriving.
local SORT_SETTLE_SECONDS = 0.75
local EVENT_REFRESH_SECONDS = 0.10

local function TryReceiveDragOnMouseFocus()
    local frames = {}

    if GetMouseFoci then
        frames = { GetMouseFoci() }
    elseif GetMouseFocus then
        local focus = GetMouseFocus()

        if focus then
            frames[1] = focus
        end
    end

    for _, frame in ipairs(frames) do
        local current = frame

        while current do
            if current.GetScript then
                local onReceiveDrag = current:GetScript("OnReceiveDrag")

                if onReceiveDrag then
                    onReceiveDrag(current)

                    if not CursorHasItem or not CursorHasItem() then
                        return true
                    end
                end
            end

            current = current.GetParent and current:GetParent() or nil
        end
    end

    return false
end

local function IsPointInsideFrame(frame, cursorX, cursorY)
    if not frame or not frame:IsShown() then
        return false
    end

    local scale = frame:GetEffectiveScale()
    local x = cursorX / scale
    local y = cursorY / scale
    local left, bottom, width, height = frame:GetRect()

    return left
        and bottom
        and x >= left
        and x <= left + width
        and y >= bottom
        and y <= bottom + height
end

local function TryDropOnSendMail(cursorX, cursorY)
    if not ClickSendMailItemButton
        or not SendMailFrame
        or not SendMailFrame:IsShown()
    then
        return false
    end

    local attachments = SendMailFrame.SendMailAttachments

    if attachments then
        for index, button in ipairs(attachments) do
            if IsPointInsideFrame(button, cursorX, cursorY) then
                ClickSendMailItemButton(index)
                return not CursorHasItem or not CursorHasItem()
            end
        end
    else
        local maxAttachments = ATTACHMENTS_MAX_SEND or 12

        for index = 1, maxAttachments do
            local button = _G["SendMailAttachment" .. index]

            if IsPointInsideFrame(button, cursorX, cursorY) then
                ClickSendMailItemButton(index)
                return not CursorHasItem or not CursorHasItem()
            end
        end
    end

    if IsPointInsideFrame(_G.SendMailPackageButton, cursorX, cursorY) then
        ClickSendMailItemButton()
        return not CursorHasItem or not CursorHasItem()
    end

    return false
end

local function TryDropOnCharacterSlot(cursorX, cursorY)
    if InCombatLockdown and InCombatLockdown() then
        return false
    end

    if not PickupInventoryItem or not UI.GetModule then
        return false
    end

    local characters = UI:GetModule("Characters")

    if not characters or not characters.frame then
        return false
    end

    local characterFrame = characters.frame

    if not characterFrame:IsShown()
        or characterFrame.page ~= "character"
    then
        return false
    end

    for _, button in ipairs(characterFrame.equipmentSlots or {}) do
        if button.slotID
            and IsPointInsideFrame(button, cursorX, cursorY)
        then
            PickupInventoryItem(button.slotID)
            return not CursorHasItem or not CursorHasItem()
        end
    end

    return false
end

local function TryDropOnActionBar(cursorX, cursorY)
    if InCombatLockdown and InCombatLockdown() then
        return false
    end

    if not PlaceAction or not UI.GetModule then
        return false
    end

    local actionBars = UI:GetModule("ActionBars")

    if not actionBars or not actionBars.bars then
        return false
    end

    for _, bar in pairs(actionBars.bars) do
        for _, button in ipairs(bar.buttons or {}) do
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
                    local action = button:GetAttribute("action")

                    if type(action) == "number" then
                        PlaceAction(action)
                        return true
                    end
                end
            end
        end
    end

    return false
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

    local cursorX, cursorY = GetCursorPosition()

    if TryDropOnSendMail(cursorX, cursorY) then
        return
    end

    if TryDropOnCharacterSlot(cursorX, cursorY) then
        return
    end

    if TryDropOnActionBar(cursorX, cursorY) then
        return
    end

    if TryReceiveDragOnMouseFocus() then
        return
    end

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

                if C_Container and C_Container.PickupContainerItem then
                    C_Container.PickupContainerItem(bagID, slotID)
                elseif PickupContainerItem then
                    PickupContainerItem(bagID, slotID)
                end

                return
            end
        end
    end

    local bankFrame = _G.KamiUIBankFrame

    if bankFrame
        and bankFrame:IsShown()
        and bankFrame.liveBankAccess
    then
        for _, button in ipairs(bankFrame.activeButtons or {}) do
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

local BAG_DATABASE_DEFAULTS = {
    bagBarExpanded = false,
    ridingGearExpanded = true, -- Legacy key: now Utility Gear.
    toolsExpanded = false,
    questItemsExpanded = true,
    consumablesExpanded = true,
    recipesExpanded = false,
    cookingIngredientsExpanded = true,
    junkExpanded = false,
    hiddenBags = {},
    characters = {},
}

local function GetDatabase()
    return UI:GetDatabase("bags", BAG_DATABASE_DEFAULTS)
end

local function CleanupLegacyCharacterMetadata()
    if not UI:GetCharactersModule() then
        return
    end

    for _, character in pairs(GetDatabase().characters) do
        character.name = nil
        character.firstName = nil
        character.surname = nil
        character.classFile = nil
        character.realm = nil
        character.money = nil
    end
end

local function GetBagFamilyColor(bagID)
    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    if bagID == keyring then
        return Palette.bagFamily.keyring
    end

    local inventoryID = UI:GetBagInventoryID(bagID)

    if inventoryID then
        local link = GetInventoryItemLink("player", inventoryID)

        if link and GetItemInfoInstant then
            local _, _, _, _, _, classID, subClassID =
                GetItemInfoInstant(link)

            if classID == 11 then
                if subClassID == 2 then
                    return Palette.bagFamily.arrows
                elseif subClassID == 3 then
                    return Palette.bagFamily.bullets
                end
            elseif classID == 1 then
                if subClassID == 1 then
                    return Palette.bagFamily.soul
                elseif subClassID == 2 then
                    return Palette.bagFamily.herbs
                elseif subClassID == 3 then
                    return Palette.bagFamily.enchanting
                elseif subClassID == 6 then
                    return Palette.bagFamily.mining
                elseif subClassID == 7 then
                    return Palette.bagFamily.leather
                end
            end
        end
    end

    local _, family = UI:GetContainerNumFreeSlots(bagID)

    return Palette:GetBagFamilyColor(family, false)
end

local function AddUniqueBag(bags, seen, bagID)
    if bagID == nil or seen[bagID] then
        return
    end

    seen[bagID] = true
    bags[#bags + 1] = bagID
end

local function GetReagentBagID()
    local normalBagCount = NUM_BAG_SLOTS or 4
    local reagentBag = Enum
        and Enum.BagIndex
        and Enum.BagIndex.ReagentBag

    if reagentBag == nil
        and NUM_TOTAL_EQUIPPED_BAG_SLOTS
        and NUM_TOTAL_EQUIPPED_BAG_SLOTS > normalBagCount
    then
        reagentBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    end

    if reagentBag == nil
        and NUM_REAGENTBAG_SLOTS
        and NUM_REAGENTBAG_SLOTS > 0
    then
        reagentBag = normalBagCount + 1
    end

    return reagentBag
end

local function GetInventoryBags()
    local bags = {}
    local seen = {}

    AddUniqueBag(bags, seen, BACKPACK_CONTAINER or 0)
    for bagID = 1, (NUM_BAG_SLOTS or 4) do
        AddUniqueBag(bags, seen, bagID)
    end
    AddUniqueBag(bags, seen, GetReagentBagID())

    local keyring = KEYRING_CONTAINER

    if keyring == nil and Enum and Enum.BagIndex then
        keyring = Enum.BagIndex.Keyring
    end

    if keyring ~= nil then
        AddUniqueBag(bags, seen, keyring)
    end

    return bags
end

-- Reusable profession tools span weapon and trade-good classes.
-- Match the finished tools only, never raw rods or crafting materials.
local PROFESSION_TOOLS = {
    [2901] = true, -- Mining Pick
    [5956] = true, -- Blacksmith Hammer
    [7005] = true, -- Skinning Knife
    [6219] = true, -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [6218] = true, -- Runed Copper Rod
    [6339] = true, -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [271965] = true, -- Jewelcrafting Chisel (Forever)
}

local function IsProfessionTool(button)
    local id = button.KamiBagItemID
    if not UI:CanAccessValue(id) or type(id) ~= "number" then
        local link = button.itemLink
        if not UI:CanAccessValue(link) or type(link) ~= "string" then
            return false
        end
        id = tonumber(link:match("item:(%d+)"))
    end
    return PROFESSION_TOOLS[id] == true
end

-- Explicit IDs cover the AutoEquipment items and known permanent
-- profession enchants, independently of locale or item cache state.
local UTILITY_ITEMS = {
    [11122] = true, -- Carrot on a Stick
    [12846] = true, -- Argent Dawn Commission
    [13209] = true, -- Seal of the Dawn
    [19812] = true, -- Rune of the Dawn
    [23206] = true, -- Mark of the Champion (attack power)
    [23207] = true, -- Mark of the Champion (spell power)
    [276395] = true, -- Grimm's Packing Gloves
}
local UTILITY_ENCHANTS = {
    [464] = true, -- Mithril Spurs
    [930] = true, -- Riding Skill
    [844] = true, [906] = true, -- Mining
    [845] = true, [909] = true, -- Herbalism
    [846] = true, -- Fishing
    [865] = true, [8210] = true, -- Skinning / Advanced Skinning
    [8695] = true, -- Lotus Claw
}
local PROFESSION_NAMES = {
    "herbalism", "mining", "skinning", "fishing", "alchemy",
    "blacksmithing", "enchanting", "engineering", "leatherworking",
    "tailoring", "cooking", "first aid",
    "kräuterkunde", "bergbau", "kürschnerei", "angeln", "alchemie",
    "schmiedekunst", "verzauberkunst", "ingenieurskunst",
    "lederverarbeitung", "schneiderei", "kochkunst", "erste hilfe",
}
local utilityCache = {}

local function IsUtilityEffect(text)
    if not UI:CanAccessValue(text) or type(text) ~= "string" then
        return false
    end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:lower():gsub("^%s+", ""):gsub("%s+$", "")

    -- Only actual passive effects or standalone enchant bonus lines,
    -- never profession/reputation requirements, recipes or use effects.
    local effect = text:match("^equip:%s*(.+)")
        or text:match("^anlegen:%s*(.+)")
    if effect then
        if effect:find("scourgestones", 1, true)
            or effect:find("geißelsteine", 1, true)
            or effect:find("underwater breathing", 1, true)
            or effect:find("breathe underwater", 1, true)
            or effect:find("unter wasser atmen", 1, true)
            or effect:find("unterwasseratmung", 1, true)
            or effect:find("mount speed", 1, true)
            or effect:find("mounted movement speed", 1, true)
            or effect:find("reittempo", 1, true)
            or effect:find("reputation gains", 1, true)
            or effect:find("reputation gained", 1, true)
            or effect:find("increases reputation", 1, true)
            or effect:find("rufgewinn", 1, true)
            or effect:find("erhöht den ruf", 1, true) then
            return true
        end
    end

    local bonus = effect or text
    for _, profession in ipairs(PROFESSION_NAMES) do
        if bonus:match("^" .. profession .. "%s*%+%s*%d+")
            or bonus:match("^" .. profession .. "%s+skill%s*%+%s*%d+")
            or bonus:match("^%+%s*%d+%s+" .. profession .. "%f[%A]")
            or bonus:match("^increased " .. profession .. "%s*%+%s*%d+")
            or bonus:match("^increases " .. profession
                .. " skill by %d+")
            or bonus:match("^erhöht.-" .. profession .. ".-%d+")
            or bonus:match("^erhöhte[rns]?%s+" .. profession
                .. "%s*%+%s*%d+") then
            return true
        end
    end
    return false
end

local function IsUtilityGear(link)
    if not UI:CanAccessValue(link) or type(link) ~= "string" then
        return false
    end

    local itemID, enchantID = link:match("item:(%d+):(%-?%d+)")
    if not itemID then itemID = link:match("item:(%d+)") end
    itemID = tonumber(itemID)
    enchantID = tonumber(enchantID)
    if UTILITY_ITEMS[itemID] or UTILITY_ENCHANTS[enchantID] then
        return true
    end

    -- The complete hyperlink distinguishes different enchants.
    if utilityCache[link] ~= nil then return utilityCache[link] end
    if InCombatLockdown and InCombatLockdown() then return false end

    local instant = GetItemInfoInstant
        or (C_Item and C_Item.GetItemInfoInstant)
    if not instant then return false end
    local _, _, _, equipLoc, _, classID, subclassID =
        UI:SafeCall(instant, link)
    if not UI:CanAccessValue(equipLoc)
        or type(equipLoc) ~= "string" then return false end
    if equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP"
        or equipLoc == "INVTYPE_BAG" then
        utilityCache[link] = false
        return false
    end

    -- Fishing poles are utility equipment even without a skill bonus.
    if UI:CanAccessValue(classID) and UI:CanAccessValue(subclassID)
        and classID == 2 and subclassID == 20 then
        utilityCache[link] = true
        return true
    end

    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then
        return false
    end
    local data = UI:SafeCall(C_TooltipInfo.GetHyperlink, link)
    if not UI:CanAccessValue(data) or type(data) ~= "table"
        or not UI:CanAccessValue(data.lines)
        or type(data.lines) ~= "table" or #data.lines == 0 then
        return false
    end
    for _, line in ipairs(data.lines) do
        if UI:CanAccessValue(line) and type(line) == "table" then
            if IsUtilityEffect(line.leftText)
                or IsUtilityEffect(line.rightText) then
                utilityCache[link] = true
                return true
            end
        end
    end

    -- Do not cache a negative result while item data is still loading.
    local cached = C_Item and C_Item.IsItemDataCachedByID
    if cached and itemID then
        local ready = UI:SafeCall(cached, itemID)
        if UI:CanAccessValue(ready) and ready == true then
            utilityCache[link] = false
        end
    else
        utilityCache[link] = false
    end
    return false
end

-- Display order only; item classification has its own precedence.
local INVENTORY_SECTIONS = {
    { key = "consumables", title = "Consumables",
        setting = "consumablesExpanded" },
    { key = "gear", title = "Gear" },
    { key = "sets", title = "Equipment Sets" },
    { key = "quest", title = "Quest Items", setting = "questItemsExpanded",
        compact = true },
    { key = "cooking", title = "Cooking",
        setting = "cookingIngredientsExpanded", compact = true },
    { key = "utility", title = "Utility", setting = "ridingGearExpanded",
        compact = true },
    { key = "tools", title = "Tools", setting = "toolsExpanded",
        compact = true },
    { key = "recipes", title = "Recipes", setting = "recipesExpanded",
        compact = true },
    { key = "junk", title = "Junk", setting = "junkExpanded",
        compact = true },
}

-- Native item class/subclass is stable across item copies and locales.
local classCategoryCache = {}
local function GetClassCategory(item)
    if not UI:CanAccessValue(item)
        or (type(item) ~= "string" and type(item) ~= "number") then
        return nil
    end
    local id = type(item) == "number" and item
        or tonumber(item:match("item:(%d+)"))
    local cached = id and classCategoryCache[id]
    if cached ~= nil then return cached or nil end
    if InCombatLockdown and InCombatLockdown() then return nil end

    local instant = GetItemInfoInstant
        or (C_Item and C_Item.GetItemInfoInstant)
    if not instant then return nil end
    local _, _, _, equipLoc, _, classID, subclassID =
        UI:SafeCall(instant, item)
    if not UI:CanAccessValue(classID)
        or type(classID) ~= "number" then return nil end

    local category
    if classID == 0 then -- Consumable, all subclasses.
        -- Supply crates and undeciphered Mage scrolls stay outside
        -- Consumables.
        -- GetItemInfoInstant does not return the item name.
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local name = UI:SafeCall(getInfo, item)
        if not UI:CanAccessValue(name)
            or type(name) ~= "string" or name == "" then return nil end

        if not name:match("^Waylaid Crate")
            and not name:match("^Sealed .*Crate")
            and not name:match("^Scroll:")
        then
            category = "consumables"
        end
    elseif classID == 2 or classID == 4 then -- Weapons / Armor.
        if not UI:CanAccessValue(equipLoc)
            or type(equipLoc) ~= "string" then return nil end
        if equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP" then
            category = "gear"
        end
    elseif classID == 9 then -- Recipe, all professions/subclasses.
        category = "recipes"
    elseif classID == 7 then -- Trade Goods
        if not UI:CanAccessValue(subclassID)
            or type(subclassID) ~= "number" then return nil end
        if subclassID == 8 then -- Cooking / Meat
            category = "cooking"
        end
    end
    if id then classCategoryCache[id] = category or false end
    return category
end

local function GetItemCategory(button)
    local link = button.itemLink
    if IsUtilityGear(link) then return "utility" end
    if IsProfessionTool(button) then return "tools" end
    if button.KamiQuestItem then return "quest" end
    local category = GetClassCategory(link or button.KamiBagItemID)
    if category and category ~= "gear" then return category end
    if button.KamiBagQuality == 0 then return "junk" end
    return category
end

local function UpdateItemButton(button, bagID, slotID, borderColor, visualOnly)
    local search = Module.frame
        and Module.frame.search
        and Module.frame.search:GetText()
        or ""

    if not visualOnly
        and not Components:BindContainerSlot(button, bagID, slotID)
    then
        return
    end

    local info = Components:RefreshContainerSlot(button, bagID, slotID, {
        borderColor = borderColor or GetBagFamilyColor(bagID),
        search = search,
    })
    -- RefreshContainerSlot returns readable info or nil. Preserve the
    -- native identity and avoid treating missing quality as poor quality.
    button.KamiBagItemID = info and info.itemID or nil
    button.KamiBagQuality = info and info.quality or nil
end

-- A rebuild is needed only when the grid's set of slots or equipped bag
-- containers changes. Item movement, counts and cooldowns leave this intact.
local function GetInventoryStructureKey()
    local sections = {}
    local hiddenBags = GetDatabase().hiddenBags
    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    for _, bagID in ipairs(GetInventoryBags()) do
        local hidden = hiddenBags[bagID] == true
        local slotCount = UI:GetContainerNumSlots(bagID)
        local inventoryID = UI:GetBagInventoryID(bagID)
        local equippedID = inventoryID and GetInventoryItemID
            and UI:SafeCall(GetInventoryItemID, "player", inventoryID)
            or 0
        if not UI:CanAccessValue(equippedID) then
            equippedID = 0
        end

        sections[#sections + 1] = table.concat({
            tostring(bagID),
            hidden and "hidden" or "visible",
            tostring(slotCount),
            tostring(equippedID or 0),
        }, ":")

        -- Unlike normal bags, the keyring grid intentionally hides unused
        -- slots. A key appearing/disappearing changes its actual grid size.
        if bagID == keyring and not hidden then
            local occupied = {}
            for slotID = 1, slotCount do
                local info = UI:SafeCall(
                    UI.GetContainerItemInfo, UI, bagID, slotID
                )
                if info and UI:CanAccessValue(info) then
                    occupied[#occupied + 1] = tostring(slotID)
                end
            end
            sections[#sections + 1] = table.concat(occupied, ",")
        end
    end

    return table.concat(sections, "|")
end

local function UpdateCachedItemButton(button, slot, bag)
    button.bagID = bag.bagID
    button.KamiBagItemID = slot and slot.itemID or nil
    button.KamiBagQuality = slot and slot.quality or nil

    local borderColor = Palette:GetBagFamilyColor(
        bag.family,
        bag.isKeyring
    )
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
        icon = slot and slot.icon or nil,
        count = slot and slot.count or 0,
        quality = slot and slot.quality or nil,
        questItemID = slot and slot.itemID,
        isQuestItem = slot and slot.isQuestItem,
        questID = slot and slot.questID,
        questActive = slot and slot.questActive,
        borderColor = borderColor,
        alpha = alpha,
    })
end

local function GetBagButtonTexture(bagID)
    if bagID == (BACKPACK_CONTAINER or 0) then
        return "Interface\\Buttons\\Button-Backpack-Up"
    end

    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    if bagID == keyring then
        return "Interface\\ContainerFrame\\KeyRing-Bag-Icon"
    end

    local inventoryID = UI:GetBagInventoryID(bagID)

    if inventoryID then
        return GetInventoryItemTexture("player", inventoryID)
    end
end

local function GetBagName(bagID)
    if bagID == (BACKPACK_CONTAINER or 0) then
        return BACKPACK_TOOLTIP or "Backpack"
    end

    local reagentBag = Enum
        and Enum.BagIndex
        and Enum.BagIndex.ReagentBag

    if reagentBag and bagID == reagentBag then
        return REAGENT_BAG or "Reagent Bag"
    end

    if C_Container and C_Container.GetBagName then
        local name = C_Container.GetBagName(bagID)

        if name then
            return name
        end
    end

    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    if bagID == keyring then
        return KEYRING or "Keyring"
    end

    return "Bag " .. tostring(bagID)
end

local bagContextMenu

local function IsCursorInside(frame)
    if not frame or not frame:IsShown() then
        return false
    end

    local cursorX, cursorY = GetCursorPosition()

    return IsPointInsideFrame(frame, cursorX, cursorY)
end

local function HideBagContextMenu()
    if bagContextMenu then
        bagContextMenu:Hide()
    end
end

local function IsBackpack(bagID)
    return bagID == (BACKPACK_CONTAINER or 0)
end

local function IsReagentBag(bagID)
    local reagentBag = GetReagentBagID()
    return reagentBag ~= nil and bagID == reagentBag
end

local function IsProfessionBag(bagID)
    if IsBackpack(bagID) or IsReagentBag(bagID) then
        return false
    end

    if not IsInventoryItemProfessionBag then
        return false
    end

    local inventoryID = UI:GetBagInventoryID(bagID)

    return inventoryID ~= nil
        and IsInventoryItemProfessionBag("player", inventoryID)
end

local function CanAssignBagFilters(bagID)
    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    return bagID ~= keyring
        and not IsBackpack(bagID)
        and not IsReagentBag(bagID)
        and not IsProfessionBag(bagID)
end

local function GetBagSlotFlag(bagID, flag)
    if not flag
        or not C_Container
        or not C_Container.GetBagSlotFlag
    then
        return false
    end

    return C_Container.GetBagSlotFlag(bagID, flag) == true
end

local function SetBagSlotFlag(
    bagID,
    flag,
    value,
    syncFilterCache
)
    if not flag
        or not C_Container
        or not C_Container.SetBagSlotFlag
    then
        return
    end

    value = value == true

    C_Container.SetBagSlotFlag(bagID, flag, value)

    if syncFilterCache
        and ContainerFrameSettingsManager
        and ContainerFrameSettingsManager.SetFilterFlag
    then
        ContainerFrameSettingsManager:SetFilterFlag(
            bagID,
            flag,
            value
        )
    end
end

local function GetCleanupIgnored(bagID)
    if IsBackpack(bagID)
        and C_Container
        and C_Container.GetBackpackAutosortDisabled
    then
        return C_Container.GetBackpackAutosortDisabled() == true
    end

    local flag = Enum
        and Enum.BagSlotFlags
        and Enum.BagSlotFlags.DisableAutoSort

    return GetBagSlotFlag(bagID, flag)
end

local function SetCleanupIgnored(bagID, value)
    if IsBackpack(bagID)
        and C_Container
        and C_Container.SetBackpackAutosortDisabled
    then
        C_Container.SetBackpackAutosortDisabled(value == true)
        return
    end

    local flag = Enum
        and Enum.BagSlotFlags
        and Enum.BagSlotFlags.DisableAutoSort

    SetBagSlotFlag(bagID, flag, value)
end

local function GetJunkSellIgnored(bagID)
    if IsBackpack(bagID)
        and C_Container
        and C_Container.GetBackpackSellJunkDisabled
    then
        return C_Container.GetBackpackSellJunkDisabled() == true
    end

    local flag = Enum
        and Enum.BagSlotFlags
        and Enum.BagSlotFlags.ExcludeJunkSell

    return GetBagSlotFlag(bagID, flag)
end

local function SetJunkSellIgnored(bagID, value)
    if IsBackpack(bagID)
        and C_Container
        and C_Container.SetBackpackSellJunkDisabled
    then
        C_Container.SetBackpackSellJunkDisabled(value == true)
        return
    end

    local flag = Enum
        and Enum.BagSlotFlags
        and Enum.BagSlotFlags.ExcludeJunkSell

    SetBagSlotFlag(bagID, flag, value)
end

local function GetBagFilterEntries(bagID)
    local entries = {}
    local flags = Enum and Enum.BagSlotFlags

    if CanAssignBagFilters(bagID) and flags then
        entries[#entries + 1] = {
            kind = "title",
            text = BAG_FILTER_ASSIGN_TO or "Assign to Bag",
        }

        local filters = {
            {
                BAG_FILTER_EQUIPMENT or "Equipment",
                flags.ClassEquipment,
            },
            {
                BAG_FILTER_CONSUMABLES or "Consumables",
                flags.ClassConsumables,
            },
            {
                BAG_FILTER_PROFESSION_GOODS or "Profession Goods",
                flags.ClassProfessionGoods,
            },
            {
                BAG_FILTER_JUNK or "Junk",
                flags.ClassJunk,
            },
            {
                BAG_FILTER_QUEST_ITEMS or "Quest Items",
                flags.ClassQuestItems,
            },
            {
                BAG_FILTER_REAGENTS or "Reagents",
                flags.ClassReagents,
            },
        }

        for _, filter in ipairs(filters) do
            local label = filter[1]
            local flag = filter[2]

            if flag then
                entries[#entries + 1] = {
                    kind = "check",
                    text = label,
                    checked = function()
                        return GetBagSlotFlag(bagID, flag)
                    end,
                    onClick = function()
                        SetBagSlotFlag(
                            bagID,
                            flag,
                            not GetBagSlotFlag(bagID, flag),
                            true
                        )
                    end,
                }
            end
        end
    end

    entries[#entries + 1] = {
        kind = "title",
        text = BAG_FILTER_IGNORE or "Ignore this bag",
    }
    entries[#entries + 1] = {
        kind = "check",
        text = BAG_FILTER_CLEANUP or "Cleanup",
        checked = function()
            return GetCleanupIgnored(bagID)
        end,
        onClick = function()
            SetCleanupIgnored(
                bagID,
                not GetCleanupIgnored(bagID)
            )
        end,
    }
    entries[#entries + 1] = {
        kind = "check",
        text = SELL_ALL_JUNK_ITEMS_EXCLUDE_FLAG or "Sell Junk",
        checked = function()
            return GetJunkSellIgnored(bagID)
        end,
        onClick = function()
            SetJunkSellIgnored(
                bagID,
                not GetJunkSellIgnored(bagID)
            )
        end,
    }

    return entries
end

local function AcquireBagContextRow(menu, index)
    local row = Components:AcquirePopupMenuButton(
        menu,
        index,
        menu.KamiPopupOptions
    )

    if not row.KamiBagContextCheck then
        local check = CreateFrame(
            "Frame",
            nil,
            row,
            "BackdropTemplate"
        )
        check:SetSize(10, 10)
        check:SetPoint("LEFT", row, "LEFT", 2, 0)
        Styles:ApplyBackdrop(
            check,
            { 0, 0, 0, 0.55 },
            Palette.emptyBorder
        )

        local fill = check:CreateTexture(nil, "ARTWORK")
        fill:SetSize(6, 6)
        fill:SetPoint("CENTER")
        Styles:SetColor(fill, Palette.highlight)
        check.fill = fill

        row.KamiBagContextCheck = check
    end

    return row
end

local function BuildBagContextMenu(menu, bagID)
    local entries = GetBagFilterEntries(bagID)
    local options = menu.KamiPopupOptions or {}

    for index, entry in ipairs(entries) do
        local rowEntry = entry
        local row = AcquireBagContextRow(menu, index)
        local check = row.KamiBagContextCheck

        row.text:ClearAllPoints()
        row.text:SetPoint(
            "LEFT",
            row,
            "LEFT",
            rowEntry.kind == "check" and 16 or 3,
            0
        )
        row.text:SetPoint("RIGHT", row, "RIGHT", -3, 0)
        row.text:SetText(rowEntry.text or "")

        row:SetScript("OnClick", nil)

        if rowEntry.kind == "title" then
            check:Hide()
            row:SetEnabled(false)
            row:SetAlpha(1)
            Styles:SetTextColor(row.text, Palette.gold)
        else
            check:Show()
            check.fill:SetShown(
                rowEntry.checked
                    and rowEntry.checked()
                    or false
            )
            row:SetEnabled(true)
            row:SetAlpha(1)
            Styles:SetTextColor(row.text, Palette.text)
            row:SetScript("OnClick", function()
                if rowEntry.onClick then
                    rowEntry.onClick()
                end

                menu:Hide()
            end)
        end

        row:Show()
    end

    Components:FinishPopupMenu(
        menu,
        #entries,
        options
    )
end

local function EnsureBagContextMenu(parent)
    if bagContextMenu then
        return bagContextMenu
    end

    local menu = Components:CreatePopupMenu(
        parent,
        parent,
        {
            width = 164,
            rowHeight = 18,
            inset = 4,
            textInset = 3,
            fontSize = 9,
            frameStrata = "DIALOG",
        }
    )

    menu:SetScript("OnEvent", function(self, event)
        if event ~= "GLOBAL_MOUSE_DOWN" then
            return
        end

        if IsCursorInside(self)
            or IsCursorInside(self.anchor)
        then
            return
        end

        self:Hide()
    end)

    menu:HookScript("OnShow", function(self)
        if self.RegisterEvent then
            pcall(
                self.RegisterEvent,
                self,
                "GLOBAL_MOUSE_DOWN"
            )
        end
    end)

    menu:HookScript("OnHide", function(self)
        if self.UnregisterEvent then
            pcall(
                self.UnregisterEvent,
                self,
                "GLOBAL_MOUSE_DOWN"
            )
        end

        self.anchor = nil
    end)

    bagContextMenu = menu

    return menu
end

local function ShowBagContextMenu(button)
    if not button or button.isCached then
        return
    end

    local menu = EnsureBagContextMenu(Module.frame)

    if menu:IsShown() and menu.anchor == button then
        menu:Hide()
        return
    end

    menu:Hide()
    menu.anchor = button
    menu:ClearAllPoints()
    menu:SetPoint(
        "TOPLEFT",
        button,
        "BOTTOMLEFT",
        0,
        -2
    )

    BuildBagContextMenu(menu, button.bagID)
    menu:Show()
end

local function SaveCurrentCharacter()
    local db = GetDatabase()
    local key = UI:GetCurrentCharacterKey()
    local characters = UI:GetCharactersModule()

    if characters and characters.UpdateCurrentCharacter then
        characters:UpdateCurrentCharacter()
    end

    local existing = db.characters[key] or {}
    local character = {
        items = {},
        bags = {},
        equippedBags = {},
        updated = time and time() or 0,
        bank = existing.bank,
        bankItems = existing.bankItems,
    }

    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    for _, bagID in ipairs(GetInventoryBags()) do
        local _, family = UI:GetContainerNumFreeSlots(bagID)
        local slotCount = UI:GetContainerNumSlots(bagID)
        local bag = {
            bagID = bagID,
            name = GetBagName(bagID),
            icon = GetBagButtonTexture(bagID),
            family = family or 0,
            isKeyring = bagID == keyring,
            slotCount = slotCount,
            slots = {},
        }

        for slotID = 1, slotCount do
            local info = UI:GetContainerItemInfo(bagID, slotID)

            if info then
                local questInfo

                if C_Container
                    and C_Container.GetContainerItemQuestInfo
                then
                    questInfo = UI:SafeCall(
                        C_Container.GetContainerItemQuestInfo,
                        bagID,
                        slotID
                    )
                end

                local itemID = info.itemID
                local itemName

                if info.hyperlink and GetItemInfo then
                    itemName = GetItemInfo(info.hyperlink)
                end

                bag.slots[slotID] = {
                    itemID = itemID,
                    link = info.hyperlink,
                    icon = info.iconFileID,
                    count = info.stackCount or 1,
                    quality = info.quality,
                    isBound = UI:GetContainerItemBound(info),
                    isQuestItem = questInfo and questInfo.isQuestItem,
                    questID = questInfo and questInfo.questID,
                    questActive = questInfo and questInfo.isActive,
                    name = itemName,
                }

                if itemID then
                    character.items[itemID] =
                        (character.items[itemID] or 0) + (info.stackCount or 1)
                end
            end
        end

        character.bags[#character.bags + 1] = bag
    end

    -- Worn bags are separate inventory items; they do not appear in their
    -- own container slots. Save them for account-wide searches without
    -- counting the contents of the bags twice.
    for _, bag in ipairs(character.bags) do
        if bag.bagID ~= (BACKPACK_CONTAINER or 0)
            and not bag.isKeyring
        then
            local inventoryID = UI:GetBagInventoryID(bag.bagID)
            local link = inventoryID
                and GetInventoryItemLink
                and GetInventoryItemLink("player", inventoryID)
            if link then
                local itemID = tonumber(string.match(link, "item:(%d+)"))
                local name, quality
                if GetItemInfo then
                    name, _, quality = GetItemInfo(link)
                end
                if quality == nil and GetInventoryItemQuality then
                    quality = GetInventoryItemQuality("player", inventoryID)
                end
                local icon = GetInventoryItemTexture
                    and GetInventoryItemTexture("player", inventoryID)
                character.equippedBags[#character.equippedBags + 1] = {
                    itemID = itemID,
                    link = link,
                    name = name,
                    icon = icon,
                    quality = quality,
                    isBound = UI:GetEquipmentItemBound(inventoryID),
                    count = 1,
                    bagID = bag.bagID,
                }
            end
        end
    end

    db.characters[key] = character

    return key, character
end

function Module:SaveCurrentCharacter()
    -- Persist the latest snapshot once combat ends, without blocking the
    -- visible bag-slot refresh.
    return UI:RunOutOfCombat("bags.snapshot", SaveCurrentCharacter)
end

local function GetViewedCharacter()
    return UI:GetViewedCharacterData(
        Module.viewCharacterKey,
        GetDatabase().characters
    )
end

local function GetSortedCharacters()
    return UI:GetSortedCharacterData(GetDatabase().characters)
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

local function CreateBagBarButton(parent)
    local button = Components:CreateItemSlot(parent, {
        size = 32,
        metallic = true,
        frameColor = FRAME_TINT,
        count = true,
        countFontSize = 9,
        rarityGlow = false,
    })

    button:RegisterForClicks(
        "LeftButtonUp",
        "RightButtonUp"
    )
    button:RegisterForDrag("LeftButton")

    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            ShowBagContextMenu(self)
            return
        end

        HideBagContextMenu()

        if self.isCached then
            local db = GetDatabase()
            db.hiddenBags[self.bagID] = not db.hiddenBags[self.bagID]
            Module:Rebuild()
            return
        end

        local inventoryID = UI:GetBagInventoryID(self.bagID)

        if CursorHasItem and CursorHasItem() and inventoryID then
            if not InCombatLockdown or not InCombatLockdown() then
                PickupInventoryItem(inventoryID)
            end

            return
        end

        local db = GetDatabase()
        db.hiddenBags[self.bagID] = not db.hiddenBags[self.bagID]

        Module:Rebuild()
    end)

    button:SetScript("OnReceiveDrag", function(self)
        if self.isCached then
            return
        end

        local inventoryID = UI:GetBagInventoryID(self.bagID)

        if inventoryID
            and (not InCombatLockdown or not InCombatLockdown())
        then
            PickupInventoryItem(inventoryID)
        end
    end)

    button:SetScript("OnDragStart", function(self)
        if self.isCached then
            return
        end

        local inventoryID = UI:GetBagInventoryID(self.bagID)

        if inventoryID
            and (not InCombatLockdown or not InCombatLockdown())
        then
            PickupInventoryItem(inventoryID)
        end
    end)

    button:SetScript("OnEnter", function(self)
        Module:SetBagSlotHighlight(self.bagID, true)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")

        if self.isCached then
            GameTooltip:SetText(self.cachedName or ("Bag " .. tostring(self.bagID)))
            GameTooltip:AddLine("Click: show/hide bag", 0.75, 0.75, 0.75)
            GameTooltip:Show()
            return
        end

        local inventoryID = UI:GetBagInventoryID(self.bagID)

        if inventoryID and GameTooltip:SetInventoryItem("player", inventoryID) then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: show/hide bag", 0.75, 0.75, 0.75)
            GameTooltip:AddLine("Right-click: bag settings", 0.75, 0.75, 0.75)
            GameTooltip:AddLine("Drag: equip/swap bag", 0.75, 0.75, 0.75)
            GameTooltip:Show()
            return
        end

        GameTooltip:SetText(GetBagName(self.bagID))
        GameTooltip:AddLine("Click: show/hide bag", 0.75, 0.75, 0.75)
        GameTooltip:AddLine("Right-click: bag settings", 0.75, 0.75, 0.75)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        Module:SetBagSlotHighlight(self.bagID, false)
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
    local bags = {}

    if isCurrent then
        for _, bagID in ipairs(GetInventoryBags()) do
            bags[#bags + 1] = {
                bagID = bagID,
                icon = GetBagButtonTexture(bagID),
                name = GetBagName(bagID),
                free = UI:CountContainerFreeSlots(bagID),
                isKeyring = bagID == (
                    KEYRING_CONTAINER
                    or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)
                ),
                isCached = false,
            }
        end
    elseif character then
        for _, bag in ipairs(character.bags or {}) do
            local used = 0

            for slotID = 1, bag.slotCount or 0 do
                local slot = bag.slots and bag.slots[slotID]

                if slot then
                    used = used + 1
                end
            end

            bags[#bags + 1] = {
                bagID = bag.bagID,
                icon = bag.icon,
                name = bag.name,
                free = math.max(0, (bag.slotCount or 0) - used),
                isKeyring = bag.isKeyring,
                isCached = true,
            }
        end
    end

    for index, bag in ipairs(bags) do
        local button = frame.bagBarButtons[index]

        if not button then
            button = CreateBagBarButton(frame.bagBar)
            frame.bagBarButtons[index] = button
        end

        button.bagID = bag.bagID
        button.isCached = bag.isCached
        button.cachedName = bag.name
        button.icon:SetTexture(bag.icon)

        if bag.isKeyring then
            button.icon:SetTexCoord(0, 0.9, 0.1, 1)
        else
            button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end

        button.count:SetText(bag.free)

        local hidden = GetDatabase().hiddenBags[bag.bagID] == true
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

    for index = #bags + 1, #frame.bagBarButtons do
        frame.bagBarButtons[index]:Hide()
    end
end

function Module:UpdateMoney()
    if not self.frame or not self.frame.money then
        return
    end

    local key, character, isCurrent = GetViewedCharacter()
    local profile = UI:GetCharacterProfile(key, character)
    local money = isCurrent and GetMoney()
        or profile.money
        or 0

    self.frame.money:SetText(UI:FormatMoney(money))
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

    self.frame.title:SetText(name .. "'s Inventory")
    self.frame.header:SetCached(not isCurrent)
end

function Module:SetViewedCharacter(key)
    local currentKey = UI:GetCurrentCharacterKey()

    self.viewCharacterKey = key == currentKey and nil or key

    if self.frame and self.frame.characterMenu then
        self.frame.characterMenu:Hide()
    end

    self:Rebuild()
end

function Module:UpdateBagBarVisibility()
    local frame = self.frame

    if not frame then
        return
    end

    local expanded = GetDatabase().bagBarExpanded

    frame.bagBar:SetShown(expanded)
    Components:StyleExpandButton(frame.bagBarToggle, expanded, true)

    self:Layout()
end

-- Equipment set locations distinguish individual copies of identical gear.
-- Never infer live membership from a base item ID alone.
local function GetEquipmentSetMembers(frame)
    local members = {}
    local api = C_EquipmentSet
    if not frame.liveInventory or not api
        or not api.GetEquipmentSetIDs or not api.GetEquipmentSetInfo
        or not api.GetItemLocations or not EquipmentManager_GetLocationData
    then
        return members, ""
    end

    local visible = {}
    for _, button in ipairs(frame.itemButtons) do
        if UI:CanAccessValue(button.itemLink) and button.itemLink then
            local bagID = button.KamiBagID
            visible[bagID] = visible[bagID] or {}
            visible[bagID][button.KamiSlotID] = button
        end
    end

    local ids = UI:SafeCall(api.GetEquipmentSetIDs)
    if not UI:CanAccessValue(ids) or type(ids) ~= "table" then
        return members, ""
    end

    for _, id in ipairs(ids) do
        if UI:CanAccessValue(id) and type(id) == "number" then
            local _, _, _, _, numItems =
                UI:SafeCall(api.GetEquipmentSetInfo, id)
            if UI:CanAccessValue(numItems)
                and type(numItems) == "number" and numItems > 0 then
                local locations = UI:SafeCall(api.GetItemLocations, id)
                if UI:CanAccessValue(locations)
                    and type(locations) == "table" then
                    for slot = 1, (INVSLOT_LAST_EQUIPPED or 19) do
                        local location = locations[slot]
                        if UI:CanAccessValue(location)
                            and type(location) == "number"
                            and location > 0 then
                            local data = UI:SafeCall(
                                EquipmentManager_GetLocationData, location
                            )
                            if data and data.isPlayer and data.isBags
                                and not data.isBank then
                                local bag = visible[data.bag]
                                local button = bag and bag[data.slot]
                                if button then members[button] = true end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Stable physical slot order; sharing a slot across sets never
    -- creates a second button or triggers an unnecessary relayout.
    local signature = {}
    for _, button in ipairs(frame.itemButtons) do
        if members[button] then
            signature[#signature + 1] = button.KamiBagID
                .. ":" .. button.KamiSlotID
        end
    end
    return members, table.concat(signature, "|")
end

local function LayoutInventorySection(frame, header, buttons, expanded,
    title, gridWidth, gridHeight, gridOptions, x)
    local content = header.content
    header:SetShown(#buttons > 0)
    content:SetShown(#buttons > 0 and expanded)
    if #buttons == 0 then return gridHeight end

    local gap = Layout.SECTION_GAP
    header:SetExpanded(expanded)
    header:SetSectionText(title .. " (" .. #buttons .. ")")
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", frame.content, "TOPLEFT",
        x or 0, -(gridHeight + gap))
    header:SetWidth(gridWidth)
    gridHeight = gridHeight + gap + header:GetHeight()

    if expanded then
        content:ClearAllPoints()
        local itemGap = Layout.SECTION_ITEM_GAP
        content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -itemGap)
        local _, height = Components:LayoutItemGrid(
            buttons, content, gridOptions
        )
        content:SetSize(gridWidth, height)
        gridHeight = gridHeight + itemGap + height
    end
    return gridHeight
end

-- Reserve at least two slots for a compact section, including when
-- collapsed. Measure the actual header so its counter never gets clipped.
local function GetCompactColumns(header, title, count, expanded)
    local step = Layout.SLOT_SIZE + Layout.SLOT_SPACING
    -- The icon reserves a fixed width in either state.
    header:SetWidth(Layout.COLUMNS * step - Layout.SLOT_SPACING)
    header:SetSectionText(title .. " (" .. count .. ")")
    header:SetExpanded(expanded)
    local label = header.label
    local textWidth = label.GetUnboundedStringWidth
        and label:GetUnboundedStringWidth() or label:GetStringWidth()
    local headerWidth = textWidth + header.KamiHeaderExtraWidth
    local textColumns = math.ceil((headerWidth + Layout.SLOT_SPACING) / step)
    return math.min(Layout.COLUMNS, math.max(
        Layout.COMPACT_MIN_COLUMNS, textColumns, expanded and count or 0
    ))
end

function Module:Layout()
    local frame = self.frame

    if not frame then
        return
    end

    -- Native container buttons must not move or hide during combat.
    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("bags.layout", function()
            Module:Layout()
        end)
        return
    end
    UI:CancelOutOfCombat("bags.layout")

    local members, signature = GetEquipmentSetMembers(frame)
    frame.equipmentSetSignature = signature

    local grids = { normal = {}, reagent = {}, keyring = {} }
    local groups = {}
    local expanded = {}
    local db = GetDatabase()
    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)
    for _, section in ipairs(INVENTORY_SECTIONS) do
        groups[section.key] = {}
        expanded[section.key] = not section.setting or db[section.setting]
    end
    for _, button in ipairs(frame.activeButtons or frame.itemButtons) do
        local category = GetItemCategory(button)
        button.KamiItemCategory = category
        if category ~= "utility" and members[button] then
            category = "sets"
        end
        if category then
            local group = groups[category]
            group[#group + 1] = button
            button:SetShown(expanded[category])
        else
            local bag = button.KamiCachedBag
            local bagID = frame.liveInventory and button.KamiBagID
                or (bag and bag.bagID)
            local grid = grids.normal
            if (not frame.liveInventory and bag and bag.isKeyring)
                or (keyring ~= nil and bagID == keyring) then
                grid = grids.keyring
            elseif IsReagentBag(bagID) then
                grid = grids.reagent
            end
            grid[#grid + 1] = button
            button:Show()
        end
    end
    local bagBarOffset = GetDatabase().bagBarExpanded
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

    local gridOptions = {
        columns = Layout.COLUMNS,
        slotSize = Layout.SLOT_SIZE,
        spacing = Layout.SLOT_SPACING,
    }
    local gridWidth = Layout.COLUMNS * Layout.SLOT_SIZE
        + (Layout.COLUMNS - 1) * Layout.SLOT_SPACING
    local gridHeight = 0

    local function LayoutSection(section)
        gridHeight = LayoutInventorySection(
            frame, frame.inventorySections[section.key],
            groups[section.key], expanded[section.key], section.title,
            gridWidth, gridHeight, gridOptions
        )
    end

    -- Consumables precede the ordinary grid. Separate the remaining
    -- reagent and keyring slots at row boundaries, without reparenting.
    LayoutSection(INVENTORY_SECTIONS[1])
    local afterConsumables = gridHeight > 0
    for _, key in ipairs({ "normal", "reagent", "keyring" }) do
        local buttons = grids[key]
        local anchor = frame.inventoryGrids[key]
        anchor:SetShown(#buttons > 0)
        if #buttons > 0 then
            local gap = gridHeight > 0 and Layout.SECTION_GAP or 0
            if afterConsumables or (key == "reagent" and gridHeight > 0) then
                gap = Styles.Metrics.windowContentGap
                afterConsumables = false
            end
            anchor:ClearAllPoints()
            anchor:SetPoint("TOPLEFT", frame.content, "TOPLEFT",
                0, -(gridHeight + gap))
            local _, height = Components:LayoutItemGrid(
                buttons, anchor, gridOptions
            )
            anchor:SetSize(gridWidth, height)
            gridHeight = gridHeight + gap + height
        end
    end

    -- Full-width equipment sections remain separate. Pack the remaining
    -- categories in order, advancing by the tallest section in each row.
    local usedColumns = 0
    local rowBottom = gridHeight
    local step = Layout.SLOT_SIZE + Layout.SLOT_SPACING
    for index = 2, #INVENTORY_SECTIONS do
        local section = INVENTORY_SECTIONS[index]
        local header = frame.inventorySections[section.key]
        local items = groups[section.key]
        if not section.compact then
            gridHeight = rowBottom
            usedColumns = 0
            LayoutSection(section)
            rowBottom = gridHeight
        elseif #items == 0 then
            header:Hide()
            header.content:Hide()
        else
            local isExpanded = expanded[section.key]
            local columns = GetCompactColumns(
                header, section.title, #items, isExpanded
            )
            if usedColumns + columns > Layout.COLUMNS then
                gridHeight = rowBottom
                usedColumns = 0
            end
            local width = columns * step - Layout.SLOT_SPACING
            local bottom = LayoutInventorySection(
                frame, header, items, isExpanded, section.title,
                width, gridHeight, {
                    columns = columns,
                    slotSize = Layout.SLOT_SIZE,
                    spacing = Layout.SLOT_SPACING,
                }, usedColumns * step
            )
            rowBottom = math.max(rowBottom, bottom)
            usedColumns = usedColumns + columns
        end
    end
    gridHeight = rowBottom

    Components:ResizeTopWindow(
        frame,
        gridWidth + Layout.FRAME_PADDING * 2,
        contentTop + gridHeight + Layout.FOOTER_HEIGHT + Layout.FRAME_PADDING,
        GetDatabase(),
        "position"
    )
    frame.content:SetSize(gridWidth, gridHeight)
end

function Module:Rebuild()
    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("bags.rebuild", function()
            Module:Rebuild()
        end)
        return
    end

    UI:CancelOutOfCombat("bags.rebuild")
    local frame = self.frame

    if not frame then
        return
    end

    self:SaveCurrentCharacter()

    for _, button in ipairs(frame.itemButtons) do
        button:Hide()
    end

    for _, button in ipairs(frame.cachedButtons or {}) do
        button:Hide()
    end

    local _, character, isCurrent = GetViewedCharacter()

    if not isCurrent and character then
        frame.liveInventory = false
        frame.inventoryStructureKey = nil
        local activeButtons = {}
        local index = 0

        for _, bag in ipairs(character.bags or {}) do
            if not GetDatabase().hiddenBags[bag.bagID] then
                local slotCount = bag.slotCount or 0

                if slotCount == 0 then
                    for slotID in pairs(bag.slots or {}) do
                        slotCount = math.max(slotCount, slotID)
                    end
                end

                for slotID = 1, slotCount do
                    local slot = bag.slots and bag.slots[slotID]
                    local showSlot = not bag.isKeyring or slot ~= nil

                    if showSlot then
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

                        button.KamiCachedSlot = slot
                        button.KamiCachedBag = bag
                        UpdateCachedItemButton(button, slot, bag)
                        button:Show()
                        activeButtons[#activeButtons + 1] = button
                    end
                end
            end
        end

        for i = index + 1, #frame.cachedButtons do
            frame.cachedButtons[i]:Hide()
        end

        frame.activeButtons = activeButtons

        if self.highlightedBagID then
            self:SetBagSlotHighlight(self.highlightedBagID, true)
        end

        frame.bagBarToggle:Show()
        frame.sort:Hide()
        self:UpdateBagBar()
        self:UpdateMoney()
        self:UpdateTitle()
        self:UpdateBagBarVisibility()

        return
    end

    frame.liveInventory = true
    frame.bagBarToggle:Show()
    frame.sort:Show()

    local activeButtons = {}
    local bags = GetInventoryBags()
    local keyring = KEYRING_CONTAINER
        or (Enum and Enum.BagIndex and Enum.BagIndex.Keyring)

    for _, bagID in ipairs(bags) do
        if not GetDatabase().hiddenBags[bagID] then
            local carrier = frame.bagCarriers[bagID]

            if not carrier then
                carrier = Components:CreateCarrier(frame.content, bagID)
                frame.bagCarriers[bagID] = carrier
            end

            carrier:SetID(bagID)

            -- Cache the actual button for each bag/slot, not its transient
            -- position in the combined grid. A changed keyring/hidden-bag
            -- layout must never create replacement ItemButton frames.
            local bySlot = frame.itemButtonsByBag[bagID]

            if not bySlot then
                bySlot = {}
                frame.itemButtonsByBag[bagID] = bySlot
            end

            local slotCount = UI:GetContainerNumSlots(bagID)
            local borderColor = GetBagFamilyColor(bagID)

            for slotID = 1, slotCount do
                local showSlot = bagID ~= keyring
                    or UI:GetContainerItemInfo(bagID, slotID) ~= nil

                if showSlot then
                    local button = bySlot[slotID]

                    if not button then
                        button = Components:CreateContainerItemButton(
                            carrier,
                            {
                                size = Layout.SLOT_SIZE,
                                metallic = true,
                                frameColor = FRAME_TINT,
                                bagFamilyTint = true,
                                onDragStart = function()
                                    itemDragFrame:Show()
                                end,
                            }
                        )
                        -- Intercept only plain right clicks for the
                        -- visible KamiUI auction browser. Preserve native
                        -- item actions, modified clicks and drag behavior.
                        local nativeClick = button:GetScript("OnClick")
                        button:SetScript("OnClick", function(slot, mouse, ...)
                            local auctions = UI:GetModule("Auctions")
                            if mouse == "RightButton" and auctions
                                and auctions.ahOpen and auctions.frame
                                and auctions.frame:IsShown()
                                and auctions.SearchClickedItem
                                and not IsModifiedClick()
                                and not InCombatLockdown()
                                and not GetCursorInfo()
                                and not SpellIsTargeting() then
                                local link = UI:SafeCall(
                                    C_Container.GetContainerItemLink,
                                    slot.KamiBoundBagID, slot.KamiBoundSlotID)
                                if auctions:SearchClickedItem(link) then
                                    return
                                end
                            end
                            if nativeClick then
                                nativeClick(slot, mouse, ...)
                            end
                        end)
                        bySlot[slotID] = button
                    end

                    button:Show()
                    UpdateItemButton(button, bagID, slotID, borderColor)
                    -- Slot identity is stable until a real structural rebuild.
                    -- These fields are ordinary Lua metadata for visual-only
                    -- refreshes and never replace the native secure binding.
                    button.KamiBagID = bagID
                    button.KamiSlotID = slotID
                    button.KamiBagBorderColor = borderColor
                    activeButtons[#activeButtons + 1] = button
                end
            end
        end
    end

    frame.itemButtons = activeButtons
    frame.activeButtons = activeButtons
    frame.inventoryStructureKey = GetInventoryStructureKey()

    if self.highlightedBagID then
        self:SetBagSlotHighlight(self.highlightedBagID, true)
    end

    self:UpdateBagBar()
    self:UpdateMoney()
    self:UpdateTitle()
    self:UpdateBagBarVisibility()
end

function Module:Refresh()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end

    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent then
        if frame.liveInventory then
            self:Rebuild()
            return true
        end

        -- Cached characters only need their search dimming refreshed;
        -- their nonsecure display buttons do not need reconstructing.
        local layoutChanged = false
        for _, button in ipairs(frame.activeButtons or {}) do
            UpdateCachedItemButton(
                button, button.KamiCachedSlot, button.KamiCachedBag
            )
            if button.KamiItemCategory ~= GetItemCategory(button) then
                layoutChanged = true
            end
        end
        if layoutChanged then self:Layout() end
        return
    elseif not frame.liveInventory then
        self:Rebuild()
        return true
    end

    if frame.inventoryStructureKey ~= GetInventoryStructureKey() then
        if not (InCombatLockdown and InCombatLockdown()) then
            self:Rebuild()
            return true
        end

        -- The grid is protected: only queue its structural update.
        UI:RunOutOfCombat("bags.rebuild", function()
            Module:Rebuild()
        end)
    end

    -- Relayout only if item category or equipment-set membership changes.
    local layoutChanged = false
    for _, button in ipairs(frame.itemButtons or {}) do
        UpdateItemButton(
            button,
            button.KamiBagID,
            button.KamiSlotID,
            button.KamiBagBorderColor,
            true
        )
        if button.KamiItemCategory ~= GetItemCategory(button) then
            layoutChanged = true
        end
    end
    if not (InCombatLockdown and InCombatLockdown()) then
        local _, signature = GetEquipmentSetMembers(frame)
        layoutChanged = layoutChanged
            or signature ~= frame.equipmentSetSignature
    else
        UI:RunOutOfCombat("bags.layout", function()
            if frame:IsShown() then Module:Refresh() end
        end)
    end
    if layoutChanged then self:Layout() end

    -- The bag bar is not a secure container and only its free counts need
    -- refreshing here. Its icons and positions change during Rebuild().
    for _, button in ipairs(frame.bagBarButtons or {}) do
        if not button.isCached and button.bagID ~= nil and button.count then
            -- Ask the container API for its free count instead of scanning
            -- every slot just to redraw the small bag-bar counter.
            local free = UI:SafeCall(
                UI.GetContainerNumFreeSlots, UI, button.bagID
            )
            if UI:CanAccessValue(free) and type(free) == "number" then
                button.count:SetText(free)
            end
        end
    end
end

function Module:Show()
    if not self.frame or self.frame:IsShown() then
        return
    end

    -- OnShow refreshes existing slots and rebuilds only if bag structure
    -- changed while the window was closed.
    self.frame:Show()

    if PlaySound then
        PlaySound(
            SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN or 862
        )
    end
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
    local db = GetDatabase()
    db.position = nil

    if self.frame then
        Components:ApplyTopWindowPosition(
            self.frame, GetDatabase(), "position", 280, 0
        )
        Components:SaveTopWindowPosition(self.frame, GetDatabase(), "position")
    end

    UI:Print("Bag position reset")
end

-- Delay the final rebuild until the latest sort-related inventory event
-- has settled. Generation tokens make stale timer callbacks harmless.
local function ScheduleSortFinish(delay)
    if not sortingBags then
        return
    end

    sortGeneration = sortGeneration + 1
    local generation = sortGeneration

    C_Timer.After(delay or SORT_SETTLE_SECONDS, function()
        if not sortingBags or sortGeneration ~= generation then
            return
        end

        sortingBags = false

        if Module.frame and Module.frame.sort then
            Module.frame.sort:Enable()
        end

        local rebuilt
        if Module.frame and Module.frame:IsShown() then
            rebuilt = Module:Refresh()
        end
        -- Sorting changes slot contents, not the grid topology.
        if not rebuilt then Module:SaveCurrentCharacter() end
    end)
end

-- BAG_UPDATE_COOLDOWN/ITEM_LOCK_CHANGED may fire dozens of times during
-- a sort or a single inventory transaction. Coalesce normal UI refreshes.
local function ScheduleEventRefresh(saveSnapshot)
    -- Cooldown/lock events need only a visual refresh. BAG_UPDATE_DELAYED
    -- (or a mail transaction) signals a genuine content change to persist.
    if saveSnapshot then pendingEventSnapshot = true end
    if pendingEventRefresh then return end

    pendingEventRefresh = true
    C_Timer.After(EVENT_REFRESH_SECONDS, function()
        pendingEventRefresh = false
        local shouldSave = pendingEventSnapshot
        pendingEventSnapshot = false

        if sortingBags or _G.KamiUIBankSortInProgress then
            return
        end

        local rebuilt
        if Module.frame and Module.frame:IsShown() then
            rebuilt = Module:Refresh()
        end
        -- The persistent account snapshot can be deferred during combat;
        -- it must not delay the visible inventory update. Rebuild() already
        -- saves it, so never scan the whole inventory a second time.
        if shouldSave and not rebuilt then
            Module:SaveCurrentCharacter()
        end
    end)
end

local function CreateFrameUI()
    local frame, header = Components:CreateWindow("KamiUIBagFrame", {
        metallic = true,
        backgroundColor = Palette.window.inventory,
        borderColor = Palette.windowBorder.inventory,
        onDragStop = function(target)
            Components:SaveTopWindowPosition(target, GetDatabase(), "position")
        end,
        header = {
            height = Layout.HEADER_HEIGHT,
            title = UI:GetCurrentCharacterName() .. "'s Inventory",
        },
    })

    local title = header.Title
    frame.title = title

    Components:AttachHeaderSearch(frame, header, {
        metallic = true,
        frameColor = FRAME_TINT,
        closeOnFocusLost = true,
        onTextChanged = function()
            Components:ClearNativeContainerSearch()
            Module:Refresh()
        end,
        onEscape = function()
            -- SetText("") may not trigger OnTextChanged if already empty.
            -- Reapply full opacity after the search field closes.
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
                backgroundColor = { 0.04, 0.02, 0.06, 0.95 },
                borderColor = Palette.windowBorder.inventory,
                fontSize = 9,
                heightPadding = 6,
                minHeight = 26,
                getEntries = GetSortedCharacters,
                getCharacter = function(entry)
                    return entry.profile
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
        db.bagBarExpanded = not db.bagBarExpanded
        Module:UpdateBagBarVisibility()
    end)
    frame.bagBarToggle = bagBarToggle

    local bagBar = CreateFrame("Frame", nil, frame)
    bagBar:SetHeight(32)
    bagBar:SetPoint("TOPLEFT", frame, "TOPLEFT", Layout.FRAME_PADDING, -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap)
    bagBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Layout.FRAME_PADDING, -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap)
    frame.bagBar = bagBar
    frame.bagBarButtons = {}

    local content = CreateFrame("Frame", nil, frame)
    frame.content = content
    frame.itemButtons = {}
    frame.itemButtonsByBag = {}
    frame.cachedButtons = {}
    frame.activeButtons = frame.itemButtons
    frame.bagCarriers = {}

    frame.inventoryGrids = {}
    for _, key in ipairs({ "normal", "reagent", "keyring" }) do
        local anchor = CreateFrame("Frame", nil, content)
        anchor:Hide()
        frame.inventoryGrids[key] = anchor
    end

    frame.inventorySections = {}
    for _, section in ipairs(INVENTORY_SECTIONS) do
        local setting = section.setting
        local header = Components:CreateSection(content, {
            text = section.title,
            height = Layout.SECTION_HEADER_HEIGHT,
            inset = Layout.SECTION_INSET,
            button = setting ~= nil,
            collapsible = setting ~= nil,
            expanded = not setting or GetDatabase()[setting],
        })
        header:Hide()
        if setting then
            header:SetScript("OnClick", function()
                if InCombatLockdown and InCombatLockdown() then return end
                local db = GetDatabase()
                db[setting] = not db[setting]
                Module:Layout()
            end)
        end
        header.content = CreateFrame("Frame", nil, content)
        header.content:Hide()
        frame.inventorySections[section.key] = header
    end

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
        if sortingBags then
            return
        end

        sortingBags = true
        sort:Disable()

        if C_Container and C_Container.SortBags then
            C_Container.SortBags()
        elseif SortBags then
            SortBags()
        end

        ScheduleSortFinish(1.0)
    end)
    frame.sort = sort

    local money = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    money:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT",
        -Layout.FRAME_PADDING, Layout.FRAME_PADDING + 4)
    money:SetTextColor(0.85, 0.85, 0.85)
    frame.money = money

    local moneyButton = CreateFrame("Button", nil, frame)
    moneyButton:SetPoint("TOPLEFT", money, "TOPLEFT", -4, 4)
    moneyButton:SetPoint("BOTTOMRIGHT", money, "BOTTOMRIGHT", 4, -4)
    frame.moneyButton = moneyButton

    moneyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Money")

        local total = 0

        for _, entry in ipairs(UI:GetSortedCharacterProfiles(GetDatabase().characters)) do
            local character = entry.character
            local amount = character.money or 0
            local color = Palette:GetClassColor(character.classFile)
            local r = color and color.r or 0.75
            local g = color and color.g or 0.75
            local b = color and color.b or 0.75

            total = total + amount

            GameTooltip:AddDoubleLine(
                character.name or "Unknown",
                UI:FormatMoney(amount),
                r,
                g,
                b,
                1,
                1,
                1
            )
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(
            "Total",
            UI:FormatMoney(total),
            1,
            0.82,
            0,
            1,
            1,
            1
        )
        GameTooltip:Show()
    end)

    moneyButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame:SetScript("OnShow", function()
        Module:Refresh()
    end)

    frame:SetScript("OnHide", function()
        HideBagContextMenu()
        Module.viewCharacterKey = nil
        GameTooltip:Hide()

        if PlaySound then
            PlaySound(
                SOUNDKIT and SOUNDKIT.IG_BACKPACK_CLOSE or 863
            )
        end
    end)

    Components:RegisterEscapeClose(frame)

    Components:ApplyTopWindowPosition(
        frame, GetDatabase(), "position", 280, 0
    )

    return frame
end

local function InstallBagHooks()
    if Module.hooksInstalled then
        return
    end

    Module.hooksInstalled = true

    -- Do not replace Blizzard's global bag functions. BankFrame:OnShow()
    -- calls OpenAllBags() before Forever's protected PurchaseFirstSlot()
    -- path, so replacing OpenAllBags/CloseAllBags taints that execution
    -- and blocks C_Bank.PurchaseBankTab().
    Module.blizzardBagParent = UI:GetHiddenFrameSink()

    UI:KeepFrameHidden(ContainerFrameCombinedBags)

    local containerCount = NUM_CONTAINER_FRAMES or 20

    for index = 1, containerCount do
        UI:KeepFrameHidden(_G["ContainerFrame" .. index])
    end

    local function HookBagButton(button)
        if not button
            or not button.HookScript
            or button.KamiUIBagsHooked
        then
            return
        end

        button.KamiUIBagsHooked = true
        button:HookScript("OnClick", function()
            Module:Toggle()
        end)
    end

    HookBagButton(MainMenuBarBackpackButton)

    for index = 0, 4 do
        HookBagButton(_G["CharacterBag" .. index .. "Slot"])
    end

    HookBagButton(_G.CharacterReagentBag0Slot)
end

UI:RegisterCommand(
    "bags",
    "reset",
    function()
        Module:ResetPosition()
    end,
    "Reset bag position"
)

UI:RegisterCommand(
    "bags",
    "dbreset",
    function()
        local db = GetDatabase()

        db.characters = {}
        Module.viewCharacterKey = nil

        SaveCurrentCharacter()

        if Module.frame then
            Module:Rebuild()
        end

        UI:Print("Bag database reset")
    end,
    "Reset cached character inventories"
)

local function AddCharacterCountsToTooltip(tooltip, data)
    if not tooltip then
        return
    end

    -- Keep the item level immediately above KamiUI's alt inventory table.
    -- The Tooltips module also has its own independent item post-hook;
    -- its existing-line check prevents duplicate item level labels.
    local tooltips = UI.GetModule and UI:GetModule("Tooltips")
    if tooltips and tooltips.AppendItemLevel then
        tooltips:AppendItemLevel(tooltip, data)
    end

    local itemID = data and data.id

    if not itemID and type(tooltip.GetItem) == "function" then
        local _, link = tooltip:GetItem()

        if link then
            itemID = tonumber(string.match(link, "item:(%d+)"))
        end
    end

    itemID = tonumber(itemID)

    if not itemID or tooltip.KamiCountItemID == itemID then
        return
    end

    tooltip.KamiCountItemID = itemID

    local lines = {}

    for _, entry in ipairs(GetSortedCharacters()) do
        local bagCount = entry.character.items
            and entry.character.items[itemID]
            or 0
        local bankCount = entry.character.bankItems
            and entry.character.bankItems[itemID]
            or 0
        local equippedCount = 0
        local bankEquippedCount = 0

        for _, slot in ipairs(entry.character.equippedBags or {}) do
            if slot.itemID == itemID then
                equippedCount = equippedCount + (slot.count or 1)
            end
        end

        local bank = entry.character.bank
        for _, slot in ipairs(bank and bank.equippedBags or {}) do
            if slot.itemID == itemID then
                bankEquippedCount = bankEquippedCount + (slot.count or 1)
            end
        end

        -- Character equipment is cached by KamiUI_Characters. Read it
        -- rather than keeping a duplicate copy inside the bag database.
        local profile = entry.profile or {}
        for _, slot in pairs(profile.equipment or {}) do
            local equippedID = slot.link
                and tonumber(string.match(slot.link, "item:(%d+)"))
            if equippedID == itemID then
                equippedCount = equippedCount + 1
            end
        end

        local count = bagCount + bankCount + equippedCount + bankEquippedCount

        if count > 0 then
            lines[#lines + 1] = {
                name = profile.name or "Unknown",
                classFile = profile.classFile,
                count = count,
                bagCount = bagCount,
                bankCount = bankCount,
                equippedCount = equippedCount,
                bankEquippedCount = bankEquippedCount,
            }
        end
    end

    if #lines == 0 then
        return
    end

    tooltip:AddLine(" ")

    local totalCount = 0

    for _, line in ipairs(lines) do
        totalCount = totalCount + line.count
        local color = Palette:GetClassColor(line.classFile)
        local r = color and color.r or 0.75
        local g = color and color.g or 0.65
        local b = color and color.b or 0.90

        local locations = {}
        if line.bagCount > 0 then
            locations[#locations + 1] = "Bags: " .. line.bagCount
        end
        local bankTotal = line.bankCount + line.bankEquippedCount
        if bankTotal > 0 then
            locations[#locations + 1] = "Bank: " .. bankTotal
        end
        if line.equippedCount > 0 then
            locations[#locations + 1] = "Equipped: " .. line.equippedCount
        end
        local countText = line.count .. " (" .. table.concat(locations, ", ") .. ")"

        tooltip:AddDoubleLine(
            line.name,
            countText,
            r,
            g,
            b,
            r,
            g,
            b
        )
    end

    tooltip:AddDoubleLine(
        "Total",
        tostring(totalCount),
        0.75,
        0.75,
        0.75,
        1,
        1,
        1
    )

    tooltip:Show()
end

local function InstallTooltipHook()
    if Module.tooltipHookInstalled then
        return
    end

    Module.tooltipHookInstalled = true

    if TooltipDataProcessor
        and TooltipDataProcessor.AddTooltipPostCall
        and Enum
        and Enum.TooltipDataType
        and Enum.TooltipDataType.Item
    then
        TooltipDataProcessor.AddTooltipPostCall(
            Enum.TooltipDataType.Item,
            AddCharacterCountsToTooltip
        )

        for _, tooltip in ipairs({
            GameTooltip,
            ShoppingTooltip1,
            ShoppingTooltip2,
        }) do
            if tooltip and tooltip.HookScript then
                tooltip:HookScript("OnTooltipCleared", function(self)
                    self.KamiCountItemID = nil
                end)
            end
        end
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(self)
            AddCharacterCountsToTooltip(self)
        end)
        GameTooltip:HookScript("OnTooltipCleared", function(self)
            self.KamiCountItemID = nil
        end)
    end
end

function Module:Initialize()
    GetDatabase()
    CleanupLegacyCharacterMetadata()
    SaveCurrentCharacter()

    self.frame = CreateFrameUI()
    InstallBagHooks()

    local hotkeyButton = CreateFrame("Button", "KamiUIBagsHotkeyButton", UIParent)
    hotkeyButton:SetScript("OnClick", function()
        Module:Toggle()
    end)
    self.hotkeyButton = hotkeyButton

    if SetOverrideBindingClick then
        if ClearOverrideBindings then
            ClearOverrideBindings(hotkeyButton)
        end

        local boundKeys = {}

        local function BindKey(key)
            if not key or boundKeys[key] then
                return
            end

            boundKeys[key] = true

            SetOverrideBindingClick(
                hotkeyButton,
                true,
                key,
                "KamiUIBagsHotkeyButton",
                "LeftButton"
            )
        end

        local function BindCommand(command)
            if not GetBindingKey then
                return
            end

            local key1, key2 = GetBindingKey(command)
            BindKey(key1)
            BindKey(key2)
        end

        for _, command in ipairs({
            "TOGGLEBACKPACK",
            "OPENALLBAGS",
            "TOGGLEBAG1",
            "TOGGLEBAG2",
            "TOGGLEBAG3",
            "TOGGLEBAG4",
            "TOGGLEBAG5",
        }) do
            BindCommand(command)
        end

        BindKey("B")
    end

    self:Rebuild()

    InstallTooltipHook()

    UI:RegisterEvent("BAG_UPDATE_DELAYED", function()
        if sortingBags then
            ScheduleSortFinish()
            return
        end

        if not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh(true)
        end
    end)

    UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        if Module.frame and Module.frame:IsShown() then
            ScheduleEventRefresh()
        end
    end)

    UI:RegisterEvent("EQUIPMENT_SETS_CHANGED", function()
        if not sortingBags and not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh()
        end
    end)

    UI:RegisterEvent("BAG_UPDATE_COOLDOWN", function()
        if not sortingBags and not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh()
        end
    end)

    UI:RegisterEvent("ITEM_LOCK_CHANGED", function()
        if sortingBags then
            ScheduleSortFinish()
        elseif not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh()
        end
    end)

    UI:RegisterEvent("MAIL_SEND_INFO_UPDATE", function()
        if not sortingBags and not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh(true)
        end
    end)

    UI:RegisterEvent("MAIL_CLOSED", function()
        if not sortingBags and not _G.KamiUIBankSortInProgress then
            ScheduleEventRefresh(true)
        end
    end)

    UI:RegisterEvent("PLAYER_MONEY", function()
        local characters = UI:GetCharactersModule()

        if characters and characters.UpdateCurrentCharacter then
            characters:UpdateCurrentCharacter()
        end

        Module:UpdateMoney()
    end)

    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        -- The central scheduler already replays any deferred rebuild or
        -- snapshot. Finish combat-deferred quest glows if the bag is open.
        if Module.frame and Module.frame:IsShown() then
            Module:Refresh()
        end
    end)
end

Module:Initialize()
