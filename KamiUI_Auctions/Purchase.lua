local UI = KamiUI
local Module = UI:GetModule("Auctions")

local Clock = GetTimePreciseSec or GetTime
local FAILED_REFRESH_DELAY = 0.5

-- Diagnostics are session-only and off by default. A purchase keeps
-- the setting it had at the click so its trace is internally consistent.
UI:RegisterCommand("auctions", "debug", function(mode)
    if mode == "on" then
        Module.purchaseDebug = true
    elseif mode == "off" then
        Module.purchaseDebug = false
    elseif not mode then
        Module.purchaseDebug = not Module.purchaseDebug
    else
        print("|cffffd700KamiUI Auctions|r Usage: /kami auctions debug [on|off]")
        return
    end
    print("|cffffd700KamiUI Auctions|r Purchase debug "
        .. (Module.purchaseDebug and "enabled." or "disabled."))
end, "Toggle verbose purchase diagnostics (session only).")

local function Milliseconds(first, last)
    if not first or not last then return "-" end
    return tostring(math.floor(math.max(0, last - first) * 1000 + 0.5))
        .. "ms"
end

local function QuoteRemaining()
    local fn = C_AuctionHouse and C_AuctionHouse.GetQuoteDurationRemaining
    if type(fn) ~= "function" then return nil end
    local value = UI:SafeCall(fn)
    if Module:IsNumber(value) then return value end
end

local function Seconds(value)
    if not Module:IsNumber(value) then return "-" end
    return string.format("%.3fs", value)
end

local function EstimatedRemaining(plan, now)
    if not plan.quoteDeadline then return nil end
    return math.max(0, plan.quoteDeadline - now)
end

-- Native AH events are shared, not uniquely correlated with our quote.
local function TraceEvent(plan, event, ...)
    if not plan or not plan.debug or not plan.clickedAt then return end
    plan.trace = plan.trace or {}
    if #plan.trace >= 32 then return end
    local args = {}
    for i = 1, math.min(select("#", ...), 4) do
        local value = select(i, ...)
        local kind = type(value)
        if UI:CanAccessValue(value) and (kind == "number"
            or kind == "string" or kind == "boolean") then
            args[#args + 1] = tostring(value)
        else
            args[#args + 1] = "-"
        end
    end
    local now = Clock()
    local quote = ""
    if plan.commodity and plan.quoteAt then
        local remaining = QuoteRemaining()
        quote = " | Quote left: " .. Seconds(remaining)
            .. " | Est: " .. Seconds(EstimatedRemaining(plan, now))
    end
    plan.trace[#plan.trace + 1] = Milliseconds(plan.foundAt, now)
        .. " " .. (plan.phase or "preflight") .. " " .. event
        .. (#args > 0 and ("(" .. table.concat(args, ",") .. ")") or "")
        .. quote
end

-- One compact chat line per clicked purchase, followed by optional
-- diagnostics. Never infer a successful purchase from a quote alone.
local function ReportTiming(plan, outcome)
    if plan.timingReported or not plan.clickedAt then return end
    plan.timingReported = true
    local prefix = plan.sniper and "KamiUI Sniper" or "KamiUI Auctions"
    local message = outcome
    if outcome == "Purchase successful." then
        local total = plan.commodity and plan.quoteTotal or plan.total
        message = "|cff45cc65Purchased for|r " .. Module:Money(total)
        if plan.quantity > 1 then
            message = message .. " total"
        end
        if plan.sniper and not plan.strict and total > plan.total then
            message = message .. " (within max)"
        end
    elseif outcome == "Price increased." then
        message = "|cffffaa40Price increased|r ("
            .. Module:Money(plan.total) .. " -> "
            .. Module:Money(plan.quoteTotal) .. " total)"
        if plan.maximum and Module:IsNumber(plan.quoteUnit)
            and plan.quoteUnit > plan.maximum then
            message = message .. "; " .. Module:Money(plan.quoteUnit)
                .. "/unit exceeds " .. Module:Money(plan.maximum)
        end
    elseif outcome == "Purchase failed." then
        message = "|cffff6666Purchase failed.|r"
    else
        message = "|cffffaa40" .. outcome .. "|r"
    end
    print(string.format("|cffffd700%s|r %s x%d - %s",
        prefix, plan.name or "Item", plan.quantity, message))
    if not plan.debug then return end
    -- Client-observed intervals, not pure network latency.
    local finished = Clock()
    print(string.format(
        "|cffffd700KamiUI Auctions|r %s x%d [%s] | Preflight: %s"
        .. " | Quote: %s | Confirm: %s | Result: %s | Total: %s",
        plan.name or "Item", plan.quantity, outcome,
        Milliseconds(plan.clickedAt, plan.requestAt),
        Milliseconds(plan.commodity and plan.requestAt, plan.quoteAt),
        Milliseconds(plan.quoteAt, plan.submittedAt),
        Milliseconds(plan.submittedAt, finished),
        Milliseconds(plan.clickedAt, finished)))
    if plan.sniper then
        local function Copper(value)
            return Module:IsNumber(value) and tostring(value) .. "c" or "-"
        end
        print(string.format(
            "|cffffd700KamiUI Sniper|r Found->Button: %s"
            .. " | Button->Click: %s | Found->Click: %s"
            .. " | Found->Quote: %s | Expected total: %s"
            .. " | Quoted total: %s | Quoted unit: %s | Max/unit: %s"
            .. " | Strict: %s | Total cap: %s",
            Milliseconds(plan.foundAt, plan.readyAt),
            Milliseconds(plan.readyAt, plan.clickedAt),
            Milliseconds(plan.foundAt, plan.clickedAt),
            Milliseconds(plan.foundAt, plan.quoteAt),
            Copper(plan.total), Copper(plan.quoteTotal),
            Copper(plan.quoteUnit), Copper(plan.maximum),
            tostring(plan.strict), Copper(plan.ceiling)))
        print("|cffffd700KamiUI Queue|r Native ready at click: "
            .. tostring(plan.nativeReadyAtClick)
            .. " | At quote call: " .. tostring(plan.nativeReadyAtRequest)
            .. " | Found->NativeReady: "
            .. Milliseconds(plan.foundAt, plan.nativeReadyAt))
    end
    if plan.commodity then
        print("|cffffd700KamiUI Quote|r At receive: "
            .. Seconds(plan.quoteRemainingAtReceive)
            .. " | Before confirm: " .. Seconds(plan.quoteRemainingAtConfirm)
            .. " | At outcome: " .. Seconds(QuoteRemaining())
            .. " | Est at outcome: "
            .. Seconds(EstimatedRemaining(plan, finished)))
        print(string.format(
            "|cffffd700KamiUI Clicks|r Quote calls: %d | Confirm calls: %d"
            .. " | Ignored extra clicks: %d | Extra quote events: %d",
            plan.quoteCalls or 0, plan.confirmCalls or 0,
            plan.ignoredClicks or 0, plan.extraQuoteEvents or 0))
    end
    if plan.trace then
        for _, entry in ipairs(plan.trace) do
            print("|cffffd700KamiUI AH|r " .. entry)
        end
    end
end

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

local function QuoteWithinLimit(plan, unit, total)
    return PositiveInteger(unit) and PositiveInteger(total)
        and total <= (plan.ceiling or plan.total)
        and (not plan.maximum or unit <= plan.maximum)
end

local function Affordable(total)
    local money = UI:SafeCall(GetMoney)
    return Module:IsNumber(money) and money >= total
end

-- Only a complete current detail result can authorize a purchase.
function Module:PurchasePlan(quantity, selected)
    local snapshot = self.purchaseSnapshot
    if self.purchaseBlocked or not self.ahOpen or self.nativeMode
        or self.sellPost or self.job or self.queryUncertain or not snapshot or snapshot.purchaseStarted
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
        local sniper = self.sniper
        if sniper then
            local _, signature = self:CopyItemKey(request.key)
            if snapshot.scope ~= sniper.scope
                or signature ~= sniper.signature
                or quantity ~= sniper.remaining then return nil end
            plan.sniper, plan.maximum = sniper, sniper.maximum
            plan.strict = sniper.strict ~= false
        end
        local remaining, total, available = quantity, 0, 0
        -- Scanner rows are sorted by price, independent of UI sorting.
        for _, row in ipairs(snapshot.rows) do
            if not plan.maximum or row.price <= plan.maximum then
                local qty = row.buyable or 0
                available = available + qty
                local take = math.min(qty, remaining)
                total = total + take * row.price
                remaining = remaining - take
            end
        end
        if total <= 0 or (remaining > 0 and not sniper) then
            return nil, available
        end
        plan.quantity = quantity - remaining
        plan.total, plan.available = total, available
        -- Non-strict is an explicit opt-in to a higher total up to the
        -- average unit cap. Never enlarge the clicked quantity.
        plan.ceiling = plan.sniper and not plan.strict
            and plan.maximum * plan.quantity or plan.total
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
                and result.numOwnerItems == 0
                and (not plan.maximum or result.unitPrice <= plan.maximum) then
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
        return remaining == 0 and total <= (plan.ceiling or plan.total)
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

function Module:RefreshPurchaseResults(plan, message, bought, delay)
    self.purchaseSnapshot = nil
    self.results = {}
    self.selected = nil
    self.purchaseNotice = not bought
        and (message .. " Nothing bought. Refreshing prices...") or nil
    self:SetStatus(message)
    if self.Refresh then self:Refresh() end
    if self.ahOpen and not self.closingAH and not self.job
        and self:GetMarketKey() == plan.scope and self.detailItem then
        -- Keep the original Back navigation and quantity.
        if self:StartJob("detail", plan.request, delay) then
            if not bought then self.job.purchaseRefresh = message end
            if plan.sniper and self.sniper == plan.sniper then
                self.job.sniper = plan.sniper
            end
            return
        end
    end
    if not bought then
        self.purchaseNotice = message .. " Nothing bought. Refresh unavailable."
        if self.UpdateControls then self:UpdateControls() end
    end
end

function Module:FinishPurchase(plan, message, uncertain, refresh)
    if self.purchase ~= plan then return end
    self.purchase = nil
    ReportTiming(plan, uncertain
        and (message .. " Outcome unknown; check mail/gold before unlocking.")
        or message)
    if uncertain then
        -- Generic AH errors can occur after a successful purchase.
        -- Never permit a duplicate retry until the player has checked.
        self.purchaseBlocked = true
        self.blockedPurchase = plan
        self.purchaseUnlockArmed = nil
        if self.sniper then
            self:StopSniping("Sniping stopped: Purchase outcome unknown.", true)
        end
        self.purchaseNotice = "Purchase outcome unknown. Check mail and gold."
        self.purchaseSnapshot = nil
        self.results = {}
        self.selected = nil
        self:SetStatus(message .. " Check mail/gold before unlocking.")
        if self.Refresh then self:Refresh() end
    elseif refresh then
        if self.OnSnipePurchaseSucceeded then
            self:OnSnipePurchaseSucceeded(plan)
        end
        self:RefreshPurchaseResults(plan, message, true)
    else
        self:SetStatus(message)
    end
end

-- Require manual reconciliation; never replay the old purchase.
function Module:UnlockPurchase()
    if not self.purchaseBlocked or not self.ahOpen or self.nativeMode
        or self.job or self.purchase or self.queryUncertain or self.page ~= "Browse" then
        return
    end
    if not self.purchaseUnlockArmed then
        self.purchaseUnlockArmed = true
        self.purchaseNotice = "Check mail and gold, then confirm unlock."
        if self.UpdateControls then self:UpdateControls() end
        return
    end
    local previous = self.blockedPurchase
    local snapshot = self.purchaseSnapshot
    local request = snapshot and snapshot.request
    if not request and previous and self.detailItem then
        local _, current = self:CopyItemKey(self.detailItem.itemKey)
        local _, blocked = self:CopyItemKey(previous.request.key)
        if current and current == blocked
            and self:GetMarketKey() == previous.scope then
            request = previous.request
        end
    end
    self.purchaseBlocked = nil
    self.blockedPurchase = nil
    self.purchaseUnlockArmed = nil
    self.purchaseSnapshot = nil
    self.purchaseNotice = nil
    self.sniperNotice = nil
    self.sniperError = false
    if self.detailItem then
        self.results = {}
        self.selected = nil
    end
    self:SetStatus("Purchases unlocked. Refresh or search before buying.")
    if self.Refresh then self:Refresh() end
    if request and self.detailItem then
        self:StartJob("detail", request)
    end
end

function Module:CancelPurchase(reason)
    local plan = self.purchase
    if not plan or plan.phase == "submitted" then return end
    local wasCommodity = plan.commodity
    self.purchase = nil
    ReportTiming(plan, reason or "Purchase canceled.")
    if wasCommodity then API("CancelCommoditiesPurchase") end
    self:RefreshPurchaseResults(plan, reason or "Purchase canceled.")
end

local function Watch(plan, seconds, submitted)
    C_Timer.After(seconds, function()
        if Module.purchase ~= plan
            or (plan.phase == "submitted") ~= submitted then return end
        if submitted then
            Module:FinishPurchase(plan, "Purchase outcome unknown.", true)
        else
            Module:CancelPurchase("Quote timed out.")
        end
    end)
end

function Module:BeginPurchase(quantity, selected)
    local clickedAt = Clock()
    if self.purchase then
        self.purchase.ignoredClicks = (self.purchase.ignoredClicks or 0) + 1
        return
    end
    local snapshot = self.purchaseSnapshot
    if not snapshot or snapshot.purchaseStarted then return end
    local plan = self:PurchasePlan(quantity, selected)
    if not plan or not Affordable(plan.total) then return end
    local allowQueue = plan.sniper ~= nil and plan.commodity == true
    local allowed, ready = self:CanPurchaseRequest(allowQueue)
    if not allowed then return end
    plan.clickedAt = clickedAt
    plan.foundAt = self.purchaseSnapshot.foundAt
    plan.readyAt = self.purchaseSnapshot.readyAt
    plan.nativeReadyAt = self.purchaseSnapshot.nativeReadyAt
    plan.nativeReadyAtClick = ready
    plan.debug = self.purchaseDebug == true
    self.purchaseNotice = nil
    if not CheckLive(plan) then
        ReportTiming(plan, "Offer changed.")
        self:RefreshPurchaseResults(plan, "Offer changed.")
        return
    end
    if plan.commodity then
        if type(C_AuctionHouse.StartCommoditiesPurchase) ~= "function" then
            return
        end
        local reserved, nativeReady = self:ReservePurchaseRequest(allowQueue)
        if not reserved then return end
        plan.nativeReadyAtRequest = nativeReady
        -- Consume this snapshot only once. Do not introduce a click
        -- delay; a fresh complete result can authorize the next click.
        snapshot.purchaseStarted = true
        self.purchase = plan
        plan.phase = "waiting"
        -- Do not disable the clicked button or change focus before
        -- the restricted call. Record the state first so synchronous
        -- events can identify the pending quote.
        self.status = "Requesting purchase quote..."
        Watch(plan, 15, false)
        plan.requestAt = Clock()
        -- Still execute directly on LeftButtonUp; only the native
        -- client decides whether to queue or drop this quote.
        plan.quoteCalls = 1
        C_AuctionHouse.StartCommoditiesPurchase(
            plan.request.id, plan.quantity)
        if self.UpdateControls then self:UpdateControls() end
    else
        -- A gear buyout already has an exact auction ID and price.
        -- It must stay on the original hardware click stack.
        if type(C_AuctionHouse.PlaceBid) ~= "function"
            or not self:ReservePurchaseRequest() then return end
        snapshot.purchaseStarted = true
        self.purchase = plan
        plan.phase = "submitted"
        self.status = "Waiting for purchase result..."
        Watch(plan, 15, true)
        plan.requestAt = Clock()
        plan.submittedAt = plan.requestAt
        C_AuctionHouse.PlaceBid(plan.auctionID, plan.total)
        if self.UpdateControls then self:UpdateControls() end
    end
end

-- ConfirmCommoditiesPurchase is not a hardware-restricted API in the
-- Forever documentation. It only completes an explicitly clicked,
-- immutable purchase plan after a server quote within the price cap.
function Module:TryConfirmCommodity(plan)
    if self.closingAH then return end
    if self.purchase ~= plan or not plan.commodity
        or plan.phase ~= "quoted" then return end
    if not self.ahOpen or self.page ~= "Browse"
        or self:GetMarketKey() ~= plan.scope
        or not QuoteWithinLimit(plan, plan.quoteUnit, plan.quoteTotal)
        or not Affordable(plan.quoteTotal) then
        self:CancelPurchase("Quote no longer valid.")
        return
    end
    local remaining = QuoteRemaining()
    plan.quoteRemainingAtConfirm = remaining
    if not Module:IsNumber(remaining) or remaining <= 0 then
        self:CancelPurchase("Quote expired.")
        return
    end
    if type(C_AuctionHouse.ConfirmCommoditiesPurchase) ~= "function" then
        self:CancelPurchase("Confirmation API unavailable.")
        return
    end
    -- The validated quote can be confirmed immediately, as in Aux.
    -- Do not wait for the query readiness gate or rolling local cap.
    -- Record the attempt so subsequent new requests remain throttled.
    self:AccountPurchaseConfirmation()
    plan.phase = "submitted"
    self.status = "Waiting for purchase result..."
    Watch(plan, 15, true)
    plan.submittedAt = Clock()
    plan.confirmCalls = 1
    C_AuctionHouse.ConfirmCommoditiesPurchase(
        plan.request.id, plan.quantity)
    if self.UpdateControls then self:UpdateControls() end
end

function Module:OnPurchaseAHClosed()
    local plan = self.purchase
    if not plan then return end
    if plan.phase == "submitted" then
        self:FinishPurchase(plan, "AH closed during purchase.", true)
    else
        self.purchase = nil
        ReportTiming(plan, "AH closed before submission.")
        if plan.commodity then API("CancelCommoditiesPurchase") end
    end
end

for _, name in ipairs({
    "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
}) do
    local ok = pcall(UI.RegisterEvent, UI, name, function(event, ...)
        local plan = Module.purchase
        if not plan or not plan.debug then return end
        if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY"
            and not plan.nativeReadyAt then
            plan.nativeReadyAt = Clock()
        end
        TraceEvent(plan, event, ...)
    end)
    if not ok then
        print("|cffffd700KamiUI AH|r Diagnostic event unavailable: " .. name)
    end
end

UI:RegisterEvent("COMMODITY_PRICE_UPDATED", function(_, unit, total)
    local plan = Module.purchase
    if not plan or not plan.commodity then return end
    if plan.phase ~= "waiting" then
        plan.extraQuoteEvents = (plan.extraQuoteEvents or 0) + 1
        TraceEvent(plan, "EXTRA_COMMODITY_PRICE_UPDATED", unit, total)
        return
    end
    plan.quoteAt = Clock()
    if plan.debug then
        plan.quoteRemainingAtReceive = QuoteRemaining()
        if Module:IsNumber(plan.quoteRemainingAtReceive) then
            plan.quoteDeadline = plan.quoteAt + plan.quoteRemainingAtReceive
        end
    end
    TraceEvent(plan, "COMMODITY_PRICE_UPDATED", unit, total)
    if not PositiveInteger(unit) or not PositiveInteger(total) then
        Module:CancelPurchase("Invalid quote.")
        return
    end
    -- Save the actual quote before any rejection for diagnostics.
    plan.quoteUnit, plan.quoteTotal = unit, total
    if not QuoteWithinLimit(plan, unit, total) then
        Module:CancelPurchase("Price increased.")
        return
    end
    if not Affordable(total) then
        Module:CancelPurchase("Not enough gold.")
        return
    end
    plan.phase = "quoted"
    -- No UI redraw between receiving the quote and confirming it.
    Module:TryConfirmCommodity(plan)
end)

UI:RegisterEvent("COMMODITY_PRICE_UNAVAILABLE", function()
    local plan = Module.purchase
    if plan and plan.commodity and plan.phase ~= "submitted" then
        TraceEvent(plan, "COMMODITY_PRICE_UNAVAILABLE")
        plan.quoteAt = Clock()
        Module:CancelPurchase("Price no longer available.")
    end
end)

UI:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED", function(event, ...)
    local plan = Module.purchase
    if plan and plan.commodity and plan.phase == "submitted" then
        TraceEvent(plan, event, ...)
        Module:FinishPurchase(plan, "Purchase successful.", false, true)
    end
end)

UI:RegisterEvent("COMMODITY_PURCHASE_FAILED", function(event, ...)
    local plan = Module.purchase
    if not plan or not plan.commodity then return end
    TraceEvent(plan, event, ...)
    if plan.phase == "submitted" then
        -- The explicit terminal failure is distinct from a missing
        -- outcome. Discard the consumed snapshot, keep the target
        -- quantity, and refresh. Never retry a purchase automatically.
        Module.purchase = nil
        ReportTiming(plan, "Purchase failed.")
        Module:RefreshPurchaseResults(plan, "Purchase failed.", false,
            FAILED_REFRESH_DELAY)
    else
        Module:CancelPurchase("Purchase quote failed.")
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
    local plan = Module.purchase
    if plan and not plan.commodity and plan.phase == "submitted"
        and Module:IsNumber(auctionID) and auctionID == plan.auctionID then
        Module:FinishPurchase(plan, "Purchase successful.", false, true)
    end
end)

local function PurchaseError(event, errorCode, ...)
    local plan = Module.purchase
    if not plan then return end
    TraceEvent(plan, event, errorCode, ...)
    if plan.phase == "submitted" then
        local errors = Enum and Enum.AuctionHouseError
        -- An explicit item-not-found rejection of the selected gear
        -- buyout means that listing is unavailable. Generic/internal
        -- errors do not establish whether payment happened.
        if not plan.commodity and event == "AUCTION_HOUSE_SHOW_ERROR"
            and errors and errors.ItemNotFound ~= nil
            and Module:IsNumber(errorCode)
            and errorCode == errors.ItemNotFound then
            Module.purchase = nil
            ReportTiming(plan, "Auction no longer available.")
            Module:RefreshPurchaseResults(plan, "Auction no longer available.")
        else
            Module:FinishPurchase(plan, "Purchase returned an AH error.", true)
        end
    else
        Module:CancelPurchase("Auction house refused the quote.")
    end
end
UI:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", PurchaseError)
UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", PurchaseError)

-- Passive context only: these errors may be unrelated to the purchase.
-- Do not infer success/failure or retry from a generic UI message.
UI:RegisterEvent("UI_ERROR_MESSAGE", function(event, ...)
    if Module.purchase then TraceEvent(Module.purchase, event, ...) end
end)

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
        ReportTiming(plan, "Purchase quote blocked.")
        if plan.commodity then API("CancelCommoditiesPurchase") end
        Module:RefreshPurchaseResults(plan, "Purchase quote blocked.")
    end
end)
