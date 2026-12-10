local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Clock = GetTimePreciseSec or GetTime
local DEAL_HOLD = 0.75
local SNIPE_POLL = 0.025

-- One compact money input; reject duplicates, reversed units, junk,
-- fractions and overflow. Missing denominations are zero.
function Module:ParseSnipePrice(value)
    if not self:IsString(value) then return nil end
    local rest = value:lower():match("^%s*(.-)%s*$")
    local order = { g = 1, s = 2, c = 3 }
    local factors = { g = 10000, s = 100, c = 1 }
    local previous, total = 0, 0
    while rest ~= "" do
        local digits, unit, tail = rest:match("^(%d+)%s*([gsc])%s*(.*)$")
        if not digits or order[unit] <= previous or #digits > 6 then
            return nil
        end
        local amount = tonumber(digits)
        if unit ~= "g" and amount > 99 then return nil end
        total = total + amount * factors[unit]
        previous, rest = order[unit], tail
    end
    if total > 0 then return total end
end

function Module:FormatSnipePrice(total)
    return string.format("%dg %02ds %02dc", math.floor(total / 10000),
        math.floor(total / 100) % 100, total % 100)
end

function Module:StopSniping(reason, failure)
    self.sniper = nil
    self.sniperNotice = reason
    self.sniperError = failure == true
    if self.UpdateControls then self:UpdateControls() end
end

-- Keep ownership of the one native query until its response arrives.
-- Never cancel an in-flight query by dropping Module.job.
function Module:ScheduleSnipe(session, delay)
    if self.sniper ~= session then return end
    local wait = delay or 0
    local due = GetTime() + wait
    if session.wakeAt and session.wakeAt <= due then return end
    -- A native ready/result event can advance a pending fallback poll.
    -- Superseded callbacks do nothing; the hold/readiness gates remain.
    local token = (session.wakeToken or 0) + 1
    session.wakeToken, session.wakeAt = token, due
    C_Timer.After(wait, function()
        if Module.sniper ~= session or session.wakeToken ~= token then return end
        session.wakeAt = nil
        Module:PumpSnipe(session)
    end)
end

function Module:StartSniping(expression, priceText, quantity, strict)
    if self.sniper then return end
    local function Reject(reason)
        self:StopSniping("Sniping stopped: " .. reason, true)
    end
    if not self.ahOpen or self.job or self.purchase
        or self.queryUncertain or self.purchaseBlocked
        or self.page ~= "Browse" then
        Reject("Auction house not ready.")
        return
    end
    local name = expression and not expression:find(";", 1, true)
        and expression:match("^%s*(.-)%s*/[eE][xX][aA][cC][tT]%s*$")
    if not name or name == "" or name:find("/", 1, true) then
        Reject("Enter one item name/exact.")
        return
    end
    local maximum = self:ParseSnipePrice(priceText)
    if not maximum then Reject("Invalid max/unit price."); return end
    if not self:IsNumber(quantity) or quantity % 1 ~= 0
        or quantity < 1 or quantity > 999999 then
        Reject("Enter a positive quantity.")
        return
    end
    local row = self:ResolveKnownSearch(name)
    local key, signature
    if row then key, signature = self:CopyItemKey(row.itemKey) end
    if not key or row.inferred then
        Reject("No unambiguous confirmed ItemKey.")
        return
    end
    if row.isCommodity ~= true then
        Reject("Commodities only.")
        return
    end
    local scope = self:GetMarketKey()
    if not scope then Reject("Unknown market."); return end
    local session = {
        scope = scope, signature = signature, maximum = maximum,
        strict = strict ~= false,
        remaining = quantity, target = quantity, nextAt = 0,
        request = { row = row, key = key, id = row.itemID, commodity = true },
    }
    self.sniper = session
    self.sniperNotice = "Sniping " .. row.name .. "..."
    self.sniperError = false
    self.purchaseSearchSignature = name:lower() .. "/exact"
    self.purchaseItemSignature = signature
    self.purchaseNotice = nil
    self.purchaseSnapshot = nil
    self.results, self.summaryResults = {}, nil
    self.detailItem, self.directQuery = row, name
    self.resultScope = scope
    self.searchText = expression
    self.frame.snipePrice:SetText(self:FormatSnipePrice(maximum))
    if self.Refresh then self:Refresh() end
    self:ScheduleSnipe(session)
end

function Module:PumpSnipe(session)
    if self.sniper ~= session then return end
    if not self.ahOpen or self.page ~= "Browse" or self.purchaseBlocked
        or self.queryUncertain or self:GetMarketKey() ~= session.scope
        or not self.frame or not self.frame:IsShown() then
        self:StopSniping("Sniping stopped: Auction house unavailable.", true)
        return
    end
    if self.job or self.purchase then
        self:ScheduleSnipe(session, SNIPE_POLL)
        return
    end
    local wait = session.nextAt - GetTime()
    if wait > 0 then self:ScheduleSnipe(session, wait); return end
    -- Leave room for a quote and its confirmation. Native readiness
    -- and the existing search manager still control every search.
    if not self:CanRequest(2) then
        self:ScheduleSnipe(session, SNIPE_POLL)
        return
    end
    if self:StartJob("detail", session.request) then
        self.job.sniper = session
    else
        self:StopSniping("Sniping stopped: Query could not start.", true)
        return
    end
    self:ScheduleSnipe(session, SNIPE_POLL)
end

function Module:OnSnipeQueryFinished(job, message, uncertain)
    local session = self.sniper
    if not session or job.query ~= session.request then return end
    if uncertain or not self.purchaseSnapshot
        or self.purchaseSnapshot.request ~= session.request then
        self:StopSniping("Sniping stopped: " .. message, true)
        return
    end
    local eligible = 0
    for _, row in ipairs(self.purchaseSnapshot.rows) do
        if row.price <= session.maximum then
            eligible = eligible + (row.buyable or 0)
        end
    end
    -- Count the short hold from the completed result, not button
    -- readiness. Time already spent rendering the result counts too.
    local age = Clock() - self.purchaseSnapshot.foundAt
    local hold = eligible > 0 and math.max(0, DEAL_HOLD - age) or 0
    session.nextAt = GetTime() + hold
    self.sniperNotice = string.format("Sniping: %d/%d acquired",
        session.target - session.remaining, session.target)
    self:ScheduleSnipe(session)
    if self.UpdateControls then self:UpdateControls() end
    if self.purchaseDebug then
        local snapshot = self.purchaseSnapshot
        local function ms(a, b)
            return a and b and tostring(math.floor(math.max(0, b - a)
                * 1000 + 0.5)) .. "ms" or "-"
        end
        local resultAt = job.explicitAt or job.lastResultAt
        print("|cffffd700KamiUI Search|r " .. (job.received and "explicit" or "fallback")
            .. " | Job->Call: " .. ms(job.createdClock, job.callClock)
            .. " | Call->Sent: " .. ms(job.callClock, job.nativeSentClock)
            .. " | Sent->Result: " .. ms(job.nativeSentClock, resultAt)
            .. " | Call->Result: " .. ms(job.callClock, resultAt)
            .. " | Result->Snapshot: " .. ms(resultAt, snapshot.foundAt)
            .. " | Snapshot->Button: " .. ms(snapshot.foundAt, snapshot.readyAt)
            .. " | Call interval: " .. ms(job.previousCallClock, job.callClock)
            .. " | Eligible: " .. eligible)
    end
end

function Module:OnSnipePurchaseSucceeded(plan)
    local session = plan.sniper
    if not session then return end
    session.remaining = math.max(0, session.remaining - plan.quantity)
    if self.frame and self.purchaseItemSignature == session.signature then
        self.frame.buyQuantity:SetText(tostring(session.remaining))
    end
    if self.sniper ~= session then return end
    if session.remaining == 0 then
        self:StopSniping("Target acquired. Sniping stopped.")
    else
        self.sniperNotice = string.format("Sniping: %d/%d acquired",
            session.target - session.remaining, session.target)
    end
end
