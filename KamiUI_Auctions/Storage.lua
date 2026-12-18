local _, addon = ...
local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Codec = addon.StorageCodec
local Clock = GetTimePreciseSec or GetTime

-- Format 2 is a small header plus independently packed hash buckets.
-- The bucket count/hash are part of the on-disk format.
local BUCKETS = 1024
local COLLECTIONS = { "items", "itemKeys", "referenceBlocks" }
local known = { items = true, itemKeys = true, referenceBlocks = true }
local BUDGET = 0.00025

local runtime, legacy, readFailed
local states, byMarket = {}, {}
local queue, first, last = {}, 1, 0
local active, deadline, backgroundFailed
local frame = CreateFrame("Frame")

local function Defaults(db)
    assert(type(db) == "table", "Invalid auction database")
    if db.schemaVersion == nil then db.schemaVersion = 1 end
    assert(db.schemaVersion == 1, "Unknown auction database schema")
    if db.markets == nil then db.markets = {} end
    if db.searchHistory == nil then db.searchHistory = {} end
    if db.lastFullRequest == nil then db.lastFullRequest = 0 end
    assert(type(db.markets) == "table" and type(db.searchHistory) == "table",
        "Invalid auction database tables")
    return db
end

local function BucketIndex(key)
    local kind = type(key)
    local text
    if kind == "string" then text = key
    elseif kind == "number" then text = string.format("%.17g", key)
    elseif kind == "boolean" then text = tostring(key)
    else error("Invalid auction record key") end
    local hash = 0
    for i = 1, #text do
        hash = (hash * 33 + text:byte(i)) % BUCKETS
    end
    return hash + 1
end

local function Dirty(bucket)
    bucket.version = bucket.version + 1
    if not bucket.queued then
        bucket.queued = true
        last = last + 1
        queue[last] = bucket
    end
end

local function GetBucket(section, index)
    local bucket = section.buckets[index]
    if not bucket then
        bucket = { section = section, index = index, values = {}, version = 0 }
        section.buckets[index] = bucket
    end
    return bucket
end

local function NewSection(source)
    return { source = source, buckets = {}, packed = {}, live = true }
end

local function ReplaceSection(state, field)
    local old = state.sections[field]
    local source = state.market[field]
    if old and old.source == source then return old end
    if old then
        -- Queued/resumable work on a replaced collection is discarded.
        old.live = false
        state.sections[field] = nil
    end
    if type(source) ~= "table" then return nil end
    local section = NewSection(source)
    state.sections[field] = section
    for key, value in pairs(source) do
        local bucket = GetBucket(section, BucketIndex(key))
        bucket.values[key] = value
        Dirty(bucket)
    end
    return section
end

local function AddMarket(scope, market)
    assert(type(market) == "table", "Invalid auction market")
    local previous = states[scope]
    if previous then
        byMarket[previous.market] = nil
        for _, section in pairs(previous.sections) do section.live = false end
    end
    local state = { market = market, sections = {} }
    states[scope], byMarket[market] = state, state
    for _, field in ipairs(COLLECTIONS) do ReplaceSection(state, field) end
    return state
end

-- Read the old packed whole-table format (and legacy raw tables) as-is.
-- Only a successful logout write replaces the original representation.
local function IndexDatabase(db)
    for scope, market in pairs(db.markets) do AddMarket(scope, market) end
end

local function DecodeSnapshot(packed)
    assert(type(packed.markets) == "table", "Invalid auction market index")
    local db = Codec.Decode(packed.header)
    assert(db.markets == nil, "Conflicting auction market index")
    db.markets = {}
    for scope, stored in pairs(packed.markets) do
        assert(type(stored) == "table" and type(stored.sections) == "table",
            "Invalid auction market snapshot")
        local market = Codec.Decode(stored.header)
        db.markets[scope] = market
        local state = { market = market, sections = {} }
        states[scope], byMarket[market] = state, state
        for field, groups in pairs(stored.sections) do
            assert(known[field] and market[field] == nil
                and type(groups) == "table", "Invalid auction collection")
            local source = {}
            market[field] = source
            local section = NewSection(source)
            state.sections[field] = section
            for index, value in pairs(groups) do
                assert(type(index) == "number" and index % 1 == 0
                    and index >= 1 and index <= BUCKETS,
                    "Invalid auction bucket index")
                local values = Codec.Decode(value)
                for key, entry in pairs(values) do
                    assert(BucketIndex(key) == index and source[key] == nil,
                        "Misplaced or duplicate auction record")
                    source[key] = entry
                end
                local bucket = GetBucket(section, index)
                bucket.values = values
                section.packed[index] = value
            end
        end
    end
    return db
end

local function ClearWork()
    states, byMarket = {}, {}
    queue, first, last = {}, 1, 0
    active, deadline = nil, nil
end

function Module:GetDatabase()
    if runtime then return runtime end
    local old = KamiUIDB and KamiUIDB.auctions
    local ok, result = pcall(function()
        local db
        if KamiUIAuctionsDB ~= nil then
            if KamiUIAuctionsDB.formatVersion == 2 then
                return Defaults(DecodeSnapshot(KamiUIAuctionsDB))
            end
            db = Codec.Decode(KamiUIAuctionsDB)
        elseif old ~= nil then
            db, legacy = old, old
        else
            db = {}
        end
        db = Defaults(db)
        IndexDatabase(db)
        return db
    end)
    if ok then
        runtime = result
        if old ~= nil and legacy == nil then
            UI:Print("Auctions: both databases exist; kept the legacy copy.")
        end
    else
        ClearWork()
        readFailed = true
        runtime = Defaults({})
        runtime.lastFullRequest = self:Now()
        UI:Print("Auctions: storage unreadable; changes will not be saved. "
            .. tostring(result))
    end
    return runtime
end

-- Call after creating a market, replacing a collection, or mutating a
-- record (including nested fields and deletions). Small root/market
-- headers are always packed on logout; they do not need dirty hooks.
function Module:StorageMarketCreated(scope, market)
    if not readFailed then AddMarket(scope, market) end
end

function Module:StorageCollectionChanged(market, field)
    if readFailed then return end
    local state = assert(byMarket[market], "Unknown auction market")
    ReplaceSection(state, field)
end

function Module:StorageRecordChanged(market, field, key)
    if readFailed then return end
    local state = assert(byMarket[market], "Unknown auction market")
    local section = ReplaceSection(state, field)
    if not section then return end
    local index = BucketIndex(key)
    local bucket = GetBucket(section, index)
    bucket.values[key] = section.source[key]
    Dirty(bucket)
end

local function Pop(bucket)
    bucket.queued = false
    queue[first] = nil
    first = first + 1
    if first > last then queue, first, last = {}, 1, 0 end
    active = nil
end

local function Checkpoint()
    if deadline and Clock() >= deadline then coroutine.yield() end
end

local function Process(untilTime)
    deadline = untilTime
    while first <= last and (not deadline or Clock() < deadline) do
        local bucket = queue[first]
        local section = bucket.section
        if not section.live then
            Pop(bucket)
        elseif not next(bucket.values) then
            section.packed[bucket.index] = nil
            Pop(bucket)
        else
            -- A record can change while encoding is suspended. Never
            -- resume a traversal of a bucket whose generation changed.
            if not active or active.version ~= bucket.version then
                active = { version = bucket.version,
                    co = coroutine.create(function()
                        return Codec.Encode(bucket.values, Checkpoint)
                    end) }
            end
            local ok, value = coroutine.resume(active.co)
            if not ok then
                active = nil
                error(value)
            end
            if coroutine.status(active.co) == "dead" then
                section.packed[bucket.index] = value
                Pop(bucket)
            else
                break -- checkpoint reached this frame's time budget
            end
        end
    end
    deadline = nil
end

local function CanPrepare()
    -- Fail closed if the instance/combat state cannot be determined.
    if not IsInInstance or not InCombatLockdown or not UnitAffectingCombat
        then return false end
    return not IsInInstance() and not InCombatLockdown()
        and not UnitAffectingCombat("player")
        and not Module.job and not Module.purchase and not Module.sniper
        and not Module.sellPost and not Module.auxImport
end

function Module:ProcessStorageWork()
    if readFailed or backgroundFailed or first > last or not Clock
        or not CanPrepare() then return end
    local ok, reason = pcall(Process, Clock() + BUDGET)
    if not ok then
        backgroundFailed = true
        deadline = nil
        UI:Print("Auctions: background storage paused; retry at logout. "
            .. tostring(reason))
    end
end

-- Copy only small headers and bucket maps. Never mutate the previous
-- SavedVariables snapshot, even after a later failed save.
local function Snapshot()
    local header = {}
    for key, value in pairs(runtime) do
        if key ~= "markets" then header[key] = value end
    end
    local saved = { formatVersion = 2, header = Codec.Encode(header),
        markets = {} }
    for scope, market in pairs(runtime.markets) do
        local state = assert(states[scope], "Unknown auction market")
        assert(state.market == market, "Auction market replaced")
        local fields, sections = {}, {}
        for key, value in pairs(market) do
            if not known[key] or type(value) ~= "table" then
                fields[key] = value
            end
        end
        for field, section in pairs(state.sections) do
            assert(section.source == market[field], "Auction collection replaced")
            local groups = {}
            for index, value in pairs(section.packed) do groups[index] = value end
            sections[field] = groups
        end
        saved.markets[scope] = { header = Codec.Encode(fields), sections = sections }
    end
    return saved
end

function Module:SaveDatabase()
    if not runtime or readFailed then return false end
    local ok, packed = pcall(function()
        -- Catch wholesale collection replacements before draining. Bulk
        -- record mutations already mark their own buckets at write time.
        for scope, market in pairs(runtime.markets) do
            local state = states[scope]
            if not state or state.market ~= market then
                state = AddMarket(scope, market)
            end
            for _, field in ipairs(COLLECTIONS) do
                ReplaceSection(state, field)
            end
        end
        Process(nil)
        return Snapshot()
    end)
    if not ok then
        UI:Print("Auctions: storage save failed; kept previous data. "
            .. tostring(packed))
        return false
    end
    KamiUIAuctionsDB = packed
    if legacy and KamiUIDB and KamiUIDB.auctions == legacy then
        KamiUIDB.auctions = nil
        legacy = nil
    end
    backgroundFailed = nil
    return true
end

-- Independent logout handler: another module's callback cannot prevent
-- the final synchronous flush. OnUpdate does nothing without dirty work.
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function() Module:SaveDatabase() end)
frame:SetScript("OnUpdate", function() Module:ProcessStorageWork() end)
