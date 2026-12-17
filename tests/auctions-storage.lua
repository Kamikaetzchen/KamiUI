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
local module, messages, logout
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
                assert(event == "OnEvent"); logout = fn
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
Equal(db, codec.Decode(KamiUIAuctionsDB))
local snapshot = KamiUIAuctionsDB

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
assert(codec.Decode(KamiUIAuctionsDB).lastFullRequest == 0)
print("Auctions storage tests passed")
