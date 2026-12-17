local _, addon = ...
local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Codec = addon.StorageCodec

-- Only the packed snapshot lives in SavedVariables. All consumers keep
-- using the same decoded tables through GetDatabase for this session.
local runtime, legacy, readFailed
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

function Module:GetDatabase()
    if runtime then return runtime end
    local old = KamiUIDB and KamiUIDB.auctions
    local ok, result = pcall(function()
        if KamiUIAuctionsDB ~= nil then
            return Defaults(Codec.Decode(KamiUIAuctionsDB))
        end
        if old ~= nil then
            local db = Defaults(old)
            legacy = old
            return db
        end
        return Defaults({})
    end)
    if ok then
        runtime = result
        if old ~= nil and legacy == nil then
            UI:Print("Auctions: both databases exist; kept the legacy copy.")
        end
    else
        -- Do not overwrite an unreadable saved snapshot with an empty
        -- database. Session-only fallback avoids breaking other addons.
        readFailed = true
        runtime = Defaults({})
        runtime.lastFullRequest = self:Now()
        UI:Print("Auctions: storage unreadable; changes will not be saved. "
            .. tostring(result))
    end
    return runtime
end

function Module:SaveDatabase()
    if not runtime or readFailed then return false end
    local ok, packed = pcall(Codec.Encode, runtime)
    if not ok then
        UI:Print("Auctions: storage save failed; kept previous data. "
            .. tostring(packed))
        return false
    end
    -- Replace only after encoding succeeds. A legacy table remains in
    -- the core until this point, so a failed migration never deletes it.
    KamiUIAuctionsDB = packed
    if legacy and KamiUIDB and KamiUIDB.auctions == legacy then
        KamiUIDB.auctions = nil
        legacy = nil
    end
    return true
end

-- Independent logout handler: an error in another module's shared event
-- callback must not prevent this module from packing its database.
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function() Module:SaveDatabase() end)
