local UI = KamiUI
local Module = UI:GetModule("ItemRating")

local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 },
    INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 },
    INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 },
    INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_HOLDABLE = { 17 },
    INVTYPE_SHIELD = { 17 },
    INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
    INVTYPE_TABARD = { 19 },
}

local SLOT_LABELS = {
    [11] = "Ring 1",
    [12] = "Ring 2",
    [13] = "Trinket 1",
    [14] = "Trinket 2",
}

local function Number(value)
    if value == nil or not UI:CanAccessValue(value)
        or type(value) ~= "number" then
        return nil
    end
    return value
end

-- WoW Forever rings can have "Equip: +2 Weapon Damage", separate
-- from a weapon's intrinsic DPS. First honor native stat keys; only
-- fall back to the ORIGINAL item tooltip (never our augmented tooltip).
local function GetFlatWeaponDamage(link, stats)
    local native = Number(stats.ITEM_MOD_WEAPON_DAMAGE_SHORT)
    if native then
        return native
    end


    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then
        return nil
    end

    local data = UI:SafeCall(C_TooltipInfo.GetHyperlink, link)
    if not data or not UI:CanAccessValue(data)
        or not data.lines or not UI:CanAccessValue(data.lines) then
        return nil
    end

    for _, line in ipairs(data.lines) do
        if line and UI:CanAccessValue(line) then
            local raw = line.leftText
            if raw and UI:CanAccessValue(raw)
                and type(raw) == "string" then
                local text = raw:gsub("|c%x%x%x%x%x%x%x%x", "")
                    :gsub("|r", ""):lower()
                local amount = text:match(
                    "^equip:%s*%+(%d+%.?%d*)%s+weapon%s+damage"
                ) or text:match(
                    "^equip:%s*increases%s+weapon%s+damage%s+by%s+(%d+%.?%d*)"
                ) or text:match(
                    "^anlegen:%s*%+(%d+%.?%d*)%s+waffenschaden"
                ) or text:match(
                    "^anlegen:%s*erh[oö]ht%s+den%s+waffenschaden%s+um%s+(%d+%.?%d*)"
                )
                if amount then
                    return tonumber(amount)
                end
            end
        end
    end

    return nil
end

-- Weapon speed is an intrinsic item property, not a combat stat.
-- Read the original tooltip, never the equipped player's swing timer.
local function ReadMainHandWeaponStats(link, stats, equipLoc, allowOffhand,
    allowRanged)
    if equipLoc ~= "INVTYPE_WEAPON" and equipLoc ~= "INVTYPE_2HWEAPON"
        and equipLoc ~= "INVTYPE_WEAPONMAINHAND"
        and not (allowOffhand and equipLoc == "INVTYPE_WEAPONOFFHAND")
        and not (allowRanged and (equipLoc == "INVTYPE_RANGED"
            or equipLoc == "INVTYPE_RANGEDRIGHT")) then
        return
    end
    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return end
    local data = UI:SafeCall(C_TooltipInfo.GetHyperlink, link)
    if not UI:CanAccessValue(data) or type(data) ~= "table"
        or not UI:CanAccessValue(data.lines)
        or type(data.lines) ~= "table" then return end

    for _, line in ipairs(data.lines) do
        if UI:CanAccessValue(line) and type(line) == "table" then
            for _, key in ipairs({ "leftText", "rightText" }) do
                local raw = line[key]
                if UI:CanAccessValue(raw) and type(raw) == "string" then
                    local text = raw:gsub("|c%x%x%x%x%x%x%x%x", "")
                        :gsub("|r", ""):lower()
                    local speed = text:match("^speed%s+([%d.,]+)$")
                        or text:match("^tempo%s+([%d.,]+)$")
                    local dps = text:match("([%d.,]+)%s+damage per second")
                        or text:match("([%d.,]+)%s+schaden pro sekunde")
                    if speed then
                        stats.KAMI_MAIN_HAND_SPEED =
                            tonumber((speed:gsub(",", ".")))
                    end
                    if dps and not Number(stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT) then
                        stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT =
                            tonumber((dps:gsub(",", ".")))
                    end
                end
            end
        end
    end
end

-- Only fill missing native fields from the original tooltip.
-- HP5 is per five seconds; Spirit is scored separately.
local function ReadWarriorDefensiveStats(link, stats, equipLoc)
    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return end
    local data = UI:SafeCall(C_TooltipInfo.GetHyperlink, link)
    if not UI:CanAccessValue(data) or type(data) ~= "table"
        or not UI:CanAccessValue(data.lines)
        or type(data.lines) ~= "table" then return end

    local hasArmor = Number(stats.RESISTANCE0_NAME) ~= nil
    local hasBlock = Number(stats.ITEM_MOD_BLOCK_VALUE_SHORT) ~= nil
    local hasRegen = Number(stats.ITEM_MOD_HEALTH_REGEN_SHORT) ~= nil
    local regen = 0

    for _, line in ipairs(data.lines) do
        if UI:CanAccessValue(line) and type(line) == "table" then
            local raw = line.leftText
            if UI:CanAccessValue(raw) and type(raw) == "string" then
                local value = raw:gsub("|c%x%x%x%x%x%x%x%x", "")
                    :gsub("|r", ""):lower()
                if not hasArmor then
                    local armor = value:match("^(%d+)%s+armor$")
                        or value:match("^(%d+)%s+rüstung$")
                    if armor then
                        stats.RESISTANCE0_NAME = tonumber(armor)
                    end
                end
                if not hasBlock and equipLoc == "INVTYPE_SHIELD" then
                    local block = value:match("^(%d+)%s+block$")
                        or value:match("^(%d+)%s+blockwert$")
                    if block then
                        stats.ITEM_MOD_BLOCK_VALUE_SHORT = tonumber(block)
                    end
                end
                if not hasRegen then
                    local hp5 = value:match(
                        "restores%s+(%d+)%s+health%s+per%s+5%s+sec"
                    ) or value:match(
                        "restores%s+(%d+)%s+health%s+every%s+5%s+sec"
                    ) or value:match(
                        "(%d+)%s+health%s+per%s+5%s+sec"
                    ) or value:match(
                        "(%d+)%s+gesundheit%s+alle%s+5%s+sek"
                    ) or value:match(
                        "alle%s+5%s+sek[^%d]*(%d+)%s+gesundheit"
                    )
                    if hp5 then regen = regen + tonumber(hp5) end
                end
            end
        end
    end
    if not hasRegen and regen > 0 then
        stats.ITEM_MOD_HEALTH_REGEN_SHORT = regen
    end
end

local function IsMeleeWeapon(equipLoc)
    return equipLoc == "INVTYPE_WEAPON"
        or equipLoc == "INVTYPE_WEAPONMAINHAND"
        or equipLoc == "INVTYPE_WEAPONOFFHAND"
        or equipLoc == "INVTYPE_2HWEAPON"
end

local function IsRangedWeapon(equipLoc)
    return equipLoc == "INVTYPE_RANGED"
        or equipLoc == "INVTYPE_RANGEDRIGHT"
end

-- Original-tooltip fallback for passive, explicitly scoped bonuses.
-- Do not infer ranged stats from a generic attack power or rating line.
local HUNTER_BONUSES = {
    { key = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
        labels = { "ranged attack power", "fernkampfangriffskraft" } },
    { key = "ITEM_MOD_HIT_RANGED_SHORT", divisor = 10,
        labels = { "ranged hit", "ranged hit rating",
            "fernkampftrefferwertung" } },
    { key = "ITEM_MOD_HIT_MELEE_SHORT", divisor = 10,
        labels = { "melee hit", "melee hit rating",
            "nahkampftrefferwertung" } },
    { key = "ITEM_MOD_CRIT_RANGED_SHORT", divisor = 14,
        labels = { "ranged crit", "ranged crit rating",
            "ranged critical strike", "ranged critical strike rating",
            "kritische fernkampftrefferwertung" } },
    { key = "ITEM_MOD_CRIT_MELEE_SHORT", divisor = 14,
        labels = { "melee crit", "melee crit rating",
            "melee critical strike", "melee critical strike rating",
            "kritische nahkampftrefferwertung" } },
}

-- Unified and scoped keys may alias a native item bonus.
-- Equal unresolved bonuses are counted once at the stronger weight.
local HUNTER_SCOPED = {
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "ITEM_MOD_ATTACK_POWER_SHORT",
    ITEM_MOD_HIT_RANGED_SHORT = "ITEM_MOD_HIT_RATING_SHORT",
    ITEM_MOD_HIT_MELEE_SHORT = "ITEM_MOD_HIT_RATING_SHORT",
    ITEM_MOD_CRIT_RANGED_SHORT = "ITEM_MOD_CRIT_RATING_SHORT",
    ITEM_MOD_CRIT_MELEE_SHORT = "ITEM_MOD_CRIT_RATING_SHORT",
}

local function ReadHunterStats(link, stats, equipLoc)

    ReadMainHandWeaponStats(link, stats, equipLoc, true, true)
    if not C_TooltipInfo or not C_TooltipInfo.GetHyperlink then return end
    local data = UI:SafeCall(C_TooltipInfo.GetHyperlink, link)
    if not UI:CanAccessValue(data) or type(data) ~= "table"
        or not UI:CanAccessValue(data.lines)
        or type(data.lines) ~= "table" then return end

    local found = {}
    local genericShown = {}
    for _, line in ipairs(data.lines) do
        if UI:CanAccessValue(line) and type(line) == "table" then
            local raw = line.leftText
            if UI:CanAccessValue(raw) and type(raw) == "string" then
                local value = raw:gsub("|c%x%x%x%x%x%x%x%x", "")
                    :gsub("|r", ""):lower()
                local body = value:match("^equip:%s*(.+)$")
                    or value:match("^anlegen:%s*(.+)$")
                    or value:match("^(%+.+)$")
                if body then
                    body = body:gsub("%.$", "")
                    local function Matches(label)
                        return body:match("^%+[%d.,]+%s+" .. label .. "$")
                            or body:match("^increases%s+" .. label
                                .. "%s+by%s+[%d.,]+$")
                    end
                    if Matches("attack power")
                        or Matches("angriffskraft") then
                        genericShown.ITEM_MOD_ATTACK_POWER_SHORT = true
                    end
                    if Matches("hit rating") or Matches("hit")
                        or Matches("trefferwertung") then
                        genericShown.ITEM_MOD_HIT_RATING_SHORT = true
                    end
                    if Matches("crit rating")
                        or Matches("critical strike rating")
                        or Matches("kritische trefferwertung") then
                        genericShown.ITEM_MOD_CRIT_RATING_SHORT = true
                    end
                    for _, bonus in ipairs(HUNTER_BONUSES) do
                        local amount
                        for _, label in ipairs(bonus.labels) do
                            amount = body:match("^%+([%d.,]+)%s+" .. label .. "$")
                                or body:match("^increases%s+" .. label
                                    .. "%s+by%s+([%d.,]+)$")
                            if amount then break end
                        end
                        local percent
                        if bonus.key == "ITEM_MOD_CRIT_RANGED_SHORT" then
                            percent = body:match("^improves your chance to get "
                                .. "a critical strike with missile weapons by "
                                .. "([%d.,]+)%%$")
                                or body:match("^%+([%d.,]+)%%%s+critical strike "
                                    .. "with missile weapons$")
                        elseif bonus.key == "ITEM_MOD_HIT_RANGED_SHORT" then
                            percent = body:match("^improves your chance to hit "
                                .. "with missile weapons by ([%d.,]+)%%$")
                        end
                        if bonus.divisor and not amount and not percent then
                            for _, label in ipairs(bonus.labels) do
                                percent = body:match("^%+([%d.,]+)%%%s+"
                                    .. label .. "$")
                                    or body:match("^increases%s+" .. label
                                        .. "%s+by%s+([%d.,]+)%%$")
                                if percent then break end
                            end
                        end
                        local n = tonumber(((amount or percent or "")
                            :gsub(",", ".")))
                        if n then
                            if percent then n = n * bonus.divisor end
                            found[bonus.key] = (found[bonus.key] or 0) + n
                        end
                    end
                end
            end
        end
    end
    for key, amount in pairs(found) do
        if not Number(stats[key]) then stats[key] = amount end
        local generic = HUNTER_SCOPED[key]
        -- An explicit scoped tooltip can disambiguate a generic API
        -- alias. Do not remove a separately displayed general bonus.
        if not genericShown[generic]
            and Number(stats[generic]) == amount
            and Number(stats[key]) == amount then
            stats[generic] = nil
        end
    end
end

local function IsCompatibleWeapon(profile, equipLoc, slot)
    local setup = profile.weaponSetup
    if not setup then return true end
    if setup == "shield" then
        return equipLoc ~= "INVTYPE_2HWEAPON"
            and equipLoc ~= "INVTYPE_WEAPONOFFHAND"
            and equipLoc ~= "INVTYPE_HOLDABLE"
            and not (slot == 17 and IsMeleeWeapon(equipLoc))
    elseif setup == "twoHand" then
        return (not IsMeleeWeapon(equipLoc)
            or equipLoc == "INVTYPE_2HWEAPON")
            and equipLoc ~= "INVTYPE_SHIELD"
            and equipLoc ~= "INVTYPE_HOLDABLE"
    elseif setup == "dualWield" then
        return equipLoc ~= "INVTYPE_2HWEAPON"
            and equipLoc ~= "INVTYPE_SHIELD"
            and equipLoc ~= "INVTYPE_HOLDABLE"
    end
    return true
end

local function GetEquipLoc(itemLink)
    if not C_Item or not C_Item.GetItemInfoInstant then
        return nil
    end

    local _, _, _, equipLoc =
        UI:SafeCall(C_Item.GetItemInfoInstant, itemLink)

    if not equipLoc or not UI:CanAccessValue(equipLoc)
        or type(equipLoc) ~= "string" then
        return nil
    end

    return equipLoc
end

function Module:RateItem(itemLink, profile, itemCache, slot)
    if not itemLink or not UI:CanAccessValue(itemLink)
        or type(itemLink) ~= "string"
        or not C_Item or not C_Item.GetItemStats then
        return nil
    end

    profile = profile or self:GetActiveProfile()
    if not profile then return nil end

    -- One tooltip displays several profiles. Read and parse the item's
    -- stats only once, including when comparing worn equipment.
    local item = itemCache and itemCache[itemLink]
    if item == false then return nil end
    if not item then
        local equipLoc = GetEquipLoc(itemLink)
        if not equipLoc or not EQUIP_SLOTS[equipLoc] then
            if itemCache then itemCache[itemLink] = false end
            return nil
        end
        local stats = UI:SafeCall(C_Item.GetItemStats, itemLink)
        if not stats or not UI:CanAccessValue(stats)
            or type(stats) ~= "table" then
            return nil
        end

        -- Preserve the flat Weapon Damage fallback when the item API
        -- does not expose the stat directly.
        local flatDamage = GetFlatWeaponDamage(itemLink, stats)
        if flatDamage then
            stats.ITEM_MOD_WEAPON_DAMAGE_SHORT = flatDamage
        end

        -- Keep existing Druid and Shaman scoring behavior unchanged.
        if profile.classFile == "SHAMAN" then
            ReadMainHandWeaponStats(itemLink, stats, equipLoc)
        elseif profile.classFile == "WARRIOR" then
            ReadMainHandWeaponStats(itemLink, stats, equipLoc, true)
            ReadWarriorDefensiveStats(itemLink, stats, equipLoc)
        elseif profile.classFile == "HUNTER" then
            ReadHunterStats(itemLink, stats, equipLoc)
        end
        item = { equipLoc = equipLoc, stats = stats }
        if itemCache then itemCache[itemLink] = item end
    end
    local equipLoc, stats = item.equipLoc, item.stats
    if not IsCompatibleWeapon(profile, equipLoc, slot) then return nil end
    local warrior = profile.classFile == "WARRIOR"
    local hunter = profile.classFile == "HUNTER"
    local offhand = equipLoc == "INVTYPE_WEAPONOFFHAND" or slot == 17

    local score = 0
    local recognized = false
    local healingScore
    local spellDamageScore
    local hunterAliases = {}
    for key, weight in pairs(profile.weights) do
        local amount = Number(stats[key])
        if warrior then
            -- Ranged DPS does not contribute to melee weapon DPS.
            -- Keep the intrinsic weapon stats separate for the off hand.
            if key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"
                or key == "KAMI_MAIN_HAND_SPEED" then
                if offhand or not IsMeleeWeapon(equipLoc) then amount = nil end
            elseif key == "KAMI_OFF_HAND_DPS" then
                amount = offhand and IsMeleeWeapon(equipLoc)
                    and Number(stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT) or nil
            end
        end
        if hunter then
            if key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"
                and not IsMeleeWeapon(equipLoc) then
                amount = nil
            elseif key == "KAMI_RANGED_DPS" then
                amount = IsRangedWeapon(equipLoc)
                    and Number(stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT) or nil
            end
        end
        if amount then
            -- Every profile weight is per raw point from GetItemStats.
            local weighted = amount * weight
            local generic = hunter and HUNTER_SCOPED[key]
            if generic and amount == Number(stats[generic]) then
                hunterAliases[generic] = math.max(
                    hunterAliases[generic] or 0, weighted)
            elseif profile.exclusiveHealingPower
                and (key == "ITEM_MOD_SPELL_POWER_SHORT"
                    or key == "ITEM_MOD_SPELL_HEALING_DONE_SHORT") then
                -- Some items expose both API keys for the same spell
                -- bonus. Only use the stronger healing contribution.
                healingScore = math.max(healingScore or 0, weighted)
            elseif profile.exclusiveSpellDamage
                and (key == "ITEM_MOD_SPELL_POWER_SHORT"
                    or key == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT") then
                spellDamageScore = math.max(spellDamageScore or 0, weighted)
            else
                score = score + weighted
            end
            recognized = true
        end
    end
    for key, weighted in pairs(hunterAliases) do
        local genericScore = Number(stats[key]) * (profile.weights[key] or 0)
        score = score + math.max(0, weighted - genericScore)
    end
    if healingScore then score = score + healingScore end
    if spellDamageScore then score = score + spellDamageScore end

    -- Unmodelled stats (including proc-only trinkets) are unknown, not
    -- zero DPS. Items with explicit DPS stats can have a score of zero.
    if not recognized then
        return {
            score = nil,
            equipLoc = equipLoc,
            unscored = true,
        }
    end

    return {
        score = score,
        equipLoc = equipLoc,
        unscored = false,
    }
end

function Module:GetEquippedComparisons(itemResult, profile, itemCache)
    local comparisons = {}
    local slots = itemResult
        and EQUIP_SLOTS[itemResult.equipLoc]

    if not slots or itemResult.score == nil then
        return comparisons
    end

    for _, slot in ipairs(slots) do
        local equipped = UI:SafeCall(GetInventoryItemLink, "player", slot)
        if equipped and UI:CanAccessValue(equipped) then
            local equippedResult = self:RateItem(equipped, profile, itemCache, slot)
            if equippedResult and equippedResult.score ~= nil then
                local oldScore = equippedResult.score

                -- A two-handed upgrade replaces both mainhand and offhand.
                -- (One-handed swaps intentionally compare mainhand only.)
                if itemResult.equipLoc == "INVTYPE_2HWEAPON"
                    and slot == 16 then
                    local offhand = UI:SafeCall(
                        GetInventoryItemLink, "player", 17
                    )
                    if offhand and UI:CanAccessValue(offhand) then
                        local offhandResult = self:RateItem(
                            offhand, profile, itemCache, 17
                        )
                        if offhandResult and offhandResult.score then
                            oldScore = oldScore + offhandResult.score
                        end
                    end
                end

                comparisons[#comparisons + 1] = {
                    label = SLOT_LABELS[slot] or "Equipped",
                    difference = itemResult.score - oldScore,
                }
            end
        end
    end

    return comparisons
end
