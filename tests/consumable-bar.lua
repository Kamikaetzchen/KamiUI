-- Run from repository root with Lua 5.1+ (or texlua).
local combat, pending, events = false, {}, {}
local selected, prices = {}, {}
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
            return function(_, k, v) t.attrs[k] = v end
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
    end },
    GetModule = function(_, name) return modules[name] end,
    NewModule = function(_, name)
        modules[name] = {}
        return modules[name]
    end,
    CanAccessValue = function() return true end,
    SafeCall = function(_, f, ...) return f(...) end,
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
for id, item in pairs(fakeItems) do KamiUI.Consumables.items[id] = item end
dofile("KamiUI_ConsumableBar/ConsumableBar.lua")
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
print("Consumable Bar tests passed")
