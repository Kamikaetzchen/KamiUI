local _, addon = ...
local UI = KamiUI
local Status = {}
addon.BuffStatus = Status

-- Forever item use spells which apply the persistent aura directly.
-- Source: https://www.wowhead.com/forever/item=<itemID> (Use -> spell).
-- Explicit IDs also work with a cold item cache or no items in the bags.
local auraByItem = {
    [13452] = 17538, -- Elixir of the Mongoose
    [9187] = 11334, -- Greater Agility
    [250328] = 1250918, -- Elixir of Cunning
    [250350] = 1250985, -- Elixir of Ferocity
    [12451] = 16323, -- Juju Power
    [9206] = 11405, -- Greater Strength
    [250351] = 1250986, -- Elixir of the Grizzly
    [13453] = 17537, -- Elixir of Brute Force
    [12460] = 16329, -- Juju Might
    [12820] = 17038, -- Winterfall Firewater
    [246948] = 17038, -- Winterfall Firewater
    [9179] = 11396, -- Greater Intellect
    [13447] = 17535, -- Elixir of the Sages
    [13445] = 11348, -- Greater Armor
    [13454] = 17539, -- Greater Arcane Elixir
    [250341] = 1250948, -- Greater Mageblood Elixir
    [13512] = 17628, -- Supreme Power
    [13510] = 17626, -- Flask of the Titans
    [13511] = 17627, -- Distilled Wisdom
    [8412] = 10669, -- Strike of the Scorpok
    [8410] = 10667, -- Rage of Ages
    [250337] = 1250940, -- Elixir of the Owl
    [250338] = 1250941, -- Elixir of Sages
    [250348] = 1250981, -- Elixir of the Whale
    [250347] = 1250979, -- Elixir of Greater Spirit
    [250335] = 1250931, -- Elixir of Greater Fortitude
    [250329] = 1250920, -- Elixir of the Phalanx
    [3826] = 3223, -- Troll's Blood Elixir
    [250336] = 1250932, -- Elixir of Wicked Regeneration
    [250333] = 1250926, -- Greater Cleric's Elixir
    [250343] = 1250972, -- Elixir of Nature Power
    [21546] = 1310077, -- Holy Power
    [9264] = 11474, -- Shadow Power
    [17708] = 21920, -- Frost Power
    [6373] = 7844, -- Fire Power
    [13513] = 17629, -- Chromatic Resistance
    [13506] = 17624, -- Petrification
    [274273] = 1293740, -- Flask of Natural Accuracy
    [274274] = 1293741, -- Flask of Natural Aggression
    [274275] = 1293742, -- Flask of Natural Precision
    [274276] = 1293743, -- Flask of Natural Accuracy
    [8411] = 10668, -- Spirit of Boar
    [8423] = 10692, -- Infallible Mind
    [8424] = 10693, -- Spiritual Domination
    [21151] = 25804, -- Rumsey Rum Black Label
    [12217] = 15852, -- Dragonbreath Chili
    [9224] = 11406, -- Potion of Demon Slaying
    [9088] = 11371, -- Gift of Arthas
    [247755] = 1245249, -- Elixir of Minor Force
    [5206] = 5665, -- Fury of the Bogling
    [12457] = 16325, -- Juju Chill
    [12455] = 16326, -- Juju Ember
    [12459] = 16321, -- Juju Escape
    [12450] = 16322, -- Juju Flurry
}

-- Same complete effect, separate spell IDs (not just similar stats).
local equivalentAura = {
    [1250941] = 1250981, -- Elixir of Sages / Elixir of the Whale
    [1250981] = 1250941,
    [1248688] = 1294007, -- Westfall Stew / Sweetpaw Jam
    [1294007] = 1248688,
}

-- Food/drink use spells trigger shared Well Fed auras with a dynamic
-- magnitude. Never match the eating spell, the name or the ID alone.
-- The catalogue contains the expected amount; these IDs identify the stat.
local foodAuras = {
    agi = 1248420, str = 1248422, sta = 1248406, int = 1248421,
    spi = 1249926, ap = 1249519, spell = 1249520, heal = 1249927,
    crit = 1249523, armor = 1319310,
}
local foodTooltipPatterns = {
    [1248420] = "^Your Agility is increased by (%d+)%.$",
    [1248422] = "^Your Strength is increased by (%d+)%.$",
    [1248406] = "^Your Stamina is increased by (%d+)%.$",
    [1248421] = "^Your Intellect is increased by (%d+)%.$",
    [1249926] = "^Your Spirit is increased by (%d+)%.$",
    [1249519] = "^Your Attack Power is increased by (%d+)%.$",
    [1249520] = "^Your Spell Damage is increased by (%d+)%.$",
    [1249927] = "^Your Healing Power is increased by (%d+)%.$",
    [1249523] = "^Your Critical Strike chance is increased by (%d+)%%%.$",
    [1319310] = "^Your Armor is increased by (%d+)%.$",
}

-- SpellItemEnchantment IDs, not the item IDs or item use spell IDs.
-- Forever spell IDs: 16138, 16622, 22756, 25122, 25123, 25121, 25120.
local enchantByItem = {
    [12404] = 1643, -- Dense Sharpening Stone
    [12643] = 1703, -- Dense Weightstone
    [18262] = 2506, -- Elemental Sharpening Stone
    [20749] = 2628, -- Brilliant Wizard Oil
    [20748] = 2629, -- Brilliant Mana Oil
    [20750] = 2627, -- Wizard Oil
    [20747] = 2625, -- Lesser Mana Oil
}

local function Readable(value, valueType)
    return UI:CanAccessValue(value) and type(value) == valueType
end

local function ReadableTable(value)
    return Readable(value, "table")
        and not (issecrettable and issecrettable(value))
end

local function ReadFoodAmount(aura, index, pattern)
    if ReadableTable(aura.points) and Readable(aura.points[1], "number") then
        return aura.points[1]
    end
    -- Some client builds omit points from AuraData. Read only the
    -- specific stat line of the actual aura tooltip, not the base spell.
    local tooltip = C_TooltipInfo and UI:SafeCall(
        C_TooltipInfo.GetUnitBuff, "player", index, "HELPFUL")
    if ReadableTable(tooltip) and ReadableTable(tooltip.lines) then
        for _, line in ipairs(tooltip.lines) do
            if ReadableTable(line) and Readable(line.leftText, "string") then
                local amount = line.leftText:match(pattern)
                if amount then return tonumber(amount) end
            end
        end
    end
end

function Status:ReadAuras()
    local active, food = {}, {}
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then
        return active, food
    end
    local index = 1
    while true do
        local aura = UI:SafeCall(C_UnitAuras.GetAuraDataByIndex,
            "player", index, "HELPFUL")
        if not ReadableTable(aura) then break end
        local id = aura.spellId
        if Readable(id, "number") then
            active[id] = true
            local pattern = foodTooltipPatterns[id]
            if pattern then
                local amount = ReadFoodAmount(aura, index, pattern)
                if amount then
                    food[id] = food[id] or {}
                    food[id][amount] = true
                end
            end
        end
        index = index + 1
    end
    return active, food
end

function Status:IsAuraActive(itemID, item, active, food)
    local id = item.auraID or auraByItem[itemID]
    if id then
        return active[id] == true or active[equivalentAura[id]] == true
    end
    if item.layer == "food" then
        -- Dynamic Well Fed requires the actual amount; static composite
        -- foods are matched by their distinct persistent aura above.
        local stat, amount = next(item.stats or {})
        if not stat or next(item.stats, stat) then return false end
        local id = item.foodAuraID or foodAuras[stat]
        return id and food[id] and food[id][amount] == true or false
    end
    return false
end

local function AddEnchant(active, hasEnchant, remaining, id)
    if Readable(hasEnchant, "boolean") and hasEnchant
        and Readable(remaining, "number") and remaining > 0
        and Readable(id, "number") then
        active[id] = true
    end
end

function Status:ReadWeaponEnchants()
    local active = {}
    -- Modern Forever also exposes permanent enchants and Shaman imbues.
    -- Only temporary enchants on currently equipped weapons count here.
    local slots = Enum and Enum.WeaponSlot
    if slots and C_Item and C_Item.GetWeaponEnchantInfo then
        local temporary = Enum.ItemEnchantType
            and Enum.ItemEnchantType.Temporary or 2
        for _, key in ipairs({ "MainHand", "OffHand", "Ranged" }) do
            local slot = slots[key]
            if slot ~= nil then
                local list = UI:SafeCall(C_Item.GetWeaponEnchantInfo, slot)
                if ReadableTable(list) then
                    for _, enchant in ipairs(list) do
                        if ReadableTable(enchant)
                            and Readable(enchant.enchantType, "number")
                            and enchant.enchantType == temporary then
                            AddEnchant(active, enchant.hasEnchant,
                                enchant.timeLeft, enchant.enchantID)
                        end
                    end
                end
            end
        end
    end
    -- The native aura container reads temporary enchants through
    -- PaperDollInfo in Forever. Include these even when the weapon list
    -- only exposes other enchant types.
    if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        for _, slot in ipairs({ INVSLOT_MAINHAND or 16,
            INVSLOT_OFFHAND or 17, INVSLOT_RANGED or 18 }) do
            local info = UI:SafeCall(
                C_PaperDollInfo.GetTemporaryEnchantmentInfo, slot)
            if ReadableTable(info) then
                AddEnchant(active, true, info.remainingTimeMs, info.enchantID)
            end
        end
    else
        -- Legacy main/off-hand temporary enchant API.
        local mh, mhTime, _, mhID, oh, ohTime, _, ohID =
            UI:SafeCall(GetWeaponEnchantInfo)
        AddEnchant(active, mh, mhTime, mhID)
        AddEnchant(active, oh, ohTime, ohID)
    end
    return active
end

function Status:IsWeaponActive(itemID, active)
    local item = UI.Consumables.items[itemID]
    local id = item and item.enchantID or enchantByItem[itemID]
    return id ~= nil and active[id] == true
end

-- Keep this data independently testable against the preparation catalogue.
function Status:HasMapping(itemID, item)
    if item.layer == "weapon" then
        return (item.enchantID or enchantByItem[itemID]) ~= nil
    end
    if item.auraID then return true end
    if item.layer == "food" then
        local stat = next(item.stats or {})
        return stat ~= nil and (item.foodAuraID or foodAuras[stat]) ~= nil
            and next(item.stats, stat) == nil
    end
    return auraByItem[itemID] ~= nil
end
