local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles

local Module = UI:NewModule("Auras", "KamiUI_Auras")

local Layout = UI.Layout.Auras

-- Kami Facet: soft light facets in the top/bottom 25% of each bar,
-- with a flat center from 25-75%. Its alpha stays completely uniform:
-- only RGB brightness changes, so the bars remain full-height beside icons.
local BAR_FILL_TEXTURE = UI.Media.KamiFacet


local container
local weaponEnchantBars = {}
local weaponEnchantTimers = {}
local weaponEnchantCount = 0
local pendingEnchantLayout = false
local weaponAnchor
local weaponAnchorHeight
local weaponTicker
local RefreshWeaponEnchants

-- Forever can expose multiple independent effects on one weapon.
-- The native AuraContainer represents only one per slot.
local function IsReadable(value)
    return UI:CanAccessValue(value)
end

local function IsReadableNumber(value)
    return IsReadable(value) and type(value) == "number"
end

local function IsReadableTable(value)
    return IsReadable(value)
        and not (issecrettable and issecrettable(value))
        and type(value) == "table"
end

local function HasModernWeaponEnchants()
    return C_Item and C_Item.GetWeaponEnchantInfo
        and Enum and Enum.WeaponSlot
end

local function GetWeaponEnchantSources()
    local slots = Enum and Enum.WeaponSlot or {}
    return {
        { weapon = slots.MainHand, inventory = INVSLOT_MAINHAND or 16,
            name = "Main Hand" },
        { weapon = slots.OffHand, inventory = INVSLOT_OFFHAND or 17,
            name = "Off Hand" },
        { weapon = slots.Ranged, inventory = INVSLOT_RANGED or 18,
            name = "Ranged" },
    }
end

local function ReadWeaponEnchantList()
    local entries, seen = {}, {}
    if not HasModernWeaponEnchants() then return entries end
    local types = Enum.ItemEnchantType or {}
    local temporary, imbue = types.Temporary or 2, types.Imbue or 3

    local function Add(source, id, remaining, icon, charges, kind)
        if not IsReadableNumber(id) or id <= 0
            or not IsReadableNumber(remaining) or remaining <= 0 then return end
        local key = source.inventory .. ":" .. id
        if seen[key] then return end
        seen[key] = true
        entries[#entries + 1] = {
            key = key, id = id, inventorySlot = source.inventory,
            slotName = source.name, kind = kind,
            icon = IsReadableNumber(icon) and icon > 0 and icon or nil,
            charges = IsReadableNumber(charges) and charges or 0,
            remaining = remaining / 1000,
        }
    end

    for _, source in ipairs(GetWeaponEnchantSources()) do
        if source.weapon ~= nil then
            local list = UI:SafeCall(C_Item.GetWeaponEnchantInfo, source.weapon)
            if IsReadableTable(list) then
                for _, enchant in ipairs(list) do
                    if IsReadableTable(enchant)
                        and IsReadable(enchant.hasEnchant)
                        and enchant.hasEnchant == true
                        and IsReadableNumber(enchant.enchantType)
                        and (enchant.enchantType == temporary
                            or enchant.enchantType == imbue)
                    then
                        Add(source, enchant.enchantID, enchant.timeLeft,
                            enchant.enchantIconID, enchant.charges,
                            enchant.enchantType)
                    end
                end
            end
        end
        -- Some Forever builds expose the stone/oil via PaperDoll and
        -- the imbue via C_Item. Merge by equipped slot and enchant ID.
        if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
            local info = UI:SafeCall(
                C_PaperDollInfo.GetTemporaryEnchantmentInfo, source.inventory)
            if IsReadableTable(info) then
                Add(source, info.enchantID, info.remainingTimeMs, nil,
                    info.chargesRemaining, temporary)
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.inventorySlot ~= b.inventorySlot then
            return a.inventorySlot < b.inventorySlot
        end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.id < b.id
    end)
    return entries
end

local function FormatEnchantTime(seconds)
    if seconds >= 3600 then
        return string.format("%dh %dm", math.floor(seconds / 3600),
            math.floor(seconds % 3600 / 60))
    elseif seconds >= 60 then
        return string.format("%dm %ds", math.floor(seconds / 60),
            math.floor(seconds % 60))
    end
    return string.format("%ds", math.ceil(seconds))
end

local weaponEnchantNames = {}
-- Stable IDs from the Forever consumable spell data (also used by
-- ConsumableBar). Only used for names/icons when native metadata is absent.
local enchantItems = {
    [1643] = {12404, "Dense Sharpening Stone"},
    [1703] = {12643, "Dense Weightstone"},
    [2506] = {18262, "Elemental Sharpening Stone"},
    [2628] = {20749, "Brilliant Wizard Oil"},
    [2629] = {20748, "Brilliant Mana Oil"},
    [2627] = {20750, "Wizard Oil"},
    [2625] = {20747, "Lesser Mana Oil"},
}

local function GetGreenLines(tooltip)
    local lines = {}
    if not IsReadableTable(tooltip) or not IsReadableTable(tooltip.lines) then
        return lines
    end
    for _, line in ipairs(tooltip.lines) do
        if IsReadableTable(line) and IsReadable(line.leftText)
            and type(line.leftText) == "string"
            and IsReadableTable(line.leftColor)
        then
            local r, g, b = line.leftColor.r, line.leftColor.g, line.leftColor.b
            if IsReadableNumber(r) and IsReadableNumber(g)
                and IsReadableNumber(b) and r < 0.45 and g > 0.65 and b < 0.45
            then
                lines[#lines + 1] = line.leftText
            end
        end
    end
    return lines
end

local function GetEnchantName(entry, entries)
    if weaponEnchantNames[entry.id] then return weaponEnchantNames[entry.id] end
    if C_Item and C_Item.GetEnchantInfo then
        local info = UI:SafeCall(C_Item.GetEnchantInfo, entry.id)
        if IsReadableTable(info) and IsReadable(info.name)
            and type(info.name) == "string" and info.name ~= ""
        then
            weaponEnchantNames[entry.id] = info.name
            return info.name
        end
    end

    if not (InCombatLockdown and InCombatLockdown()) and C_TooltipInfo then
        -- Resolve the ID independently of the order of the live tooltip:
        -- compare the same item link with and without this enchant ID.
        local itemID = GetInventoryItemID and UI:SafeCall(
            GetInventoryItemID, "player", entry.inventorySlot)
        if IsReadableNumber(itemID) and C_TooltipInfo.GetHyperlink then
            local baseTooltip = UI:SafeCall(C_TooltipInfo.GetHyperlink,
                "item:" .. itemID .. ":0")
            local base = GetGreenLines(baseTooltip)
            local enchanted = GetGreenLines(UI:SafeCall(
                C_TooltipInfo.GetHyperlink, "item:" .. itemID .. ":" .. entry.id))
            local existing, difference = {}, {}
            for _, line in ipairs(base) do existing[line] = true end
            for _, line in ipairs(enchanted) do
                if not existing[line] then difference[#difference + 1] = line end
            end
            if IsReadableTable(baseTooltip) and IsReadableTable(baseTooltip.lines)
                and #baseTooltip.lines > 0 and #difference == 1 then
                weaponEnchantNames[entry.id] = difference[1]
                return difference[1]
            end
        end

        -- Match live tooltip lines only where the duration identifies
        -- exactly one effect. Never cache the first green line for every ID.
        if C_TooltipInfo.GetInventoryItem then
            local lines = GetGreenLines(UI:SafeCall(
                C_TooltipInfo.GetInventoryItem, "player", entry.inventorySlot))
            local matches = {}
            for _, line in ipairs(lines) do
                local name, amount, unit = line:match(
                    "^%s*(.-)%s*%((%d+)%s*(%a+)%s*%)%s*$")
                local multiplier = unit and ({min = 60, sec = 1, hr = 3600})[unit]
                if name and multiplier then
                    local seconds = tonumber(amount) * multiplier
                    local possible, count = nil, 0
                    for _, candidate in ipairs(entries) do
                        if candidate.inventorySlot == entry.inventorySlot
                            and math.abs(candidate.remaining - seconds) < multiplier + 1
                        then
                            possible, count = candidate, count + 1
                        end
                    end
                    if count == 1 and possible == entry then
                        matches[#matches + 1] = name
                    end
                end
            end
            if #matches == 1 then
                weaponEnchantNames[entry.id] = matches[1]
                return matches[1]
            end
        end
    end

    local item = enchantItems[entry.id]
    return item and item[2] or entry.slotName .. " Enchant #" .. entry.id
end

local function GetEnchantIcon(entry)
    if entry.icon then return entry.icon end
    local item = enchantItems[entry.id]
    if item and C_Item and C_Item.GetItemIconByID then
        local icon = UI:SafeCall(C_Item.GetItemIconByID, item[1])
        if IsReadableNumber(icon) and icon > 0 then return icon end
    end
    return 134400 -- question mark: do not imply the weapon is the enchant
end

local function CreateWeaponEnchantBar()
    local button = CreateFrame("Button", nil, UIParent)
    button:SetSize(Layout.WIDTH, Layout.HEIGHT)
    button:EnableMouse(true)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(Layout.ICON_SIZE, Layout.ICON_SIZE)
    icon:SetPoint("LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", icon, "TOPRIGHT")
    background:SetPoint("BOTTOMRIGHT")
    background:SetTexture(BAR_FILL_TEXTURE)
    background:SetVertexColor(
        Palette.auras.background[1],
        Palette.auras.background[2],
        Palette.auras.background[3],
        Styles.State.aurasBackgroundAlpha
    )

    local barContainer = CreateFrame("Frame", nil, button)
    barContainer:SetPoint("TOPLEFT", icon, "TOPRIGHT")
    barContainer:SetPoint("BOTTOMRIGHT")
    barContainer:SetAlpha(Styles.State.aurasBarAlpha)

    local bar = CreateFrame("StatusBar", nil, barContainer)
    bar:SetAllPoints()
    bar:SetStatusBarTexture(BAR_FILL_TEXTURE)
    local color = Palette.auras.weaponEnchant
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    button.bar = bar

    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(bar:GetFrameLevel() + 10)
    overlay:EnableMouse(false)

    local fontPath, _, fontFlags = GameFontNormalSmall:GetFont()
    local name = overlay:CreateFontString(nil, "OVERLAY")
    name:SetFont(fontPath, Styles.FontSize.Auras, fontFlags)
    name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    name:SetPoint("RIGHT", bar, "RIGHT", -55, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetTextColor(1, 1, 1)
    name:SetShadowColor(0, 0, 0, 1)
    name:SetShadowOffset(1, -1)
    button.nameText = name

    local timeText = overlay:CreateFontString(nil, "OVERLAY")
    timeText:SetFont(fontPath, Styles.FontSize.Auras, fontFlags)
    timeText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    timeText:SetTextColor(1, 1, 1)
    timeText:SetShadowColor(0, 0, 0, 1)
    timeText:SetShadowOffset(1, -1)
    button.timeText = timeText

    local countText = overlay:CreateFontString(nil, "OVERLAY")
    countText:SetFont(fontPath, Styles.FontSize.Auras, "OUTLINE")
    countText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
    countText:SetTextColor(1, 1, 1)
    button.countText = countText

    button:SetScript("OnEnter", function(self)
        if not self.inventorySlot then return end
        -- Anchoring the tooltip to a restricted aura layout can taint it.
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
        GameTooltip:SetInventoryItem("player", self.inventorySlot)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    button:Hide()
    return button
end

-- Attach the protected AuraContainer to a normal sizing frame before
-- combat. Updating the frame's height keeps the aura and weapon-imbue bars
-- connected without changing the protected container's anchors in combat.
local function EnsureWeaponAnchor()
    if weaponAnchor then return weaponAnchor end

    weaponAnchor = CreateFrame("Frame", "KamiUIWeaponEnchantAnchor", UIParent)
    -- A zero-height anchor makes the aura group disappear on Forever.
    -- Keep a 1px baseline and offset the AuraContainer by -1px.
    weaponAnchor:SetSize(Layout.WIDTH, 1)
    weaponAnchor:SetPoint(
        "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
        Layout.X, Layout.Y + UI:GetBottomInset()
    )
    weaponAnchorHeight = 1
    return weaponAnchor
end

local function SizeWeaponAnchor()
    if not weaponAnchor then return end

    local height = 1 + (weaponEnchantCount > 0
        and weaponEnchantCount * Layout.HEIGHT + Layout.GROUP_GAP
        or 0)
    if height == weaponAnchorHeight then return end

    -- Only the sizing frame changes in combat; AuraContainer follows the
    -- already-established anchor relationship.
    weaponAnchor:SetHeight(height)
    weaponAnchorHeight = height
end

local function PositionWeaponEnchantBars()
    if not weaponAnchor then return end

    SizeWeaponAnchor()
    for index, button in ipairs(weaponEnchantBars) do
        if index <= weaponEnchantCount and button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint(
                "BOTTOMRIGHT", weaponAnchor, "BOTTOMRIGHT",
                0, (index - 1) * Layout.HEIGHT
            )
        end
    end
end

local function UpdatePosition()
    if not weaponAnchor then return end

    -- A screen-inset change is deferred until after combat. Weapon-enchant
    -- height updates do not need this function and stay live during combat.
    if InCombatLockdown and InCombatLockdown() then
        pendingEnchantLayout = true
        return
    end

    pendingEnchantLayout = false
    weaponAnchor:ClearAllPoints()
    weaponAnchor:SetPoint(
        "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
        Layout.X, Layout.Y + UI:GetBottomInset()
    )
end

RefreshWeaponEnchants = function()
    if not container then return end
    local entries = ReadWeaponEnchantList()
    local now = GetTime()
    local seen = {}

    for index, entry in ipairs(entries) do
        local button = weaponEnchantBars[index]
        if not button then
            button = CreateWeaponEnchantBar()
            weaponEnchantBars[index] = button
        end

        local key = entry.key
        local expiration = now + entry.remaining
        local timer = weaponEnchantTimers[key]
        if not timer or expiration > timer.expiration + 1 then
            timer = { duration = entry.remaining }
            weaponEnchantTimers[key] = timer
        end
        timer.expiration = expiration
        seen[key] = true

        button.inventorySlot = entry.inventorySlot
        button.expiration = expiration
        button.duration = timer.duration
        button.icon:SetTexture(GetEnchantIcon(entry))
        button.nameText:SetText(GetEnchantName(entry, entries))
        button.timeText:SetText(FormatEnchantTime(entry.remaining))
        button.countText:SetText(entry.charges > 1
            and tostring(entry.charges) or "")
        button.bar:SetMinMaxValues(0, math.max(1, timer.duration))
        button.bar:SetValue(entry.remaining)
        button:Show()
    end

    for key in pairs(weaponEnchantTimers) do
        if not seen[key] then
            weaponEnchantTimers[key] = nil
        end
    end
    for index = #entries + 1, #weaponEnchantBars do
        local button = weaponEnchantBars[index]
        button.inventorySlot = nil
        button.expiration = nil
        button:Hide()
    end

    weaponEnchantCount = #entries
    PositionWeaponEnchantBars()

    -- One visual timer for all visible enchant bars, no permanent polling.
    -- Re-read the APIs only when an effect reaches its predicted expiry.
    if weaponEnchantCount == 0 then
        if weaponTicker then weaponTicker:Cancel(); weaponTicker = nil end
    elseif not weaponTicker then
        weaponTicker = C_Timer.NewTicker(0.25, function()
            local current, expired = GetTime(), false
            for index = 1, weaponEnchantCount do
                local button = weaponEnchantBars[index]
                local remaining = math.max(0, button.expiration - current)
                button.bar:SetValue(remaining)
                button.timeText:SetText(FormatEnchantTime(remaining))
                if remaining == 0 then expired = true end
            end
            if expired then RefreshWeaponEnchants() end
        end)
    end
end

local function HideBlizzardAuras()
    UI:KeepFrameHidden(BuffFrame)
    UI:KeepFrameHidden(DebuffFrame)
end

local function InitializeAuraButton(button, color, useDispelColor)
    button:SetSize(Layout.WIDTH, Layout.HEIGHT)
    button:EnableMouse(true)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(Layout.ICON_SIZE, Layout.ICON_SIZE)
    icon:SetPoint("LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Put the duration bar in its own alpha container. The AuraContainer's
    -- dispel-type binding recolors the status texture with SetVertexColor(),
    -- including an opaque alpha value, so applying alpha directly to the
    -- texture is not stable. Parent alpha survives those secure color updates.
    local barContainer = CreateFrame("Frame", nil, button)
    barContainer:SetSize(Layout.WIDTH - Layout.ICON_SIZE, Layout.HEIGHT)
    barContainer:SetPoint("LEFT", icon, "RIGHT", 0, 0)
    barContainer:SetAlpha(Styles.State.aurasBarAlpha)

    local bar = CreateFrame("StatusBar", nil, barContainer)
    bar:SetAllPoints()
    bar:SetStatusBarTexture(BAR_FILL_TEXTURE)
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)

    local statusTexture = bar:GetStatusBarTexture()

    -- Keep the dark row background outside the alpha container so only the
    -- colored duration fill gets the same transparency as normal buff bars.
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", barContainer, "TOPLEFT")
    background:SetPoint("BOTTOMRIGHT", barContainer, "BOTTOMRIGHT")
    background:SetTexture(BAR_FILL_TEXTURE)
    background:SetVertexColor(
        Palette.auras.background[1],
        Palette.auras.background[2],
        Palette.auras.background[3],
        Styles.State.aurasBackgroundAlpha
    )

    -- Keep text regions outside the duration StatusBar. Once a region is
    -- registered with the AuraContainer API it receives secret/forbidden
    -- aspects, so all visual children must exist before those bindings.
    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(bar:GetFrameLevel() + 10)
    overlay:EnableMouse(false)

    local nameText = overlay:CreateFontString(nil, "OVERLAY")
    nameText:SetPoint("LEFT", bar, "LEFT", 4, 0)
    nameText:SetPoint("RIGHT", bar, "RIGHT", -42, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    nameText:SetTextColor(1, 1, 1)
    nameText:SetShadowColor(0, 0, 0, 1)
    nameText:SetShadowOffset(1, -1)

    local timeText = overlay:CreateFontString(nil, "OVERLAY")
    timeText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    timeText:SetJustifyH("RIGHT")
    timeText:SetTextColor(1, 1, 1)
    timeText:SetShadowColor(0, 0, 0, 1)
    timeText:SetShadowOffset(1, -1)

    local stackText = overlay:CreateFontString(nil, "OVERLAY")
    stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
    stackText:SetJustifyH("RIGHT")
    stackText:SetTextColor(1, 1, 1)
    stackText:SetShadowColor(0, 0, 0, 1)
    stackText:SetShadowOffset(1, -1)

    local fontPath, _, fontFlags = GameFontNormalSmall:GetFont()
    nameText:SetFont(fontPath, Styles.FontSize.Auras, fontFlags)
    timeText:SetFont(fontPath, Styles.FontSize.Auras, fontFlags)
    stackText:SetFont(fontPath, Styles.FontSize.Auras, "OUTLINE")

    -- Bind only after the complete visual tree exists. Blizzard applies
    -- access restrictions to these objects as part of the binding calls.
    button:SetIcon(icon)
    button:SetDurationBar(bar, {
        direction = Enum.StatusBarTimerDirection.RemainingTime,
        interpolation = Enum.StatusBarInterpolation.Immediate,
    })

    if useDispelColor then
        -- Let Blizzard color the existing duration-bar texture from the aura's
        -- dispel type. This works with secret aura data in combat and gives us
        -- the standard Magic/Curse/Disease/Poison/Bleed/None colors.
        button:AddDispelTypeTexture(statusTexture, {
            showAlways = true,
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
        })
    end

    button:SetSpellName(nameText)
    button:SetDurationText(timeText)
    button:SetApplicationCount(stackText)
    button:SetCancelAuraButtons("RightButtonUp")
end

local function CreateAuraContainer()
    local auraContainer = CreateFrame(
        "AuraContainer",
        "KamiUIAuraContainer",
        UIParent,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )

    -- This relationship is established once, outside combat. The weapon
    -- anchor grows upward when imbues appear, moving all auras with it.
    auraContainer:SetPoint(
        "BOTTOMRIGHT", EnsureWeaponAnchor(), "TOPRIGHT", 0, -1
    )

    auraContainer:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
    auraContainer:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
    auraContainer:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection.Left,
        AnchorUtil.FlowDirection.Up
    )
    auraContainer:SetFlowLayoutMaximumLineSize(math.huge)

    -- On older clients without the multi-enchant API, retain Blizzard's
    -- native weapon rows. Modern Forever uses only our individual rows,
    -- so the same enchant is never represented by both renderers.
    if not HasModernWeaponEnchants() and auraContainer.AddItemEnchantment
        and auraContainer.SetItemEnchantmentLayout
    then
        local enchantLayout = {
            layoutIndex = 0,
            elementWidth = Layout.WIDTH,
            elementHeight = Layout.HEIGHT,
            groupSpacing = Layout.GROUP_GAP,
        }
        if CustomAuraContainerItemEnchantmentPlacement then
            enchantLayout.placement =
                CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups
        end
        auraContainer:SetItemEnchantmentLayout(enchantLayout)
        local slots = AuraContainerItemEnchantmentSlot or {
            MainHand = 0, OffHand = 1,
        }
        for _, name in ipairs({ "MainHand", "OffHand", "Ranged" }) do
            if slots[name] ~= nil then
                auraContainer:AddItemEnchantment(slots[name], {
                    initializeFrame = function(button)
                        InitializeAuraButton(button, Palette.auras.weaponEnchant, false)
                    end,
                    hidePermanent = true,
                })
            end
        end
    end

    auraContainer:AddAuraGroup("helpful", "HELPFUL", {
        maxFrameCount = 40,
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        sortDirection = AuraContainerSortDirection.Reverse,
        initializeFrame = function(button)
            InitializeAuraButton(button, Palette.auras.helpful, false)
        end,
        layout = {
            elementWidth = Layout.WIDTH,
            elementHeight = Layout.HEIGHT,
            layoutIndex = 1,
        },
    })

    auraContainer:AddAuraGroup("harmful", "HARMFUL", {
        maxFrameCount = 40,
        sortMethod = AuraContainerSortMethod.Expiration,
        sortDirection = AuraContainerSortDirection.Reverse,
        initializeFrame = function(button)
            InitializeAuraButton(button, Palette.auras.harmful, true)
        end,
        layout = {
            elementWidth = Layout.WIDTH,
            elementHeight = Layout.HEIGHT,
            groupSpacing = Layout.GROUP_GAP,
            layoutIndex = 2,
        },
    })

    -- Match the initialization order used by working 12.1 AuraContainer
    -- implementations: configure groups first, then enable and assign unit.
    auraContainer:SetEnabled(true)
    auraContainer:SetUnit("player")
    auraContainer:UpdateAllAuras()

    return auraContainer
end

function Module:Initialize()
    HideBlizzardAuras()
    container = CreateAuraContainer()
    RefreshWeaponEnchants()

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        HideBlizzardAuras()
        RefreshWeaponEnchants()
        UpdatePosition()
    end)

    UI:RegisterEvent("WEAPON_ENCHANT_CHANGED", RefreshWeaponEnchants)
    UI:RegisterEvent("WEAPON_SLOT_CHANGED", RefreshWeaponEnchants)
    UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
        for key in pairs(weaponEnchantTimers) do
            if key:match("^(%d+):") == tostring(slot) then
                weaponEnchantTimers[key] = nil
            end
        end
        RefreshWeaponEnchants()
    end)
    UI:RegisterEvent("UNIT_INVENTORY_CHANGED", function(_, unit)
        if unit == "player" then RefreshWeaponEnchants() end
    end)
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        RefreshWeaponEnchants()
        if pendingEnchantLayout then UpdatePosition() end
    end)

    UI:RegisterBottomInsetCallback(UpdatePosition)

    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_BuffFrame" then
            HideBlizzardAuras()
        end
    end)
end

Module:Initialize()
