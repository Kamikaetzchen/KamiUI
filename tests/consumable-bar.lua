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
    Layout = { ConsumableBar = { BUTTON_SIZE = 24, BUTTON_SPACING = 1,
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
assert(bar.buttons[2].point[4] == 25)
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
for i = 1, 17 do selected[i] = true end
bar:Refresh()
assert(bar.buttons[16].point[4] == 375)
assert(bar.buttons[17].point[4] == 0 and bar.buttons[17].point[5] == 25)
selected = {}
bar:Refresh()
assert(not bar.frame.shown)
print("Consumable Bar tests passed")
