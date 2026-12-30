local UI = KamiUI
local Components = UI.Components
local DIALOG = "KAMIUI_CONFIRM_SELL_UNCOLLECTED_APPEARANCE"
local guards = setmetatable({}, { __mode = "k" })
local merchantOpen = false
local visit = 0

local function MerchantActive()
    return merchantOpen and MerchantFrame and MerchantFrame:IsShown()
        and not InCombatLockdown()
end

local function Read(bag, slot)
    if not C_Container or not C_Container.GetContainerItemInfo then return end
    local info = UI:SafeCall(C_Container.GetContainerItemInfo, bag, slot)
    if not info or not UI:CanAccessValue(info)
        or (issecrettable and issecrettable(info)) then return end
    for _, key in ipairs({ "hyperlink", "isBound", "isLocked", "stackCount" }) do
        if not UI:CanAccessValue(info[key]) then return end
    end
    return info
end

local function NeedsWarning(info)
    if not info or not info.hyperlink or info.isBound ~= false then return false end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local _, _, _, _, _, _, _, _, _, _, _, _, _, bindType =
        UI:SafeCall(getInfo, info.hyperlink)
    if not UI:CanAccessValue(bindType) or bindType ~= 2 then return false end
    local api = C_TransmogCollection
    if not api then return false end
    local appearance, source = UI:SafeCall(api.GetItemInfo, info.hyperlink)
    if not appearance or appearance == 0 or not source or source == 0 then return false end
    local data = UI:SafeCall(api.GetAppearanceInfoBySource, source)
    if type(data) == "table" and UI:CanAccessValue(data.appearanceIsCollected)
        and type(data.appearanceIsCollected) == "boolean" then
        return not data.appearanceIsCollected
    end
    -- Do not confuse a missing source with an uncollected appearance.
    local sources = UI:SafeCall(api.GetAppearanceSources, appearance)
    if type(sources) ~= "table" or #sources == 0 then return false end
    for _, entry in ipairs(sources) do
        if type(entry) ~= "table" or type(entry.isCollected) ~= "boolean" then return false end
        if entry.isCollected then return false end
    end
    return true
end

local function GUID(bag, slot)
    if not ItemLocation or not C_Item or not C_Item.GetItemGUID then return end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return UI:SafeCall(C_Item.GetItemGUID, location)
end

local function PlainClick()
    return not IsModifiedClick() and not IsShiftKeyDown()
        and not IsControlKeyDown() and not IsAltKeyDown()
        and not SpellIsTargeting() and not GetCursorInfo()
end

StaticPopupDialogs[DIALOG] = {
    text = "Are you sure you want to sell %s?\n\nYou have not collected this item's appearance. Selling and buying it back may bind it to your character.",
    button1 = YES,
    button2 = NO,
    timeout = 0,
    whileDead = false,
    hideOnEscape = true,
    OnAccept = function(_, data)
        if not data or data.visit ~= visit or not MerchantActive() or not PlainClick() then return end
        local info = Read(data.bag, data.slot)
        if not info or info.isLocked or info.isBound ~= false
            or info.hyperlink ~= data.link or info.stackCount ~= data.count
            or (data.guid and GUID(data.bag, data.slot) ~= data.guid) then return end
        C_Container.UseContainerItem(data.bag, data.slot)
    end,
}

function Components:RefreshMerchantAppearanceGuard(button)
    local guard = guards[button]
    if not MerchantActive() then
        if guard then guard:Hide() end
        return
    end
    local bag, slot = button.KamiBoundBagID, button.KamiBoundSlotID
    local active = bag and slot and NeedsWarning(Read(bag, slot))
    if active and not guard then
        guard = CreateFrame("Button", nil, button)
        guard:Hide()
        guard:SetAllPoints(button)
        guard:SetFrameLevel(button:GetFrameLevel() + 5)
        guard:RegisterForClicks("RightButtonUp")
        guard:EnableMouse(true)
        guard:EnableMouseMotion(false)
        local ok = guard.SetPassThroughButtons and pcall(
            guard.SetPassThroughButtons, guard,
            "LeftButton", "MiddleButton", "Button4", "Button5")
        if not ok then return end
        guard:SetScript("OnClick", function()
            if not MerchantActive() or not PlainClick() then return end
            local b, s = button.KamiBoundBagID, button.KamiBoundSlotID
            local info = Read(b, s)
            if not info or info.isLocked then return end
            if not NeedsWarning(info) then
                Components:RefreshMerchantAppearanceGuard(button)
                return
            end
            StaticPopup_Hide(DIALOG)
            StaticPopup_Show(DIALOG, info.hyperlink, nil, {
                bag = b, slot = s, link = info.hyperlink,
                count = info.stackCount, guid = GUID(b, s), visit = visit,
            })
        end)
        guards[button] = guard
    end
    if guard then guard:SetShown(active and true or false) end
end

local function Refresh()
    local bags = UI:GetModule("Bags")
    for _, button in ipairs(bags and bags.frame and bags.frame.activeButtons or {}) do
        Components:RefreshMerchantAppearanceGuard(button)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "TRANSMOG_COLLECTION_UPDATED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" then
        visit = visit + 1
        merchantOpen = true
    elseif event == "MERCHANT_CLOSED" then
        merchantOpen = false
        visit = visit + 1
        StaticPopup_Hide(DIALOG)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_REGEN_DISABLED" then
        StaticPopup_Hide(DIALOG)
    end
    if merchantOpen then
        Refresh()
    else
        for _, guard in pairs(guards) do guard:Hide() end
    end
end)
