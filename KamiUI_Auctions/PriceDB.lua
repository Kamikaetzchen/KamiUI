local UI = KamiUI
local Module = UI:GetModule("Auctions")

local DAY = 86400
local REFERENCE_BLOCK = 4 * 3600
local RETENTION = 30
local USUAL_DAYS = 14
local MIN_DAYS = 3
local USUAL_ALPHA = 0.25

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
        self:StorageMarketCreated(scope, markets[scope])
    end
    return markets[scope]
end

-- Native search identities are separate from approximate price keys.
-- Copy only readable integer fields; suffixes may be negative.
function Module:CopyItemKey(key)
    if not UI:CanAccessValue(key) or type(key) ~= "table" then
        return nil
    end
    local copy = {}
    for _, field in ipairs({
        "itemID", "itemLevel", "itemSuffix", "battlePetSpeciesID",
    }) do
        local value = key[field]
        if not self:IsNumber(value) or value % 1 ~= 0 then return nil end
        copy[field] = value
    end
    if copy.itemID <= 0 or copy.itemLevel < 0
        or copy.battlePetSpeciesID < 0 then return nil end
    local signature = string.format("%d:%d:%d:%d", copy.itemID,
        copy.itemLevel, copy.itemSuffix, copy.battlePetSpeciesID)
    return copy, signature
end

function Module:RememberItemKey(scope, row)
    local key, signature = self:CopyItemKey(row.itemKey)
    if not scope or not key or not self:IsString(row.name)
        or key.itemID ~= row.itemID
        or not UI:CanAccessValue(row.isCommodity)
        or type(row.isCommodity) ~= "boolean" then return end
    local market = self:GetMarket(scope, true)
    market.itemKeys = market.itemKeys or {}
    local name = row.name:lower()
    market.itemKeys[name] = market.itemKeys[name] or {}
    local previous = market.itemKeys[name][signature]
    -- A snapshot reconstruction must not replace a native identity.
    if row.inferred and previous and not previous.inferred then return end
    local record = {
        inferred = row.inferred == true or nil,
        itemID = key.itemID, itemKey = key, name = row.name,
        isCommodity = row.isCommodity,
        icon = self:IsNumber(row.icon) and row.icon or nil,
        quality = self:IsNumber(row.quality) and row.quality or nil,
        link = self:IsString(row.link) and row.link or nil,
    }
    -- Identical catalogue observations need not dirty another bucket.
    -- Compare all fields, including any old optional/unknown fields.
    local equal = type(previous) == "table"
    if equal then
        for field, value in pairs(record) do
            if field == "itemKey" then
                local oldKey = previous.itemKey
                if type(oldKey) ~= "table" then equal = false; break end
                for k, v in pairs(value) do
                    if oldKey[k] ~= v then equal = false; break end
                end
                for k in pairs(oldKey) do
                    if value[k] == nil then equal = false; break end
                end
            elseif previous[field] ~= value then
                equal = false; break
            end
        end
        for field in pairs(previous) do
            if record[field] == nil then equal = false; break end
        end
    end
    if equal then return end
    market.itemKeys[name][signature] = record
    self:StorageRecordChanged(market, "itemKeys", name)
end

-- Return only a single unambiguous known identity. Existing price
-- records without keys are considered separately by the scanner.
function Module:FindKnownItemKey(scope, name)
    local market = self:GetMarket(scope)
    local bucket = market and market.itemKeys
        and market.itemKeys[name:lower()]
    local found
    for _, entry in pairs(bucket or {}) do
        local key = self:CopyItemKey(entry.itemKey)
        if not key or key.itemID ~= entry.itemID or found then
            return nil, true
        end
        found = {
            itemID = key.itemID, itemKey = key, name = entry.name,
            isCommodity = entry.isCommodity, link = entry.link,
            icon = entry.icon, quality = entry.quality,
            inferred = entry.inferred == true or nil,
        }
    end
    return found, false
end

-- Quantity-weighted lower quartile from the observed buyout tiers. A single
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

-- Persist only one day's block samples per market. Roll over as a unit,
-- leaving already calculated daily medians intact even for unseen items.
local function ReferenceBlocks(market, today)
    if market.referenceBlockDay and market.referenceBlockDay > today then
        return nil
    end
    if market.referenceBlockDay ~= today
        or type(market.referenceBlocks) ~= "table" then
        market.referenceBlockDay = today
        market.referenceBlocks = {}
        Module:StorageCollectionChanged(market, "referenceBlocks")
    end
    return market.referenceBlocks
end

local function BlockIndex(at)
    return math.floor((at % DAY) / REFERENCE_BLOCK) + 1
end

local function RecordReference(market, key, day, today, at, price, coverage)
    local active = ReferenceBlocks(market, today)
    -- A late observation for an already finalized day must not replace
    -- its median with a single sample. Latest/low/high remain independent.
    if not active then return false end
    local blocks = active[key]
    if not blocks then
        blocks = {}
        active[key] = blocks
        -- On upgrade, reuse today's last native sample if it has a real
        -- timestamp. Do not mix imported Aux points or invent scan times.
        local oldAt = day.referenceAt
        local oldCoverage = day.referenceCoverage or 1
        if not day.importedReference and not day.referenceBlockCount
            and Module:IsNumber(day.reference) and day.reference > 0
            and Module:IsNumber(oldAt) and math.floor(oldAt / DAY) == today
            and Module:IsNumber(oldCoverage)
            and oldCoverage >= 0.75 and oldCoverage <= 1 then
            blocks[BlockIndex(oldAt)] = {
                day.reference, oldCoverage, oldAt,
            }
        end
        Module:StorageRecordChanged(market, "referenceBlocks", key)
    end
    local index = BlockIndex(at)
    local previous = blocks[index]
    if previous and (coverage < previous[2]
        or (coverage == previous[2] and at < previous[3])) then
        return false
    end
    blocks[index] = { price, coverage, at }
    Module:StorageRecordChanged(market, "referenceBlocks", key)

    local prices, minimumCoverage, latestAt = {}, 1, 0
    for _, sample in pairs(blocks) do
        prices[#prices + 1] = sample[1]
        minimumCoverage = math.min(minimumCoverage, sample[2])
        latestAt = math.max(latestAt, sample[3])
    end
    table.sort(prices)
    local count = #prices
    local left, right = math.floor((count + 1) / 2),
        math.ceil((count + 1) / 2)
    day.reference = math.floor((prices[left] + prices[right]) / 2 + 0.5)
    day.referenceCoverage = minimumCoverage
    day.referenceAt = latestAt
    day.referenceBlockCount = count
    day.importedReference = nil
    return true
end

-- Do not persist seller names or auction IDs. Latest observed low and
-- quantity are distinct from a daily reference. Summary searches
-- may update the former but cannot overwrite the latter.
-- Coverage is the readable listing fraction for the full-scan item ID;
-- existing complete detail references default to 1.
function Module:Record(scope, row, source, observedAt, reference, coverage)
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
    if self:IsNumber(row.bagSlots) then item.bagSlots = row.bagSlots end
    if self:IsNumber(row.requiredLevel) then
        item.requiredLevel = row.requiredLevel
    end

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
        day.low = math.min(day.low or row.price, row.price)
        day.high = math.max(day.high or row.price, row.price)
    end
    -- The median gives each observed four-hour block equal weight,
    -- regardless of how many sniper/detail requests took place in it.
    -- Roll over on any new observation, including a browse-only low.
    ReferenceBlocks(market, today)
    local savedReference = false
    if self:IsNumber(reference) and reference > 0 then
        coverage = coverage or 1
        if self:IsNumber(coverage) and coverage >= 0.75 and coverage <= 1 then
            savedReference = RecordReference(market, key, day, today,
                observedAt, reference, coverage)
        end
    end
    for index in pairs(item.days) do
        if index < today - RETENTION + 1 then item.days[index] = nil end
    end
    self:StorageRecordChanged(market, "items", key)
    return savedReference
end

function Module:GetUsual(item, now)
    if not item then return nil, 0 end
    local today = math.floor((now or self:Now()) / DAY)
    local values = {}
    for day, point in pairs(item.days or {}) do
        -- Exclude today's deals and require multiple separate past days.
        if day < today and day >= today - USUAL_DAYS
            and point.reference and point.reference > 0 then
            values[#values + 1] = { day = day, price = point.reference }
        end
    end
    local n = #values
    if n < MIN_DAYS then return nil, n end
    -- Replay once per observed UTC day, oldest to newest. Missing days
    -- do not invent prices; today's deals remain outside their benchmark.
    table.sort(values, function(a, b) return a.day < b.day end)
    local ema = values[1].price
    for i = 2, n do
        ema = USUAL_ALPHA * values[i].price + (1 - USUAL_ALPHA) * ema
    end
    return math.floor(ema + 0.5), n
end

function Module:GetPrice(itemID, name, scope)
    local key = self:PriceKey(itemID, name)
    local market = self:GetMarket(scope or self:GetMarketKey())
    local item = market and key and market.items[key]
    if not item then return nil end
    local usual, days = self:GetUsual(item)
    return item.latest, usual, item.seenAt, item.quantity, days, item.source
end

-- Shared read-only lookup for item links or plain item IDs. Never fall
-- back from a named suffix variant to the unsuffixed item price.
function Module:GetItemPrices(item)
    local id, name
    if self:IsString(item) then
        id = tonumber(item:match("item:(%d+)")) or tonumber(item)
        name = item:match("|h%[(.-)%]|h")
        -- An item string without a name may contain a suffix. Resolve
        -- it via the client, not via a plain ID fallback.
        if id and not name and item:find("item:", 1, true) then
            name = UI:SafeCall((C_Item and C_Item.GetItemInfo) or GetItemInfo,
                item)
            if not self:IsString(name) then return nil end
        end
    elseif self:IsNumber(item) then
        id = item
    end
    if not self:IsNumber(id) or id <= 0 or id % 1 ~= 0 then return nil end
    if not self:IsString(name) then
        name = UI:SafeCall((C_Item and C_Item.GetItemNameByID), id)
        if not self:IsString(name) then
            name = UI:SafeCall((C_Item and C_Item.GetItemInfo) or GetItemInfo,
                id)
        end
    end
    if not self:IsString(name) then return nil end
    return self:GetPrice(id, name)
end

-- Same price/age calling convention as the former Aux provider.
function Module:GetLatestPrice(item)
    local latest, _, seenAt = self:GetItemPrices(item)
    if not latest then return nil end
    local age = seenAt and math.max(0,
        math.floor(self:Now() / DAY) - math.floor(seenAt / DAY))
    return latest, age
end

-- Use already observed names; never send a query on each keystroke.
function Module:GetSuggestions(query, limit)
    query = query:lower()
    if #query < 2 then return {} end
    local names, seen = {}, {}
    local function Add(name)
        if not self:IsString(name) then return end
        local lower = name:lower()
        if seen[lower] or lower:sub(1, #query) ~= query then return end
        seen[lower] = true
        names[#names + 1] = name
    end
    local market = self:GetMarket(self:GetMarketKey())
    for _, item in pairs(market and market.items or {}) do Add(item.name) end
    for _, bucket in pairs(market and market.itemKeys or {}) do
        for _, entry in pairs(bucket) do Add(entry.name) end
    end
    for _, row in ipairs(self.results or {}) do Add(row.name) end
    for _, row in ipairs(self.summaryResults or {}) do Add(row.name) end
    table.sort(names, function(a, b)
        return a:lower() < b:lower()
    end)
    while #names > limit do names[#names] = nil end
    return names
end

function Module:GetHistoryRows(filter, categoryPath, options)
    local scope = self:GetMarketKey()
    local market = self:GetMarket(scope)
    local category = self:GetBrowseCategory(categoryPath)
    local rows = {}
    if not market or (categoryPath and not category) then return rows end
    local query = (filter or ""):lower()
    for key, item in pairs(market.items) do
        if query == "" or item.name:lower():find(query, 1, true)
            or tostring(item.itemID) == query then
            local row = {
                itemID = item.itemID, name = item.name, key = key,
                link = item.link, icon = item.icon, quality = item.quality,
                price = item.latest, quantity = item.quantity,
                seenAt = item.seenAt, source = item.source,
                bagSlots = item.bagSlots, requiredLevel = item.requiredLevel,
            }
            if self:MatchesHistoryFilters(row, category, options, scope) then
                rows[#rows + 1] = row
            end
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
    local now = self:Now()
    local cutoff = now - 90 * DAY
    local today = math.floor(now / DAY)
    for _, market in pairs(self:GetDatabase().markets) do
        if market.referenceBlockDay ~= today then
            market.referenceBlockDay = nil
            market.referenceBlocks = nil
            self:StorageCollectionChanged(market, "referenceBlocks")
        end
        for key, item in pairs(market.items) do
            if not item.seenAt or item.seenAt < cutoff then
                market.items[key] = nil
                self:StorageRecordChanged(market, "items", key)
                if market.referenceBlocks and market.referenceBlocks[key] then
                    market.referenceBlocks[key] = nil
                    self:StorageRecordChanged(market, "referenceBlocks", key)
                end
            end
        end
    end
end
