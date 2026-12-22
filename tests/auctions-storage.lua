-- Run from repository root with Lua 5.1+.
local root = "KamiUI_Auctions/"
local addon = {}
assert(loadfile(root .. "StorageCodec.lua"))("KamiUI_Auctions", addon)
local codec = addon.StorageCodec

local function Equal(a, b)
    assert(type(a) == type(b))
    if type(a) ~= "table" then assert(a == b); return end
    for k, v in pairs(a) do Equal(v, b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end

local function Raw(s)
    return { formatVersion = 1, bytes = #s, chunks = { s } }
end

local db = {
    schemaVersion = 1, lastFullRequest = 1797537494,
    markets = {
        ["EU|Normal|Horde"] = {
            items = {
                ["12008:example"] = {
                    itemID = 12008, name = "Example",
                    latest = 20000, quantity = 2,
                    days = {
                        [20804] = { low = 4300, high = 20000,
                            reference = 7150, referenceAt = 1797537494,
                            referenceCoverage = 0.9523809523809523,
                            referenceBlockCount = 2 },
                        [20797] = { reference = 9900,
                            importedReference = true },
                    },
                },
            },
            itemKeys = { example = { ["12008:23:-2:0"] = {
                name = "Example", isCommodity = false, inferred = true,
                itemKey = { itemID = 12008, itemLevel = 23,
                    itemSuffix = -2, battlePetSpeciesID = 0 },
            } } },
            referenceBlocks = { ["12008:example"] = {
                [2] = { 7150, 0.9523809523809523, 1797537494 },
            } },
        },
    },
    searchHistory = { ["weird\031key"] = {
        expression = 'quote" backslash\\ newline\n null\000 ',
        bookmarked = false,
    } },
    wishlist = { ["12008:example"] = {
        key = "12008:example", itemID = 12008, name = "Example",
        maximum = 700000, expires = "2026-12-22", expiryNotified = true,
    } },
    futureField = { [false] = true, [3] = 0, [""] = {} },
    huge = string.rep("a:$#;{}\n\000", 10000),
}
local packed = codec.Encode(db)
assert(#packed.chunks > 1)
Equal(db, codec.Decode(packed))
local many = {}
for i = 1, 20000 do many[i] = { name = "a", reference = i } end
local multi = codec.Encode(many)
assert(#multi.chunks > 1)
for _, s in ipairs(multi.chunks) do assert(#s <= 65536) end
Equal(many, codec.Decode(multi))
assert(not pcall(codec.Decode, { formatVersion = 2 }))
assert(not pcall(codec.Decode, Raw("{")))
assert(not pcall(codec.Decode, Raw("{}{}")))
assert(not pcall(codec.Decode, Raw("{$10:x}")))
assert(not pcall(codec.Decode, Raw("{A#1;A#2;}")))
assert(not pcall(codec.Decode, Raw("{A#nan;}")))
assert(not pcall(codec.Decode, { formatVersion = 1,
    bytes = 2, chunks = { "{}x" } }))
local cycle = {}; cycle.self = cycle
assert(not pcall(codec.Encode, cycle))
assert(not pcall(codec.Encode, { x = math.huge }))

-- Run the actual runtime persistence adapter against stubbed WoW globals.
local module, messages, logout, update
local clock, inCombat, inInstance = 0, false, false
GetTimePreciseSec = function() clock = clock + 0.00015; return clock end
IsInInstance = function() return inInstance end
InCombatLockdown = function() return inCombat end
UnitAffectingCombat = function() return inCombat end
local function Start(core, saved)
    KamiUIDB, KamiUIAuctionsDB = core, saved
    module, messages = {}, {}
    module.Now = function() return 100000 end
    KamiUI = {
        GetModule = function() return module end,
        Print = function(_, message) messages[#messages + 1] = message end,
    }
    CreateFrame = function()
        return {
            RegisterEvent = function(_, event)
                assert(event == "PLAYER_LOGOUT")
            end,
            SetScript = function(_, event, fn)
                if event == "OnEvent" then logout = fn
                elseif event == "OnUpdate" then update = fn
                else error("Unexpected script") end
            end,
        }
    end
    assert(loadfile(root .. "Storage.lua"))("KamiUI_Auctions", addon)
    return module
end

-- Failed legacy encode does not delete the source.
local old = { auctions = db, elsewhere = { value = 2 } }
local m = Start(old, nil)
assert(m:GetDatabase() == db)
db.bad = function() end
assert(not m:SaveDatabase() and old.auctions == db)
assert(KamiUIAuctionsDB == nil)
db.bad = nil
logout()
assert(old.auctions == nil and old.elsewhere.value == 2)
local snapshot = KamiUIAuctionsDB
assert(snapshot.formatVersion == 2)
Equal(db, Start({}, snapshot):GetDatabase())

-- Packed login, mutation, failed save, successful save, reload.
m = Start(old, snapshot)
local loaded = m:GetDatabase()
Equal(db, loaded)
assert(m:GetDatabase() == loaded)
loaded.lastFullRequest = 1797539999
loaded.bad = function() end
assert(not m:SaveDatabase() and KamiUIAuctionsDB == snapshot)
loaded.bad = nil
assert(m:SaveDatabase())
m = Start(old, KamiUIAuctionsDB)
assert(m:GetDatabase().lastFullRequest == 1797539999)

-- Unknown/corrupt snapshot is never replaced with fallback data.
local bad = Raw("{")
m = Start({}, bad)
assert(type(m:GetDatabase().markets) == "table" and #messages == 1)
assert(not m:SaveDatabase() and KamiUIAuctionsDB == bad)
local dual = { auctions = { marker = true } }
m = Start(dual, snapshot)
Equal(db, m:GetDatabase())
assert(m:SaveDatabase() and dual.auctions.marker)

m = Start({}, nil)
assert(m:GetDatabase().schemaVersion == 1)
assert(m:SaveDatabase())
assert(Start({}, KamiUIAuctionsDB):GetDatabase().lastFullRequest == 0)
-- Upgrade the whole-table packed format and prepare buckets before logout.
m = Start({}, packed)
Equal(db, m:GetDatabase())
local encode = codec.Encode
local bulk = 0
codec.Encode = function(value, checkpoint)
    if checkpoint then bulk = bulk + 1 end
    return encode(value, checkpoint)
end
inCombat = true
update()
assert(bulk == 0)
inCombat, inInstance = false, true
update()
assert(bulk == 0)
inInstance = false
m.job = {}
update()
assert(bulk == 0)
m.job = nil
for _ = 1, 200 do update() end
local prepared = bulk
assert(prepared == 3)
assert(m:SaveDatabase() and bulk == prepared)
local upgraded = KamiUIAuctionsDB
assert(upgraded.formatVersion == 2)
m = Start({}, upgraded)
Equal(db, m:GetDatabase())

-- No changes: encode only tiny headers, and retain every packed bucket.
bulk = 0
assert(m:SaveDatabase() and bulk == 0)
local before = KamiUIAuctionsDB
local scope = "EU|Normal|Horde"
local market = m:GetDatabase().markets[scope]
local item = market.items["12008:example"]
item.latest = 40000
m:StorageRecordChanged(market, "items", "12008:example")
update() -- Suspend encoding in the middle of a bucket.
assert(bulk == 1)
item.latest = 50000
m:StorageRecordChanged(market, "items", "12008:example")
inInstance = true
update()
assert(bulk == 1)
inInstance = false
for _ = 1, 200 do update() end
assert(bulk == 2) -- stale generation restarted
assert(m:SaveDatabase() and bulk == 2)
local after = KamiUIAuctionsDB
local beforeSections = before.markets[scope].sections
local afterSections = after.markets[scope].sections
for field, groups in pairs(beforeSections) do
    for i, group in pairs(groups) do
        assert((afterSections[field][i] == group) == (field ~= "items"))
    end
end
m = Start({}, after)
market = m:GetDatabase().markets[scope]
assert(market.items["12008:example"].latest == 50000)

-- Whole collection reset, last-minute insertion/deletion and no-loss
-- failure handling for a corrupt dirty bucket.
market.referenceBlocks = {}
m:StorageCollectionChanged(market, "referenceBlocks")
market.items["12008:example"] = nil
m:StorageRecordChanged(market, "items", "12008:example")
market.items.new = { latest = 9 }
m:StorageRecordChanged(market, "items", "new")
market.items.new.bad = function() end
m:StorageRecordChanged(market, "items", "new")
assert(not m:SaveDatabase() and KamiUIAuctionsDB == after)
market.items.new.bad = nil
m:StorageRecordChanged(market, "items", "new")
inCombat = true -- logout must still flush
assert(m:SaveDatabase())
inCombat = false
local final = KamiUIAuctionsDB
m = Start({}, final)
market = m:GetDatabase().markets[scope]
assert(next(market.referenceBlocks) == nil)
assert(market.items["12008:example"] == nil and market.items.new.latest == 9)
assert(market.itemKeys.example["12008:23:-2:0"].isCommodity == false)
codec.Encode = encode

-- Real PriceDB write hooks: creation, detail/full references, native
-- ItemKeys, rollover and inactivity pruning must reach the new snapshot.
local fixture = { schemaVersion = 1, markets = {}, searchHistory = {} }
m = Start({}, encode(fixture))
m.IsNumber = function(_, v) return type(v) == "number" end
m.IsString = function(_, v) return type(v) == "string" and v ~= "" end
KamiUI.CanAccessValue = function() return true end
local now = 20804 * 86400
m.Now = function() return now end
assert(loadfile(root .. "PriceDB.lua"))()
local row = { itemID = 123, name = "Test Item", price = 100, quantity = 5,
    itemKey = { itemID=123, itemLevel=0, itemSuffix=0, battlePetSpeciesID=0 },
    isCommodity = true, quality=2, icon=10 }
assert(m:Record(scope, row, "full", now, 100, 1))
m:RememberItemKey(scope, row)
assert(m:SaveDatabase())
local saved = KamiUIAuctionsDB
local expected = m:GetDatabase()
m = Start({}, saved)
Equal(expected, m:GetDatabase())
m.IsNumber = function(_, v) return type(v) == "number" end
m.IsString = function(_, v) return type(v) == "string" and v ~= "" end
KamiUI.CanAccessValue = function() return true end
m.Now = function() return now end
assert(loadfile(root .. "PriceDB.lua"))()
local keyBefore = saved.markets[scope].sections.itemKeys
m:RememberItemKey(scope, row) -- identical data is not re-encoded
now = now + 86400
row.price = 120
assert(m:Record(scope, row, "full", now, 120, 0.95))
assert(m:SaveDatabase())
for i, group in pairs(keyBefore) do
    assert(KamiUIAuctionsDB.markets[scope].sections.itemKeys[i] == group)
end
expected = m:GetDatabase()
local recordKey = "123:test item"
assert(expected.markets[scope].items[recordKey].days[20804].reference==100)
assert(expected.markets[scope].items[recordKey].days[20805].reference==120)
saved = KamiUIAuctionsDB
m = Start({}, saved)
Equal(expected, m:GetDatabase())
m.Now = function() return now + 91 * 86400 end
assert(loadfile(root .. "PriceDB.lua"))()
m:PrunePrices()
assert(m:SaveDatabase())
expected = m:GetDatabase()
assert(next(expected.markets[scope].items) == nil)
assert(expected.markets[scope].referenceBlocks == nil)
saved = KamiUIAuctionsDB
m = Start({}, saved)
Equal(expected, m:GetDatabase())

-- Actual Aux command: import both new and existing historical records.
m.IsNumber = function(_, v) return type(v) == "number" end
m.IsString = function(_, v) return type(v) == "string" and v ~= "" end
m.Now = function() return now end
m.GetMarketKey = function() return scope end
KamiUI.RegisterCommand = function() end
assert(loadfile(root .. "PriceDB.lua"))()
assert(loadfile(root .. "ImportAux.lua"))()
aux = {
    account = { items = { [456] = "Aux Item#data" } },
    faction = { ["EU-Normal|Horde"] = {
        history_version = 3,
        history = { ["456:0"] = "20805#20#25#2#20804@30#" },
    } },
}
m:ImportAuxHistory()
assert(not m.auxImport)
expected = m:GetDatabase()
assert(expected.markets[scope].items["456:aux item"].days[20804].reference==30)
assert(expected.markets[scope].items["456:aux item"].days[20805].reference==25)
assert(expected.markets[scope].auxHistoryImported)
assert(m:SaveDatabase())
saved = KamiUIAuctionsDB
m = Start({}, saved)
Equal(expected, m:GetDatabase())
aux = nil

-- A market replaced while its old bucket is pending must discard the
-- old generation rather than trying to encode its obsolete records.
market = m:GetDatabase().markets[scope]
market.items["456:aux item"].bad = function() end
m:StorageRecordChanged(market, "items", "456:aux item")
m:GetDatabase().markets[scope] = { items = { new = { latest = 8 } } }
assert(m:SaveDatabase())
expected = m:GetDatabase()
m = Start({}, KamiUIAuctionsDB)
Equal(expected, m:GetDatabase())
print("Auctions storage tests passed")
