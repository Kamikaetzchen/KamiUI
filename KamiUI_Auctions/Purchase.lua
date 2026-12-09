local UI = KamiUI
local Module = UI:GetModule("Auctions")

local function API(name, ...)
    local fn = C_AuctionHouse and C_AuctionHouse[name]
    if type(fn) ~= "function" then return nil end
    return UI:SafeCall(fn, ...)
end

local function Table(value)
    return UI:CanAccessValue(value) and type(value) == "table"
end

local function External(result)
    return UI:CanAccessValue(result.containsOwnerItem)
        and result.containsOwnerItem == false
        and UI:CanAccessValue(result.containsAccountItem)
        and result.containsAccountItem == false
end

local function PositiveInteger(value)
    return Module:IsNumber(value) and value > 0 and value % 1 == 0
end

local function Affordable(total)
    local money = UI:SafeCall(GetMoney)
    return Module:IsNumber(money) and money >= total
end

-- Only a complete current detail result can authorize a purchase.
function Module:PurchasePlan(quantity, selected)
    local snapshot = self.purchaseSnapshot
    if self.purchaseBlocked or not self.ahOpen or self.job
        or self.queryUncertain or not snapshot
        or snapshot.rows ~= self.results or not self.detailItem
        or self.page ~= "Browse"
        or snapshot.scope ~= self:GetMarketKey()
        or not PositiveInteger(quantity) then return nil end
    local request = snapshot.request
    local plan = {
        request = request, quantity = quantity, scope = snapshot.scope,
        commodity = request.commodity, name = request.row.name,
    }
    if request.commodity then
        local remaining, total, available = quantity, 0, 0
        -- Scanner rows are sorted by price, independent of UI sorting.
        for _, row in ipairs(snapshot.rows) do
            local qty = row.buyable or 0
            available = available + qty
            local take = math.min(qty, remaining)
            total = total + take * row.price
            remaining = remaining - take
        end
        if remaining > 0 or total <= 0 then return nil, available end
        plan.total, plan.available = total, available
    else
        if quantity ~= 1 or not selected or not selected.auctionID
            or selected.buyable ~= 1 then return nil end
        local found = false
        for _, row in ipairs(snapshot.rows) do
            if row == selected then found = true; break end
        end
        if not found then return nil end
        plan.auctionID = selected.auctionID
        plan.link = selected.link
        plan.total, plan.available = selected.price, 1
    end
    return plan, plan.available
end

-- Re-read the current native buffer before submitting. Do not rely on
-- stale historical prices, row indices or an inferred auction identity.
local function CheckLive(plan)
    local request = plan.request
    if request.commodity then
        local full = API("HasFullCommoditySearchResults", request.id)
        if not UI:CanAccessValue(full) or full ~= true then return false end
        local n = API("GetNumCommoditySearchResults", request.id)
        if not PositiveInteger(n) then return false end
        local tiers = {}
        for index = 1, n do
            local result = API("GetCommoditySearchResultInfo",
                request.id, index)
            if not Table(result) or not Module:IsNumber(result.itemID)
                or result.itemID ~= request.id
                or not PositiveInteger(result.quantity)
                or not PositiveInteger(result.unitPrice) then return false end
            if External(result) and Module:IsNumber(result.numOwnerItems)
                and result.numOwnerItems == 0 then
                tiers[#tiers + 1] = {
                    price = result.unitPrice, quantity = result.quantity,
                }
            end
        end
        table.sort(tiers, function(a, b) return a.price < b.price end)
        local remaining, total = plan.quantity, 0
        for _, tier in ipairs(tiers) do
            local take = math.min(remaining, tier.quantity)
            total = total + take * tier.price
            remaining = remaining - take
            if remaining == 0 then break end
        end
        return remaining == 0 and total <= plan.total
    end
    local full = API("HasFullItemSearchResults", request.key)
    if not UI:CanAccessValue(full) or full ~= true then return false end
    local count = API("GetNumItemSearchResults", request.key)
    if not PositiveInteger(count) then return false end
    local _, signature = Module:CopyItemKey(request.key)
    for index = 1, count do
        local result = API("GetItemSearchResultInfo", request.key, index)
        if Table(result) and Module:IsNumber(result.auctionID)
            and result.auctionID == plan.auctionID then
            local _, liveSignature = Module:CopyItemKey(result.itemKey)
            return signature ~= nil and signature == liveSignature
                and External(result)
                and Module:IsNumber(result.quantity) and result.quantity == 1
                and Module:IsNumber(result.buyoutAmount)
                and result.buyoutAmount == plan.total
                and Module:IsString(result.itemLink)
                and result.itemLink == plan.link
        end
    end
    return false
end

function Module:RefreshPurchaseResults(plan, message)
    self.purchaseSnapshot = nil
    self.results = {}
    self.selected = nil
    self:SetStatus(message)
    if self.Refresh then self:Refresh() end
    if self.ahOpen and not self.job
        and self:GetMarketKey() == plan.scope and self.detailItem then
        -- Keep the original Back navigation and refresh only the detail.
        self:StartJob("detail", plan.request)
    end
end

function Module:FinishPurchase(plan, message, uncertain, refresh)
    if self.purchase ~= plan then return end
    self.purchase = nil
    if uncertain then
        -- Generic AH errors can occur after a successful purchase.
        -- Never permit a duplicate retry until the player has checked.
        self.purchaseBlocked = true
        self.purchaseSnapshot = nil
        self.results = {}
        self.selected = nil
        self:SetStatus(message .. " Check mail/gold; reload before buying again.")
        if self.Refresh then self:Refresh() end
    elseif refresh then
        self:RefreshPurchaseResults(plan, message)
    else
        self:SetStatus(message)
    end
end

function Module:CancelPurchase()
    local plan = self.purchase
    if not plan or plan.phase == "submitted" then return end
    local wasCommodity = plan.commodity
    self.purchase = nil
    if wasCommodity then API("CancelCommoditiesPurchase") end
    self:RefreshPurchaseResults(plan, "Purchase canceled.")
end

local function Watch(plan, seconds, submitted)
    C_Timer.After(seconds, function()
        if Module.purchase ~= plan
            or (plan.phase == "submitted") ~= submitted then return end
        if submitted then
            Module:FinishPurchase(plan, "Purchase outcome unknown.", true)
        else
            Module:CancelPurchase()
        end
    end)
end

function Module:BeginPurchase(quantity, selected)
    if self.purchase or not self:CanRequest() then return end
    local plan = self:PurchasePlan(quantity, selected)
    if not plan or not Affordable(plan.total) then return end
    if not CheckLive(plan) then
        self:RefreshPurchaseResults(plan, "Offer changed; refreshing.")
        return
    end
    if plan.commodity then
        if type(C_AuctionHouse.StartCommoditiesPurchase) ~= "function"
            or not self:ReservePurchaseRequest() then return end
        self.purchase = plan
        plan.phase = "waiting"
        -- Do not disable the clicked button or change focus before
        -- the restricted call. Record the state first so synchronous
        -- events can identify the pending quote.
        self.status = "Requesting purchase quote..."
        Watch(plan, 15, false)
        C_AuctionHouse.StartCommoditiesPurchase(
            plan.request.id, plan.quantity)
        if self.UpdateControls then self:UpdateControls() end
    else
        self.purchase = plan
        plan.phase = "quoted"
        plan.quoteTotal = plan.total
        self:SetStatus("Confirm the selected auction buyout.")
        Watch(plan, 15, false)
    end
end

function Module:ConfirmPurchase()
    local plan = self.purchase
    if not plan or plan.phase ~= "quoted" or not self.ahOpen
        or self.page ~= "Browse" or not self:CanRequest()
        or self:GetMarketKey() ~= plan.scope
        or not Affordable(plan.quoteTotal) then return end
    if plan.commodity then
        local remaining = API("GetQuoteDurationRemaining")
        if not Module:IsNumber(remaining) or remaining <= 0 then
            self:CancelPurchase()
            return
        end
    elseif not CheckLive(plan) then
        self:FinishPurchase(plan, "Auction changed.", false, true)
        return
    end
    if plan.commodity then
        if type(C_AuctionHouse.ConfirmCommoditiesPurchase) ~= "function" then
            return
        end
    elseif type(C_AuctionHouse.PlaceBid) ~= "function" then
        return
    end
    if not self:ReservePurchaseRequest() then return end
    plan.phase = "submitted"
    self.status = "Waiting for purchase result..."
    Watch(plan, 15, true)
    -- Only explicit button clicks can reach these direct API calls.
    if plan.commodity then
        C_AuctionHouse.ConfirmCommoditiesPurchase(
            plan.request.id, plan.quantity)
    else
        C_AuctionHouse.PlaceBid(plan.auctionID, plan.total)
    end
    if self.UpdateControls then self:UpdateControls() end
end

function Module:OnPurchaseAHClosed()
    local plan = self.purchase
    if not plan then return end
    if plan.phase == "submitted" then
        self:FinishPurchase(plan, "AH closed during purchase.", true)
    else
        self.purchase = nil
        if plan.commodity then API("CancelCommoditiesPurchase") end
    end
end

UI:RegisterEvent("COMMODITY_PRICE_UPDATED", function(_, unit, total)
    local plan = Module.purchase
    if not plan or not plan.commodity or plan.phase == "submitted" then
        return
    end
    if not PositiveInteger(unit) or not PositiveInteger(total)
        or total > plan.total or not Affordable(total) then
        Module:CancelPurchase()
        return
    end
    plan.quoteTotal = total
    plan.phase = "quoted"
    Module:SetStatus("Confirm quoted purchase price.")
end)

UI:RegisterEvent("COMMODITY_PRICE_UNAVAILABLE", function()
    local plan = Module.purchase
    if plan and plan.commodity and plan.phase ~= "submitted" then
        Module:CancelPurchase()
    end
end)

UI:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED", function()
    local plan = Module.purchase
    if plan and plan.commodity and plan.phase == "submitted" then
        Module:FinishPurchase(plan, "Purchase successful.", false, true)
    end
end)

UI:RegisterEvent("COMMODITY_PURCHASE_FAILED", function()
    local plan = Module.purchase
    if plan and plan.commodity and plan.phase == "submitted" then
        Module:FinishPurchase(plan, "Purchase failed or unconfirmed.", true)
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
    local plan = Module.purchase
    if plan and not plan.commodity and plan.phase == "submitted"
        and Module:IsNumber(auctionID) and auctionID == plan.auctionID then
        Module:FinishPurchase(plan, "Purchase successful.", false, true)
    end
end)

local function PurchaseError()
    local plan = Module.purchase
    if not plan then return end
    if plan.phase == "submitted" then
        Module:FinishPurchase(plan, "Purchase returned an AH error.", true)
    else
        Module:CancelPurchase()
    end
end
UI:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", PurchaseError)
UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", PurchaseError)

UI:RegisterEvent("ADDON_ACTION_BLOCKED", function(_, addon)
    if not Module:IsString(addon) or addon ~= "KamiUI_Auctions" then
        return
    end
    local plan = Module.purchase
    if not plan then return end
    if plan.phase == "submitted" then
        Module:FinishPurchase(plan, "Purchase action blocked.", true)
    else
        -- No payment submitted. Release the quote, but do not
        -- automatically reattempt a protected action.
        Module.purchase = nil
        if plan.commodity then API("CancelCommoditiesPurchase") end
        Module:RefreshPurchaseResults(plan, "Purchase quote blocked.")
    end
end)
