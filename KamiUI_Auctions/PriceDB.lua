local UI = KamiUI
local Module = UI:GetModule("Auctions")

local DAY = 86400
local RETENTION = 30
local USUAL_DAYS = 14
local MIN_DAYS = 3

-- Price history is grouped by item ID and actual English display name,
-- including the random suffix. This is not a purchase/auction identity;
-- the live native ItemKey is kept separately. Same-name stat variants
-- may share a price estimate and must never authorize a purchase.
function Module:PriceKey(itemID, name)
    if not self:IsNumber(itemID) or itemID <= 0
        or itemID % 1 ~= 0 or not self:IsString(name) then return nil end
    return tostring(itemID) .. ":" .. name:lower()
end

function Module:GetMarket(scope, create)
    if not scope then return nil end
    local markets = self:GetDatabase().markets
    if create and not markets[scope] then
        markets[scope] = { items = {} }
    end
    return markets[scope]
end

-- Quantity-weighted lower quartile from a completed snapshot. A single
-- tiny undercut in a deep market should not set the reference price.
function Module:ReferencePrice(tiers, quantity)
    if quantity <= 0 then return nil end
    local prices = {}
    for price in pairs(tiers) do prices[#prices + 1] = price end
    table.sort(prices)
    local threshold = math.max(1, math.ceil(quantity * 0.25))
    local cumulative = 0
    for _, price in ipairs(prices) do
        cumulative = cumulative + tiers[price]
        if cumulative >= threshold then return price end
    end
end

-- Do not persist seller names or auction IDs. Latest observed low and
-- quantity are distinct from a full-depth daily reference. Summary
-- searches may update the former but cannot overwrite the latter.
function Module:Record(scope, row, source, observedAt, reference)
    local key = self:PriceKey(row.itemID, row.name)
    if not scope or not key or not self:IsNumber(row.price)
        or row.price <= 0 or not self:IsNumber(row.quantity)
        or row.quantity <= 0 then return end
    local market = self:GetMarket(scope, true)
    local item = market.items[key]
    if not item then
        item = { itemID = row.itemID, name = row.name, days = {} }
        market.items[key] = item
    end
    if self:IsString(row.link) then item.link = row.link end
    if self:IsNumber(row.icon) then item.icon = row.icon end
    if self:IsNumber(row.quality) then item.quality = row.quality end

    if not item.seenAt or observedAt >= item.seenAt then
        item.latest = row.price
        item.quantity = row.quantity
        item.seenAt = observedAt
        item.source = source
    end
    local today = math.floor(observedAt / DAY)
    local day = item.days[today]
    if not day then
        day = { low = row.price, high = row.price }
        item.days[today] = day
    else
        day.low = math.min(day.low, row.price)
        day.high = math.max(day.high, row.price)
    end
    -- Complete full or detail scans supply the reference series.
    if reference and reference > 0
        and (not day.referenceAt or observedAt >= day.referenceAt) then
        day.reference = reference
        day.referenceAt = observedAt
    end
    for index in pairs(item.days) do
        if index < today - RETENTION + 1 then item.days[index] = nil end
    end
end

function Module:GetUsual(item, now)
    if not item then return nil, 0 end
    local today = math.floor((now or self:Now()) / DAY)
    local values = {}
    for day, point in pairs(item.days or {}) do
        -- Exclude today's deals and require multiple separate past days.
        if day < today and day >= today - USUAL_DAYS
            and point.reference and point.reference > 0 then
            values[#values + 1] = point.reference
        end
    end
    table.sort(values)
    local n = #values
    if n < MIN_DAYS then return nil, n end
    local middle = math.floor((n + 1) / 2)
    if n % 2 == 1 then return values[middle], n end
    return math.floor((values[middle] + values[middle + 1]) / 2 + 0.5), n
end

function Module:GetPrice(itemID, name, scope)
    local key = self:PriceKey(itemID, name)
    local market = self:GetMarket(scope or self:GetMarketKey())
    local item = market and key and market.items[key]
    if not item then return nil end
    local usual, days = self:GetUsual(item)
    return item.latest, usual, item.seenAt, item.quantity, days, item.source
end

-- Use already observed names; never send a query on each keystroke.
function Module:GetSuggestions(query, limit)
    query = query:lower():match("^%s*(.-)%s*$")
    if #query < 2 then return {} end
    local names, seen = {}, {}
    local function Add(name)
        if not self:IsString(name) then return end
        local lower = name:lower()
        if seen[lower] or not lower:find(query, 1, true) then return end
        seen[lower] = true
        names[#names + 1] = name
    end
    local market = self:GetMarket(self:GetMarketKey())
    for _, item in pairs(market and market.items or {}) do Add(item.name) end
    for _, row in ipairs(self.results or {}) do Add(row.name) end
    for _, row in ipairs(self.summaryResults or {}) do Add(row.name) end
    table.sort(names, function(a, b)
        local al, bl = a:lower(), b:lower()
        local ap = al:sub(1, #query) == query
        local bp = bl:sub(1, #query) == query
        if ap ~= bp then return ap end
        return al < bl
    end)
    while #names > limit do names[#names] = nil end
    return names
end

function Module:GetHistoryRows(filter)
    local market = self:GetMarket(self:GetMarketKey())
    local rows = {}
    if not market then return rows end
    local query = (filter or ""):lower()
    for key, item in pairs(market.items) do
        if query == "" or item.name:lower():find(query, 1, true)
            or tostring(item.itemID) == query then
            rows[#rows + 1] = {
                itemID = item.itemID, name = item.name, key = key,
                link = item.link, icon = item.icon, quality = item.quality,
                price = item.latest, quantity = item.quantity,
                seenAt = item.seenAt, source = item.source,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.name == b.name then return a.key < b.key end
        return a.name < b.name
    end)
    return rows
end

function Module:GetHistoryItem(row, scope)
    local market = self:GetMarket(scope or self:GetMarketKey())
    local key = row and (row.key or self:PriceKey(row.itemID, row.name))
    return market and key and market.items[key] or nil
end

-- Prune inactive records once per login, not in every tooltip or query.
function Module:PrunePrices()
    local cutoff = self:Now() - 90 * DAY
    for _, market in pairs(self:GetDatabase().markets) do
        for key, item in pairs(market.items) do
            if not item.seenAt or item.seenAt < cutoff then
                market.items[key] = nil
            end
        end
    end
end
