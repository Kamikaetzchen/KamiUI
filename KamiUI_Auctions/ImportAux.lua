local UI = KamiUI
local Module = UI:GetModule("Auctions")
local DAY = 86400
local RETENTION = 30

local function Positive(value)
    local n = tonumber(value)
    if Module:IsNumber(n) and n > 0 and n % 1 == 0 then return n end
end

-- Aux version 3 uses local calendar day numbers, with optional units
-- and a Unix timestamp. Keep day labels as day indices; past points
-- do not tell us the actual UTC time or the day's true low/high.
local function ImportRow(market, id, name, packed, today)
    local day, low, price, units, points, seen =
        packed:match("^(%d+)#(%d*)#(%d*)#(%d*)#([^#]*)#?(%d*)$")
    day = Positive(day)
    if not day or day > today or day < today - RETENTION + 1 then
        return nil
    end
    low, price, units, seen = Positive(low), Positive(price),
        Positive(units), Positive(seen)
    local key = Module:PriceKey(id, name)
    if not key then return nil end
    local item = market.items[key]
    local changed, added = false, 0
    local latestDay, latestPrice, latestUnits
    local function AddPoint(index, value, quantity, observedLow)
        if not index or index > today or index < today - RETENTION + 1
            or not value then return end
        if not item then
            item = { itemID = id, name = name, days = {} }
            market.items[key] = item
        end
        local point = item.days[index]
        if not point then
            point = {}
            item.days[index] = point
        end
        if not point.reference then
            point.reference = value
            point.importedReference = true
            added = added + 1
            changed = true
        end
        if observedLow and not point.low then
            point.low = observedLow
            point.high = observedLow
        end
        if not latestDay or index > latestDay then
            latestDay, latestPrice, latestUnits =
                index, observedLow or value, quantity
        end
    end
    AddPoint(day, price or low, units, low)
    for entry in points:gmatch("[^;]+") do
        local d, v, q = entry:match("^(%d+)@(%d+)@?(%d*)$")
        AddPoint(Positive(d), Positive(v), Positive(q))
    end
    -- Do not overwrite any native observation. A missing timestamp
    -- has day precision only; use the start of its recorded day.
    if item and latestDay and not item.latest then
        local now = Module:Now()
        item.latest, item.quantity = latestPrice, latestUnits
        item.seenAt = seen and seen <= now
            and math.abs(math.floor(seen / DAY) - latestDay) <= 1
            and seen or latestDay * DAY
        item.source = "import"
        changed = true
    end
    if item and latestDay then
        Module:StorageRecordChanged(market, "items", key)
    end
    return changed, added
end

function Module:ImportAuxHistory()
    if self.auxImport or self.job or self.purchase or self.ahOpen then
        print("KamiUI: Close the AH and wait for active work before importing.")
        return
    end
    local scope = self:GetMarketKey()
    local region, ruleset, faction
    if scope then
        region, ruleset, faction = scope:match("^([^|]+)|([^|]+)|([^|]+)$")
    end
    local root = _G.aux
    local account = type(root) == "table" and root.account
    local markets = type(root) == "table" and root.faction
    local source = region and type(markets) == "table"
        and markets[region .. "-" .. ruleset .. "|" .. faction]
    if type(account) ~= "table" or type(account.items) ~= "table"
        or type(source) ~= "table" or source.history_version ~= 3
        or type(source.history) ~= "table" then
        print("KamiUI: No supported Aux v3 history for the current market.")
        print("Enable auxForever for this login, then try again.")
        return
    end
    local market = self:GetMarket(scope, true)
    if market.auxHistoryImported then
        print("KamiUI: Aux history was already imported for this market.")
        return
    end
    local history = source.history
    -- Snapshot keys rather than keeping a next() cursor across frames.
    local keys = {}
    for key in pairs(history) do keys[#keys + 1] = key end
    local names = {}
    local index, changed, points, skipped = 1, 0, 0, 0
    local today = math.floor(self:Now() / DAY)
    self.auxImport = true
    print("KamiUI: Importing Aux history for " .. scope .. "...")
    local function Step()
        local start = GetTimePreciseSec and GetTimePreciseSec() or GetTime()
        local stop = math.min(index + 199, #keys)
        while index <= stop do
            local key = keys[index]
            local packed = history[key]
            local id, suffix
            if type(key) == "string" then
                id, suffix = key:match("^(%d+):(.+)$")
                id = Positive(id)
            end
            if id and names[id] == nil then
                local cached = account.items[id]
                local name = type(cached) == "string"
                    and cached:match("^([^#]+)#")
                if not Module:IsString(name) then
                    name = UI:SafeCall((C_Item and C_Item.GetItemNameByID),
                        id)
                end
                names[id] = Module:IsString(name) and name or false
            end
            local name = id and names[id]
            if name and suffix ~= "0" then
                -- Aux keys contain the exact English suffix in lowercase.
                -- KamiUI uses case-insensitive ID + full-name price keys.
                name = name .. " " .. suffix
            end
            if name and type(packed) == "string" then
                local ok, count = ImportRow(market, id, name, packed, today)
                if ok then changed = changed + 1 end
                if count then points = points + count
                else skipped = skipped + 1 end
            else
                skipped = skipped + 1
            end
            index = index + 1
            local now = GetTimePreciseSec and GetTimePreciseSec() or GetTime()
            if now - start >= 0.006 then break end
        end
        if index <= #keys then
            C_Timer.After(0, Step)
        else
            Module.auxImport = nil
            if points > 0 then market.auxHistoryImported = true end
            print(string.format("KamiUI: Aux import finished: %d items "
                .. "changed, %d daily references added, %d rows skipped.",
                changed, points, skipped))
            if Module.Refresh then Module:Refresh() end
        end
    end
    Step()
end

UI:RegisterCommand("auctions", "importaux", function()
    Module:ImportAuxHistory()
end, "Import current-market Aux v3 price history once")
