-- Exercise the real Core and merchant guard with mocked Forever APIs.
local eventFrames = {}
local createdGuard
CreateFrame = function(kind)
    local frame = {
        RegisterEvent = function() end,
        SetScript = function(self, name, fn) self[name] = fn end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, shown) self.shown = shown end,
        SetAllPoints = function() end,
        SetFrameLevel = function() end,
        RegisterForClicks = function() end,
        EnableMouse = function() end,
        EnableMouseMotion = function() end,
        SetPassThroughButtons = function() end,
    }
    if kind == "Button" then
        createdGuard = frame
    else
        eventFrames[#eventFrames + 1] = frame
    end
    return frame
end
SlashCmdList = {}
dofile("KamiUI/Core.lua")
local UI = KamiUI
local button = { KamiBoundBagID = 2, KamiBoundSlotID = 11,
    GetFrameLevel = function() return 1 end }
function UI:GetModule()
    return { frame = { activeButtons = { button } } }
end
UI.Components = {}

local link = "|cff1eff00|Hitem:15620|h[Gryphon Mail Bracelets]|h|r"
local info = { hyperlink = link, isBound = false, isLocked = false,
    stackCount = 1 }
local bindType, collected, itemReady = 2, false, true
local secret = {}
canaccessvalue = function(value) return value ~= secret end
local sold, popup = 0, nil
C_Container = {
    GetContainerItemInfo = function(bag, slot)
        assert(bag == 2 and slot == 11)
        return info
    end,
    UseContainerItem = function(bag, slot)
        assert(bag == 2 and slot == 11)
        sold = sold + 1
    end,
}
C_Item = {
    GetItemInfo = function()
        if not itemReady then return end
        return "Gryphon Mail Bracelets", link, 2, 50, 45, "Armor",
            "Mail", 1, "INVTYPE_WRIST", 123, 1234, 4, 3, bindType,
            0, nil, false
    end,
}
C_TransmogCollection = {
    GetItemInfo = function() return 65871, 162505 end,
    GetAppearanceInfoBySource = function()
        return { appearanceIsCollected = collected }
    end,
}
MerchantFrame = { IsShown = function() return true end }
InCombatLockdown = function() return false end
IsModifiedClick = function() return false end
IsShiftKeyDown = IsModifiedClick
IsControlKeyDown = IsModifiedClick
IsAltKeyDown = IsModifiedClick
SpellIsTargeting = IsModifiedClick
GetCursorInfo = function() return nil end
StaticPopupDialogs = {}
YES, NO = "Yes", "No"
StaticPopup_Hide = function() popup = nil end
StaticPopup_Show = function(dialog, text, _, data)
    assert(text == link)
    popup = { dialog = StaticPopupDialogs[dialog], data = data }
end
dofile("KamiUI_Bags/MerchantGuard.lua")
local events = eventFrames[#eventFrames]
local function Fire(event) events:OnEvent(event) end
local function Refresh()
    UI.Components:RefreshMerchantAppearanceGuard(button)
end

Fire("MERCHANT_SHOW")
assert(createdGuard and createdGuard.shown, "green uncollected BoE needs guard")
createdGuard:OnClick()
assert(popup and sold == 0, "click must ask before selling")
local first = popup
StaticPopup_Hide()
assert(sold == 0)
createdGuard:OnClick()
assert(popup and popup ~= first)
info.stackCount = 2
popup.dialog.OnAccept(nil, popup.data)
assert(sold == 0, "do not sell a changed slot")
info.stackCount = 1
createdGuard:OnClick()
popup.dialog.OnAccept(nil, popup.data)
assert(sold == 1, "confirmed sale must use correct bag and slot")

collected = true
Refresh()
assert(not createdGuard.shown, "known appearance")
collected = false
info.isBound = true
Refresh()
assert(not createdGuard.shown, "already bound")
info.isBound = false
bindType = 1
Refresh()
assert(not createdGuard.shown, "not BoE")
bindType = secret
Refresh()
assert(not createdGuard.shown, "unreadable bind type")
bindType = 2
itemReady = false
Refresh()
assert(not createdGuard.shown, "cold item data")
itemReady = true
Refresh()
assert(createdGuard.shown)
createdGuard:OnClick()
local stale = popup
Fire("MERCHANT_CLOSED")
assert(not createdGuard.shown and not popup)
stale.dialog.OnAccept(nil, stale.data)
assert(sold == 1, "closed merchant must not sell")
print("merchant-appearance-guard: OK")
