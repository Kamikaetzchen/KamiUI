-- Run from the repository root with Lua or texlua.
local addon, player, char, events = {}, {}, {}, {}
local slots, bank, combat, cursor = {}, true, false, nil
local inventory = { [0] = {}, [8] = {} }
local db = { characters = { me = { bank = { tabs = {{ slots = slots }} } } } }
local messages, lost = {}, 0
KamiUI = {
    SafeCall = function(_, fn, ...) return fn(...) end,
    CanAccessValue = function() return true end,
    RegisterEvent = function(_, name, fn) events[name] = fn end,
    GetDatabase = function() return db end,
    GetContainerNumFreeSlots = function() return 0, 0 end,
    GetContainerNumSlots = function() return 2 end,
    GetContainerItemInfo = function(_, bag, slot) return inventory[bag][slot] end,
    GetModule = function() end,
    Print = function(_, msg) messages[#messages + 1] = msg end,
}
function player:GetCurrentCharacter() return "me", char end
function player:GetViewedCharacter() return "me", char, true end
function GetCursorInfo() return cursor end
function InCombatLockdown() return combat end
function EquipmentManager_GetLocationData(id)
    if id == 3 then return { isPlayer = true, slot = 3 } end
    for bag, contents in pairs(inventory) do
        for slot, item in pairs(contents) do
            if item.index == id and (bag == 0 or bank) then
                return { isPlayer = true, isBags = true,
                    isBank = bag == 8, bag = bag, slot = slot }
            end
        end
    end
end
function GetInventoryItemLink() return "item:42:3" end
C_EquipmentSet = {
    GetEquipmentSetInfo = function() return "Test", 1, 1, false, 3, 1, 2, lost end,
    GetItemIDs = function() return {42, 42, 42, 42} end,
    GetIgnoredSlots = function() return {[4] = true} end,
    GetItemLocations = function() return {1, 2, 3, 4} end,
}
C_Container = { GetContainerItemID = function(b, s) return inventory[b][s] end }
C_Timer = { After = function(_, fn) C_Timer.timeout = fn end }
local function noop() end
function CreateFrame()
    return {
        SetPoint = noop, SetSize = noop, SetShown = function(self, v) self.shown = v end,
        SetScript = function(self, event, fn) self[event] = fn end,
        CreateTexture = function()
            return setmetatable({}, { __index = function() return noop end })
        end,
    }
end

assert(loadfile("KamiUI_Characters/EquipmentSets.lua"))("Characters", addon)
local sets, bags = addon.EquipmentSets, addon.EquipmentContainers
sets.Initialize(player)
function bags.BankBags() if bank then return {8} end end
function bags.Link(b, s) return inventory[b][s] and inventory[b][s].link end
function bags.Pickup(b, s)
    inventory[b][s], cursor = cursor, inventory[b][s]
end
function bags.HasItem() return cursor ~= nil end
function bags.EmptyBagSlot()
    for i = 1, 2 do if not inventory[0][i] then return 0, i end end
end
local color
local row = { setID = 1, setName = "Test", IsVisible = function() return true end,
    name = { SetPoint = noop, SetTextColor = function(_, red) color = red end } }
sets.CreateButtons(row)
local function check(red)
    sets.Update(row, sets.State(), lost)
    assert(color == red, tostring(color))
    assert(row.deposit.shown == bank and row.withdraw.shown == bank)
end
local first = { index = 1, itemID = 42, link = "item:42:1" }
local second = { index = 2, itemID = 42, link = "item:42:2" }
inventory[0][1], inventory[0][2] = first, second
sets.Capture(char, {1})
check(0.92)
row.deposit.OnClick()
assert(inventory[8][1] == first and inventory[0][2] == second)
events.BAG_UPDATE_DELAYED()
events.BAG_UPDATE_DELAYED()
assert(inventory[8][2] == second and not cursor)
check(0.30)
slots[1], slots[2], bank, lost = first, second, false, 2
check(0.30)
local saved = db.characters.me.bank
db.characters.me.bank = nil
check(0.92) -- No reliable bank snapshot yet.
db.characters.me.bank = saved
slots[2] = nil
check(1)
slots[2] = first
check(1) -- Same ID, wrong enchant. Missing takes priority over banked.
slots[2], bank, lost = second, true, 0
row.withdraw.OnClick()
events.BAG_UPDATE_DELAYED()
events.BAG_UPDATE_DELAYED()
assert(inventory[0][1] == first and inventory[0][2] == second)
check(0.92)
inventory[8][2] = { index = 4 }
row.deposit.OnClick()
events.BAG_UPDATE_DELAYED()
assert(messages[#messages]:match("1/2 moved. No free space"))
assert(inventory[0][2] == second and not cursor)
inventory[8][2] = nil
row.withdraw.OnClick()
events.BAG_UPDATE_DELAYED()
row.deposit.OnClick()
bank = false
player:RefreshSetBankState()
bank = true
events.BAG_UPDATE_DELAYED()
assert(inventory[0][2] == second)
combat = true
row.deposit.OnClick()
assert(inventory[0][2] == second)
combat = false
second.isLocked = true
row.deposit.OnClick()
assert(inventory[0][2] == second and not cursor)
second.isLocked = false
cursor = "spell"
row.deposit.OnClick()
assert(inventory[0][2] == second and cursor == "spell")
cursor = nil
row.deposit.OnClick()
C_Timer.timeout()
assert(inventory[8][2] == second and not cursor)
print("Equipment set tests passed")
