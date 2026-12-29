local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Components, Styles, Palette = UI.Components, UI.Styles, UI.Palette
local GOLD = Palette.metallicTint.auctions
local INVENTORY_ROWS = 15
local INVENTORY_ROW_HEIGHT = 26

local function API(name, ...)
    return UI:SafeCall(C_AuctionHouse and C_AuctionHouse[name], ...)
end

local function Integer(value, minimum)
    return Module:IsNumber(value) and value >= minimum and value % 1 == 0
end

local function CarriedBagIDs()
    local bags, seen = {}, {}
    local function Add(id)
        if Module:IsNumber(id) and not seen[id] then
            seen[id] = true
            bags[#bags + 1] = id
        end
    end
    Add(BACKPACK_CONTAINER or 0)
    for bag = 1, (NUM_BAG_SLOTS or 4) do Add(bag) end
    local index = Enum and Enum.BagIndex
    Add(index and index.ReagentBag
        or (NUM_TOTAL_EQUIPPED_BAG_SLOTS
            and NUM_TOTAL_EQUIPPED_BAG_SLOTS > (NUM_BAG_SLOTS or 4)
            and NUM_TOTAL_EQUIPPED_BAG_SLOTS))
    Add(KEYRING_CONTAINER or (index and index.Keyring))
    return bags, seen
end

local function ReadSlot(bag, slot)
    if not ItemLocation or not C_Container then
        return nil, "Inventory API unavailable."
    end
    local _, carried = CarriedBagIDs()
    if not carried[bag] or not Integer(slot, 1) then
        return nil, "Select a carried bag item."
    end
    local info = UI:SafeCall(C_Container.GetContainerItemInfo, bag, slot)
    if not UI:CanAccessValue(info) or type(info) ~= "table" then
        return nil, "Empty or unreadable slot."
    end
    if not UI:CanAccessValue(info.isLocked) or info.isLocked then
        return nil, "Item is locked."
    end
    if not Integer(info.itemID, 1) or not Integer(info.stackCount, 1) then
        return nil, "Item ID or stack count unavailable."
    end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if not location:IsValid() then return nil, "Invalid item location." end
    local valid = API("IsSellItemValid", location, false)
    if not UI:CanAccessValue(valid) then
        return nil, "IsSellItemValid returned unreadable data."
    end
    if valid ~= true then
        return nil, valid == false and "Item is not auctionable."
            or "IsSellItemValid returned no readable result."
    end
    local status = API("GetItemCommodityStatus", location)
    local kinds = Enum and Enum.ItemCommodityStatus
    if not kinds or not UI:CanAccessValue(status)
        or (status ~= kinds.Commodity and status ~= kinds.Item) then
        return nil, "GetItemCommodityStatus unavailable or unknown."
    end
    -- Match Blizzard's truthiness test: nil is not an auctionable token.
    if C_WowTokenPublic and C_WowTokenPublic.IsAuctionableWowToken then
        local ok, token = pcall(
            C_WowTokenPublic.IsAuctionableWowToken, info.itemID)
        if not ok or not UI:CanAccessValue(token) then
            return nil, "Token eligibility unavailable."
        end
        if token then return nil, "Use Native AH for tokens." end
    end
    local raw = API("GetItemKeyFromItem", location)
    if not UI:CanAccessValue(raw) or type(raw) ~= "table" then
        return nil, "GetItemKeyFromItem returned no readable key."
    end
    -- Native ItemKey documents zero defaults for these three fields.
    -- Normalize only absent readable fields, not invalid/secret values.
    local normalized = { itemID = raw.itemID }
    for _, field in ipairs({
        "itemLevel", "itemSuffix", "battlePetSpeciesID",
    }) do
        local value = raw[field]
        if not UI:CanAccessValue(value) then
            return nil, "Unreadable item key: " .. field
        end
        normalized[field] = value == nil and 0 or value
    end
    local key, signature = Module:CopyItemKey(normalized)
    if not key or key.itemID ~= info.itemID then
        return nil, "Invalid native item key."
    end
    if key.battlePetSpeciesID ~= 0 then
        return nil, "Use Native AH for battle pets."
    end
    local count = API("GetAvailablePostCount", location)
    if not Integer(count, 1) then
        return nil, "GetAvailablePostCount returned no sellable quantity."
    end
    local commodity = status == kinds.Commodity
    count = commodity and math.min(count, 999999) or 1
    local link = info.hyperlink
    if not Module:IsString(link) then
        link = UI:SafeCall(C_Container.GetContainerItemLink, bag, slot)
    end
    if not Module:IsString(link) then return nil, "Item link unavailable." end
    local name = link:match("|h%[(.-)%]|h")
    -- Prefer the modern namespaced API. A cache miss or unavailable
    -- vendor value must not exclude an otherwise valid carried item.
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, itemName, _, quality, _, _, _, _, _, _, icon, vendor =
        pcall(getInfo, link)
    if not ok then
        itemName, quality, icon, vendor = nil, nil, nil, nil
    end
    if not Module:IsString(name) then name = itemName end
    if not Module:IsString(name) then
        name = C_Item and UI:SafeCall(C_Item.GetItemNameByID, info.itemID)
    end
    if not Module:IsString(name) then return nil, "Item name unavailable." end
    if not Integer(vendor, 0) then vendor = nil end
    if not Module:IsNumber(icon) then icon = info.iconFileID end
    if not Module:IsNumber(quality) then quality = info.quality end
    local guid = C_Item and UI:SafeCall(C_Item.GetItemGUID, location)
    if not Module:IsString(guid) then guid = nil end
    return {
        bag = bag, slot = slot, location = location, itemID = info.itemID,
        itemKey = key, signature = signature, link = link,
        guid = guid, name = name, icon = Module:IsNumber(icon) and icon or nil,
        quality = Module:IsNumber(quality) and quality or nil,
        commodity = commodity, vendor = vendor, max = count,
        stack = math.min(info.stackCount, count),
    }
end

local function SameSelection(saved, live)
    return live and saved.signature == live.signature
        and saved.link == live.link and saved.commodity == live.commodity
        and (not saved.guid or saved.guid == live.guid)
end

-- Heuristic, not evidence of intent. Find a viable tier and skip
-- sub-vendor or isolated tiny tiers; pricing mode is applied separately.
local function PriceMarket(selection, rows)
    local tiers = {}
    for _, row in ipairs(rows) do
        local last = tiers[#tiers]
        if last and last.price == row.price then
            last.quantity = last.quantity + row.quantity
        else
            tiers[#tiers + 1] = { price = row.price, quantity = row.quantity }
        end
    end
    local suggested, bait
    for i, tier in ipairs(tiers) do
        local nextTier = tiers[i + 1]
        local tiny = selection.commodity and nextTier and tier.quantity <= 2
            and nextTier.price >= tier.price * 1.5
        local below = selection.vendor and tier.price < selection.vendor
        if tiny or below then bait = true
        else suggested = tier.price; break end
    end
    return tiers, suggested, bait
end

local function ModePrice(selection, panel, base)
    if not selection or not Integer(base, 1) then return nil end
    local step = panel.undercutMode and (selection.commodity and 1 or 100)
        or 0
    return base > step and base - step or nil
end

-- Keep the source price separate from the editable output so toggling
-- never compounds an undercut or accidentally chooses another tier.
local function ApplySellPrice(panel, base, source)
    local price = ModePrice(Module.sellSelection, panel, base)
    if not price then
        Module:SetStatus("Selected price is too low to undercut.")
        return false
    end
    panel.priceBase, panel.priceSource = base, source
    Module.sellArmed = nil
    panel.price:SetText(Module:FormatSnipePrice(price))
    Module:UpdateSellControls()
    return true
end

function Module:ClearSellSelection()
    self.sellSelection, self.sellArmed = nil, nil
    local panel = self.frame and self.frame.sellPanel
    if panel then
        panel.priceBase, panel.priceSource = nil, nil
        panel.quantity:SetText("1")
        panel.price:SetText("")
        panel.quantity:ClearFocus()
        panel.price:ClearFocus()
    end
end

function Module:RefreshSellMarket()
    local selection = self.sellSelection
    if not selection or self.page ~= "Sell" or self.nativeMode
        or not self.ahOpen or self.job or self.purchase or self.sellPost
        or self.queryUncertain or InCombatLockdown() then return end
    local live = ReadSlot(selection.bag, selection.slot)
    if not SameSelection(selection, live) then
        self:ClearSellSelection()
        self:SetStatus("Item moved or changed. Select it again.")
        return
    end
    selection.vendor = live.vendor
    selection.tiers, selection.suggested, selection.bait = nil, nil, nil
    self.frame.sellPanel.tierOffset = 0
    self.frame.sellPanel.priceBase, self.frame.sellPanel.priceSource = nil, nil
    selection.marketComplete, self.sellArmed = nil, nil
    local row = {
        itemID = selection.itemID, itemKey = selection.itemKey,
        name = selection.name, link = selection.link, icon = selection.icon,
        quality = selection.quality, isCommodity = selection.commodity,
    }
    local request = {
        row = row, key = selection.itemKey, id = selection.itemID,
        commodity = selection.commodity,
    }
    if self:StartJob("detail", request) then self.job.sellSelection = selection end
end

function Module:SelectSellSlot(bag, slot)
    if not self.ahOpen or self.nativeMode or self.page ~= "Sell"
        or not self.frame or not self.frame:IsShown() then return false end
    if self.job or self.purchase or self.sellPost or self.queryUncertain
        or InCombatLockdown() then
        self:SetStatus("Finish the current operation before selecting an item.")
        return true
    end
    local selection, reason = ReadSlot(bag, slot)
    if not selection then
        self:SetStatus(reason or "Item cannot be posted here.")
        return true
    end
    self:ClearSellSelection()
    self.sellSelection = selection
    self.purchaseSnapshot = nil
    self:FocusSellInventory(selection)
    self.frame.sellPanel.quantity:SetText(tostring(selection.stack))
    self:RefreshSellMarket()
    return true
end

-- Inventory enumeration is local; selecting a row is the only action
-- that starts a market query. Group commodities by native identity,
-- never sum GetAvailablePostCount (it is already the native post limit).
local function InventoryIdentity(item)
    return item.commodity and ("commodity:" .. item.signature)
        or ("slot:" .. item.bag .. ":" .. item.slot)
end

function Module:RefreshSellInventory()
    local panel = self.frame and self.frame.sellPanel
    if not panel or not panel.inventoryRows or self.page ~= "Sell"
        or not self.ahOpen or self.nativeMode or InCombatLockdown()
        or self.sellPost then return end
    local items, byKey, rejected = {}, {}, {}
    local bags = CarriedBagIDs()
    for _, bag in ipairs(bags) do
        local count = UI:SafeCall(C_Container.GetContainerNumSlots, bag)
        if Integer(count, 0) then
            for slot = 1, count do
                local item, reason = ReadSlot(bag, slot)
                if item then
                    local identity = InventoryIdentity(item)
                    local existing = byKey[identity]
                    if not existing then
                        item.inventoryKey = identity
                        byKey[identity] = item
                        items[#items + 1] = item
                    elseif item.max > existing.max then
                        existing.max = item.max
                    end
                elseif reason and reason ~= "Empty or unreadable slot." then
                    rejected[reason] = (rejected[reason] or 0) + 1
                end
            end
        end
    end
    table.sort(items, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        if left ~= right then return left < right end
        if a.signature ~= b.signature then return a.signature < b.signature end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    panel.inventory = items
    panel.inventoryRejected = rejected
    self.sellInventoryDirty = false
    self:RenderSellInventory()
end

function Module:FocusSellInventory(selection)
    local panel = self.frame and self.frame.sellPanel
    if not panel then return end
    if self.sellInventoryDirty or not panel.inventory then
        self:RefreshSellInventory()
    end
    local key = InventoryIdentity(selection)
    for i, item in ipairs(panel.inventory or {}) do
        if item.inventoryKey == key then
            local offset = panel.inventoryOffset or 0
            if i <= offset then panel.inventoryOffset = i - 1
            elseif i > offset + INVENTORY_ROWS then
                panel.inventoryOffset = i - INVENTORY_ROWS
            end
            break
        end
    end
    self:RenderSellInventory()
end

-- Read-only displays (Professions, cached Bags, equipment) can select
-- a corresponding carried item, but never invent a posting location.
function Module:SelectSellItem(link, itemID)
    if self.page ~= "Sell" then return false end
    if self.job or self.purchase or self.sellPost or self.queryUncertain then
        self:SetStatus("Finish the current operation before selecting an item.")
        return true
    end
    self:RefreshSellInventory()
    local panel = self.frame and self.frame.sellPanel
    local match
    for _, item in ipairs(panel and panel.inventory or {}) do
        local same = self:IsString(link) and link == item.link
            or not self:IsString(link) and self:IsNumber(itemID)
                and itemID == item.itemID
        if same then
            if match then
                self:SetStatus("Multiple matching bag items. Select a row.")
                return true
            end
            match = item
        end
    end
    if match then return self:SelectSellSlot(match.bag, match.slot) end
    self:SetStatus("No matching sellable item in your carried inventory.")
    return true
end

function Module:OnSellQueryFinished(job, message, uncertain)
    local selection = job.sellSelection
    if not selection or selection ~= self.sellSelection then return end
    if not uncertain and job.sellRows then
        selection.tiers, selection.suggested, selection.bait =
            PriceMarket(selection, job.sellRows)
        selection.marketComplete, selection.marketAt = true, GetTime()
        local panel = self.frame and self.frame.sellPanel
        if panel and selection.suggested and selection.vendor ~= nil
            and panel.price:GetText() == "" then
            ApplySellPrice(panel, selection.suggested, "tier")
        end
    else
        selection.marketComplete = nil
    end
    self:UpdateSellControls()
end

local function SellPlan(allowPending)
    local selection = Module.sellSelection
    local panel = Module.frame and Module.frame.sellPanel
    if not selection or not panel then return nil, "Select a bag item." end
    if not Module.ahOpen or Module.nativeMode or Module.page ~= "Sell"
        or InCombatLockdown() then return nil, "Auction house unavailable." end
    if Module.queryUncertain then return nil, "Reopen AH after reconciliation." end
    if Module.purchase or Module.job or (Module.sellPost and not allowPending)
        then return nil, "Waiting for current operation." end
    if not selection.marketComplete then return nil, "Refresh market prices first." end
    if not allowPending and GetTime() - selection.marketAt > 60 then
        return nil, "Market prices older than 60s. Refresh first."
    end
    local live = ReadSlot(selection.bag, selection.slot)
    if not SameSelection(selection, live) then
        return nil, "Item moved, locked or changed. Select again."
    end
    local quantity = tonumber(panel.quantity:GetText())
    local price = Module:ParseSnipePrice(panel.price:GetText())
    if not Integer(quantity, 1) or quantity > live.max then
        return nil, "Invalid quantity (available: " .. live.max .. ")."
    end
    if not price or price * quantity > 9007199254740991 then
        return nil, "Enter a valid positive price per unit."
    end
    local duration, deposit = panel.duration
    if live.commodity then
        deposit = API("CalculateCommodityDeposit", live.itemID, duration, quantity)
    else
        deposit = API("CalculateItemDeposit", live.location, duration, quantity)
    end
    if not Integer(deposit, 0) then return nil, "Deposit unavailable." end
    local funds = UI:SafeCall(GetMoney)
    if not Integer(funds, 0) or funds < deposit then
        return nil, "Not enough money for the deposit."
    end
    return {
        selection = selection, live = live, quantity = quantity,
        price = price, total = price * quantity, duration = duration,
        deposit = deposit, scope = Module:GetMarketKey(),
        low = live.vendor ~= nil and price < live.vendor,
        risky = selection.bait and selection.suggested
            and price < selection.suggested or false,
        unknownVendor = live.vendor == nil,
    }
end

local function SamePlan(a, b)
    return a and b and a.selection == b.selection and a.scope == b.scope
        and a.quantity == b.quantity and a.price == b.price
        and a.duration == b.duration and a.deposit == b.deposit
        and a.live.vendor == b.live.vendor
end

local function FinishPost(plan, message, uncertain)
    if Module.sellPost ~= plan then return end
    Module.sellPost = nil
    if uncertain then
        Module.queryUncertain = true
        message = message .. " Check owned auctions before reopening the AH."
    end
    print("|cffffd700KamiUI Sell|r " .. plan.live.name .. " x"
        .. plan.quantity .. " - " .. message)
    Module:ClearSellSelection()
    Module.sellInventoryDirty = true
    Module:SetStatus(message)
    if Module.ahOpen and not Module.closingAH and Module.frame
        and not Module.frame:IsShown() then
        Module.nativeMode = true
        Module:RestoreNativeWindow()
    end
end

local function WatchPost(plan, phase, seconds)
    -- Separate tokens prevent an initial timeout affecting confirmation.
    plan.watchToken = (plan.watchToken or 0) + 1
    local token = plan.watchToken
    C_Timer.After(seconds, function()
        if Module.sellPost == plan and plan.phase == phase
            and plan.watchToken == token then
            FinishPost(plan, "Posting outcome unknown.", true)
        end
    end)
end

function Module:BeginSell()
    local pending = self.sellPost
    if pending and pending.phase ~= "confirm" then return end
    local plan, reason = SellPlan(pending ~= nil)
    if not plan then self:SetStatus(reason); return end
    if not plan.scope then self:SetStatus("Market identity unavailable."); return end
    if pending then
        if not SamePlan(pending, plan) then
            FinishPost(pending, "Posting confirmation changed.", true)
            return
        end
        local confirm = plan.live.commodity and C_AuctionHouse.ConfirmPostCommodity
            or C_AuctionHouse.ConfirmPostItem
        if type(confirm) ~= "function" or not self:ReservePurchaseRequest(false)
            then return end
        pending.phase = "submitted"
        self.status = "Waiting for posting result..."
        WatchPost(pending, "submitted", 20)
        if plan.live.commodity then
            C_AuctionHouse.ConfirmPostCommodity(plan.live.location,
                plan.duration, plan.quantity, plan.price)
        else
            C_AuctionHouse.ConfirmPostItem(plan.live.location,
                plan.duration, 1, nil, plan.price)
        end
        self:UpdateControls()
        return
    end
    if (plan.low or plan.risky or plan.unknownVendor)
        and not SamePlan(self.sellArmed, plan) then
        self.sellArmed = plan
        self:SetStatus("Check the price warning; click Post again to accept.")
        return
    end
    local post = plan.live.commodity and C_AuctionHouse.PostCommodity
        or C_AuctionHouse.PostItem
    if type(post) ~= "function" or not self:CanRequest(1)
        or not self:ReservePurchaseRequest(false) then return end
    self.sellArmed, self.sellPost = nil, plan
    plan.phase = "submitted"
    self.purchaseSnapshot = nil
    self.status = "Waiting for posting result..."
    WatchPost(plan, "submitted", 20)
    -- Both restricted APIs must stay on the original hardware click.
    -- No UI redraw or pcall before invoking them.
    local needsConfirmation
    if plan.live.commodity then
        needsConfirmation = C_AuctionHouse.PostCommodity(plan.live.location,
            plan.duration, plan.quantity, plan.price)
    else
        needsConfirmation = C_AuctionHouse.PostItem(plan.live.location,
            plan.duration, 1, nil, plan.price)
    end
    if self.sellPost ~= plan then return end
    if UI:CanAccessValue(needsConfirmation) and needsConfirmation == true then
        plan.phase = "confirm"
        self.status = "Server requests confirmation. Click Confirm Post."
        WatchPost(plan, "confirm", 30)
    end
    self:UpdateControls()
end

UI:RegisterEvent("AUCTION_HOUSE_POST_WARNING", function()
    local plan = Module.sellPost
    if not plan then return end
    -- The logically shown native AH opens its own warning, but does
    -- not have our pending args. Dismiss it only for our own post.
    C_Timer.After(0, function()
        if Module.sellPost == plan and not Module.nativeMode
            and StaticPopup_Visible and StaticPopup_Hide
            and StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING") then
            StaticPopup_Hide("AUCTION_HOUSE_POST_WARNING")
        end
    end)
end)

UI:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED", function(_, auctionID)
    local plan = Module.sellPost
    if plan and plan.phase == "submitted" and Integer(auctionID, 1) then
        FinishPost(plan, "Posted for " .. Module:Money(plan.total) .. " total.")
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_POST_ERROR", function()
    if Module.sellPost then FinishPost(Module.sellPost, "Posting rejected.") end
end)

for _, event in ipairs({
    "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
}) do
    UI:RegisterEvent(event, function()
        if Module.sellPost then
            FinishPost(Module.sellPost, "Posting outcome unknown.", true)
        end
    end)
end

function Module:OnSellAHClosed()
    if self.sellPost then FinishPost(self.sellPost, "AH closed during posting.", true) end
    self:ClearSellSelection()
    self.sellInventoryDirty = true
    if self.frame and self.frame.sellPanel then
        self.frame.sellPanel.inventory = nil
        self.frame.sellPanel.inventoryOffset = 0
    end
end

for _, event in ipairs({
    "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED",
    "PLAYER_REGEN_ENABLED",
}) do
    UI:RegisterEvent(event, function()
        -- Coalesce bursts; the visible Sell update consumes this flag.
        Module.sellInventoryDirty = true
    end)
end

local function Label(parent, x, y, width, text, size, color)
    local label = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(label, size or 11, color or Palette.text)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetText(text or "")
    return label
end

local function Button(parent, x, y, width, text, callback)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 22)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    Components:StyleButton(button, { metallic = true, frameColor = GOLD, text = text })
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", callback)
    return button
end

local function Input(parent, x, y, width, numeric)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 24)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetAutoFocus(false)
    box:SetNumeric(numeric)
    box:SetMaxLetters(numeric and 6 or 24)
    box:SetTextInsets(6, 6, 0, 0)
    Components:StyleInput(box, { metallic = true, frameColor = GOLD })
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", function()
        Module.sellArmed = nil
        if not parent.building then Module:UpdateSellControls() end
    end)
    return box
end

local DURATIONS = {
    AUCTION_DURATION_ONE or "2 Hours", AUCTION_DURATION_TWO or "8 Hours",
    AUCTION_DURATION_THREE or "24 Hours",
}

local function ScrollInventory(delta)
    local panel = Module.frame and Module.frame.sellPanel
    if not panel then return end
    panel.inventoryOffset = (panel.inventoryOffset or 0) + delta
    Module:RenderSellInventory()
end

function Module:RenderSellInventory()
    local panel = self.frame and self.frame.sellPanel
    if not panel or not panel.inventoryRows then return end
    local items = panel.inventory or {}
    local maximum = math.max(0, #items - INVENTORY_ROWS)
    local offset = math.min(maximum, math.max(0, panel.inventoryOffset or 0))
    panel.inventoryOffset = offset
    local selection = self.sellSelection and InventoryIdentity(self.sellSelection)
    local enabled = self.ahOpen and not self.nativeMode and not self.job
        and not self.purchase and not self.sellPost and not self.queryUncertain
        and not InCombatLockdown()
    for index, row in ipairs(panel.inventoryRows) do
        local item = items[offset + index]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            self:SetListRowStripe(row, offset + index)
            Components:SetItemSlotData(row.icon, {
                itemID = item.itemID, link = item.link, icon = item.icon,
                quality = item.quality,
            })
            row.name:SetText(item.name)
            Styles:SetTextColor(row.name, self:ItemRarityColor(
                item.quality, item.link or item.itemID))
            row.count:SetText(tostring(item.max))
            row.selected:SetShown(selection == item.inventoryKey)
            row:SetEnabled(enabled == true)
        end
    end
    panel.inventoryCount:SetText(#items == 0 and "No sellable items"
        or string.format("%d-%d / %d", offset + 1,
            math.min(#items, offset + INVENTORY_ROWS), #items))
    panel.syncingInventoryScroll = true
    local slider = panel.inventoryScroll
    slider:SetMinMaxValues(0, math.max(1, maximum))
    slider:SetValue(offset)
    slider:EnableMouse(maximum > 0)
    slider:SetAlpha(maximum > 0 and 1 or 0.45)
    local thumb = slider:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, slider:GetHeight()
            * math.min(1, INVENTORY_ROWS / math.max(1, #items))))
    end
    panel.syncingInventoryScroll = false
end

local function CreateInventory(panel)
    Label(panel, 0, 0, 320, "Sellable inventory", 12, Palette.gold)
    Label(panel, 0, -22, 285, "Item", 10, Palette.muted)
    local heading = Label(panel, 278, -22, 35, "Qty", 10, Palette.muted)
    heading:SetJustifyH("RIGHT")
    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -40)
    list:SetSize(316, INVENTORY_ROWS * INVENTORY_ROW_HEIGHT)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) ScrollInventory(-3 * delta) end)
    panel.inventoryRows = {}
    for i = 1, INVENTORY_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0,
            -(i - 1) * INVENTORY_ROW_HEIGHT)
        row:SetSize(316, INVENTORY_ROW_HEIGHT)
        Module:StyleListRow(row)
        row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(1, 0.84, 0, 0.12)
        row.selected:Hide()
        row.icon = Components:CreateItemSlot(row, {
            frameType = "Frame", size = 22, metallic = true,
            highlight = false, count = false,
        })
        row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
        row.icon:EnableMouse(false)
        row.name = Label(row, 29, -7, 247, "", 10)
        row.name:SetWordWrap(false)
        row.count = Label(row, 278, -7, 35, "", 10)
        row.count:SetJustifyH("RIGHT")
        row:RegisterForClicks("LeftButtonUp")
        row:SetScript("OnClick", function(self)
            local item = self.item
            if not item then return end
            if Module:HandleItemRowModifier(item) then return end
            local live = ReadSlot(item.bag, item.slot)
            if not SameSelection(item, live) then
                Module.sellInventoryDirty = true
                Module:SetStatus("Inventory changed. Select the item again.")
                return
            end
            Module:SelectSellSlot(item.bag, item.slot)
        end)
        row:SetScript("OnEnter", function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:SetHyperlink(self.item.link)
            GameTooltip:Show()
            Module:PositionItemTooltip()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta)
            ScrollInventory(-3 * delta)
        end)
        row:Hide()
        panel.inventoryRows[i] = row
    end
    local slider = CreateFrame("Slider", nil, panel)
    slider:SetOrientation("VERTICAL")
    slider:SetPoint("TOPLEFT", list, "TOPRIGHT", 3, 0)
    slider:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 3, 0)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    Components:StyleScrollBar(slider)
    slider:SetScript("OnValueChanged", function(_, value)
        if panel.syncingInventoryScroll then return end
        panel.inventoryOffset = math.floor(value + 0.5)
        Module:RenderSellInventory()
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta)
        ScrollInventory(-3 * delta)
    end)
    panel.inventoryScroll = slider
    panel.inventoryCount = Label(panel, 0, -438, 325, "", 10, Palette.muted)
    -- Explain the local eligibility filters without spamming chat.
    local diagnostic = CreateFrame("Frame", nil, panel)
    diagnostic:SetAllPoints(panel.inventoryCount)
    diagnostic:EnableMouse(true)
    diagnostic:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Inventory eligibility")
        for reason, count in pairs(panel.inventoryRejected or {}) do
            GameTooltip:AddLine(count .. " - " .. reason, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    diagnostic:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Module:CreateSellPanel(frame)
    local panel = CreateFrame("Frame", nil, frame)
    local inset = Styles.Metrics.windowContentInset
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -94)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, 12)
    panel.building = true
    frame.sellPanel = panel
    CreateInventory(panel)
    Label(panel, 340, 0, 575,
        "Shift-click a bag item or select one from the list.", 11, Palette.muted)
    panel.icon = Components:CreateItemDisplayButton(panel, {
        metallic = true, size = 42, frameColor = GOLD,
    })
    panel.icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 340, -26)
    panel.name = Label(panel, 392, -30, 570, "No item selected", 14)
    panel.name:SetWordWrap(false)
    panel.stock = Label(panel, 392, -51, 410, "", 10, Palette.muted)
    panel.refresh = Button(panel, 340, -82, 62, "Refresh", function()
        Module:RefreshSellMarket()
    end)
    panel.undercutMode = false
    panel.priceMode = Button(panel, 407, -82, 82, "Match Price", function()
        local base, source = panel.priceBase, panel.priceSource
        panel.undercutMode = not panel.undercutMode
        Module.sellArmed = nil
        if base and not ApplySellPrice(panel, base, source) then
            -- Never leave a stale price armed after an impossible undercut.
            panel.price:SetText("")
        end
        Module:UpdateSellControls()
    end)
    panel.priceMode:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(panel.undercutMode and "Undercut" or "Match Price")
        GameTooltip:AddLine("Click to switch pricing mode.", 1, 1, 1, true)
        GameTooltip:AddLine("Applies to the selected market or Usual row.",
            1, 1, 1, true)
        GameTooltip:AddLine("Undercut: 1 copper for commodities; 1 silver otherwise.",
            1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel.priceMode:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.clear = Button(panel, 494, -82, 50, "Clear", function()
        Module:ClearSellSelection()
        Module:UpdateSellControls()
    end)
    Label(panel, 340, -124, 195, "Market prices / unit", 12, Palette.gold)
    local columns = {
        { key = "price", title = "Price", x = 2, width = 87 },
        { key = "quantity", title = "Qty", x = 92, width = 42 },
        { key = "percent", title = "% Usual", x = 137, width = 52 },
    }
    for _, col in ipairs(columns) do
        local label = Label(panel, 340 + col.x, -146, col.width,
            col.title, 10, Palette.muted)
        label:SetJustifyH("RIGHT")
    end
    local market = CreateFrame("Frame", nil, panel)
    market:SetPoint("TOPLEFT", panel, "TOPLEFT", 340, -163)
    market:SetSize(190, 10 * 20)
    panel.tiers = {}
    local function ScrollTiers(delta)
        panel.tierOffset = (panel.tierOffset or 0) - delta * 3
        Module:UpdateSellControls()
    end
    market:EnableMouse(true)
    market:EnableMouseWheel(true)
    market:SetScript("OnMouseWheel", function(_, delta) ScrollTiers(delta) end)
    for i = 1, 10 do
        local row = CreateFrame("Button", nil, market)
        row:SetPoint("TOPLEFT", market, "TOPLEFT", 0, -(i - 1) * 20)
        row:SetSize(190, 20)
        Module:StyleListRow(row)
        row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(1, 0.84, 0, 0.16)
        row.selected:Hide()
        row.cells = {}
        for _, col in ipairs(columns) do
            local label = Label(row, col.x, -4, col.width, "", 10)
            label:SetJustifyH("RIGHT")
            row.cells[col.key] = label
        end
        row:RegisterForClicks("LeftButtonUp")
        row:SetScript("OnClick", function(self)
            if self.price and not Module.sellPost then
                ApplySellPrice(panel, self.price, "tier")
            end
        end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) ScrollTiers(delta) end)
        row:Hide()
        panel.tiers[i] = row
    end
    local slider = CreateFrame("Slider", nil, panel)
    slider:SetOrientation("VERTICAL")
    slider:SetPoint("TOPLEFT", market, "TOPRIGHT", 3, 0)
    slider:SetPoint("BOTTOMLEFT", market, "BOTTOMRIGHT", 3, 0)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    Components:StyleScrollBar(slider)
    slider:SetScript("OnValueChanged", function(_, value)
        if panel.syncingTiers then return end
        panel.tierOffset = math.floor(value + 0.5)
        Module:UpdateSellControls()
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta) ScrollTiers(delta) end)
    panel.tierScroll = slider
    panel.extra = Label(panel, 340, -367, 194, "", 10, Palette.muted)
    -- Pinned historical reference, separate from actual market supply.
    local reference = CreateFrame("Button", nil, panel)
    reference:SetPoint("TOPLEFT", panel, "TOPLEFT", 340, -386)
    reference:SetSize(190, 18)
    Module:StyleListRow(reference)
    reference.stripe:SetShown(true)
    reference.selected = reference:CreateTexture(nil, "BACKGROUND", nil, 1)
    reference.selected:SetAllPoints()
    reference.selected:SetColorTexture(1, 0.84, 0, 0.16)
    reference.selected:Hide()
    reference.priceLabel = Label(reference, 2, -3, 87, "", 10, Palette.gold)
    reference.priceLabel:SetJustifyH("RIGHT")
    local label = Label(reference, 92, -3, 42, "Usual", 10, Palette.muted)
    label:SetJustifyH("RIGHT")
    reference.percent = Label(reference, 137, -3, 52, "", 10, Palette.gold)
    reference.percent:SetJustifyH("RIGHT")
    reference:RegisterForClicks("LeftButtonUp")
    reference:SetScript("OnClick", function(self)
        if self.price and not Module.sellPost then
            ApplySellPrice(panel, self.price, "usual")
        end
    end)
    panel.usualRow = reference
    Label(panel, 620, -82, 280, "Create auction", 12, Palette.gold)
    Label(panel, 620, -113, 90, "Quantity")
    panel.quantity = Input(panel, 715, -108, 72, true)
    panel.quantity:SetText("1")
    panel.max = Button(panel, 794, -108, 65, "Max", function()
        local selection = Module.sellSelection
        local live = selection and ReadSlot(selection.bag, selection.slot)
        if selection and SameSelection(selection, live) then
            panel.quantity:SetText(tostring(live.max))
        end
    end)
    Label(panel, 620, -147, 90, "Price / unit")
    panel.price = Input(panel, 715, -142, 144, false)
    panel.price:HookScript("OnTextChanged", function(_, userInput)
        if userInput then
            panel.priceBase, panel.priceSource = nil, nil
            Module:UpdateSellControls()
        end
    end)
    Label(panel, 620, -201, 100, "Duration")
    panel.duration, panel.durations = 2, {}
    for i, name in ipairs(DURATIONS) do
        local index = i
        panel.durations[i] = Button(panel, 620 + (i - 1) * 81,
            -218, 77, name, function()
                panel.duration = index
                Module.sellArmed = nil
                Module:UpdateSellControls()
            end)
    end
    panel.vendor = Label(panel, 620, -254, 250, "")
    panel.usual = Label(panel, 620, -275, 250, "")
    panel.suggested = Label(panel, 620, -296, 250, "")
    panel.total = Label(panel, 620, -322, 250, "")
    panel.deposit = Label(panel, 620, -343, 250, "")
    panel.warning = Label(panel, 620, -365, 250, "", 11, Palette.gold)
    panel.warning:SetWordWrap(true)
    panel.reason = Label(panel, 340, -407, 380, "", 10, Palette.muted)
    panel.reason:SetWordWrap(true)
    panel.post = Button(panel, 735, -407, 128, "Post", function()
        Module:BeginSell()
    end)
    panel.building = false
    panel:Hide()
end

function Module:UpdateSellControls()
    local panel = self.frame and self.frame.sellPanel
    if not panel or panel.building or self.page ~= "Sell" then return end
    if self.sellInventoryDirty or not panel.inventory then
        self:RefreshSellInventory()
    end
    self:RenderSellInventory()
    local selection, pending = self.sellSelection, self.sellPost
    local editable = self.ahOpen and not self.nativeMode and not self.job
        and not self.purchase and not pending and not self.queryUncertain
        and not InCombatLockdown()
    panel.name:SetText(selection and selection.name or "No item selected")
    Styles:SetTextColor(panel.name, selection and self:ItemRarityColor(
        selection.quality, selection.link or selection.itemID) or Palette.text)
    Components:SetItemSlotData(panel.icon, selection and {
        link = selection.link, itemID = selection.itemID, icon = selection.icon,
        quality = selection.quality,
    } or {})
    local live = selection and ReadSlot(selection.bag, selection.slot)
    if selection and not SameSelection(selection, live) then live = nil end
    panel.stock:SetText(live and ("Available: " .. live.max
        .. (live.commodity and " (commodity)" or " (single item)")) or "")
    local vendor = live and live.vendor
    panel.vendor:SetText("Vendor / unit: " .. (vendor == 0 and "0c"
        or self:Money(vendor)))
    local history = selection and self:GetHistoryItem(selection)
    local usual = self:GetUsual(history)
    panel.usual:SetText("Usual / unit: " .. self:Money(usual))
    panel.suggested:SetText("Suggested / unit: "
        .. self:Money(selection and selection.suggested))
    local tiers = selection and selection.tiers or {}
    local maximum = math.max(0, #tiers - #panel.tiers)
    local offset = math.max(0, math.min(panel.tierOffset or 0, maximum))
    panel.tierOffset = offset
    local chosen = self:ParseSnipePrice(panel.price:GetText())
    for i, row in ipairs(panel.tiers) do
        local tier = tiers[offset + i]
        row.price = tier and tier.price or nil
        row:SetShown(tier ~= nil)
        if tier then
            self:SetListRowStripe(row, offset + i)
            local selected = panel.priceBase and panel.priceSource == "tier"
                and panel.priceBase == tier.price
                or not panel.priceBase and chosen == tier.price
            row.selected:SetShown(selected == true)
            row.cells.price:SetText(self:Money(tier.price))
            row.cells.quantity:SetText(tostring(tier.quantity))
            local percent = usual and usual > 0
                and math.floor(tier.price / usual * 100 + 0.5)
            row.cells.percent:SetText(percent and (percent .. "%") or "-")
            Styles:SetTextColor(row.cells.percent,
                self:PricePercentColor(percent))
            row:SetEnabled(editable == true)
        end
    end
    panel.syncingTiers = true
    local slider = panel.tierScroll
    slider:SetMinMaxValues(0, math.max(1, maximum))
    slider:SetValue(offset)
    slider:EnableMouse(maximum > 0)
    slider:SetAlpha(maximum > 0 and 1 or 0.45)
    local thumb = slider:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, slider:GetHeight()
            * math.min(1, #panel.tiers / math.max(1, #tiers))))
    end
    panel.syncingTiers = false
    panel.extra:SetText(#tiers > 0 and string.format("%d-%d / %d",
        offset + 1, math.min(#tiers, offset + #panel.tiers), #tiers)
        or selection and selection.marketComplete and "No current buyout offers."
        or "")
    panel.refresh:SetEnabled(editable == true and live ~= nil)
    panel.clear:SetEnabled(editable == true and selection ~= nil)
    panel.quantity:SetEnabled(editable == true and live ~= nil)
    panel.price:SetEnabled(editable == true and live ~= nil)
    panel.max:SetEnabled(editable == true and live ~= nil)
    local priceEditable = editable == true and live ~= nil
    Components:SetButtonText(panel.priceMode,
        panel.undercutMode and "Undercut" or "Match Price")
    Components:SetButtonSelected(panel.priceMode, panel.undercutMode)
    panel.priceMode:SetEnabled(editable == true)
    local reference = panel.usualRow
    reference.price = usual and usual > 0 and usual or nil
    reference.priceLabel:SetText(self:Money(reference.price))
    reference.percent:SetText(reference.price and "100%" or "-")
    Styles:SetTextColor(reference.percent,
        self:PricePercentColor(reference.price and 100))
    reference.selected:SetShown(reference.price ~= nil
        and (panel.priceBase and panel.priceSource == "usual"
            and panel.priceBase == reference.price
            or not panel.priceBase and chosen == reference.price))
    reference:SetEnabled(priceEditable and reference.price ~= nil)
    for i, button in ipairs(panel.durations) do
        Components:SetButtonSelected(button, i == panel.duration)
        button:SetEnabled(editable == true)
    end
    local plan, reason = SellPlan(pending ~= nil)
    panel.total:SetText("Total: " .. self:Money(plan and plan.total))
    panel.deposit:SetText("Deposit: " .. (plan and plan.deposit == 0
        and "0c" or self:Money(plan and plan.deposit)))
    local warning = selection and selection.bait
        and "Possible bait listing: cheap outlier ignored." or ""
    if plan and plan.low then
        warning = "Vendor pays more! " .. self:Money(plan.live.vendor) .. "/unit."
    elseif plan and plan.risky then
        warning = "Warning: price is below the filtered market suggestion."
    elseif plan and plan.unknownVendor then
        warning = "Vendor price unknown; verify before posting."
    end
    panel.warning:SetText(warning)
    Styles:SetTextColor(panel.warning, plan and plan.low
        and { 1, 0.28, 0.28, 1 } or { 1, 0.66, 0.25, 1 })
    local confirming = pending and pending.phase == "confirm"
    local ready = plan and (confirming and self:CanRequest(0)
        or not pending and self:CanRequest(1))
    Components:SetButtonText(panel.post, confirming and "Confirm Post"
        or pending and "Waiting..." or self.sellArmed and "Post anyway" or "Post")
    panel.post:SetEnabled(ready == true)
    panel.reason:SetText(pending and (confirming
        and "Server confirmation required." or "Waiting for posting result.")
        or reason or (not ready and "Waiting for auction house readiness." or ""))
end
