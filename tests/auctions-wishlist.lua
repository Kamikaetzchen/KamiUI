-- Run from repository root with Lua 5.1+.
local root = "KamiUI_Auctions/"
local m, messages, events = {}, {}, {}
local db = {markets = {}}
local scope = "EU|Normal|Horde"
local current = os.time({year=2026, month=12, day=22, hour=12})
date, time = os.date, os.time
local link = "|cff0070dd|Hitem:19258:0:0:0|h[Ace of Warlords]|h|r"
GetItemInfo = function(value)
    if value == 19258 or value == "Ace of Warlords" or value == link then
        return "Ace of Warlords", link, 3
    end
end
GetItemIcon = function() return 12345 end
KamiUI = {
    GetModule = function() return m end,
    RegisterEvent = function(_, event, fn) events[event] = fn end,
    Print = function(_, msg) messages[#messages + 1] = msg end,
    SafeCall = function(_, fn, ...) if fn then return fn(...) end end,
    Palette = {metallicTint = {auctions = {}}},
}
function m:IsNumber(v) return type(v) == "number" and v == v and math.abs(v) < math.huge end
function m:IsString(v) return type(v) == "string" and v ~= "" end
function m:GetDatabase() return db end
function m:GetMarketKey() return scope end
function m:Now() return current end
function m:Money(v) return tostring(v) end
function m:SetStatus() end
for _, file in ipairs({"PriceDB", "Sniper", "Wishlist", "Scanner"}) do
    assert(loadfile(root .. file .. ".lua"))()
end
assert(m:ParseWishlistDate("2028-02-29") == "2028-02-29")
local _, bad = m:ParseWishlistDate("2026-02-29")
assert(bad)
assert(not m:SaveWishlistEntry("Ace of Warlords", "70", ""))
assert(not m:SaveWishlistEntry("unknown", "70g", ""))
assert(not m:SaveWishlistEntry("Ace of Warlords", "70g", "2026-12-21"))
assert(m:SaveWishlistEntry("Ace of Warlords", "70g", "2026-12-22"))
local key = m:PriceKey(19258, "Ace of Warlords")
local row = m:GetWishlist()[key]
assert(row.maximum == 700000 and row.link == link and row.icon == 12345)
assert(not m:SaveWishlistEntry("19258", "71g", ""))
assert(m:ResolveWishlistItem(link).key == key)
assert(m:SaveWishlistEntry("", "65g", "2026-12-22", key))
assert(row.maximum == 650000)
local rows = {
    {itemID=19258, name="Ace of Warlords", price=640000, quantity=1},
    {itemID=19258, name="Ace of Warlords", price=550000, quantity=2},
    {itemID=19258, name="Ace of Warlords", price=1, quantity=0},
    {itemID=19259, name="Ace of Warlords", price=1, quantity=1},
    {itemID=19258, name="Ace of Warlords", price=0, quantity=1},
}
local function Finish(job, uncertain, completed)
    m.job = job
    m:FinishJob(job, "Done", uncertain, completed)
end
local job = {kind="browse", wishlistManual=true, scope=scope}
m:CollectWishlistPrices(job, rows)
assert(#messages == 0 and job.wishlistPrices[key].price == 550000)
Finish(job, false, true)
assert(#messages == 1 and messages[1]:find("550000", 1, true))
m:NotifyWishlist(job, scope, false)
assert(#messages == 1)
job = {kind="browse", wishlistManual=true, scope=scope}
m:CollectWishlistPrices(job, rows)
Finish(job, true, false)
assert(#messages == 1)
job = {kind="detail", scope=scope}
m:CollectWishlistPrices(job, rows)
Finish(job, false, true)
assert(#messages == 1)
job = {kind="browse", scope=scope}
m:CollectWishlistPrices(job, rows)
Finish(job, false, true)
assert(#messages == 1)
Finish({kind="full", groups=rows, scope=scope, partialReason="abandoned"}, false, true)
assert(#messages == 1)
Finish({kind="full", groups=rows, scope=scope}, false, true)
assert(#messages == 2 and messages[2]:find("buyout/unit", 1, true))
Finish({kind="full", groups=rows, scope="other"}, false, true)
assert(#messages == 2)
-- Combined operations must not notify until their final group.
local function Multi()
    local multi = {scope=scope, tasks={1,2}, index=1, rows={}}
    m.multiSearch = multi
    m.NextMultiSearch = function() end
    return multi
end
local multi = Multi()
m:CollectWishlistPrices(multi, {rows[1]})
Finish({kind="browse", multi=multi, scope=scope}, false, true)
assert(#messages == 2 and multi.index == 2)
m:CollectWishlistPrices(multi, {rows[2]})
Finish({kind="browse", multi=multi, scope=scope}, false, true)
assert(#messages == 3 and messages[3]:find("550000", 1, true))
multi = Multi()
m:CollectWishlistPrices(multi, rows)
Finish({kind="browse", multi=multi, scope=scope}, false, true)
Finish({kind="browse", multi=multi, scope=scope}, false, false)
assert(#messages == 3)
current = current + 86400
m:CheckWishlistExpiry()
m:CheckWishlistExpiry()
assert(#messages == 4 and row.expiryNotified)
Finish({kind="full", groups=rows, scope=scope}, false, true)
assert(#messages == 4)
assert(m:SaveWishlistEntry("", "65g", "", key))
Finish({kind="full", groups=rows, scope=scope}, false, true)
assert(#messages == 5 and not row.expiryNotified)
print("Auctions wishlist tests passed")
