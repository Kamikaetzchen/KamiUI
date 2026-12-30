local _, addon = ...
local UI = KamiUI
local Module = UI:NewModule("ConsumableBar", "KamiUI_ConsumableBar")
local Components = UI.Components
local BuffStatus = addon.BuffStatus
local BuffColors = UI.Palette.tooltipReaction
local Layout = UI.Layout.ConsumableBar
local Meter = UI.Layout.DamageMeter
local SIZE = Layout.BUTTON_SIZE
local SPACING = Layout.BUTTON_SPACING

-- This bar is for preparation, not the combat consumable loadout.
local excludedGroups = {
    potions = true, runes = true, recovery = true, explosives = true,
}

local function IsPreparationItem(item)
    if not item or excludedGroups[item.layer] then return false end
    for _, group in ipairs(item.groups or {}) do
        if excludedGroups[group] then return false end
    end
    return true
end

local function GetSortPriority(item)
    if item.layer == "weapon" then return 1 end
    if item.layer == "food" then return 2 end
    return 3
end

local function OpenEquipmentTarget()
    if InCombatLockdown() or not CharacterFrame or not ShowUIPanel then
        return
    end
    local targeting = UI:SafeCall(SpellIsTargeting)
    local itemTarget = UI:SafeCall(SpellCanTargetItem)
    if UI:CanAccessValue(targeting) and targeting == true
        and UI:CanAccessValue(itemTarget) and itemTarget == true then
        ShowUIPanel(CharacterFrame)
    end
end

local function IsNumber(value)
    return UI:CanAccessValue(value) and type(value) == "number"
end

local function GetEntries(level)
    local account = UI:GetModule("Account")
    local selected = account:GetActiveConsumableSelection()
    local auctions = UI:GetModule("Auctions")
    local catalogue = UI.Consumables
    local items = catalogue.items
    level = level or catalogue:GetPlayerLevel()
    local entries = {}
    for id, active in pairs(selected) do
        if active == true and IsPreparationItem(items[id])
            and catalogue:IsUsable(id, level) then
            local price = auctions and auctions.GetLatestPrice
                and auctions:GetLatestPrice(id)
            if not IsNumber(price) or price <= 0 then price = nil end
            entries[#entries + 1] = {
                id = id, price = price, name = items[id].name,
                priority = GetSortPriority(items[id]),
            }
        end
    end
    table.sort(entries, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        if a.price ~= b.price then
            if not a.price then return false end
            if not b.price then return true end
            return a.price < b.price
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return entries
end

local function UpdateCount(button)
    local count = UI:SafeCall(C_Item.GetItemCount,
        button.itemID, false, false, false, false)
    local known = IsNumber(count)
    button.Count:SetText(known and tostring(count) or "")
    button.icon:SetDesaturated(known and count == 0)
    button.icon:SetAlpha(known and count == 0 and 0.45 or 1)
end

local function UpdateCooldown(button)
    local start, duration = UI:SafeCall(
        C_Container.GetItemCooldown, button.itemID)
    if IsNumber(start) and IsNumber(duration)
        and start > 0 and duration > 0 then
        button.cooldown:SetCooldown(start, duration)
    else
        button.cooldown:Clear()
    end
end

local function CreateButton(parent)
    local button = Components:CreateItemSlot(parent, {
        template = "SecureActionButtonTemplate",
        size = SIZE, metallic = true, rarityGlow = false,
    })
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    -- Explicit no-op actions prevent modifiers from consuming an item.
    for _, modifier in ipairs({
        "alt-", "ctrl-", "shift-", "alt-ctrl-", "alt-shift-",
        "ctrl-shift-", "alt-ctrl-shift-",
    }) do
        button:SetAttribute(modifier .. "type1", "none")
    end

    local cooldown = CreateFrame("Cooldown", nil, button,
        "CooldownFrameTemplate")
    cooldown:SetAllPoints(button.icon)
    cooldown:EnableMouse(false)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    button.cooldown = cooldown
    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    overlay:EnableMouse(false)
    button.Count = overlay:CreateFontString(nil, "OVERLAY")
    button.Count:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    button.Count:SetPoint("BOTTOMRIGHT", -2, 2)

    button:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:HookScript("PostClick", function(self, mouseButton, down)
        if down or mouseButton ~= "LeftButton" or not self.itemID then
            return
        end
        if IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() then
            local _, link = C_Item.GetItemInfo(self.itemID)
            if UI:CanAccessValue(link) and link and HandleModifiedItemClick then
                HandleModifiedItemClick(link)
            end
        else
            local item = UI.Consumables.items[self.itemID]
            if item and item.layer == "weapon" then
                -- The secure action has already activated item targeting.
                -- Leave the actual enchant and confirmation to Blizzard.
                OpenEquipmentTarget()
            end
        end
    end)
    return button
end

function Module:RefreshCounts()
    for _, button in ipairs(self.buttons) do
        if button.itemID then UpdateCount(button) end
    end
end

function Module:RefreshCooldowns()
    for _, button in ipairs(self.buttons) do
        if button.itemID then UpdateCooldown(button) end
    end
end

-- Only tint the existing metallic texture. No protected action attributes,
-- visibility or geometry changes are needed for live status in combat.
local function SetBuffStatus(button, active)
    if button.buffActive == active then return end
    button.buffActive = active
    Components:SetItemSlotFrameColor(button,
        active and BuffColors.friendly or BuffColors.hostile)
end

function Module:RefreshAuraStatus()
    local active, food
    for _, button in ipairs(self.buttons) do
        local item = UI.Consumables.items[button.itemID]
        if item and item.layer ~= "weapon" then
            if not active then active, food = BuffStatus:ReadAuras() end
            SetBuffStatus(button,
                BuffStatus:IsAuraActive(button.itemID, item, active, food))
        end
    end
end

function Module:RefreshWeaponStatus()
    local active
    for _, button in ipairs(self.buttons) do
        local item = UI.Consumables.items[button.itemID]
        if item and item.layer == "weapon" then
            if not active then active = BuffStatus:ReadWeaponEnchants() end
            SetBuffStatus(button,
                BuffStatus:IsWeaponActive(button.itemID, active))
        end
    end

    -- Enchant expiry does not reliably emit UNIT_AURA. A lightweight
    -- one-second timer reads only weapon status while such a slot exists.
    if active and not self.weaponStatusTicker then
        self.weaponStatusTicker = C_Timer.NewTicker(1, function()
            self:RefreshWeaponStatus()
        end)
    elseif not active and self.weaponStatusTicker then
        self.weaponStatusTicker:Cancel()
        self.weaponStatusTicker = nil
    end
end

function Module:Refresh(level)
    UI:RunOutOfCombat("ConsumableBar.Refresh", function()
        local entries = GetEntries(level)
        local count = #entries
        -- Scale the whole row so icons, frames and text stay proportional.
        -- Its unscaled parent retains the fixed HUD anchor. Compensate for
        -- scale in the slot offsets to preserve the one-unit visible gap.
        local scale = count > 0 and math.min(1,
            (Meter.WIDTH - (count - 1) * SPACING) / (count * SIZE)) or 1
        local step = SIZE + SPACING / scale
        self.row:SetScale(scale)
        self.row:SetSize(count > 0 and (count - 1) * step + SIZE or SIZE,
            SIZE)
        for index, entry in ipairs(entries) do
            local button = self.buttons[index]
            if not button then
                button = CreateButton(self.row)
                self.buttons[index] = button
            end
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", self.row, "BOTTOMLEFT",
                (index - 1) * step, 0)
            if button.itemID ~= entry.id then
                if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
                button.itemID = entry.id
                button:SetAttribute("type1", "item")
                button:SetAttribute("item1", "item:" .. entry.id)
            end
            button.icon:SetTexture(C_Item.GetItemIconByID(entry.id) or 134400)
            button:Show()
        end
        for index = #entries + 1, #self.buttons do
            local button = self.buttons[index]
            if button.itemID then
                button.itemID = nil
                button:SetAttribute("type1", nil)
                button:SetAttribute("item1", nil)
                button.cooldown:Clear()
                button:Hide()
            end
        end
        self.frame:SetShown(#entries > 0)
        self:RefreshCounts()
        self:RefreshCooldowns()
        self:RefreshAuraStatus()
        self:RefreshWeaponStatus()
    end)
end

function Module:Position()
    UI:RunOutOfCombat("ConsumableBar.Position", function()
        -- Anchor to the expanded meter geometry, never to its live frame.
        self.frame:ClearAllPoints()
        self.frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMRIGHT",
            -Meter.WIDTH, UI:GetBottomInset() + Meter.HEIGHT + Layout.GAP)
    end)
end

function Module:Initialize()
    self.buttons = {}
    self.frame = CreateFrame("Frame", "KamiUIConsumableBar", UIParent)
    self.frame:SetSize(Meter.WIDTH, SIZE)
    self.row = CreateFrame("Frame", nil, self.frame)
    self.row:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, 0)
    self.frame:Hide()
    self:Position()
    UI:RegisterBottomInsetCallback(function() self:Position() end)

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        if InCombatLockdown() then
            self:RefreshAuraStatus()
            self:RefreshWeaponStatus()
        end
        self:Refresh()
    end)
    -- Re-read any data that was inaccessible under combat restrictions.
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        self:RefreshAuraStatus()
        self:RefreshWeaponStatus()
    end)
    UI:RegisterEvent("AUCTION_HOUSE_CLOSED", function() self:Refresh() end)
    UI:RegisterEvent("PLAYER_LEVEL_UP", function(_, level)
        self:Refresh(IsNumber(level) and level or nil)
    end)
    UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, id)
        if IsNumber(id) and IsPreparationItem(UI.Consumables.items[id])
            and UI:GetModule("Account"):GetActiveConsumableSelection()[id]
        then self:Refresh() end
    end)
    UI:RegisterEvent("UNIT_AURA", function(_, unit)
        if unit == "player" then self:RefreshAuraStatus() end
    end)
    UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function()
        self:RefreshWeaponStatus()
    end)
    UI:RegisterEvent("UNIT_INVENTORY_CHANGED", function(_, unit)
        if unit == "player" then self:RefreshWeaponStatus() end
    end)
    UI:RegisterEvent("BAG_UPDATE_DELAYED", function()
        self:RefreshCounts()
        self:RefreshWeaponStatus()
    end)
    UI:RegisterEvent("BAG_UPDATE_COOLDOWN", function() self:RefreshCooldowns() end)
    UI:RegisterEvent("SPELL_UPDATE_COOLDOWN", function() self:RefreshCooldowns() end)
    self:Refresh()
end

Module:Initialize()
