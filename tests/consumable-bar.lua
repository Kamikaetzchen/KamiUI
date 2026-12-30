-- Run from repository root with Lua 5.1+ (or texlua).
local combat, pending, events = false, {}, {}
local selected, prices = {}, {}
local auras, enchants, legacy, ticker, auraReads, weaponReads =
    {}, {}, {}, nil, 0, 0
local secret = {}
local shift, ctrl, alt, targeting, itemTarget = false, false, false, true, true
local panels = 0
function InCombatLockdown() return combat end
function IsShiftKeyDown() return shift end
function IsControlKeyDown() return ctrl end
function IsAltKeyDown() return alt end
function SpellIsTargeting() return targeting end
function SpellCanTargetItem() return itemTarget end
CharacterFrame = {}
function ShowUIPanel(frame)
    assert(frame == CharacterFrame)
    panels = panels + 1
end
C_Timer = { NewTicker = function(interval, callback)
    assert(interval == 1 and (not ticker or ticker.cancelled))
    ticker = { callback = callback, Cancel = function(self)
        self.cancelled = true
    end }
    return ticker
end }
C_UnitAuras = { GetAuraDataByIndex = function(unit, index, filter)
    assert(unit == "player" and filter == "HELPFUL")
    auraReads = auraReads + 1
    return auras[index]
end }
local tooltipLines = {}
C_TooltipInfo = { GetUnitBuff = function(unit, index, filter)
    assert(unit == "player" and filter == "HELPFUL")
    return { lines = tooltipLines[index] or {} }
end }
Enum = { WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 },
    ItemEnchantType = { Permanent = 1, Temporary = 2, Imbue = 3 } }
function GetWeaponEnchantInfo()
    return legacy[1], legacy[2], nil, legacy[4],
        legacy[5], legacy[6], nil, legacy[8]
end
local modules = {
    Account = { GetActiveConsumableSelection = function() return selected end },
    Auctions = { GetLatestPrice = function(_, id) return prices[id] end },
}
local function Object()
    local o = { attrs = {}, shown = true }
    local function noop() end
    return setmetatable(o, { __index = function(t, key)
        if key == "CreateFontString" or key == "CreateTexture" then
            return function() return Object() end
        elseif key == "SetAttribute" then
            return function(_, k, v)
                assert(not combat, "protected attribute modified in combat")
                t.attrs[k] = v
            end
        elseif key == "HookScript" then
            return function(_, event, callback) t[event] = callback end
        elseif key == "SetPoint" then
            return function(_, ...) t.point = {...} end
        elseif key == "SetScale" then
            return function(_, scale) t.scale = scale end
        elseif key == "SetSize" then
            return function(_, width, height)
                t.width, t.height = width, height
            end
        elseif key == "Show" or key == "Hide" then
            return function() t.shown = key == "Show" end
        elseif key == "SetShown" then
            return function(_, shown) t.shown = shown end
        elseif key == "SetText" then
            return function(_, text) t.text = text end
        elseif key == "SetDesaturated" then
            return function(_, value) t.desaturated = value end
        elseif key == "GetFrameLevel" then
            return function() return 1 end
        end
        return noop
    end })
end
UIParent = Object()
function CreateFrame() return Object() end
GameTooltip = { IsOwned = function() return false end }
C_Item = {
    GetItemCount = function(id) return id == 1 and 0 or 2 end,
    GetItemIconByID = function(id) return id end,
    GetItemInfo = function(id) return "Item", "item:" .. id end,
    GetWeaponEnchantInfo = function(slot)
        weaponReads = weaponReads + 1
        return enchants[slot]
    end,
}
C_Container = { GetItemCooldown = function() return 0, 0 end }
KamiUI = {
    Layout = { ConsumableBar = { BUTTON_SIZE = 30, BUTTON_SPACING = 1,
        GAP = 2 }, DamageMeter = { WIDTH = 400, HEIGHT = 240 } },
    Consumables = { items = {} },
    Components = { CreateItemSlot = function()
        local o = Object()
        o.icon = Object()
        return o
    end, SetItemSlotFrameColor = function(_, button, color)
        button.tint = color
    end },
    GetModule = function(_, name) return modules[name] end,
    NewModule = function(_, name)
        modules[name] = {}
        return modules[name]
    end,
    CanAccessValue = function(_, value) return value ~= secret end,
    SafeCall = function(_, f, ...) if f then return f(...) end end,
    GetBottomInset = function() return 10 end,
    RegisterBottomInsetCallback = function() end,
    RegisterEvent = function(_, event, callback) events[event] = callback end,
    RunOutOfCombat = function(_, key, callback)
        if combat then pending[key] = callback else callback() end
    end,
}
for i = 1, 17 do
    KamiUI.Consumables.items[i] = { name = string.format("Item %02d", i) }
end
-- Use the real catalogue for the combat categories and a multi-stat buff.
local fakeItems = KamiUI.Consumables.items
dofile("KamiUI/Consumables.lua")
dofile("KamiUI/Palette.lua")
local addon = {}
assert(loadfile("KamiUI_ConsumableBar/BuffStatus.lua"))("KamiUI_ConsumableBar", addon)
local status = addon.BuffStatus
local excluded = { potions = true, runes = true, recovery = true,
    explosives = true }
for id, item in pairs(KamiUI.Consumables.items) do
    if not excluded[item.layer] then
        assert(status:HasMapping(id, item), "missing buff mapping: " .. id)
    end
end
for id, item in pairs(fakeItems) do KamiUI.Consumables.items[id] = item end
assert(loadfile("KamiUI_ConsumableBar/ConsumableBar.lua"))("KamiUI_ConsumableBar", addon)
local bar = modules.ConsumableBar
assert(not bar.frame.shown)
selected = { [1] = true, [2] = true, [3] = true, [4] = true }
prices = { [1] = 50, [3] = 10, [4] = 50 }
bar:Refresh()
assert(bar.frame.shown and bar.frame.point[4] == -400
    and bar.frame.point[5] == 252)
assert(bar.buttons[1].itemID == 3 and bar.buttons[2].itemID == 1
    and bar.buttons[3].itemID == 4 and bar.buttons[4].itemID == 2)
assert(bar.buttons[2].Count.text == "0" and bar.buttons[2].icon.desaturated)
assert(bar.buttons[1].attrs.item1 == "item:3"
    and bar.buttons[1].attrs["shift-type1"] == "none")
assert(bar.buttons[2].point[4] == 31 and bar.row.scale == 1)
combat = true
selected = { [2] = true }
bar:Refresh()
assert(bar.buttons[1].itemID == 3)
selected = { [4] = true }
bar:Refresh()
combat = false
pending["ConsumableBar.Refresh"]()
assert(bar.buttons[1].itemID == 4 and not bar.buttons[2].shown
    and bar.buttons[2].attrs.item1 == nil)
-- All four combat categories are filtered, even if they have prices.
selected = { [13452] = true, [13444] = true, [20520] = true,
    [10646] = true, [11951] = true, [250328] = true }
bar:Refresh()
assert(bar.buttons[1].itemID == 250328 or bar.buttons[1].itemID == 13452)
assert(bar.buttons[2].itemID == 250328 or bar.buttons[2].itemID == 13452)
assert(bar.buttons[1].itemID ~= bar.buttons[2].itemID)
assert(not bar.buttons[3].shown and selected[20520])
-- Eleven and twelve fit without scaling.
for i = 1, 12 do selected[i] = true end
selected[13452], selected[250328] = nil, nil
bar:Refresh()
assert(bar.row.scale == 1 and bar.row.width == 371)
-- Oversized selection stays in one row with a fixed one-unit gap.
for i = 1, 17 do selected[i] = true end
bar:Refresh()
local scale = bar.row.scale
assert(scale < 1 and math.abs(bar.row.width * scale - 400) < 0.0001)
assert(bar.buttons[17].point[5] == 0)
assert(math.abs(bar.buttons[17].point[4] * scale + 30 * scale - 400)
    < 0.0001)
assert(math.abs(bar.buttons[2].point[4] * scale - 30 * scale - 1)
    < 0.0001)
-- Restore full size when changing back to a smaller profile.
selected = { [1] = true }
bar:Refresh()
assert(bar.row.scale == 1 and bar.buttons[1].point[4] == 0)
assert(not bar.buttons[17].shown)
selected = { [20520] = true }
bar:Refresh()
assert(not bar.frame.shown)
selected = {}
bar:Refresh()
assert(not bar.frame.shown)
-- Weapon/food priority wins over price; buff status is independent of
-- inventory and the active zone. Direct and equivalent auras are exact.
selected = { [12643] = true, [12404] = true, [250069] = true,
    [250072] = true, [13452] = true, [9187] = true, [12820] = true,
    [246948] = true, [250338] = true, [250348] = true, [274273] = true,
    [274276] = true, [21151] = true, [12217] = true, [13931] = true,
    [13935] = true, [20748] = true, [20747] = true }
prices = { [12643] = 100, [12404] = 99, [20748] = 98, [20747] = 97,
    [250069] = 500, [13452] = 1 }
local function button(id)
    for _, b in ipairs(bar.buttons) do
        if b.itemID == id then return b end
    end
    error("missing " .. id)
end
local function expect(id, active)
    local b = button(id)
    assert(b.buffActive == active, "wrong buff status for " .. id)
    local palette = KamiUI.Palette.tooltipReaction
    assert(b.tint == (active and palette.friendly or palette.hostile))
end
auras = {
    { spellId = 17538 }, { spellId = 17038 }, { spellId = 1250981 },
    { spellId = 1293743 }, { spellId = 25804 }, { spellId = 15852 },
    { spellId = 1248420, points = {20} },
    { spellId = 1249520, points = {22} },
}
enchants[0] = {
    { hasEnchant = true, enchantID = 1703, enchantType = 2, timeLeft = 1000 },
    { hasEnchant = true, enchantID = 1643, enchantType = 1, timeLeft = 1000 },
    { hasEnchant = true, enchantID = 2625, enchantType = 3, timeLeft = 1000 },
}
legacy[5], legacy[6], legacy[8] = true, 2000, 2629
bar:Refresh()
assert(bar.buttons[1].itemID == 20747 and bar.buttons[4].itemID == 12643)
assert(KamiUI.Consumables.items[bar.buttons[5].itemID].layer == "food")
for _, id in ipairs({ 12643, 20748, 250069, 250072, 13452, 12820,
    246948, 250338, 250348, 274276, 21151, 12217, 13931 }) do
    expect(id, true)
end
for _, id in ipairs({ 12404, 9187, 274273, 13935, 20747 }) do
    expect(id, false)
end
-- Native window opens only for unmodified weapon targeting outside combat.
button(12643):PostClick("LeftButton", false)
assert(panels == 1)
button(12643):PostClick("LeftButton", true)
button(250069):PostClick("LeftButton", false)
targeting = false
button(12643):PostClick("LeftButton", false)
targeting, itemTarget = true, false
button(12643):PostClick("LeftButton", false)
itemTarget = true
shift = true
button(12643):PostClick("LeftButton", false)
shift = false
assert(panels == 1)
-- A weaker Well Fed aura, even with the same ID, is not the selected buff.
-- Secret values and eating/drinking alone do not count.
combat = true
button(12643):PostClick("LeftButton", false)
assert(panels == 1)
auras = {
    { spellId = 1248420, points = {15} },
    { spellId = 1249520, points = {secret} },
    { spellId = 1248399 }, { spellId = 1131 },
    { spellId = 11334 }, { spellId = secret },
}
local reads = auraReads
events.UNIT_AURA(nil, "target")
assert(auraReads == reads)
events.UNIT_AURA(nil, "player")
expect(250069, false)
expect(250072, false)
expect(13452, false)
expect(9187, true)
expect(13931, false)
expect(13935, false)
-- Actual aura tooltip fallback checks both identity and stat value.
auras[2].points = nil
tooltipLines[2] = { { leftText = "Well Fed" },
    { leftText = "Your Spell Damage is increased by 28." } }
events.UNIT_AURA(nil, "player")
expect(13935, true)
expect(13931, false)
-- No UNIT_AURA when a weapon enchant expires: only the weapon timer reads.
enchants[0][1].timeLeft = 0
legacy[6] = 0
reads = auraReads
ticker.callback()
assert(auraReads == reads)
expect(12643, false)
expect(20748, false)
enchants[1] = {
    { hasEnchant = true, enchantID = 1643, enchantType = 2, timeLeft = 1000 },
}
events.PLAYER_EQUIPMENT_CHANGED(nil, 17)
expect(12404, true)
enchants[1] = {}
events.UNIT_INVENTORY_CHANGED(nil, "player")
expect(12404, false)
-- Modern native temporary enchant data works independently of the
-- general list and legacy function (which may not exist on Forever).
local paper = { enchantID = 1703, remainingTimeMs = 500 }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
    if slot == 16 then return paper end
end }
GetWeaponEnchantInfo = nil
events.UNIT_INVENTORY_CHANGED(nil, "player")
expect(12643, true)
paper.remainingTimeMs = 0
ticker.callback()
expect(12643, false)
-- Layout/attributes remain deferred; changing profile stops the ticker
-- once the actual visible weapon buttons are gone.
selected = { [250069] = true }
bar:Refresh()
assert(button(12643).attrs.item1 == "item:12643" and not ticker.cancelled)
combat = false
pending["ConsumableBar.Refresh"]()
assert(ticker.cancelled and bar.weaponStatusTicker == nil)
assert(bar.buttons[1].itemID == 250069 and not bar.buttons[2].shown)
expect(250069, false)
auras = { { spellId = 1248420, points = {20} } }
events.PLAYER_ENTERING_WORLD()
expect(250069, true)
local weaponScans = weaponReads
events.PLAYER_EQUIPMENT_CHANGED()
assert(weaponReads == weaponScans)
for _, sample in ipairs({
    { 250069, 1248420, 20 }, { 250072, 1248420, 20 },
    { 250070, 1248422, 20 }, { 250071, 1248422, 20 },
    { 250081, 1248406, 20 }, { 250068, 1248406, 20 },
    { 250067, 1248421, 20 }, { 250066, 1248421, 20 },
    { 249876, 1249926, 20 }, { 13934, 1249519, 40 },
    { 13932, 1249519, 40 }, { 13933, 1249520, 28 },
    { 13931, 1249520, 22 }, { 13935, 1249520, 28 },
    { 249870, 1249927, 44 }, { 13928, 1249523, 1 },
    { 286152, 1319310, 150 },
}) do
    local id, spell, amount = sample[1], sample[2], sample[3]
    local item = KamiUI.Consumables.items[id]
    for _, n in ipairs({ amount - 1, amount, amount + 1 }) do
        auras = { { spellId = spell, points = {n} } }
        local active, food = status:ReadAuras()
        assert(status:IsAuraActive(id, item, active, food) == (n == amount))
    end
end
-- New low-level ranks, retired no-XP food and retired scrolls.
local level = 20
UnitLevel = function() return level end
selected = { [2454] = true, [9206] = true, [2871] = true,
    [12404] = true, [10308] = true, [20746] = true, [3664] = true,
    [3727] = true, [2680] = true, [7807] = true, [7808] = true }
auras = {{spellId = 2367}, {spellId = 1248420, points = {5}},
    {spellId = 19705}}
enchants = {[0] = {{hasEnchant = true, enchantID = 14,
    enchantType = 2, timeLeft = 1000}}}
legacy = {}
bar:Refresh()
expect(2454, true)
expect(2871, true)
expect(3664, true)
expect(3727, true)
expect(2680, false)
local function hasVisible(id)
    for _, b in ipairs(bar.buttons) do
        if b.itemID == id and b.shown then return true end
    end
    return false
end
assert(not hasVisible(7807) and not hasVisible(7808))
assert(selected[7807] and selected[7808])
assert(not hasVisible(9206) and not hasVisible(10308)
    and not hasVisible(12404) and not hasVisible(20746))
events.PLAYER_LEVEL_UP("PLAYER_LEVEL_UP", 30)
level = 30
assert(hasVisible(20746) and not hasVisible(12404))
level = 60
events.PLAYER_LEVEL_UP()
expect(9206, false)
expect(12404, false)
assert(selected[9206] and selected[10308])
-- The two movement foods have zone-specific effects, not equivalent auras.
assert(not status:IsAuraActive(267341, KamiUI.Consumables.items[267341],
    {[1248688] = true}, {}))
assert(status:IsAuraActive(267341, KamiUI.Consumables.items[267341],
    {[1294007] = true}, {}))
assert(status:IsAuraActive(733, KamiUI.Consumables.items[733],
    {[1248688] = true}, {}))
assert(not status:IsAuraActive(733, KamiUI.Consumables.items[733],
    {[1294007] = true}, {}))
print("Consumable Bar tests passed")
