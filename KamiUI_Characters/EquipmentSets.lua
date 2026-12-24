local _, addon = ...
local UI = KamiUI
local Module
local Bags = {}
addon.EquipmentContainers = Bags
local Sets = {}
addon.EquipmentSets = Sets

local function Read(fn, ...)
    if fn then
        local value = UI:SafeCall(fn, ...)
        if UI:CanAccessValue(value) then return value end
    end
end

-- Keep enchant, gems, suffix and unique ID. Display text and the viewer's
-- level can change between the live link and the saved bank snapshot.
local function Key(link)
    if type(link) ~= "string" then return end
    local item = link:match("item:([^|]+)")
    if item then
        return item:match("^(%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*):")
            or item
    end
end

local function LiveBank()
    local _, _, current = Module:GetViewedCharacter()
    local ids = current and Bags.BankBags and Bags.BankBags()
    if not ids or not ids[1] then return end
    local bank = {}
    for _, bag in ipairs(ids) do bank[bag] = true end
    return bank, ids
end

local function Resolve(location, bank)
    if not UI:CanAccessValue(location) or type(location) ~= "number"
        or location <= 0 then return end
    local data = Read(EquipmentManager_GetLocationData, location)
    if not data or not data.slot then return end
    local bag, slot = data.bag, data.slot
    if bank and bank[bag] and (data.isBank or data.isBags) then
        return "bank", bag, slot
    elseif data.isBank then
        return "bank"
    elseif data.isPlayer and data.isBags and bag
        and bag >= 0 and bag <= (NUM_BAG_SLOTS or 4) then
        return "bags", bag, slot
    elseif data.isPlayer and not data.isBags then
        return "equipped", nil, slot
    end
end

-- Saved keys are for display only. Transfer candidates must resolve to
-- a physical slot in the current character's live containers.
local function Inspect(id, bank, links, visit)
    local api = C_EquipmentSet
    local locations = Read(api.GetItemLocations, id)
    if type(locations) ~= "table" then return end
    local ignored = Read(api.GetIgnoredSlots, id) or {}
    local ids = Read(api.GetItemIDs, id) or {}
    for index = 1, (INVSLOT_LAST_EQUIPPED or 19) do
        if ignored[index] then
            links[index] = nil
        else
            local kind, bag, slot = Resolve(locations[index], bank)
            local itemID = ids[index]
            if not UI:CanAccessValue(itemID) or type(itemID) ~= "number"
                or itemID <= 0 then itemID = nil end
            local link
            if bag then
                link = Read(Bags.Link, bag, slot)
            elseif slot then
                link = Read(GetInventoryItemLink, "player", slot)
            end
            local key = Key(link)
            if itemID and key and tonumber(key:match("^%d+")) ~= itemID then
                kind, key, bag = nil, nil, nil
            end
            if key then
                links[index] = key
            elseif itemID and links[index]
                and tonumber(links[index]:match("^%d+")) ~= itemID then
                links[index] = nil
            end
            if visit then
                visit(index, kind, bag, slot, key, links[index], itemID)
            end
        end
    end
    return true
end

function Sets.Capture(character, ids)
    local previous = character.equipmentSetLinks or {}
    local bank = LiveBank()
    local links = {}
    for _, id in ipairs(ids) do
        links[id] = previous[id] or {}
        Inspect(id, bank, links[id])
    end
    character.equipmentSetLinks = links
end

function Sets.State()
    local key, character = Module:GetCurrentCharacter()
    local db = UI:GetDatabase("bags")
    local saved = db and db.characters and db.characters[key]
    local bank = LiveBank()
    return { bank = bank, character = character, saved = saved and saved.bank }
end

-- Count copies within one set only. Two different sets can share one ring.
local function BankCounts(state)
    if state.counts then return state.counts end
    local counts = {}
    for _, tab in ipairs(state.saved.tabs or {}) do
        for _, entry in pairs(tab.slots or {}) do
            local key = Key(entry.link)
            if key then counts[key] = (counts[key] or 0) + 1 end
            local id = entry.itemID
            if id then counts[id] = (counts[id] or 0) + 1 end
            if id and not key then counts["unread:" .. id] = true end
        end
    end
    state.counts = counts
    return counts
end

local function Status(state, id, lost)
    local character = state.character
    if not character or not UI:CanAccessValue(lost) or not lost then return end
    character.equipmentSetLinks = character.equipmentSetLinks or {}
    local links = character.equipmentSetLinks[id] or {}
    character.equipmentSetLinks[id] = links
    local banked, missing = 0, 0
    local used, pending = {}, {}
    local function Count(_, kind, _, _, _, key, itemID)
        if kind == "bank" then
            banked = banked + 1
            if key then used[key] = (used[key] or 0) + 1 end
        elseif not kind and (key or itemID) then
            pending[#pending + 1] = { key = key, id = itemID }
        end
    end
    if not Inspect(id, state.bank, links, Count) then return end
    if lost > 0 and state.saved and state.saved.tabs then
        local counts = BankCounts(state)
        for _, item in ipairs(pending) do
            local key = item.key
            local itemID = item.id or tonumber(key:match("^%d+"))
            if key and (counts[key] or 0) > (used[key] or 0) then
                used[key] = (used[key] or 0) + 1
                banked = banked + 1
            elseif not counts[itemID]
                or (key and not counts["unread:" .. itemID]) then
                missing = missing + 1
            end
        end
        -- If even the identity of a lost slot is unreadable, a nonempty
        -- bank could still contain it. Do not mark the set red on a guess.
        if missing > 0 or (not next(counts) and lost > banked) then
            return "missing"
        end
    end
    if banked > 0 and lost <= banked then return "bank" end
end

function Sets.Update(row, state, lost)
    local visible = state.bank ~= nil and not InCombatLockdown()
    row.deposit:SetShown(visible)
    row.withdraw:SetShown(visible)
    row.name:SetPoint("RIGHT", visible and row.deposit or row.edit, "LEFT", -4, 0)
    if InCombatLockdown() then return end
    local status = Status(state, row.setID, lost)
    if status == "missing" then
        row.name:SetTextColor(1, 0.28, 0.28)
    elseif status == "bank" then
        row.name:SetTextColor(0.30, 0.65, 1)
    else
        row.name:SetTextColor(0.92, 0.92, 0.94)
    end
end

local function SlotEmpty(bag, slot)
    return not UI:GetContainerItemInfo(bag, slot)
        and (not C_Container.GetContainerItemID
            or not C_Container.GetContainerItemID(bag, slot))
end

-- Reserve distinct empty normal-bag slots before submitting any moves.
-- Forever's bank free-slot count can be zero even with empty slots.
local function Destinations(source, ids, count)
    local targets = {}
    if source == "bank" then
        ids = {}
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            ids[#ids + 1] = bag
        end
    end
    for _, bag in ipairs(ids) do
        local _, family = UI:GetContainerNumFreeSlots(bag)
        if family == 0 or (source == "bank" and bag == 0) then
            for slot = 1, UI:GetContainerNumSlots(bag) do
                if SlotEmpty(bag, slot) then
                    targets[#targets + 1] = { bag = bag, slot = slot }
                    if #targets == count then return targets end
                end
            end
        end
    end
    return targets
end

-- Idols occupy the ranged/relic slot. Detect the native armor subclass
-- so bows, guns, librams and other ranged-slot items are unaffected.
local function KeepOnDeposit(index, key)
    local instant = (C_Item and C_Item.GetItemInfoInstant)
        or GetItemInfoInstant
    local id = tonumber(key:match("^%d+"))
    local _, _, _, _, _, class, subclass = UI:SafeCall(instant, id)
    if UI:CanAccessValue(class) and UI:CanAccessValue(subclass)
        and type(class) == "number" and type(subclass) == "number" then
        return class == 4 and subclass == 8
    end
    -- If relic metadata is unavailable, err on the side of keeping it.
    return index == (INVSLOT_RANGED or 18)
end

local job

function Sets.Cancel(reason)
    if not job then return end
    local current = job
    job = nil
    UI:Print(("%s: %d/%d moved. %s"):format(current.name,
        current.done, #current.items, reason or ""))
end

local function Blocked()
    local bags = UI:GetModule("Bags")
    if InCombatLockdown() then return "In combat." end
    if GetCursorInfo() then return "Clear your cursor first." end
    if KamiUIBankSortInProgress or (bags and bags.IsSorting and bags:IsSorting()) then
        return "Sorting in progress."
    end
end

local function Guid(bag, slot)
    if C_Item and C_Item.GetItemGUID and ItemLocation then
        local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
        return Read(C_Item.GetItemGUID, location)
    end
end

-- Check submitted moves together. Never retry an ambiguous move: the
-- server may still be processing it.
local function Verify()
    if not job or job.sending then return end
    if not LiveBank() then return Sets.Cancel("Bank unavailable.") end
    local pending = 0
    for _, item in ipairs(job.items) do
        if item.sent and not item.confirmed then
            local info = UI:GetContainerItemInfo(item.toBag, item.toSlot)
            if info and not info.isLocked and SlotEmpty(item.bag, item.slot)
                and Key(Bags.Link(item.toBag, item.toSlot)) == item.key
                and (not item.guid or Guid(item.toBag, item.toSlot) == item.guid)
            then
                item.confirmed = true
                job.done = job.done + 1
            else
                pending = pending + 1
            end
        end
    end
    if pending == 0 then Sets.Cancel(job.note) end
end

local function Submit(item, bank)
    local blocked = Blocked()
    if blocked then return blocked end
    if not job.row:IsVisible() or job.row.setID ~= job.id then
        return "Set view changed."
    end
    local locations = Read(C_EquipmentSet.GetItemLocations, job.id)
    if type(locations) ~= "table" then return "Set unavailable." end
    local kind, bag, slot = Resolve(locations[item.index], bank)
    if kind ~= job.source or bag ~= item.bag or slot ~= item.slot
        or Key(Bags.Link(bag, slot)) ~= item.key
        or (item.guid and Guid(bag, slot) ~= item.guid) then
        return "Source changed."
    end
    local info = UI:GetContainerItemInfo(bag, slot)
    if not info or info.isLocked then return "Item locked." end
    if not SlotEmpty(item.toBag, item.toSlot) then
        return "Destination changed."
    end
    Bags.Pickup(bag, slot)
    if not Bags.HasItem() then return "Pickup failed." end
    Bags.Pickup(item.toBag, item.toSlot)
    if Bags.HasItem() then
        -- Return our pickup to its source if placement failed.
        if SlotEmpty(bag, slot) then Bags.Pickup(bag, slot) end
        if Bags.HasItem() and ClearCursor then ClearCursor() end
        return "Move failed."
    end
    item.sent = true
end

local function Start(row, source)
    if job then return UI:Print("A set transfer is already running.") end
    local bank, ids = LiveBank()
    if not bank then return end
    local blocked = Blocked()
    if blocked then return UI:Print(blocked) end
    local items, seen = {}, {}
    local kept = 0
    local _, _, _, _, _, _, _, lost =
        UI:SafeCall(C_EquipmentSet.GetEquipmentSetInfo, row.setID)
    local unresolved = UI:CanAccessValue(lost) and lost and lost > 0
    local function Collect(index, kind, bag, slot, key, _, itemID)
        if not kind and itemID then unresolved = true end
        if kind ~= source then return end
        if not bag or not key then
            unresolved = true
            return
        end
        if source == "bags" and KeepOnDeposit(index, key) then
            kept = kept + 1
            return
        end
        local address = bag .. ":" .. slot
        if seen[address] then return end
        seen[address] = true
        items[#items + 1] = {
            index = index, bag = bag, slot = slot, key = key,
            guid = Guid(bag, slot),
        }
    end
    if not Inspect(row.setID, bank, {}, Collect) then
        return UI:Print("Set locations unavailable.")
    end
    if #items == 0 then
        return UI:Print(row.setName .. ": Nothing to move."
            .. (kept > 0 and " Idols retained." or "")
            .. (unresolved and " Missing or unresolved items skipped." or ""))
    end

    local targets = Destinations(source, ids, #items)
    local notes = {}
    if #targets < #items then
        notes[#notes + 1] = "No free space for " .. (#items - #targets) .. " item(s)."
    end
    if kept > 0 then notes[#notes + 1] = "Idols retained." end
    if unresolved then notes[#notes + 1] = "Missing or unresolved items skipped." end
    if #targets == 0 then
        return UI:Print(row.setName .. ": 0/" .. #items .. " moved. "
            .. table.concat(notes, " "))
    end

    local current = {
        row = row, id = row.setID, name = row.setName, items = items, done = 0,
        source = source, sending = true,
    }
    job = current
    for index, target in ipairs(targets) do
        if job ~= current then return end
        -- This loop runs within the initiating click. The live bank IDs
        -- and reserved targets remain local to the operation.
        local item = items[index]
        item.toBag, item.toSlot = target.bag, target.slot
        local reason = Submit(item, bank)
        if reason then
            notes[#notes + 1] = reason
            break
        end
    end
    current.note = table.concat(notes, " ")
    current.sending = false
    Verify()
    if job == current then
        C_Timer.After(3, function()
            if job ~= current then return end
            Verify()
            if job == current then
                Sets.Cancel(current.note .. " Move(s) unconfirmed.")
            end
        end)
    end
end

local function Arrow(row, deposit)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(16, 16)
    button:SetPoint("RIGHT", row, "RIGHT", deposit and -57 or -38, 0)
    local texture = button:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexture("Interface\\Icons\\Misc_Arrow" .. (deposit and "Down" or "LUp"))
    texture:SetDesaturated(true)
    if deposit then
        texture:SetVertexColor(0.3, 0.9, 0.3)
    else
        texture:SetVertexColor(0.9, 0.25, 0.25)
    end
    texture:SetAlpha(0.55)
    button:SetScript("OnEnter", function(self)
        texture:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(deposit and "Deposit to Bank" or "Withdraw from Bank")
        GameTooltip:AddLine(deposit and "Move carried set items except idols to the bank."
            or "Move banked set items to your bags.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        texture:SetAlpha(0.55)
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function()
        Start(row, deposit and "bags" or "bank")
    end)
    return button
end

function Sets.CreateButtons(row)
    row.deposit = Arrow(row, true)
    row.withdraw = Arrow(row, false)
end

local function RefreshSetBankState(self)
    if job and not LiveBank() then Sets.Cancel("Bank unavailable.") end
    local sidebar = self.frame and self.frame.sidebar
    local pane = sidebar and sidebar.equipmentPane
    if not pane or not pane:IsVisible() then return end
    if InCombatLockdown() then
        for _, row in ipairs(pane.rows) do
            row.deposit:Hide()
            row.withdraw:Hide()
        end
        return
    end
    local state = Sets.State()
    for _, row in ipairs(pane.rows) do
        if row.setID then
            local _, _, _, _, _, _, _, lost =
                UI:SafeCall(C_EquipmentSet.GetEquipmentSetInfo, row.setID)
            Sets.Update(row, state, lost)
        end
    end
end

function Sets.Initialize(characters)
    Module = characters
    Module.RefreshSetBankState = RefreshSetBankState
    UI:RegisterEvent("BAG_UPDATE_DELAYED", function()
        Verify()
        Module:RefreshSetBankState()
    end)
    UI:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        Sets.Cancel("In combat.")
        Module:RefreshSetBankState()
    end)
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        Module:RefreshSetBankState()
    end)
end
