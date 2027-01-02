-- Native refund code expects itemButton.count to be a number, while
-- itemButton.Count is the FontString. Exercise real slot creation/refresh.
local function noop() end
local function widget()
    return {
        SetFont = noop, SetPoint = noop, ClearAllPoints = noop,
        SetSize = noop, SetAllPoints = noop, SetTexCoord = noop,
        SetTexture = noop, SetAlpha = noop, Show = noop,
        SetText = function(self, text) self.text = text end,
    }
end
local info, combat
local secret = {}
KamiUI = {
    Palette = { slot = {}, text = {} },
    Styles = { SetColor = noop, SetTextColor = noop },
    Components = {},
    GetModule = function() return nil end,
    CanAccessValue = function(_, value) return value ~= secret end,
    SafeCall = function(_, fn, ...) if fn then return fn(...) end end,
    GetContainerItemInfo = function() return info end,
}
function InCombatLockdown() return combat end
function CreateFrame(kind)
    local button = widget()
    button.CreateTexture = widget
    button.CreateFontString = widget
    button.UnregisterAllEvents = noop
    button.RegisterForDrag = noop
    button.HookScript = noop
    button.SetBagID = noop
    button.SetID = noop
    button.SetHasItem = function(self, value) self.hasItem = value end
    if kind == "ItemButton" then
        button.Count = widget()
        button.count = 1
    end
    return button
end
dofile("KamiUI/Components/ItemSlots.lua")
local components = KamiUI.Components
local options = { size = 32, rarityGlow = false, border = false,
    highlight = false, createIcon = false, count = true }
local native = components:CreateContainerItemButton({}, options)
assert(native.count == 1, "styling must preserve native numeric count")
assert(type(native.Count) == "table")
assert(components:BindContainerSlot(native, 1, 8))
local function refresh(quantity)
    info = quantity and {
        itemID = 253926, hyperlink = "item:253926", stackCount = quantity,
        quality = 3,
    } or nil
    components:RefreshContainerSlot(native, 1, 8)
end
refresh(1)
assert(native.count == 1 and native.Count.text == "")
-- Model Blizzard's refund price arithmetic from the reported stack trace.
assert(30 * native.count == 30)
refresh(4)
assert(native.count == 4 and native.Count.text == "4")
combat = true
refresh(2)
assert(native.count == 2 and native.Count.text == "2")
refresh(secret)
assert(native.count == 2 and native.Count.text == "2",
    "unreadable stack must preserve last valid state")
refresh(nil)
assert(native.count == 0 and native.Count.text == "" and not native.hasItem)

-- Plain custom slots (including bag bar free-slot counts) retain their
-- existing lowercase FontString alias.
local custom = components:CreateItemSlot({}, options)
assert(custom.count == custom.Count)
components:SetItemSlotData(custom, { count = 7 })
assert(custom.count.text == "7")
print("Native container stack count regression passed")
