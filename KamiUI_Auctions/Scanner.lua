local UI = KamiUI
local Module = UI:GetModule("Auctions")

local COOLDOWN = 900
local PACE = 1
local MAX_REQUESTS = 60
local requests = {}
local lastRequest = -math.huge

local function API(name, ...)
    local fn = C_AuctionHouse and C_AuctionHouse[name]
    if type(fn) ~= "function" then return nil end
    return UI:SafeCall(fn, ...)
end

local function ReadableTable(value)
    return UI:CanAccessValue(value) and type(value) == "table"
end

function Module:FullScanRemaining()
    local last = self:GetDatabase().lastFullRequest
    return math.max(0, COOLDOWN - (self:Now() - last))
end

function Module:CanRequest()
    local now = GetTime()
    while requests[1] and now - requests[1] >= 60 do
        table.remove(requests, 1)
    end
    if #requests >= MAX_REQUESTS or now - lastRequest < PACE then
        return false
    end
    local ready = API("IsThrottledMessageSystemReady")
    return UI:CanAccessValue(ready) and ready == true
end

local function Send(name, ...)
    local fn = C_AuctionHouse and C_AuctionHouse[name]
    if type(fn) ~= "function" then return false end
    lastRequest = GetTime()
    requests[#requests + 1] = lastRequest
    return pcall(fn, ...)
end

function Module:FinishJob(job, message, uncertain)
    if self.job ~= job then return end
    self.job = nil
    -- Result events have no request token. After an uncertain in-flight
    -- request, require reopening the AH before accepting another one.
    if uncertain then self.queryUncertain = true end
    self:SetStatus(message)
    if self.Refresh then self:Refresh() end
end

function Module:Wake(job, delay)
    if self.job ~= job or job.wakeQueued then return end
    job.wakeQueued = true
    C_Timer.After(delay or 0, function()
        job.wakeQueued = false
        if Module.job == job then Module:Pump(job) end
    end)
end

function Module:StartJob(kind, query)
    if not self.ahOpen then
        self:SetStatus("Visit an auctioneer first.")
        return
    end
    if self.job then
        self:SetStatus("An auction query is already running.")
        return
    end
    if self.queryUncertain then
        self:SetStatus("Reopen the auction house before searching again.")
        return
    end
    if not C_AuctionHouse or not C_AuctionHouse.IsThrottledMessageSystemReady then
        self:SetStatus("Auction API unavailable.")
        return
    end
    local scope = self:GetMarketKey()
    if kind == "full" then
        if not scope then
            self:SetStatus("Market identity unavailable; no prices saved.")
            return
        end
        if self:FullScanRemaining() > 0 then
            self:SetStatus("Full scan is on its 15-minute cooldown.")
            return
        end
    end
    local job = {
        kind = kind, query = query, scope = scope,
        phase = "ready", deadline = GetTime() + 15,
    }
    self.job = job
    if kind == "browse" then
        self.results = {}
        self.resultScope = scope
    end
    self:SetStatus("Waiting for auction house readiness...")
    if self.Refresh then self:Refresh() end
    self:Wake(job)
end

function Module:Search(query)
    query = (query or ""):match("^%s*(.-)%s*$")
    if query == "" then
        self:SetStatus("Enter an item name.")
        return
    end
    self:StartJob("browse", query)
end

function Module:FullScan()
    self:StartJob("full")
end

local function NameFromLink(link)
    if Module:IsString(link) then
        return link:match("|h%[(.-)%]|h")
    end
end

local function ResolveRow(row)
    local info = API("GetItemKeyInfo", row.itemKey)
    if not ReadableTable(info) or not Module:IsString(info.itemName) then
        if C_Item and C_Item.RequestLoadItemDataByID then
            UI:SafeCall(C_Item.RequestLoadItemDataByID, row.itemID)
        end
        return false
    end
    row.name = info.itemName
    row.key = Module:PriceKey(row.itemID, row.name)
    if Module:IsNumber(info.iconFileID) then row.icon = info.iconFileID end
    if Module:IsNumber(info.quality) then row.quality = info.quality end
    local link = API("GetItemKeySampleLink", row.itemKey)
    if Module:IsString(link) then row.link = link end
    return true
end

function Module:ReadBrowse(job)
    local results = API("GetBrowseResults")
    if not ReadableTable(results) then
        self:FinishJob(job, "Could not read auction results.", true)
        return
    end
    local rows = {}
    local invalid = 0
    local now = self:Now()
    for _, result in ipairs(results) do
        local key = ReadableTable(result) and result.itemKey
        if ReadableTable(key) and self:IsNumber(key.itemID)
            and key.itemID > 0 and self:IsNumber(result.minPrice)
            and result.minPrice >= 0 and self:IsNumber(result.totalQuantity)
            and result.totalQuantity >= 0 then
            -- Preserve the native variant key for the detail-query phase.
            local validKey = true
            local copy = { itemID = key.itemID }
            for _, field in ipairs({
                "itemLevel", "itemSuffix", "battlePetSpeciesID",
            }) do
                local value = key[field]
                if not self:IsNumber(value) then validKey = false; break end
                copy[field] = value
            end
            if validKey then
                local row = {
                    itemID = copy.itemID, itemKey = copy,
                    price = result.minPrice, quantity = result.totalQuantity,
                    seenAt = now, source = "browse",
                }
                ResolveRow(row)
                rows[#rows + 1] = row
            else
                invalid = invalid + 1
            end
        else
            invalid = invalid + 1
        end
    end
    -- Merge duplicate price-history identities only in the observation
    -- layer. Live result rows retain their distinct native ItemKeys.
    local observations = {}
    for _, row in ipairs(rows) do
        if row.key and row.price > 0 and row.quantity > 0 then
            local old = observations[row.key]
            if old then
                old.price = math.min(old.price, row.price)
                old.quantity = old.quantity + row.quantity
            else
                observations[row.key] = {
                    itemID = row.itemID, name = row.name, price = row.price,
                    quantity = row.quantity, link = row.link,
                    icon = row.icon, quality = row.quality,
                }
            end
        end
    end
    if job.scope and job.scope == self:GetMarketKey() then
        for _, row in pairs(observations) do
            self:Record(job.scope, row, "browse", now)
        end
    end
    table.sort(rows, function(a, b)
        local ap = a.price > 0 and a.price or math.huge
        local bp = b.price > 0 and b.price or math.huge
        if ap == bp then return (a.name or "") < (b.name or "") end
        return ap < bp
    end)
    self.results = rows
    self.resultScope = job.scope
    local message = string.format("%d item keys found.", #rows)
    if invalid > 0 then message = message .. " Unreadable rows skipped." end
    if not job.scope then message = message .. " Market unknown; not saved." end
    self:FinishJob(job, message)
end

-- ReplicateItems has a 0-based index and 18 return values. UI:SafeCall
-- returns only eight values, so use pcall directly for this API.
local function ReadListing(index)
    local ok, name, icon, count, quality, _, _, _, _, _, buyout,
        _, _, _, _, _, _, id, complete =
        pcall(C_AuctionHouse.GetReplicateItemInfo, index)
    local knownID = ok and Module:IsNumber(id) and id > 0
        and id % 1 == 0 and id or nil
    if not ok or not UI:CanAccessValue(complete) or complete ~= true
        or not knownID or not Module:IsNumber(count) or count <= 0
        or count % 1 ~= 0 or not Module:IsNumber(buyout)
        or buyout < 0 or buyout % 1 ~= 0 then
        return nil, knownID
    end
    if buyout == 0 then return false end -- bid-only listing
    local link = API("GetReplicateItemLink", index)
    name = NameFromLink(link) or name
    if not Module:IsString(name) then return nil, knownID end
    return {
        itemID = id, name = name,
        link = Module:IsString(link) and link or nil,
        icon = Module:IsNumber(icon) and icon or nil,
        quality = Module:IsNumber(quality) and quality or nil,
        price = math.ceil(buyout / count), quantity = count,
    }
end

local function Collect(job, row)
    local key = Module:PriceKey(row.itemID, row.name)
    if not key then return false end
    local group = job.groups[key]
    if not group then
        group = row
        group.tiers = {}
        job.groups[key] = group
        job.keys[#job.keys + 1] = key
    else
        group.price = math.min(group.price, row.price)
        group.quantity = group.quantity + row.quantity
    end
    -- Capture the original unit tier before the group's low changes.
    return true
end

local function TakeListing(job, index)
    local row, id = ReadListing(index)
    if row == false then return true end -- bid-only
    if row then
        local price, qty = row.price, row.quantity
        local key = Module:PriceKey(row.itemID, row.name)
        if key and Collect(job, row) then
            local group = job.groups[key]
            group.tiers[price] = (group.tiers[price] or 0) + qty
            return true
        end
        id = row.itemID
    end
    -- Request metadata once per missing item. Do not retry the whole
    -- snapshot, and do not send another auction house request.
    if id and not job.requestedItems[id] then
        job.requestedItems[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            UI:SafeCall(C_Item.RequestLoadItemDataByID, id)
        end
    end
    return false, id
end

local function Harvest(job)
    local stop = math.min(job.count, job.index + 250)
    while job.index < stop do
        local index = job.index
        job.index = job.index + 1
        local ok = TakeListing(job, index)
        if not ok then
            job.pending[#job.pending + 1] = index
        end
    end
end

local function RetryListings(job)
    local stop = math.min(#job.pending, job.retryIndex + 249)
    while job.retryIndex <= stop do
        local index = job.pending[job.retryIndex]
        job.retryIndex = job.retryIndex + 1
        local ok, id = TakeListing(job, index)
        if not ok then
            if job.retryRound < 2 then
                job.retryPending[#job.retryPending + 1] = index
            else
                job.unread = job.unread + 1
                if id then
                    job.unreadIDs[id] = true
                else
                    job.unknownUnread = true
                end
            end
        end
    end
end

local function StartRetry(job, pending, round)
    job.phase = "retry"
    job.pending = pending
    job.retryPending = {}
    job.retryIndex = 1
    job.retryRound = round
    job.retryAfter = GetTime() + 1
end

function Module:Pump(job)
    if self.job ~= job or not self.ahOpen then return end
    local now = GetTime()
    if job.scope and job.scope ~= self:GetMarketKey() then
        self:FinishJob(job, "Market changed; scan discarded.", job.sent)
        return
    end
    if now > job.deadline then
        self:FinishJob(job, "Auction query timed out.", job.sent)
        return
    end

    if job.phase == "ready" or job.phase == "page" then
        if not self:CanRequest() then self:Wake(job, 0.2); return end
        local page = job.phase == "page"
        job.phase = "reply"
        job.sent = true
        job.dirty = false
        job.deadline = now + (job.kind == "full" and 60 or 20)
        local ok
        if page then
            ok = Send("RequestMoreBrowseResults")
        elseif job.kind == "browse" then
            ok = Send("SendBrowseQuery", {
                searchString = job.query, sorts = {},
            })
        else
            -- Keep the local account-wide cooldown even when a call
            -- errors: a throwing call may already have reached the server.
            self:GetDatabase().lastFullRequest = self:Now()
            ok = Send("ReplicateItems")
        end
        if self.job ~= job then return end
        if not ok then
            self:FinishJob(job, "Auction request failed.", true)
            return
        end
        self:SetStatus(job.kind == "full" and "Waiting for full scan..."
            or "Waiting for search results...")
    elseif job.phase == "reply" and job.dirty then
        job.dirty = false
        if job.kind == "browse" then
            local full = API("HasFullBrowseResults")
            if not UI:CanAccessValue(full) or type(full) ~= "boolean" then
                self:FinishJob(job, "Browse completeness unavailable.", true)
                return
            end
            if full then self:ReadBrowse(job); return end
            job.phase = "page"
            job.deadline = now + 15
        else
            job.phase = "settle"
            job.count = -1
            job.quietUntil = now + 2
            job.deadline = now + 60
        end
    elseif job.phase == "settle" then
        local count = API("GetNumReplicateItems")
        if not self:IsNumber(count) or count < 0 then
            self:FinishJob(job, "Invalid full-scan count.", true)
            return
        end
        if count ~= job.count or job.dirty then
            job.count, job.quietUntil = count, now + 2
            job.dirty = false
        elseif now >= job.quietUntil then
            if count == 0 then
                self:FinishJob(job, "Full scan returned no listings.")
                return
            end
            job.phase = "harvest"
            job.index, job.unread = 0, 0
            job.groups, job.keys = {}, {}
            job.pending, job.requestedItems, job.unreadIDs = {}, {}, {}
            job.observedAt = self:Now()
            job.deadline = now + 180
        end
    elseif job.phase == "harvest" or job.phase == "retry" then
        local count = API("GetNumReplicateItems")
        if job.dirty or not self:IsNumber(count) or count ~= job.count then
            -- Never publish a reference from a changing replicate buffer.
            self:FinishJob(job, "Full scan changed while reading; discarded.",
                true)
            return
        end
        if job.phase == "harvest" then
            Harvest(job)
            self:SetStatus(string.format("Reading %d / %d auctions...",
                job.index, job.count))
            if job.index == job.count then
                if #job.pending > 0 then
                    StartRetry(job, job.pending, 1)
                else
                    job.phase, job.commitIndex = "commit", 1
                end
            end
        elseif now >= job.retryAfter then
            RetryListings(job)
            self:SetStatus(string.format("Retry %d: %d / %d listings...",
                job.retryRound, job.retryIndex - 1, #job.pending))
            if job.retryIndex > #job.pending then
                if #job.retryPending > 0 then
                    StartRetry(job, job.retryPending, job.retryRound + 1)
                else
                    job.phase, job.commitIndex = "commit", 1
                end
            end
        end
    elseif job.phase == "commit" then
        local last = math.min(#job.keys, job.commitIndex + 99)
        while job.commitIndex <= last do
            local group = job.groups[job.keys[job.commitIndex]]
            -- Missing rows with known item IDs only disqualify that
            -- item's reference. Unknown IDs make all groups uncertain.
            local complete = not job.unknownUnread
                and not job.unreadIDs[group.itemID]
            local reference = complete
                and self:ReferencePrice(group.tiers, group.quantity)
                or nil
            self:Record(job.scope, group, complete and "full" or "partial",
                job.observedAt, reference)
            job.commitIndex = job.commitIndex + 1
        end
        if job.commitIndex > #job.keys then
            local market = self:GetMarket(job.scope, true)
            market.lastScan = job.observedAt
            market.lastScanComplete = job.unread == 0
            self:FinishJob(job, string.format(
                "%d auctions, %d price keys, %d unreadable.",
                job.count, #job.keys, job.unread))
            return
        end
    end

    local immediate = job.phase == "harvest" or job.phase == "commit"
        or (job.phase == "retry" and GetTime() >= job.retryAfter)
    self:Wake(job, immediate and 0 or 0.2)
end

local function Signal(kind)
    local job = Module.job
    if job and job.kind == kind and job.sent then
        job.dirty = true
        Module:Wake(job)
    end
end

UI:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    function() Signal("browse") end)
UI:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    function() Signal("browse") end)
UI:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE",
    function() Signal("full") end)
UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if Module.job then Module:Wake(Module.job) end
end)

local function QueryError()
    local job = Module.job
    if job and job.phase == "reply" then
        Module:FinishJob(job, "Auction request rejected; reopen the AH.",
            true)
    end
end

UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", QueryError)
UI:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", QueryError)

UI:RegisterEvent("AUCTION_HOUSE_SHOW", function()
    Module.ahOpen = true
    Module.queryUncertain = false
    Module.results = {}
    Module.resultScope = Module:GetMarketKey()
    Module:SetStatus("Ready to search.")
    if Module.Show then Module:Show("Browse") end
end)

UI:RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Module.ahOpen = false
    Module.job = nil
    Module.results = {}
    Module.resultScope = nil
    Module:SetStatus("Auction house closed.")
    if Module.frame then Module.frame:Hide() end
end)

UI:RegisterEvent("PLAYER_LOGIN", function() Module:PrunePrices() end)
