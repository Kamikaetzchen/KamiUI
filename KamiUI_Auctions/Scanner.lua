local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Clock = GetTimePreciseSec or GetTime

local COOLDOWN = 900
local FULL_REPLY_TIMEOUT = 600
local FULL_SILENT_TIMEOUT = 180
local FULL_READ_TIMEOUT = 300
local FULL_METADATA_TIMEOUT = 60
local FULL_PROGRESS_WINDOW = 10
local FULL_PROGRESS_FRACTION = 0.001
local FULL_FALLBACK_PASSES = 2
local FULL_REFERENCE_COVERAGE = 0.75
local FULL_SAMPLE_LIMIT = 16
local FULL_SAMPLE_INTERVAL = 2
local FULL_SETTLE_TIMEOUT = 90
local FULL_RESTART_LIMIT = 2
local FULL_CHUNK_LIMIT = 1500
local FULL_CHUNK_SECONDS = 0.006
local FULL_TRACE_INTERVAL = 10
local FULL_LOG_LIMIT = 2000
local FULL_MISSING_TOP = 20

-- Keep only the latest manual scan in session memory.
-- Never persist diagnostics or raw auction rows in SavedVariables.
local function FullTrace(job, message)
    if not job or job.kind ~= "full" or not job.debugLog
        or job.debugLog.finished then return end
    local log = job.debugLog
    if #log.lines >= FULL_LOG_LIMIT then
        table.remove(log.lines, 2)
        log.omitted = (log.omitted or 0) + 1
    end
    log.lines[#log.lines + 1] = string.format("+%.2fs [%s] %s",
        GetTime() - job.createdAt, job.phase, message:sub(1, 2000))
end

local function FullCounters(values)
    local parts = {}
    for key, value in pairs(values or {}) do
        parts[#parts + 1] = key .. "=" .. value
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, ", ") or "-"
end

local function FullPhase(job, now)
    if job.debugPhase == job.phase then return end
    if job.debugPhase then
        local times = job.debugPhaseTimes
        times[job.debugPhase] = (times[job.debugPhase] or 0)
            + now - job.debugPhaseAt
    end
    job.debugPhase, job.debugPhaseAt = job.phase, now
    FullTrace(job, "phase entered")
end

local function FullReport(job, message)
    if not job or job.kind ~= "full" or not job.debugLog
        or job.debugLog.finished then return end
    local now = GetTime()
    FullPhase(job, now)
    local times = job.debugPhaseTimes
    times[job.phase] = (times[job.phase] or 0) + now - job.debugPhaseAt
    local durations = {}
    for phase, seconds in pairs(times) do
        durations[phase] = string.format("%.2fs", seconds)
    end
    FullTrace(job, message)
    FullTrace(job, "phase times: " .. FullCounters(durations)
        .. "; rereads=" .. (job.restarts or 0))
    FullTrace(job, "native events: " .. FullCounters(job.debugEvents)
        .. "; raw sample checks=" .. (job.debugSampleChecks or 0))
    FullTrace(job, "read attempt failures (including retries/rereads): "
        .. FullCounters(job.debugFailures))
    FullTrace(job, string.format(
        "readable=%s/%s; unread=%s; price groups=%s; learned keys=%s; "
        .. "reference prices saved=%d (complete=%d, estimated=%d); "
        .. "partial groups saved=%d; references retained=%d; no reference=%d",
        tostring(job.readable or "-"), tostring(job.count or "-"),
        tostring(job.unread or "-"), job.keys and #job.keys or "-",
        tostring(job.learnedKeys or "-"), job.debugReferences or 0,
        job.debugCompleteReferences or 0, job.debugEstimatedReferences or 0,
        job.debugPartialGroups or 0, job.debugRetainedReferences or 0,
        job.debugNoReference or 0))
    if job.initialPending ~= nil then
        local initial = job.fallbackInitial or 0
        local complete = job.fallbackComplete or 0
        local incomplete = job.fallbackIncomplete or 0
        local recovered = complete + incomplete
        FullTrace(job, string.format(
            "initial harvest: hasAllInfo not true=%d; pending=%d; "
            .. "fallback input=%d; recovered=%d (%.2f%%); "
            .. "late complete=%d; usable despite incomplete=%d; "
            .. "fallback unresolved=%d",
            job.initialIncomplete or 0, job.initialPending,
            initial, recovered, initial > 0 and recovered * 100 / initial or 0,
            complete, incomplete, initial - recovered))
    end
    job.debugLog.finished = true
    job.debugLog.summary = message
    print("|cffffd700KamiUI Full Scan|r " .. message
        .. " Copy diagnostics: /kami auctions scanlog")
end
-- Local conservative ceiling across all AH request attempts. The
-- documented 100/minute limit concerns detailed search calls; native
-- readiness still controls actual throughput and any burst limits.
local MAX_REQUESTS = 100
-- Temporary normal-chat diagnostics while investigating failed refreshes.
-- Move behind purchaseDebug once the cause is understood.
local REPORT_QUERY_ERRORS = true
local DROPPED_REFRESH_RETRY_DELAY = 0.5
local requests = {}

local function API(name, ...)
    local fn = C_AuctionHouse and C_AuctionHouse[name]
    if type(fn) ~= "function" then return nil end
    return UI:SafeCall(fn, ...)
end

local function ReadableTable(value)
    return UI:CanAccessValue(value) and type(value) == "table"
end

local function FullCooldownRemaining()
    local last = Module:GetDatabase().lastFullRequest
    return math.max(0, COOLDOWN - (Module:Now() - last))
end

-- A silent timeout permits one manual exception to the local cooldown.
-- Keep the permit in memory, bound to the original request and market.
-- Never clear the persisted cooldown or assume the server did not receive it.
function Module:FullScanRetryAvailable()
    local retry = self.fullScanRetry
    return retry ~= nil and FullCooldownRemaining() > 0
        and retry.requestAt == self:GetDatabase().lastFullRequest
        and retry.scope == self:GetMarketKey()
end

function Module:FullScanRemaining()
    return self:FullScanRetryAvailable() and 0 or FullCooldownRemaining()
end

function Module:HasRequestBudget(reserved)
    local now = GetTime()
    while requests[1] and now - requests[1] >= 60 do
        table.remove(requests, 1)
    end
    return #requests + (reserved or 0) < MAX_REQUESTS
end

function Module:GetNativeRequestReady()
    local ready = API("IsThrottledMessageSystemReady")
    if UI:CanAccessValue(ready) and type(ready) == "boolean" then
        return ready
    end
end

function Module:CanRequest(reserved)
    return self:HasRequestBudget(reserved)
        and self:GetNativeRequestReady() == true
end

-- Experimental: only a manually clicked sniper commodity quote may
-- test the native queue when readiness is explicitly false.
function Module:CanPurchaseRequest(allowQueue)
    if not self:HasRequestBudget(allowQueue and 1 or 0) then
        return false
    end
    local ready = self:GetNativeRequestReady()
    return ready == true or (allowQueue and ready == false), ready
end

local function Send(name, ...)
    local fn = C_AuctionHouse and C_AuctionHouse[name]
    if type(fn) ~= "function" then return false end
    requests[#requests + 1] = GetTime()
    return pcall(fn, ...)
end

-- Reserve a request slot before initiating a player-clicked purchase.
function Module:ReservePurchaseRequest(allowQueue)
    local allowed, ready = self:CanPurchaseRequest(allowQueue)
    if not allowed then return false end
    requests[#requests + 1] = GetTime()
    return true, ready
end

-- A valid quote is the second half of an already authorized purchase.
-- Account for confirmation without delaying it behind new searches.
-- Native server restrictions still apply; never resend confirmation.
function Module:AccountPurchaseConfirmation()
    requests[#requests + 1] = GetTime()
end

function Module:FinishJob(job, message, uncertain, completed)
    if self.job ~= job then return end
    FullReport(job, message)
    self.job = nil
    if job.purchaseRefresh then
        local refreshed = not uncertain and self.purchaseSnapshot
            and self.purchaseSnapshot.request == job.query
        self.purchaseNotice = job.purchaseRefresh .. " Nothing bought. "
            .. (refreshed and "Prices refreshed." or "Price refresh incomplete.")
    end
    -- Result events have no request token. After an uncertain in-flight
    -- request, require reopening the AH before accepting another one.
    -- Replicate replies have their own buffer and event channel.
    if uncertain and job.kind ~= "full" then
        self.queryUncertain = true
        message = message .. " Reopen the AH to search again."
    end
    local multi = self.multiSearch
    if multi and job.multi == multi then
        self.results = multi.rows
        self.resultScope = multi.scope
        if completed and not uncertain then
            multi.index = multi.index + 1
            if multi.index <= #multi.tasks then
                self:NextMultiSearch()
                return
            end
            message = string.format("%d item keys found (%d search groups).",
                #multi.rows, #multi.tasks)
            if multi.warnings then
                message = message .. " Some results were unreadable."
            end
        else
            message = "Combined search stopped: " .. message
                .. " Previous results retained."
        end
        self.multiSearch = nil
    end
    self:SetStatus(message)
    if self.Refresh then self:Refresh() end
    if self.OnSnipeQueryFinished then
        self:OnSnipeQueryFinished(job, message, uncertain)
    end
    if job.sellSelection then
        self:OnSellQueryFinished(job, message, uncertain)
    end
end

function Module:Wake(job, delay)
    if self.job ~= job then return end
    local wait = delay or 0
    local due = GetTime() + wait
    if job.wakeQueued and (not job.sniper or job.wakeAt <= due) then return end
    local token = (job.wakeToken or 0) + 1
    job.wakeToken, job.wakeAt, job.wakeQueued = token, due, true
    C_Timer.After(wait, function()
        if Module.job ~= job or job.wakeToken ~= token then return end
        job.wakeQueued, job.wakeAt = false, nil
        Module:Pump(job)
    end)
end

function Module:StartJob(kind, query, delay)
    if self.closingAH then return end
    if self.sellPost then
        self:SetStatus("Finish the current posting first.")
        return
    end
    if self.nativeMode then
        self:SetStatus("Hide the native AH before searching with KamiUI.")
        return
    end
    if self.purchase then
        self:SetStatus("Finish or cancel the current purchase first.")
        return
    end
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
    local now = GetTime()
    local job = {
        kind = kind, query = query, scope = scope,
        phase = "ready", deadline = now + (kind == "full" and 30 or 15),
        createdAt = now,
        notBefore = delay and (now + delay) or nil,
    }
    self.job = job
    if kind == "full" then
        job.manualRetry = self:FullScanRetryAvailable()
        local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata
            or GetAddOnMetadata
        local version = UI:SafeCall(getMetadata, "KamiUI_Auctions", "Version")
        local log = {
            lines = { "KamiUI Auctions " .. (self:IsString(version)
                and version or "unknown") .. " - Full Scan" },
            finished = false,
        }
        job.debugLog = log
        self.lastFullScanLog = log
        -- A visible copy of the previous log must not outlive it.
        if self.fullScanLogFrame then
            self.fullScanLogFrame:Hide()
            self.fullScanLogFrame.edit:SetText("")
        end
        job.debugPhaseTimes, job.debugEvents, job.debugFailures = {}, {}, {}
        job.debugNextProgress = now + FULL_TRACE_INTERVAL
        FullPhase(job, now)
        FullTrace(job, (job.manualRetry and "manual retry (1/1)"
            or "manual request") .. "; silent limit=" .. FULL_SILENT_TIMEOUT
            .. "s; reply/read limits=" .. FULL_REPLY_TIMEOUT .. "/" .. FULL_READ_TIMEOUT
            .. "s; settle limit=" .. FULL_SETTLE_TIMEOUT
            .. "s; metadata limit=" .. FULL_METADATA_TIMEOUT
            .. "s; progress window=" .. FULL_PROGRESS_WINDOW
            .. "s; minimum progress=" .. FULL_PROGRESS_FRACTION * 100
            .. "%; fallback passes=" .. FULL_FALLBACK_PASSES
            .. "; reference coverage=" .. FULL_REFERENCE_COVERAGE * 100
            .. "%; native ready=" .. tostring(self:GetNativeRequestReady()))
    end
    self.purchaseSnapshot = nil
    if kind == "browse" then
        self.results = self.multiSearch and self.multiSearch.rows or {}
        self.summaryResults = nil
        self.detailItem = nil
        self.directQuery = nil
        self.resultScope = scope
    end
    if kind == "detail" then
        self:SetStatus("Waiting to load price details for "
            .. (query.row.name or ("Item " .. query.id)) .. "...")
    elseif kind == "owned" then
        self:SetStatus("Waiting to load your auctions...")
    elseif kind == "full" then
        self:SetStatus("Waiting to start full scan...")
    else
        self:SetStatus("Waiting to search for items...")
    end
    if self.Refresh then self:Refresh() end
    self:Wake(job)
    return true
end

local function ParseSearch(expression)
    local terms, seen = {}, {}
    for part in (expression .. ";"):gmatch("(.-);") do
        part = part:match("^%s*(.-)%s*$")
        local name = part:match("^(.-)%s*/[eE][xX][aA][cC][tT]%s*$")
        local exact = name ~= nil
        name = (name or part):match("^%s*(.-)%s*$")
        if name ~= "" then
            local signature = name:lower() .. (exact and "/exact" or "")
            if not seen[signature] then
                seen[signature] = true
                terms[#terms + 1] = { name = name, exact = exact }
            end
        end
    end
    return terms
end

function Module:Search(expression, categoryPath, rawOptions)
    if self.sellPost then
        self:SetStatus("Finish the current posting first.")
        return
    end
    if self.nativeMode then
        self:SetStatus("Hide the native AH before searching with KamiUI.")
        return
    end
    if self.sniper then self:StopSniping("Sniping stopped: Manual search.") end
    local options, reason = self:NormalizeBrowseOptions(rawOptions)
    if not options then self:SetStatus(reason); return end
    local optionSignature = self:BrowseOptionsSignature(options)
    local filtered = categoryPath ~= nil or optionSignature ~= ""
    local category = self:GetBrowseCategory(categoryPath)
    if categoryPath and not category then
        self:SetStatus("Saved category unavailable. Reset filters first.")
        return
    end
    local terms = ParseSearch(expression or "")
    if #terms == 0 and filtered then
        terms[1] = { name = "", exact = false }
    end
    if #terms > 50 then
        self:SetStatus("Use at most 50 different search terms.")
        return
    end
    local signature, recordedExpression
    if #terms > 0 and self.ahOpen and not self.closingAH and not self.job
        and not self.purchase and not self.queryUncertain then
        local parts, names = {}, {}
        for _, term in ipairs(terms) do
            parts[#parts + 1] = term.name:lower()
                .. (term.exact and "/exact" or "")
            names[#names + 1] = term.name .. (term.exact and "/exact" or "")
        end
        signature = table.concat(parts, ";")
        recordedExpression = table.concat(names, "; ")
        if category then signature = "\031" .. category.path .. "\031" .. signature end
        if optionSignature ~= "" then
            signature = "\030" .. optionSignature .. "\030" .. signature
        end
        self.resultCategoryPath, self.resultBrowseOptions = categoryPath, options
        if self.SetSearchHistoryVisible then self:SetSearchHistoryVisible(false) end
        if signature ~= self.purchaseSearchSignature then
            self.purchaseSearchSignature = signature
            self.purchaseItemSignature = nil
            self.purchaseNotice = nil
            if self.ResetPurchaseQuantity then self:ResetPurchaseQuantity() end
        end
    end
    if #terms > 1 then
        self:StartMultiSearch(terms, category, options, filtered)
    elseif terms[1] then
        self:SearchSingle(terms[1].name, terms[1].exact, category, options, filtered)
    else
        self:SetStatus("Enter an item name.")
    end
    if signature and self.job then
        self:RememberSearch(recordedExpression, signature, categoryPath, options)
    end
end

function Module:SearchSingle(query, exact, category, options, filtered)
    query = (query or ""):match("^%s*(.-)%s*$")
    if query == "" and not filtered then
        self:SetStatus("Enter an item name.")
        return
    end
    if exact and not filtered and self.ahOpen and not self.job
        and not self.queryUncertain then
        local row = self:ResolveKnownSearch(query)
        if row and self:OpenDetails(row, query) then return end
    end
    if self:StartJob("browse", query) then
        self.job.exactName = exact and query or nil
        self.job.category, self.job.options = category, options
        self.job.noAutoDetail = not exact or filtered
    end
end

function Module:StartMultiSearch(terms, category, options, filtered)
    if not self.ahOpen or self.job or self.purchase
        or self.queryUncertain then
        self:SetStatus("Auction house is not ready for a new search.")
        return
    end
    local tasks, keys, signatures = {}, {}, {}
    for _, term in ipairs(terms) do
        local row = not filtered and term.exact
            and self:ResolveKnownSearch(term.name)
        -- Provisional snapshot keys need native confirmation, not a
        -- batch lookup that might silently omit them.
        local key, signature
        if row and not row.inferred then
            key, signature = self:CopyItemKey(row.itemKey)
        end
        if key then
            if not signatures[signature] then
                signatures[signature] = true
                keys[#keys + 1] = key
            end
        else
            tasks[#tasks + 1] = term
        end
    end
    if #keys > 0 then
        table.insert(tasks, 1, {
            name = "Known items", keys = keys, signatures = signatures,
        })
    end
    self.multiSearch = {
        tasks = tasks, index = 1, rows = {}, byKey = {},
        scope = self:GetMarketKey(), category = category, options = options,
    }
    self:NextMultiSearch()
end

function Module:NextMultiSearch()
    local multi = self.multiSearch
    if not multi then return end
    local task = multi.tasks[multi.index]
    if multi.scope ~= self:GetMarketKey()
        or not self:StartJob("browse", task.name) then
        self.multiSearch = nil
        self.results = multi.rows
        self.resultScope = multi.scope
        self:SetStatus("Combined search stopped. Previous results retained.")
        if self.Refresh then self:Refresh() end
        return
    end
    local job = self.job
    job.multi = multi
    job.category, job.options = multi.category, multi.options
    job.noAutoDetail = true
    job.exactName = task.exact and task.name or nil
    job.batchKeys = task.keys
    job.batchSignatures = task.signatures
end

function Module:FullScan()
    if self.sniper then self:StopSniping("Sniping stopped: Full scan.") end
    self:StartJob("full")
end

local function NameFromLink(link)
    if Module:IsString(link) then
        return link:match("|h%[(.-)%]|h")
    end
end

local function ResolveRow(row, noRequest)
    -- Do not let a cached commodity flag survive failed revalidation.
    row.isCommodity = nil
    local info = API("GetItemKeyInfo", row.itemKey)
    if not ReadableTable(info) or not Module:IsString(info.itemName)
        or not Module:IsNumber(info.itemID)
        or info.itemID ~= row.itemID then
        if not noRequest and C_Item and C_Item.RequestLoadItemDataByID then
            UI:SafeCall(C_Item.RequestLoadItemDataByID, row.itemID)
        end
        return false
    end
    row.name = info.itemName
    if UI:CanAccessValue(info.isCommodity)
        and type(info.isCommodity) == "boolean" then
        row.isCommodity = info.isCommodity
    end
    row.key = Module:PriceKey(row.itemID, row.name)
    if Module:IsNumber(info.iconFileID) then row.icon = info.iconFileID end
    if Module:IsNumber(info.quality) then row.quality = info.quality end
    local link = API("GetItemKeySampleLink", row.itemKey)
    if Module:IsString(link) then row.link = link end
    return true
end

-- A replicate snapshot has no native ItemKey. Only synthesize a
-- zero-variant key when the client confirms the commodity and name.
-- Never guess equipment item levels or random suffixes.
function Module:LearnCommodityKey(scope, item)
    if not scope or not self:IsNumber(item.itemID)
        or not self:IsString(item.name) then return nil end
    local key = self:CopyItemKey(API("MakeItemKey", item.itemID))
    if not key or key.itemID ~= item.itemID then return nil end
    local row = { itemID = item.itemID, itemKey = key }
    if not ResolveRow(row) or row.isCommodity ~= true
        or row.name:lower() ~= item.name:lower() then return nil end
    self:RememberItemKey(scope, row)
    return row
end

function Module:ResolveKnownSearch(query)
    local scope = self:GetMarketKey()
    if not scope then return nil end
    local name = query:lower()
    local row, ambiguous = self:FindKnownItemKey(scope, query)
    if ambiguous then return nil end
    local market = self:GetMarket(scope)
    local legacy
    for _, item in pairs(market and market.items or {}) do
        if self:IsString(item.name) and item.name:lower() == name then
            if (row and item.itemID ~= row.itemID)
                or (legacy and item.itemID ~= legacy.itemID) then
                return nil
            end
            legacy = item
        end
    end
    if not row and legacy then
        row = self:LearnCommodityKey(scope, legacy)
    end
    if not row then return nil end
    -- Revalidate the exact cached identity locally. A single known
    -- equipment key is also sufficient; Back can discover new variants.
    -- Ambiguous names already fell back to Browse above.
    if not ResolveRow(row) or type(row.isCommodity) ~= "boolean"
        or row.name:lower() ~= name then return nil end
    return row
end

-- Browse updates may also describe a cleared cache or a previous
-- detail query. Only accept an unconfirmed nonempty fallback if its
-- readable names actually match the requested search.
local function BatchMatches(job, rows)
    local seen = {}
    for _, row in ipairs(rows) do
        if not ReadableTable(row) then return false end
        local _, signature = Module:CopyItemKey(row.itemKey)
        if not signature or not job.batchSignatures[signature]
            or seen[signature] then return false end
        seen[signature] = true
    end
    return true
end

local function BrowseDebug(job, message)
    if _G.KamiBrowseDebug ~= true or not job or job.kind ~= "browse" then return end
    job.browseDebugSeen = job.browseDebugSeen or {}
    if job.browseDebugSeen[message] then return end
    job.browseDebugSeen[message] = true
    print("|cffffd700KamiUI Browse|r " .. message)
end

local function BrowseMatches(job, rows)
    if job.batchKeys then
        return #rows > 0 and BatchMatches(job, rows)
    end
    local query = job.query:lower()
    for _, row in ipairs(rows) do
        if not ReadableTable(row) or not ReadableTable(row.itemKey) then
            BrowseDebug(job, "Validation rejected unreadable row/key")
            return false
        end
        if not Module:IsNumber(row.itemKey.itemID)
            or not Module:MatchesBrowseCategory(job.category, row.itemKey.itemID)
        then
            BrowseDebug(job, "Validation rejected category/item ID")
            return false
        end
        if query ~= "" then
            local info = API("GetItemKeyInfo", row.itemKey)
            if not ReadableTable(info) or not Module:IsString(info.itemName)
                or not info.itemName:lower():find(query, 1, true) then
                BrowseDebug(job, "Validation rejected search text or missing name")
                return false
            end
        end
    end
    return #rows > 0
end

function Module:ReadBrowse(job)
    if job.browseRows then return end
    local results = API("GetBrowseResults")
    if not ReadableTable(results) then
        self:FinishJob(job, "Could not read auction results.", true)
        return
    end
    if job.batchKeys and not BatchMatches(job, results) then
        self:FinishJob(job, "Unexpected batch result keys.", true)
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
            local copy = self:CopyItemKey(key)
            if copy then
                local row = {
                    itemID = copy.itemID, itemKey = copy,
                    price = result.minPrice, quantity = result.totalQuantity,
                    seenAt = now, source = "browse",
                }
                ResolveRow(row)
                self:ResolveBagSlots(row)
                rows[#rows + 1] = row
            else
                invalid = invalid + 1
            end
        else
            invalid = invalid + 1
        end
    end
    -- Copy the completed native buffer once. Waiting for item metadata
    -- never sends another AH query or reads a replacement result buffer.
    BrowseDebug(job, string.format("Native results=%d; accepted=%d; invalid=%d", #results, #rows, invalid))
    job.browseRows, job.browseInvalid = rows, invalid
    job.browseMetadataDeadline = GetTime() + 8
    job.phase = "browseMetadata"
    self:FinishBrowseMetadata(job)
end

function Module:FinishBrowseMetadata(job)
    if self.job ~= job then return end
    local pending = 0
    for _, row in ipairs(job.browseRows) do
        if not row.name or row.isCommodity == nil then ResolveRow(row, true) end
        local slotsReady = self:ResolveBagSlots(row)
        if row.name then self:ResolveRequiredLevel(row) end
        if not row.name or row.isCommodity == nil
            or (not slotsReady and self:IsBagCategory(
                job.category and job.category.path, job.options)) then
            pending = pending + 1
        end
    end
    if pending > 0 and GetTime() < job.browseMetadataDeadline then
        self:SetStatus("Loading item data: " .. pending .. " remaining...")
        self:Wake(job, 0.25)
        return
    end
    local rows, invalid = job.browseRows, job.browseInvalid
    local now = self:Now()
    if job.scope and job.scope == self:GetMarketKey() then
        for _, row in ipairs(rows) do
            if row.name then self:RememberItemKey(job.scope, row) end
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
                    bagSlots = row.bagSlots, requiredLevel = row.requiredLevel,
                }
            end
        end
    end
    if job.scope and job.scope == self:GetMarketKey() then
        for _, row in pairs(observations) do
            self:Record(job.scope, row, "browse", now)
        end
    end
    -- Apply local ranges after recording all genuine native observations.
    local filteredRows, unknown = {}, 0
    for _, row in ipairs(rows) do
        local matches = self:MatchesBrowseOptions(row, job.options, job.scope)
        if matches then
            filteredRows[#filteredRows + 1] = row
        elseif matches == nil then unknown = unknown + 1 end
    end
    BrowseDebug(job, string.format("Local filters: input=%d; accepted=%d; rejected=%d; unknown=%d", #rows, #filteredRows, #rows - #filteredRows - unknown, unknown))
    rows = filteredRows
    -- Exact means the complete display name, including any suffix.
    -- Learn all native keys before filtering; never guess a suffix ID.
    local unresolved = unknown
    if job.exactName then
        local exactRows = {}
        local name = job.exactName:lower()
        for _, row in ipairs(rows) do
            if not self:IsString(row.name) then
                unresolved = unresolved + 1
            elseif row.name:lower() == name then
                exactRows[#exactRows + 1] = row
            end
        end
        rows = exactRows
        -- Some servers browse by the base name, not the random ending.
        -- Try the prefix before the final " of " once, still filtering
        -- against the original full name. No retry on uncertain replies.
        if #rows == 0 and invalid == 0 and unresolved == 0
            and not job.suffixFallback then
            local baseName = job.exactName:match("^(.*) [oO][fF] .+$")
            if baseName and baseName ~= "" then
                -- Reuse the same job, preserving combined-search ownership.
                job.query = baseName
                job.browseRows = nil
                job.suffixFallback = true
                job.phase, job.sent, job.dirty = "ready", false, false
                job.deadline = GetTime() + 15
                self:SetStatus("Looking up the base item...")
                self:Wake(job)
                return
            end
        end
    end

    if job.multi then
        local multi = job.multi
        for _, row in ipairs(rows) do
            local _, signature = self:CopyItemKey(row.itemKey)
            if signature then
                local index = multi.byKey[signature]
                if index then
                    multi.rows[index] = row
                else
                    multi.rows[#multi.rows + 1] = row
                    multi.byKey[signature] = #multi.rows
                end
            end
        end
        multi.warnings = multi.warnings or invalid > 0 or unresolved > 0
        rows = multi.rows
    end
    -- Several different native keys may share the same visible name.
    -- Distinguish those rows without changing their price-history keys.
    local nameCounts = {}
    for _, row in ipairs(rows) do
        if row.name then
            local name = row.name:lower()
            nameCounts[name] = (nameCounts[name] or 0) + 1
        end
    end
    for _, row in ipairs(rows) do
        if row.name and nameCounts[row.name:lower()] > 1 then
            local key = row.itemKey
            row.displayName = string.format("%s [%d/%d/%d/%d]",
                row.name, key.itemID, key.itemLevel,
                key.itemSuffix, key.battlePetSpeciesID)
        end
    end
    table.sort(rows, function(a, b)
        local ap = a.price > 0 and a.price or math.huge
        local bp = b.price > 0 and b.price or math.huge
        if ap == bp then return (a.name or "") < (b.name or "") end
        return ap < bp
    end)
    -- Sorting changes the row indices used for deduplication between
    -- successive query groups. Rebuild the index before the next job.
    if job.multi then
        job.multi.byKey = {}
        for index, row in ipairs(rows) do
            local _, signature = self:CopyItemKey(row.itemKey)
            if signature then job.multi.byKey[signature] = index end
        end
    end
    self.results = rows
    self.resultScope = job.scope
    local message = string.format("%d item keys found.", #rows)
    if invalid > 0 or unresolved > 0 then
        message = message .. " Unreadable/filter-unknown rows skipped."
    end
    if pending > 0 then
        message = message .. " Some item data still pending."
    end
    if not job.scope then message = message .. " Market unknown; not saved." end
    self:FinishJob(job, message, false, true)
    if not job.multi and not job.noAutoDetail and #rows == 1 and invalid == 0
        and unresolved == 0 and self.page == "Browse"
        and rows[1].isCommodity ~= nil then
        self:OpenDetails(rows[1])
    end
end

local function SameKey(a, b)
    if not ReadableTable(a) or not ReadableTable(b) then return false end
    for _, field in ipairs({
        "itemID", "itemLevel", "itemSuffix", "battlePetSpeciesID",
    }) do
        if not Module:IsNumber(a[field])
            or not Module:IsNumber(b[field]) or a[field] ~= b[field] then
            return false
        end
    end
    return true
end

function Module:OpenDetails(row, directQuery)
    if self.job or self.purchase or (self.detailItem and not directQuery)
        or not row or not row.itemKey then
        return
    end
    if row.isCommodity == nil then ResolveRow(row) end
    if row.isCommodity == nil then
        self:SetStatus("Item data loading. Select the item again.")
        return
    end
    local request = {
        row = row, key = row.itemKey,
        commodity = row.isCommodity, id = row.itemID,
    }
    if self:StartJob("detail", request) then
        local _, signature = self:CopyItemKey(row.itemKey)
        if signature ~= self.purchaseItemSignature then
            self.purchaseItemSignature = signature
            self.purchaseNotice = nil
            if self.ResetPurchaseQuantity then self:ResetPurchaseQuantity() end
        end
        self.summaryResults = not directQuery and self.results or nil
        self.directQuery = directQuery
        self.detailItem = row
        self.results = {}
        self.resultScope = self.job.scope
        if self.job.scope then self:RememberItemKey(self.job.scope, row) end
        if self.Refresh then self:Refresh() end
        return true
    end
end

function Module:BackToBrowse()
    if self.job or self.purchase or not self.detailItem
        or not self.summaryResults or #self.summaryResults < 2 then return end
    if self.sniper then self:StopSniping("Sniping stopped.") end
    self.purchaseSnapshot = nil
    self.results = self.summaryResults
    self.summaryResults = nil
    self.detailItem = nil
    self.directQuery = nil
    self:SetStatus(string.format("%d item keys found.", #self.results))
    if self.Refresh then self:Refresh() end
end

local function DetailAPI(job, commodityName, itemName, ...)
    local request = job.query
    if request.commodity then
        return API(commodityName, request.id, ...)
    end
    return API(itemName, request.key, ...)
end

function Module:ReadDetails(job)
    local request = job.query
    local source = request.row
    local count = DetailAPI(job, "GetNumCommoditySearchResults",
        "GetNumItemSearchResults")
    if not self:IsNumber(count) or count < 0 or count % 1 ~= 0 then
        self:FinishJob(job, "Invalid detail result count.", true)
        return
    end
    -- Reconstructed equipment keys are candidates until a native
    -- detailed result confirms them. A zero result is inconclusive.
    if count == 0 and source.inferred and self.directQuery then
        local query = self.directQuery
        self:FinishJob(job, "Resolving the snapshot item key via Browse...")
        if self:StartJob("browse", query) then
            self.job.exactName = query
        end
        return
    end
    local rows, tiers, groups = {}, {}, {}
    local invalid, buyoutQuantity = 0, 0
    local now = self:Now()
    for index = 1, count do
        local result = DetailAPI(job, "GetCommoditySearchResultInfo",
            "GetItemSearchResultInfo", index)
        local price, qty, link
        if ReadableTable(result) then
            local identity = request.commodity
                and self:IsNumber(result.itemID)
                and result.itemID == request.id
                or not request.commodity
                and SameKey(result.itemKey, request.key)
            if identity then
                qty = result.quantity
                if request.commodity then
                    price = result.unitPrice
                else
                    price = result.buyoutAmount
                    link = result.itemLink
                    if UI:CanAccessValue(price) and price == nil then
                        price = 0
                    end
                end
            end
        end
        if self:IsNumber(price) and price >= 0 and price % 1 == 0
            and self:IsNumber(qty) and qty > 0 and qty % 1 == 0 then
            if price > 0 then
                local row = {
                    itemID = source.itemID, itemKey = source.itemKey,
                    name = source.name, key = source.key,
                    icon = source.icon, quality = source.quality,
                    link = self:IsString(link) and link or source.link,
                    price = price, quantity = qty, seenAt = now,
                    source = "detail", isDetail = true,
                    isCommodity = request.commodity,
                }
                local account = result.containsAccountItem
                local own = result.containsOwnerItem
                local external = UI:CanAccessValue(account)
                    and account == false and UI:CanAccessValue(own)
                    and own == false
                if request.commodity then
                    local ownerCount = result.numOwnerItems
                    row.buyable = external and self:IsNumber(ownerCount)
                        and ownerCount == 0 and qty or 0
                    local group = groups[price]
                    if group then
                        group.quantity = group.quantity + qty
                        group.buyable = group.buyable + row.buyable
                    else
                        groups[price] = row
                        rows[#rows + 1] = row
                    end
                else
                    -- Item results are buckets: quantity is available
                    -- supply, not the size of the selected buyout.
                    -- PlaceBid targets one exact native auction ID.
                    local auctionID = result.auctionID
                    if external
                        and self:IsNumber(auctionID) and auctionID > 0
                        and auctionID % 1 == 0 and self:IsString(link) then
                        row.auctionID = auctionID
                        row.buyable = 1
                    end
                    rows[#rows + 1] = row
                end
                tiers[price] = (tiers[price] or 0) + qty
                buyoutQuantity = buyoutQuantity + qty
            end
        else
            invalid = invalid + 1
        end
    end
    table.sort(rows, function(a, b) return a.price < b.price end)
    if count > 0 and invalid == 0 and source.inferred
        and job.scope and job.scope == self:GetMarketKey() then
        source.inferred = nil
        self:RememberItemKey(job.scope, source)
    end
    if rows[1] and job.scope and job.scope == self:GetMarketKey() then
        local observation = {
            itemID = source.itemID, name = source.name,
            link = source.link, icon = source.icon, quality = source.quality,
            price = rows[1].price, quantity = buyoutQuantity,
        }
        local reference = invalid == 0
            and self:ReferencePrice(tiers, buyoutQuantity) or nil
        self:Record(job.scope, observation,
            invalid == 0 and "detail" or "partial", now, reference)
    end
    if job.sellSelection then
        -- Sell market data must never authorize a buy or replace Browse.
        if invalid == 0 and job.scope and job.scope == self:GetMarketKey() then
            job.sellRows = rows
        end
        self:FinishJob(job, invalid == 0 and "Sell market prices refreshed."
            or "Incomplete sell market prices. Refresh again.")
        return
    end
    self.results = rows
    self.resultScope = job.scope
    if invalid == 0 and job.scope and job.scope == self:GetMarketKey() then
        self.purchaseSnapshot = {
            request = request, rows = rows, scope = job.scope,
            foundAt = Clock(),
        }
    end
    local message = string.format("%s: %d %s, %d buyout units.",
        source.name or ("Item " .. source.itemID), #rows,
        request.commodity and "price tiers" or "auction buckets",
        buyoutQuantity)
    if invalid > 0 then message = message .. " Unreadable rows skipped." end
    self:FinishJob(job, message)
end

-- ReplicateItems has a 0-based index and 18 return values. UI:SafeCall
-- returns only eight values, so use pcall directly for this API.
local function ReadListing(index, allowIncomplete)
    local ok, name, icon, count, quality, _, _, _, _, _, buyout,
        _, _, _, _, _, _, id, complete =
        pcall(C_AuctionHouse.GetReplicateItemInfo, index)
    local knownID = ok and Module:IsNumber(id) and id > 0
        and id % 1 == 0 and id or nil
    if not ok then return nil, knownID, "GetReplicateItemInfo error" end
    local flagReadable = UI:CanAccessValue(complete)
    local incomplete = not flagReadable or complete ~= true
    if incomplete and not allowIncomplete then
        return nil, knownID, "hasAllInfo not true"
    end
    if not flagReadable then return nil, knownID, "unreadable hasAllInfo" end
    if not knownID then return nil, nil, "invalid itemID" end
    if not Module:IsNumber(count) or count <= 0 or count % 1 ~= 0 then
        return nil, knownID, "invalid count"
    end
    if not Module:IsNumber(buyout) or buyout < 0 or buyout % 1 ~= 0 then
        return nil, knownID, "invalid buyout"
    end
    -- A zero buyout in an incomplete row might be a placeholder.
    -- Do not turn it into a confirmed bid-only observation.
    if incomplete and buyout == 0 then
        return nil, knownID, "unconfirmed zero buyout"
    end
    -- Bid-only complete listings still contain catalogue identities.
    local link = API("GetReplicateItemLink", index)
    local linkName = NameFromLink(link)
    if incomplete then
        if Module:IsString(link) then
            local linkID = tonumber(link:match("|Hitem:(%d+)[:|]"))
            if linkID ~= knownID or not Module:IsString(linkName) then
                return nil, knownID, "invalid item link identity"
            end
        else
            -- Do not replace a potentially suffixed gear name with
            -- the base name obtained from GetItemInfo(itemID).
            if not Module:IsString(name) then
                return nil, knownID, "missing item name"
            end
            local instant = C_Item and C_Item.GetItemInfoInstant
            local _, _, _, _, _, class = UI:SafeCall(instant, knownID)
            local classes = Enum and Enum.ItemClass
            if not classes or not Module:IsNumber(class)
                or class == classes.Weapon or class == classes.Armor
                or class == classes.Battlepet then
                return nil, knownID, "unconfirmed variant without link"
            end
        end
    end
    name = linkName or name
    if not Module:IsString(name) then
        return nil, knownID, "missing item name"
    end
    return {
        itemID = id, name = name,
        link = Module:IsString(link) and link or nil,
        icon = Module:IsNumber(icon) and icon or nil,
        quality = Module:IsNumber(quality) and quality or nil,
        price = math.ceil(buyout / count), quantity = count,
        replicateBuyout = buyout, incomplete = incomplete,
    }
end

-- ReplicateItems has no ItemKey return. Derive a candidate from the
-- actual item hyperlink and local item metadata, never from a guessed
-- suffix name. Stage identities separately from aggregated prices.
local function CaptureSnapshotKey(job, row)
    local level, suffix, commodityOnly = 0, 0, true
    local itemString = Module:IsString(row.link)
        and row.link:match("|Hitem:([%-%d:]+)|h")
    if itemString then
        local fields = {}
        for field in (itemString .. ":"):gmatch("(.-):") do
            fields[#fields + 1] = field
            if #fields == 7 then break end
        end
        local linkID = tonumber(fields[1])
        local rawSuffix = fields[7]
        if linkID == row.itemID and rawSuffix ~= nil then
            local parsed = rawSuffix == "" and 0 or tonumber(rawSuffix)
            if Module:IsNumber(parsed) and parsed % 1 == 0 then
                suffix = parsed
                local class = job.itemClasses[row.itemID]
                if class == nil then
                    if C_Item and C_Item.GetItemInfoInstant then
                        local _, _, _, _, _, value = UI:SafeCall(
                            C_Item.GetItemInfoInstant, row.itemID)
                        if Module:IsNumber(value) then class = value end
                    end
                    job.itemClasses[row.itemID] = class
                end
                local classes = Enum and Enum.ItemClass
                if classes and Module:IsNumber(class) then
                    if class == classes.Weapon or class == classes.Armor then
                        local actual = C_Item.GetDetailedItemLevelInfo
                            and UI:SafeCall(C_Item.GetDetailedItemLevelInfo,
                                row.link)
                        if Module:IsNumber(actual) and actual > 0
                            and actual % 1 == 0 then
                            level, commodityOnly = actual, false
                        end
                    elseif suffix == 0 then
                        commodityOnly = false
                    end
                end
            end
        end
    end
    if commodityOnly then level, suffix = 0, 0 end
    local signature = string.format("%d:%d:%d:0", row.itemID, level, suffix)
        .. ":" .. row.name:lower()
    if job.catalogue[signature] then return end
    local key = Module:CopyItemKey(API("MakeItemKey",
        row.itemID, level, suffix, 0))
    if not key then return end
    job.catalogue[signature] = {
        itemID = row.itemID, itemKey = key, name = row.name,
        link = row.link, icon = row.icon, quality = row.quality,
        commodityOnly = commodityOnly,
    }
    job.catalogueKeys[#job.catalogueKeys + 1] = signature
end

local function CommitSnapshotKey(job, row)
    local name = row.name
    if not ResolveRow(row) or type(row.isCommodity) ~= "boolean"
        or row.name:lower() ~= name:lower() then return false end
    if row.commodityOnly and not row.isCommodity then return false end
    row.inferred = not row.isCommodity or nil
    Module:RememberItemKey(job.scope, row)
    return true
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

-- Sample at most one readable row per evenly spaced index bucket.
-- Raw buyout, item ID and stack size must remain stable; metadata
-- (including names and links) may legitimately become available later.
local function RememberSample(job, index, row)
    local bucket = math.floor(index / job.sampleStride)
    if job.samples[bucket] then return end
    job.samples[bucket] = {
        index = index, id = row.itemID, count = row.quantity,
        buyout = row.replicateBuyout,
    }
end

local function CheckSamples(job)
    for _, sample in pairs(job.samples) do
        local ok, _, _, count, _, _, _, _, _, _, buyout,
            _, _, _, _, _, _, id =
            pcall(C_AuctionHouse.GetReplicateItemInfo, sample.index)
        if ok and Module:IsNumber(id) and id > 0 and id % 1 == 0
            and Module:IsNumber(count) and count > 0 and count % 1 == 0
            and Module:IsNumber(buyout) and buyout >= 0 and buyout % 1 == 0 then
            job.debugSampleChecks = (job.debugSampleChecks or 0) + 1
            if id ~= sample.id or count ~= sample.count
                or buyout ~= sample.buyout then
                return string.format("sample index %d changed", sample.index)
            end
        end
    end
end

local function TakeListing(job, index, allowIncomplete)
    local row, id, reason = ReadListing(index, allowIncomplete)
    if row then
        RememberSample(job, index, row)
        -- Relax only historical price reads, never native key learning.
        if not row.incomplete then CaptureSnapshotKey(job, row) end
        if row.price == 0 then
            return true, row.itemID, "complete" -- no buyout observation
        end
        local price, qty = row.price, row.quantity
        local key = Module:PriceKey(row.itemID, row.name)
        if key and Collect(job, row) then
            local group = job.groups[key]
            group.tiers[price] = (group.tiers[price] or 0) + qty
            return true, row.itemID,
                row.incomplete and "incomplete" or "complete"
        end
        id, reason = row.itemID, "invalid price key"
    end
    reason = reason or "unknown read failure"
    local failures = job.debugFailures
    failures[reason] = (failures[reason] or 0) + 1
    if failures[reason] <= 2 then
        FullTrace(job, string.format("read failure: %s; index=%d; itemID=%s",
            reason, index, tostring(id or "-")))
    end
    -- Request metadata once per missing item. Do not retry the whole
    -- snapshot, and do not send another auction house request.
    if id and not job.requestedItems[id] then
        job.requestedItems[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            UI:SafeCall(C_Item.RequestLoadItemDataByID, id)
        end
    end
    return false, id, reason
end

local function CountReadable(job, id)
    job.readable = job.readable + 1
    job.readableIDs[id] = (job.readableIDs[id] or 0) + 1
end

local function Harvest(job)
    local stop = math.min(job.count, job.index + FULL_CHUNK_LIMIT)
    local started = Clock()
    while job.index < stop do
        local index = job.index
        job.index = job.index + 1
        local ok, id, reason = TakeListing(job, index)
        if ok then
            CountReadable(job, id)
        else
            job.pending[#job.pending + 1] = index
            job.pendingIDs[index] = id or false
            if reason == "hasAllInfo not true" then
                job.initialIncomplete = job.initialIncomplete + 1
            end
        end
        if job.index % 25 == 0
            and Clock() - started >= FULL_CHUNK_SECONDS then break end
    end
end

local function RetryListings(job, fallback)
    local stop = math.min(#job.pending, job.retryIndex + FULL_CHUNK_LIMIT - 1)
    local started = Clock()
    while job.retryIndex <= stop
        and (fallback or GetTime() < job.metadataDeadline) do
        local index = job.pending[job.retryIndex]
        job.retryIndex = job.retryIndex + 1
        -- A switch to fallback may occur halfway through a retry
        -- round. Its input still includes already resolved indices.
        if job.pendingIDs[index] ~= nil then
            local ok, id, result = TakeListing(job, index, fallback)
            if ok then
                CountReadable(job, id)
                job.pendingIDs[index] = nil
                if fallback then
                    if result == "incomplete" then
                        job.fallbackIncomplete = job.fallbackIncomplete + 1
                    else
                        job.fallbackComplete = job.fallbackComplete + 1
                    end
                    job.fallbackReasons[index] = nil
                end
            else
                job.retryPending[#job.retryPending + 1] = index
                if id then job.pendingIDs[index] = id end
                if fallback then job.fallbackReasons[index] = result end
            end
        end
        if job.retryIndex % 25 == 0
            and Clock() - started >= FULL_CHUNK_SECONDS then break end
    end
end

local function StartRetry(job, pending, round)
    local now = GetTime()
    job.phase = "retry"
    job.pending = pending
    job.retryPending = {}
    job.retryIndex = 1
    job.retryRound = round
    if round == 1 then
        job.metadataDeadline = math.min(job.readDeadline,
            now + FULL_METADATA_TIMEOUT)
        job.progressHistory = { { at = now, readable = job.readable } }
        job.nextProgressSample = now + 1
    end
    -- Give item cache events a chance to arrive between complete rounds.
    job.retryAfter = now + 0.25
    FullPhase(job, now)
    if round == 1 or round % 10 == 0 then
        FullTrace(job, string.format(
            "metadata retry round %d: %d pending; %.1fs left",
            round, #pending, math.max(0, job.metadataDeadline - now)))
    end
end

local function RetryStopReason(job, now)
    if job.readable == job.count then return "all listings readable" end
    if now >= job.metadataDeadline then return "metadata time limit" end
    if now < job.nextProgressSample then return end
    job.nextProgressSample = now + 1
    local samples = job.progressHistory
    samples[#samples + 1] = { at = now, readable = job.readable }
    -- Keep the most recent sample at or before the rolling window.
    -- Normalize the threshold for the actual elapsed sample interval.
    while #samples > 1 and samples[2].at <= now - FULL_PROGRESS_WINDOW do
        table.remove(samples, 1)
    end
    local first = samples[1]
    local elapsed = now - first.at
    if elapsed < FULL_PROGRESS_WINDOW then return end
    local gained = job.readable - first.readable
    local minimum = math.ceil(job.count * FULL_PROGRESS_FRACTION
        * elapsed / FULL_PROGRESS_WINDOW)
    if gained < minimum then
        return string.format("slow progress: %d/%d listings in %.1fs",
            gained, minimum, elapsed)
    end
end

local function StartFallback(job, pending, round, reason)
    local now = GetTime()
    job.phase = "fallback"
    job.pending, job.retryPending, job.retryIndex = pending, {}, 1
    job.fallbackRound = round
    job.retryAfter = now + (round == 1 and 0 or 0.25)
    if round == 1 then
        job.fallbackInitial = job.count - job.readable
        job.fallbackReasons = {}
        job.progressHistory = nil
        FullPhase(job, now)
        FullTrace(job, "metadata retry ended: " .. reason
            .. "; unresolved=" .. job.fallbackInitial
            .. "; strict recovery=" .. (job.initialPending - job.fallbackInitial))
    end
    FullTrace(job, string.format("fallback pass %d/%d: %d unresolved",
        round, FULL_FALLBACK_PASSES, job.count - job.readable))
end

-- Only unresolved indices remain in this map. Successful retries
-- remove their index exactly once, so repeated rounds cannot double
-- count quantities. Unknown IDs still disqualify all references.
local function FinishMetadata(job, reason)
    job.unread = 0
    local distinct, unknown = 0, 0
    for _, id in pairs(job.pendingIDs) do
        job.unread = job.unread + 1
        if id then
            if not job.unreadIDs[id] then distinct = distinct + 1 end
            job.unreadIDs[id] = (job.unreadIDs[id] or 0) + 1
        else
            job.unknownUnread = true
            unknown = unknown + 1
        end
    end
    FullTrace(job, string.format(
        "metadata finished: %d unresolved; %d distinct missing item IDs; "
        .. "%d unknown IDs; %d strict retry rounds; %s",
        job.unread, distinct, unknown, job.retryRound or 0, reason))
    if job.fallbackRound then
        local failures = {}
        for index in pairs(job.pendingIDs) do
            local why = job.fallbackReasons[index] or "not checked"
            failures[why] = (failures[why] or 0) + 1
        end
        FullTrace(job, "remaining fallback rejection reasons: "
            .. FullCounters(failures))
    end
    job.pending, job.pendingIDs, job.retryPending = nil, nil, nil
    job.fallbackReasons = nil
end

-- Compare only final unresolved listing counts from stable, fully
-- traversed snapshots. Retry attempts are not additional auctions.
-- Keep just one previous histogram in session memory, scoped to the
-- same market.
local function ReportMissingIDs(job)
    if job.partialReason then
        FullTrace(job, "missing ID comparison skipped: unstable/abandoned pass")
        return
    end
    local previous = Module.lastFullMissingIDs
    local prior = type(previous) == "table" and previous.scope == job.scope
        and type(previous.counts) == "table" and previous.counts or nil
    local counts, ranked = {}, {}
    local repeated, previousDistinct, disappeared = 0, 0, 0
    local withoutReadable, affectedReadable = 0, 0
    for id, missing in pairs(job.unreadIDs) do
        counts[id] = missing
        local read = job.readableIDs[id] or 0
        ranked[#ranked + 1] = { id = id, missing = missing, read = read }
        if read == 0 then withoutReadable = withoutReadable + 1
        else affectedReadable = affectedReadable + 1 end
        if prior and prior[id] then repeated = repeated + 1 end
    end
    table.sort(ranked, function(a, b)
        if a.missing ~= b.missing then return a.missing > b.missing end
        return a.id < b.id
    end)
    FullTrace(job, string.format(
        "missing ID distribution: %d known IDs; %d entirely unreadable; "
        .. "%d with readable and unreadable listings",
        #ranked, withoutReadable, affectedReadable))
    if prior then
        for id in pairs(prior) do
            previousDistinct = previousDistinct + 1
            if not counts[id] then disappeared = disappeared + 1 end
        end
        FullTrace(job, string.format(
            "missing IDs vs previous scan: %d previous; %d repeated (%.2f%% "
            .. "of current); %d newly missing; %d no longer missing",
            previousDistinct, repeated,
            #ranked > 0 and repeated * 100 / #ranked or 0,
            #ranked - repeated, disappeared))
        -- No longer missing does not prove the item was present/readable.
    else
        FullTrace(job, "missing IDs: no previous same-market baseline")
    end
    local limit = math.min(FULL_MISSING_TOP, #ranked)
    FullTrace(job, string.format("top %d missing item IDs "
        .. "(final unresolved listings; current readable; previous missing):",
        limit))
    for i = 1, limit do
        local row = ranked[i]
        FullTrace(job, string.format(
            "  %02d. itemID=%d; missing=%d; readable=%d; previous=%s",
            i, row.id, row.missing, row.read,
            prior and tostring(prior[row.id] or 0) or "-"))
    end
    Module.lastFullMissingIDs = { scope = job.scope, counts = counts }
end

local function FullCount()
    local count = API("GetNumReplicateItems")
    if Module:IsNumber(count) and count >= 0 and count % 1 == 0 then
        return count
    end
end

local function BeginHarvest(job, count, now)
    job.phase = "harvest"
    job.count, job.index, job.unread, job.readable = count, 0, 0, 0
    job.groups, job.keys = {}, {}
    job.catalogue, job.catalogueKeys, job.itemClasses = {}, {}, {}
    job.catalogueIndex, job.learnedKeys = 1, 0
    job.pending, job.pendingIDs, job.requestedItems, job.unreadIDs =
        {}, {}, {}, {}
    job.readableIDs = {}
    job.samples = {}
    job.sampleStride = math.max(1, math.ceil(count / FULL_SAMPLE_LIMIT))
    job.nextSampleCheck = now + FULL_SAMPLE_INTERVAL
    job.metadataDeadline, job.progressHistory = nil, nil
    job.initialIncomplete, job.initialPending = 0, nil
    job.fallbackInitial, job.fallbackRound = nil, nil
    job.fallbackComplete, job.fallbackIncomplete = 0, 0
    job.fallbackReasons, job.retryRound = nil, nil
    job.unknownUnread = nil
    job.observedAt = Module:Now()
    job.deadline = job.readDeadline
    job.dirty = false
    FullPhase(job, now)
    FullTrace(job, "reading snapshot: " .. count
        .. " listings; pass=" .. ((job.restarts or 0) + 1))
end

-- Keep only one pass's observations. A shifted replicate index can no
-- longer be matched to the previous auction (there is no auction ID).
-- Never merge counts or price tiers from two different passes.
local function KeepBestPass(job)
    if not job.readable or job.readable == 0 then return end
    if job.bestPass and job.bestPass.readable >= job.readable then return end
    job.bestPass = {
        readable = job.readable, count = job.count, observedAt = job.observedAt,
        initialIncomplete = job.initialIncomplete,
        initialPending = job.initialPending,
        fallbackInitial = job.fallbackInitial,
        fallbackComplete = job.fallbackComplete,
        fallbackIncomplete = job.fallbackIncomplete,
        groups = job.groups, keys = job.keys,
        catalogue = job.catalogue, catalogueKeys = job.catalogueKeys,
    }
end

local function BeginCommit(job)
    job.phase, job.commitIndex, job.catalogueIndex = "commit", 1, 1
    job.learnedKeys = 0
    job.bestPass = nil
    -- Finite local commit batches no longer depend on network readiness
    -- or the mutable native replicate buffer.
    job.deadline = nil
    FullPhase(job, GetTime())
    FullTrace(job, string.format(
        "captured %d/%d readable; %d unread; %d price groups; %d key candidates",
        job.readable, job.count, job.unread, #job.keys, #job.catalogueKeys))
end

local function SavePartial(job, reason)
    KeepBestPass(job)
    local best = job.bestPass
    if not best then
        Module:FinishJob(job, "Full scan: " .. reason
            .. "; no readable listings.", true)
        return
    end
    job.readable, job.count = best.readable, best.count
    job.observedAt = best.observedAt
    job.initialIncomplete, job.initialPending =
        best.initialIncomplete, best.initialPending
    job.fallbackInitial, job.fallbackComplete, job.fallbackIncomplete =
        best.fallbackInitial, best.fallbackComplete, best.fallbackIncomplete
    job.groups, job.keys = best.groups, best.keys
    job.catalogue, job.catalogueKeys = best.catalogue, best.catalogueKeys
    job.unread = math.max(0, job.count - job.readable)
    job.unreadIDs, job.unknownUnread = {}, true
    job.readableIDs = {}
    job.partialReason = reason
    FullTrace(job, "partial fallback: " .. reason
        .. "; preserving best single pass, no reference prices")
    BeginCommit(job)
end

local function BufferChanged(job, now, count, reason)
    FullTrace(job, string.format(
        "buffer changed: %s; count=%s -> %s; index=%s; readable=%s",
        reason or "count changed", tostring(job.count), tostring(count),
        tostring(job.index), tostring(job.readable)))
    KeepBestPass(job)
    if (job.restarts or 0) >= FULL_RESTART_LIMIT
        or now >= job.readDeadline then
        SavePartial(job, "buffer changed repeatedly")
        return
    end
    job.restarts = (job.restarts or 0) + 1
    job.phase = "settle"
    job.count, job.quietUntil = count or -1, now + 2
    job.deadline = math.min(job.readDeadline, now + FULL_SETTLE_TIMEOUT)
    job.dirty = false
    -- The prior pass is frozen in bestPass. Clear active progress;
    -- a later restart/timeout must not relabel it with a new count.
    job.readable, job.index = nil, nil
    job.initialIncomplete, job.initialPending, job.fallbackInitial = nil, nil, nil
    job.fallbackComplete, job.fallbackIncomplete = nil, nil
    job.groups, job.keys, job.catalogue, job.catalogueKeys = nil, nil, nil, nil
end

local function DurationText(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function Module:GetFullScanStatus()
    local job = self.job
    if not job or job.kind ~= "full" then return nil end
    local now = GetTime()
    local elapsed = DurationText(now - job.createdAt)
    local prefix = "Full scan [" .. elapsed .. "] "
    local restart = (job.restarts or 0) > 0
        and string.format(" | reread %d/%d", job.restarts, FULL_RESTART_LIMIT)
        or ""
    if job.phase == "ready" then
        return prefix .. "Waiting for native request readiness"
    elseif job.phase == "reply" then
        local silent = not job.replyActivity and not job.nativeSent
            and not job.acknowledged and not job.dirty
            and now < job.sentAt + FULL_SILENT_TIMEOUT
        local deadline = silent and (job.sentAt + FULL_SILENT_TIMEOUT)
            or job.deadline
        return prefix .. "Waiting for server snapshot ("
            .. DurationText(deadline - now)
            .. (silent and " to silence check)" or " left)")
    elseif job.phase == "settle" then
        return prefix .. "Receiving / settling: "
            .. (job.count >= 0 and tostring(job.count) .. " listings" or "waiting for count")
            .. restart
    elseif job.phase == "harvest" then
        return prefix .. string.format("Reading %d/%d (%d%%), %d pending",
            job.index, job.count, math.floor(job.index * 100 / job.count),
            #job.pending) .. restart
    elseif job.phase == "retry" then
        return prefix .. string.format(
            "Item data retry %d: %d pending, %d readable (%s left)",
            job.retryRound, job.count - job.readable, job.readable,
            DurationText(job.metadataDeadline - now)) .. restart
    elseif job.phase == "fallback" then
        return prefix .. string.format(
            "Fallback %d/%d: %d pending, %d recovered",
            job.fallbackRound, FULL_FALLBACK_PASSES, job.count - job.readable,
            job.fallbackComplete + job.fallbackIncomplete) .. restart
    elseif job.phase == "commit" then
        local partial = job.partialReason and "partial " or ""
        if job.commitIndex <= #job.keys then
            return prefix .. string.format("Saving %sprices %d/%d",
                partial, job.commitIndex - 1, #job.keys)
        end
        return prefix .. string.format("Saving %sitem keys %d/%d",
            partial, job.catalogueIndex - 1, #job.catalogueKeys)
    end
end

function Module:Pump(job)
    if self.job ~= job or not self.ahOpen or self.closingAH then return end
    local now = GetTime()
    if job.kind == "full" then
        FullPhase(job, now)
        if now >= job.debugNextProgress then
            job.debugNextProgress = now + FULL_TRACE_INTERVAL
            FullTrace(job, (self:GetFullScanStatus() or job.phase)
                .. "; native ready=" .. tostring(self:GetNativeRequestReady())
                .. "; events: " .. FullCounters(job.debugEvents))
        end
    end
    if job.scope and job.scope ~= self:GetMarketKey() then
        self:FinishJob(job, "Market changed; scan discarded.", job.sent)
        return
    end
    if job.phase == "browseMetadata" then
        self:FinishBrowseMetadata(job)
        return
    end
    if job.kind == "full" and job.phase == "reply"
        and now >= job.sentAt + FULL_SILENT_TIMEOUT
        and not job.silenceChecked then
        job.silenceChecked = true
        local count = FullCount()
        if not job.replyActivity and not job.nativeSent
            and not job.acknowledged and not job.dirty
            and count ~= nil and count == job.previousCount
            and self:GetNativeRequestReady() == true then
            FullTrace(job, "180s silence; no native events or buffer change")
            if not job.manualRetry then
                self.fullScanRetry = {
                    requestAt = job.requestAt, scope = job.scope,
                }
                self:FinishJob(job,
                    "No response after 3 minutes. Manual retry available.")
            else
                self:FinishJob(job,
                    "Retry received no response. Full scan cooldown retained.")
            end
            return
        end
        FullTrace(job, "silence check: retaining normal reply deadline")
    end
    if job.deadline and now > job.deadline then
        if job.kind == "full" then
            FullTrace(job, "phase deadline reached; nativeSent="
                .. tostring(job.nativeSent) .. "; ack="
                .. tostring(job.acknowledged) .. "; dirty=" .. tostring(job.dirty))
            if job.phase == "settle" or job.phase == "harvest"
                or job.phase == "retry" or job.phase == "fallback" then
                SavePartial(job, "local " .. job.phase .. " timeout")
                if self.job == job then self:Wake(job) end
            else
                self:FinishJob(job, "Full scan timed out in " .. job.phase
                    .. " after " .. DurationText(now - job.createdAt)
                    .. "; normal search available.", job.sent)
            end
        else
            self:FinishJob(job, "Auction query timed out.", job.sent)
        end
        return
    end

    if job.phase == "ready" or job.phase == "page" then
        if job.notBefore and now < job.notBefore then
            self:Wake(job, job.notBefore - now)
            return
        end
        job.notBefore = nil
        if not self:CanRequest(job.sniper and 2 or 0) then
            self:Wake(job, job.sniper and 0.025 or 0.05)
            return
        end
        if job.kind == "full" and job.manualRetry
            and FullCooldownRemaining() > 0
            and not self:FullScanRetryAvailable() then
            self:FinishJob(job, "Retry no longer available. Cooldown retained.")
            return
        end
        local page = job.phase == "page"
        job.requestPage = page
        job.phase = "reply"
        job.sent = true
        job.nativeSent = false
        job.dirty = false
        job.received = false
        job.acknowledged = false
        job.sentAt = now
        job.changedAt = now
        job.sending = true
        job.deadline = now + (job.kind == "full" and FULL_REPLY_TIMEOUT or 25)
        local order = Enum and Enum.AuctionHouseSortOrder
        local sorts = order and {
            { sortOrder = order.Price, reverseSort = false },
        } or {}
        local ok
        if page and job.kind == "browse" then
            ok = Send("RequestMoreBrowseResults")
        elseif page and job.kind == "detail" then
            local request = job.query
            if request.commodity then
                ok = Send("RequestMoreCommoditySearchResults", request.id)
            else
                ok = Send("RequestMoreItemSearchResults", request.key)
            end
        elseif job.kind == "browse" and job.batchKeys then
            ok = Send("SearchForItemKeys", job.batchKeys, sorts)
        elseif job.kind == "browse" then
            local category, options = job.category, job.options or {}
            local filters = category and category.implicitFilter
                and { category.implicitFilter } or {}
            -- Include all qualities explicitly, as native usable queries
            -- may require a quality mask. Keep local quality filtering.
            local nativeFilter = Enum.AuctionHouseFilter
            for _, quality in ipairs({
                nativeFilter.PoorQuality,
                nativeFilter.CommonQuality,
                nativeFilter.UncommonQuality,
                nativeFilter.RareQuality,
                nativeFilter.EpicQuality,
                nativeFilter.LegendaryQuality,
            }) do
                filters[#filters + 1] = quality
            end
            if options.usable then
                filters[#filters + 1] = nativeFilter.UsableOnly
            end
            if _G.KamiBrowseDebug == true then
                local filterNames, categories = {}, {}
                for _, value in ipairs(filters) do
                    filterNames[#filterNames + 1] = tostring(value)
                end
                for _, value in ipairs(category and category.classFilters or {}) do
                    categories[#categories + 1] = tostring(value.classID)
                        .. ":" .. tostring(value.subClassID)
                        .. ":" .. tostring(value.inventoryType)
                end
                BrowseDebug(job, string.format(
                    "Send query=%q usable=%s filters=[%s] categories=[%s] minLevel=%s maxLevel=%s quality=%s",
                    job.query, tostring(options.usable), table.concat(filterNames, ","),
                    table.concat(categories, ","), tostring(options.minLevel or 0),
                    tostring(options.maxLevel or 0), tostring(options.quality)))
            end
            ok = Send("SendBrowseQuery", {
                searchString = job.query, sorts = sorts,
                minLevel = options.minLevel or 0, maxLevel = options.maxLevel or 0,
                filters = filters,
                itemClassFilters = category and category.classFilters or {},
            })
        elseif job.kind == "detail" then
            ok = Send("SendSearchQuery", job.query.key, sorts, true)
        elseif job.kind == "owned" then
            ok = Send("QueryOwnedAuctions", {})
        else
            -- Keep the local account-wide cooldown even when a call
            -- errors: a throwing call may already have reached the server.
            -- Consume the retry permit before calling the native API.
            self.fullScanRetry = nil
            job.requestAt = self:Now()
            self:GetDatabase().lastFullRequest = job.requestAt
            job.previousCount = FullCount()
            FullPhase(job, now)
            FullTrace(job, "calling ReplicateItems; previous buffer count="
                .. tostring(job.previousCount))
            local err
            ok, err = Send("ReplicateItems")
            FullTrace(job, "ReplicateItems returned; pcall=" .. tostring(ok)
                .. (not ok and Module:IsString(err) and (": " .. err) or ""))
        end
        job.sending = false
        if self.job ~= job then return end
        -- A synchronous native drop may already have scheduled the
        -- one allowed refresh retry. Do not overwrite that state.
        if job.phase ~= "reply" then return end
        if not ok then
            self:FinishJob(job, "Auction request failed.", true)
            return
        end
        if job.kind == "full" then
            self:SetStatus("Waiting for server snapshot...")
        elseif job.kind == "owned" then
            self:SetStatus("Loading your auctions...")
        elseif job.kind == "detail" then
            self:SetStatus((page and "Loading more price details for "
                or "Loading price details for ")
                .. (job.query.row.name or ("Item " .. job.query.id)) .. "...")
        else
            local prefix = job.multi and string.format("[%d/%d] ",
                job.multi.index, #job.multi.tasks) or ""
            self:SetStatus(prefix .. (page and "Loading more matching items..."
                or job.batchKeys and "Searching known item keys..."
                or job.query == "" and job.category
                    and ("Searching " .. job.category.path .. "...")
                or "Searching for " .. job.query .. "..."))
        end
    elseif job.phase == "reply" and job.dirty then
        -- Keep the cache-clear guard for generic update events. A
        -- matching explicit NEW_RESULTS_RECEIVED signal already proves
        -- receipt; read it on the deferred pump without a fixed delay.
        if job.kind ~= "full" and not job.received
            and (now - job.changedAt < 0.4 or now - job.sentAt < 0.6) then
            -- Preserve the cache-clear guard; remove only excess poll
            -- delay. An explicit matching result can advance this timer.
            local wait = math.max(0.4 - (now - job.changedAt),
                0.6 - (now - job.sentAt))
            self:Wake(job, job.sniper and math.max(0.01, wait) or 0.2)
            return
        end
        if job.kind == "owned" then
            local count = API("GetNumOwnedAuctions")
            if self:IsNumber(count) and count >= 0
                and (count > 0 or job.acknowledged)
                and self:ReadOwnedAuctions() then
                self:FinishJob(job, "Owned auctions updated.", false, true)
                return
            end
        elseif job.kind == "browse" then
            local rows = API("GetBrowseResults")
            if not ReadableTable(rows) then
                self:Wake(job, 0.2)
                return
            end
            if not job.received then
                if #rows == 0 then
                    -- An empty cache alone is not a negative result.
                    if not job.acknowledged then
                        self:Wake(job, 0.2)
                        return
                    end
                elseif now - job.sentAt < 1
                    or not BrowseMatches(job, rows) then
                    self:Wake(job, 0.2)
                    return
                end
            end
            job.dirty = false
            BrowseDebug(job, "Reply rows=" .. tostring(#rows))
            local full = API("HasFullBrowseResults")
            if not UI:CanAccessValue(full) or type(full) ~= "boolean" then
                self:FinishJob(job, "Browse completeness unavailable.", true)
                return
            end
            if full then self:ReadBrowse(job); return end
            job.phase = "page"
            job.deadline = now + 15
        elseif job.kind == "detail" then
            job.dirty = false
            local full = DetailAPI(job, "HasFullCommoditySearchResults",
                "HasFullItemSearchResults")
            if not UI:CanAccessValue(full) or type(full) ~= "boolean" then
                self:FinishJob(job, "Detail completeness unavailable.", true)
                return
            end
            if full then self:ReadDetails(job); return end
            job.phase = "page"
            job.deadline = now + 15
        else
            job.dirty = false
            job.phase = "settle"
            job.count = -1
            job.quietUntil = now + 2
            job.readDeadline = now + FULL_READ_TIMEOUT
            job.deadline = math.min(job.readDeadline, now + FULL_SETTLE_TIMEOUT)
            FullPhase(job, now)
            FullTrace(job, "first replicate update; waiting for stable count")
        end
    elseif job.phase == "settle" then
        local count = FullCount()
        if count == nil then
            -- A temporarily unreadable count during native loading is
            -- not a failed query. Keep waiting within the settle limit.
            job.count, job.quietUntil = -1, now + 2
            job.dirty = false
        elseif count ~= job.count then
            if not job.debugSettleAt or now - job.debugSettleAt >= 2 then
                job.debugSettleAt = now
                FullTrace(job, "settling count " .. tostring(job.count)
                    .. " -> " .. count)
            end
            job.count, job.quietUntil = count, now + 2
            job.dirty = false
        elseif now >= job.quietUntil then
            if count == 0 then
                if job.bestPass then
                    SavePartial(job, "buffer became empty")
                else
                    self:FinishJob(job, "Full scan returned no listings.")
                end
            else
                BeginHarvest(job, count, now)
            end
        end
    elseif job.phase == "harvest" or job.phase == "retry"
        or job.phase == "fallback" then
        local count = FullCount()
        if count == nil then
            -- Do not advance indices against an unreadable buffer.
            self:Wake(job, 0.2)
            return
        elseif count ~= job.count then
            BufferChanged(job, now, count)
        else
            if job.phase == "harvest" then
                Harvest(job)
            elseif now >= job.retryAfter then
                RetryListings(job, job.phase == "fallback")
            end
            -- A replicate event can be a cache update, not a new
            -- snapshot. Count and a bounded raw-row sample are the
            -- structural checks; same-count events never reset progress.
            count = FullCount()
            if count == nil then
                self:Wake(job, 0.2)
                return
            elseif count ~= job.count then
                BufferChanged(job, GetTime(), count)
            else
                now = GetTime()
                local harvested = job.phase == "harvest" and job.index == job.count
                local retryReason = job.phase == "retry"
                    and RetryStopReason(job, now) or nil
                local fallbackDone = job.phase == "fallback"
                    and (job.readable == job.count
                        or job.retryIndex > #job.pending)
                local reason
                if harvested or retryReason or fallbackDone
                    or now >= job.nextSampleCheck then
                    reason = CheckSamples(job)
                    job.nextSampleCheck = now + FULL_SAMPLE_INTERVAL
                end
                -- Sample calls can themselves trigger cache events.
                count = FullCount()
                if count == nil then
                    self:Wake(job, 0.2)
                    return
                elseif count ~= job.count or reason then
                    BufferChanged(job, now, count, reason)
                elseif harvested then
                    job.initialPending = #job.pending
                    FullTrace(job, string.format(
                        "initial harvest finished: %d readable; %d pending; "
                        .. "hasAllInfo not true=%d",
                        job.readable, job.initialPending, job.initialIncomplete))
                    if #job.pending > 0 then
                        StartRetry(job, job.pending, 1)
                    else
                        BeginCommit(job)
                    end
                elseif retryReason then
                    if job.readable == job.count then
                        FinishMetadata(job, retryReason)
                        BeginCommit(job)
                    else
                        StartFallback(job, job.pending, 1, retryReason)
                    end
                elseif fallbackDone then
                    FullTrace(job, string.format(
                        "fallback pass %d finished: %d pending; "
                        .. "late complete=%d; usable despite incomplete=%d",
                        job.fallbackRound, job.count - job.readable,
                        job.fallbackComplete, job.fallbackIncomplete))
                    if job.readable < job.count
                        and job.fallbackRound < FULL_FALLBACK_PASSES then
                        StartFallback(job, job.retryPending, job.fallbackRound + 1)
                    else
                        FinishMetadata(job, "fallback finished")
                        BeginCommit(job)
                    end
                elseif job.phase == "retry" and job.retryIndex > #job.pending then
                    StartRetry(job, job.retryPending, job.retryRound + 1)
                end
            end
        end
    elseif job.phase == "commit" then
        local last = math.min(#job.keys, job.commitIndex + 99)
        while job.commitIndex <= last do
            local group = job.groups[job.keys[job.commitIndex]]
            -- Use listing coverage per native item ID, not stack
            -- quantity or global scan coverage. Name/suffix variants
            -- share this estimate; their individual coverage is unknown.
            -- Unknown IDs or an abandoned pass cannot establish coverage.
            local coverage
            if not job.unknownUnread and not job.partialReason then
                local read = job.readableIDs[group.itemID] or 0
                local missing = job.unreadIDs[group.itemID] or 0
                if read > 0 then coverage = read / (read + missing) end
            end
            local complete = coverage == 1
            local reference = coverage and coverage >= FULL_REFERENCE_COVERAGE
                and self:ReferencePrice(group.tiers, group.quantity) or nil
            local saved = self:Record(job.scope, group,
                complete and "full" or "partial", job.observedAt,
                reference, coverage)
            if not complete then
                job.debugPartialGroups = (job.debugPartialGroups or 0) + 1
            end
            if saved then
                job.debugReferences = (job.debugReferences or 0) + 1
                if complete then
                    job.debugCompleteReferences =
                        (job.debugCompleteReferences or 0) + 1
                else
                    job.debugEstimatedReferences =
                        (job.debugEstimatedReferences or 0) + 1
                end
            elseif reference then
                job.debugRetainedReferences =
                    (job.debugRetainedReferences or 0) + 1
            else
                job.debugNoReference = (job.debugNoReference or 0) + 1
            end
            job.commitIndex = job.commitIndex + 1
        end
        if job.commitIndex > #job.keys then
            local stop = math.min(#job.catalogueKeys, job.catalogueIndex + 99)
            while job.catalogueIndex <= stop do
                local entry = job.catalogue[job.catalogueKeys[job.catalogueIndex]]
                if CommitSnapshotKey(job, entry) then
                    job.learnedKeys = job.learnedKeys + 1
                end
                job.catalogueIndex = job.catalogueIndex + 1
            end
            if job.catalogueIndex > #job.catalogueKeys then
                local market = self:GetMarket(job.scope, true)
                market.lastScan = job.observedAt
                market.lastScanComplete = not job.partialReason and job.unread == 0
                ReportMissingIDs(job)
                local elapsed = DurationText(GetTime() - job.createdAt)
                if job.partialReason then
                    self:FinishJob(job, string.format(
                        "Partial scan [%s]: %d/%d listings, %d price keys (%s).",
                        elapsed, job.readable, job.count, #job.keys,
                        job.partialReason))
                else
                    self:FinishJob(job, string.format(
                        "Scan [%s]: %d/%d listings, %d full / %d estimated refs, %d unread.",
                        elapsed, job.readable, job.count,
                        job.debugCompleteReferences or 0,
                        job.debugEstimatedReferences or 0, job.unread))
                end
                return
            end
        end
    end

    local immediate = job.phase == "harvest" or job.phase == "commit"
        or ((job.phase == "retry" or job.phase == "fallback")
            and GetTime() >= job.retryAfter)
    self:Wake(job, immediate and 0 or (job.sniper and 0.05 or 0.2))
end

local function Signal(kind, received)
    local job = Module.job
    if not job or job.kind ~= kind or not job.sent then return end
    -- Ignore synchronous generic clear notifications during submission.
    -- The explicit new-results signal is allowed to be synchronous.
    if job.sending and kind ~= "full" and not received then return end
    if kind ~= "full" and job.phase ~= "reply" then return end
    -- Full-scan events after the initial response are metadata/update
    -- diagnostics only. The pump independently checks count and samples.
    if kind == "full" and job.phase ~= "reply" then return end
    if received then job.received = true end
    job.dirty = true
    job.changedAt = GetTime()
    Module:Wake(job)
end

UI:RegisterEvent("OWNED_AUCTIONS_UPDATED", function()
    local job = Module.job
    if job and job.kind == "owned" then
        -- Even synchronous updates must pass the deferred settle/full guard.
        if job.sent and job.phase == "reply" then
            job.dirty, job.changedAt = true, GetTime()
            Module:Wake(job)
        end
    elseif Module.ahOpen and not Module.nativeMode and Module.ownedReady then
        -- A native update invalidates an existing snapshot. Only read
        -- it when no unrelated query or purchase/post is in flight.
        Module.ownedStale = true
        if not job and not Module.purchase and not Module.sellPost
            and not Module.queryUncertain then
            Module:ReadOwnedAuctions()
        end
        Module:UpdateOwnedControls()
    end
end)

-- Late metadata for rows still displayed may be repaired after the
-- bounded wait. Do not touch frozen detail/purchase rows or requery.
local lateBrowseIDs, lateBrowseQueued = {}, false
local function OnBrowseMetadata(_, itemID)
    if not Module.ahOpen or Module.nativeMode or Module.closingAH
        or not Module:IsNumber(itemID) or Module.job then return end
    if Module.detailItem or Module.purchase then return end
    lateBrowseIDs[itemID] = true
    if lateBrowseQueued then return end
    lateBrowseQueued = true
    local rows = Module.results
    C_Timer.After(0, function()
        local ids = lateBrowseIDs
        lateBrowseIDs, lateBrowseQueued = {}, false
        if Module.results ~= rows or Module.job or Module.purchase
            or Module.detailItem or not Module.ahOpen or Module.nativeMode
            or Module.closingAH or Module.queryUncertain then return end
        local changed = false
        for _, row in ipairs(rows) do
            if ids[row.itemID] and row.source == "browse" then
                if not row.name or row.isCommodity == nil then
                    if ResolveRow(row, true) then
                        changed = true
                        if Module.resultScope
                            and Module.resultScope == Module:GetMarketKey() then
                            Module:RememberItemKey(Module.resultScope, row)
                        end
                    end
                end
                if row.requiredLevel == nil
                    and Module:ResolveRequiredLevel(row) ~= nil then
                    changed = true
                end
                if row.bagSlots == nil and not row.notContainer then
                    if Module:ResolveBagSlots(row) and row.bagSlots then
                        changed = true
                    end
                end
            end
        end
        if changed and Module.page == "Browse" and Module.SortRows then
            Module.viewRows = rows
            Module:SortRows()
            Module:RenderRows()
        end
    end)
end

UI:RegisterEvent("ITEM_KEY_ITEM_INFO_RECEIVED", OnBrowseMetadata)
UI:RegisterEvent("EXTRA_BROWSE_INFO_RECEIVED", OnBrowseMetadata)
UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", OnBrowseMetadata)

UI:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    function() Signal("browse") end)
UI:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    function() Signal("browse") end)
local function FullEvent(event)
    local job = Module.job
    if not job or job.kind ~= "full" then return end
    if job.phase == "reply" and job.sent then job.replyActivity = true end
    local events = job.debugEvents
    events[event] = (events[event] or 0) + 1
    local count = events[event]
    -- Log the first events and periodic progress totals, not every
    -- repeated update/ready event. Buffer changes are traced separately.
    if count <= 4 then
        FullTrace(job, event .. " #" .. count
            .. (event == "REPLICATE_ITEM_LIST_UPDATE"
                and ("; buffer count=" .. tostring(FullCount())) or ""))
    end
end

UI:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE", function()
    -- A late replicate event can be evidence that the first request ran.
    if Module.fullScanRetry then
        Module.fullScanRetry = nil
        if Module.UpdateControls then Module:UpdateControls() end
    end
    FullEvent("REPLICATE_ITEM_LIST_UPDATE")
    Signal("full")
end)
UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", function()
    FullEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED")
end)

local function CommodityResult(_, id)
    local job = Module.job
    if job and job.kind == "detail" and job.query.commodity
        and Module:IsNumber(id) and id == job.query.id then
        Signal("detail")
    end
end

local function ItemResult(_, key)
    local job = Module.job
    if job and job.kind == "detail" and not job.query.commodity
        and SameKey(key, job.query.key) then
        Signal("detail")
    end
end

UI:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", CommodityResult)
UI:RegisterEvent("COMMODITY_SEARCH_RESULTS_ADDED", CommodityResult)
UI:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", ItemResult)
UI:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED", ItemResult)

-- This event is explicitly provided for addons. A nil key denotes a
-- browse reply; detailed replies carry the corresponding native key.
UI:RegisterEvent("AUCTION_HOUSE_NEW_RESULTS_RECEIVED", function(_, key)
    local job = Module.job
    if not job or job.phase ~= "reply" or not job.sent then return end
    if job.kind == "browse" and UI:CanAccessValue(key) and key == nil then
        Signal("browse", true)
    elseif job.kind == "detail" and SameKey(key, job.query.key) then
        Signal("detail", true)
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
    function()
        FullEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED")
        local job = Module.job
        if job and job.phase == "reply" and job.sent then
            job.acknowledged = true
            Module:Wake(job)
        end
    end)

local function ReportQueryError(job, event, action, ...)
    if not REPORT_QUERY_ERRORS and not Module.purchaseDebug then return end
    local args = {}
    local count = select("#", ...)
    for i = 1, math.min(count, 4) do
        local value = select(i, ...)
        local kind = type(value)
        if UI:CanAccessValue(value) and (kind == "number"
            or kind == "string" or kind == "boolean") then
            args[#args + 1] = tostring(value)
        else
            args[#args + 1] = "-"
        end
    end
    local code = ...
    local errors = Enum and Enum.AuctionHouseError
    local name
    if event == "AUCTION_HOUSE_SHOW_ERROR" and errors
        and Module:IsNumber(code) then
        for key, value in pairs(errors) do
            if value == code then name = key; break end
        end
    end
    local now = GetTime()
    local age = math.floor((now - job.createdAt) * 1000 + 0.5)
    local sinceSend = job.phase == "reply" and job.sentAt
        and tostring(math.floor((now - job.sentAt) * 1000 + 0.5)) .. "ms"
        or "-"
    local message = event
        .. " (" .. (#args > 0 and table.concat(args, ",") or "no args")
        .. ")" .. (name and (" [" .. name .. "]") or "")
        .. " | " .. job.kind .. "/" .. job.phase
        .. " | Job: " .. age .. "ms | Since send: " .. sinceSend
        .. " | " .. action
    if job.kind == "full" then
        FullTrace(job, message)
    else
        print("|cffffd700KamiUI AH|r " .. message)
    end
end

UI:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE", function(event, ...)
    local job = Module.job
    if job and job.kind == "browse" and job.phase == "reply" then
        ReportQueryError(job, event, "rejected", ...)
        Module:FinishJob(job, "Auction house rejected the browse query.")
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    FullEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    if Module.job then
        Module:Wake(Module.job)
    elseif Module.sniper and not Module.purchase then
        Module:ScheduleSnipe(Module.sniper)
    end
    if Module.UpdateControls then Module:UpdateControls() end
end)

UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", function()
    FullEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT")
    local job = Module.job
    if job and job.phase == "reply" and job.sent then
        job.nativeSent = true
    end
end)

local function QueryError(event, ...)
    local job = Module.job
    if not job then return end
    if job.kind == "full" then
        FullEvent(event)
        if job.phase ~= "reply" then
            ReportQueryError(job, event, "outside reply; ignored", ...)
        end
    end
    -- A late purchase error during the quiet period is not evidence
    -- that the new search failed: its request has not been made.
    if job.phase == "ready" and not job.sent and job.purchaseRefresh then
        local code = ...
        local errors = Enum and Enum.AuctionHouseError
        -- Owner observed this late DatabaseError after every sampled
        -- price increase cancellation. It is not a rejection of the
        -- unsent refresh. Keep it visible only with debug enabled.
        local knownCancelError = job.purchaseRefresh == "Price increased."
            and event == "AUCTION_HOUSE_SHOW_ERROR"
            and Module:IsNumber(code) and errors
            and errors.DatabaseError ~= nil
            and code == errors.DatabaseError
        if not knownCancelError or Module.purchaseDebug then
            ReportQueryError(job, event, "before refresh send; ignored", ...)
        end
        return
    end
    if job.phase ~= "reply" then return end
    -- Only a native drop of the first post-failure detail request
    -- with no evidence of transmission/response gets one search
    -- retry. Shared events lack request IDs; generic errors and
    -- anything potentially in flight remain conservative.
    if event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"
        and job.kind == "detail" and job.purchaseRefresh == "Purchase failed."
        and not job.requestPage and not job.retryDropUsed
        and not job.nativeSent and not job.acknowledged
        and not job.received and not job.dirty then
        ReportQueryError(job, event, "refresh retry in 500ms (1/1)", ...)
        job.retryDropUsed = true
        job.phase, job.sent = "ready", false
        local now = GetTime()
        job.notBefore = now + DROPPED_REFRESH_RETRY_DELAY
        job.deadline = now + 15
        Module:SetStatus("Price refresh dropped; retrying search once...")
        Module:Wake(job, DROPPED_REFRESH_RETRY_DELAY)
        return
    end
    ReportQueryError(job, event, "rejected; stopping query", ...)
    local message = job.kind == "full"
        and "Full scan rejected; normal search is still available."
        or "Auction request rejected."
    Module:FinishJob(job, message, true)
end

UI:RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", QueryError)
UI:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", QueryError)

UI:RegisterEvent("AUCTION_HOUSE_SHOW", function()
    Module.ahOpen = true
    Module.closingAH = nil
    Module.nativeMode = false
    Module:ResetOwnedAuctions()
    Module:ClearSellSelection()
    Module.sniper = nil
    Module.sniperNotice = nil
    Module.purchaseSearchSignature = nil
    Module.browseCategoryPath, Module.resultCategoryPath = nil, nil
    Module.resultBrowseOptions = nil
    if Module.SetBrowseOptions then Module:SetBrowseOptions({}) end
    Module.browseCategories, Module.browseCategoriesByPath = nil, nil
    Module.purchaseItemSignature = nil
    Module.purchaseNotice = Module.purchaseBlocked
        and "Purchase outcome unknown. Check mail and gold." or nil
    Module.purchaseUnlockArmed = nil
    if Module.ResetPurchaseQuantity then Module:ResetPurchaseQuantity() end
    Module.multiSearch = nil
    Module.purchaseSnapshot = nil
    Module.queryUncertain = false
    Module.results = {}
    Module.summaryResults = nil
    Module.detailItem = nil
    Module.directQuery = nil
    Module.resultScope = Module:GetMarketKey()
    Module:SetStatus("Ready to search.")
    if Module.Show then Module:Show("Browse") end
    if Module.SetSearchHistoryVisible then
        Module:SetSearchHistoryVisible(true)
    end
end)

UI:RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    FullReport(Module.job, "auction house closed; scan stopped")
    Module.ahOpen = false
    Module.closingAH = nil
    Module.nativeMode = false
    Module:ResetOwnedAuctions()
    Module:OnSellAHClosed()
    if Module.RestoreNativeWindow then Module:RestoreNativeWindow() end
    if Module.sniper then Module:StopSniping("Sniping stopped: AH closed.") end
    if Module.OnPurchaseAHClosed then Module:OnPurchaseAHClosed() end
    Module.purchaseSnapshot = nil
    Module.multiSearch = nil
    Module.job = nil
    Module.results = {}
    Module.summaryResults = nil
    Module.detailItem = nil
    Module.directQuery = nil
    Module.resultScope = nil
    Module:SetStatus("Auction house closed.")
    if Module.frame then Module.frame:Hide() end
end)

UI:RegisterEvent("PLAYER_LOGIN", function()
    -- Remove diagnostics persisted by older versions. Leave market
    -- prices, key catalogue, history and cooldown data untouched.
    local db = Module:GetDatabase()
    db.lastFullScanLog = nil
    db.lastFullMissingIDs = nil
    Module:PrunePrices()
end)
