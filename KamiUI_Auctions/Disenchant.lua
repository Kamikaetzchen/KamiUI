-- Disenchant rules adapted from auxForever/core/disenchant.lua.
-- Source blob: 0a171c8a259fa5dc937fb498984b0188c8af7380
-- https://github.com/TylerHampton/aux-forever
-- Provisional Classic rules; not verified against every Forever item.
--[[
MIT License

Copyright (c) 2026 Tyler Hampton

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

local UI = KamiUI
local Module = UI:GetModule("Auctions")

local slots = {
    INVTYPE_HEAD = 4,
    INVTYPE_NECK = 4,
    INVTYPE_SHOULDER = 4,
    INVTYPE_BODY = 4,
    INVTYPE_CHEST = 4,
    INVTYPE_ROBE = 4,
    INVTYPE_WAIST = 4,
    INVTYPE_LEGS = 4,
    INVTYPE_FEET = 4,
    INVTYPE_WRIST = 4,
    INVTYPE_HAND = 4,
    INVTYPE_FINGER = 4,
    INVTYPE_TRINKET = 4,
    INVTYPE_CLOAK = 4,
    INVTYPE_HOLDABLE = 4,
    INVTYPE_SHIELD = 4,
    INVTYPE_RELIC = 4,
    INVTYPE_2HWEAPON = 5,
    INVTYPE_WEAPONMAINHAND = 5,
    INVTYPE_WEAPON = 5,
    INVTYPE_WEAPONOFFHAND = 5,
    INVTYPE_RANGED = 5,
    INVTYPE_RANGEDRIGHT = 5,
    INVTYPE_THROWN = 5,
}

local names = {
    [10938] = "Lesser Magic Essence",
    [10939] = "Greater Magic Essence",
    [10940] = "Strange Dust",
    [10978] = "Small Glimmering Shard",
    [10998] = "Lesser Astral Essence",
    [11082] = "Greater Astral Essence",
    [11083] = "Soul Dust",
    [11084] = "Large Glimmering Shard",
    [11134] = "Lesser Mystic Essence",
    [11135] = "Greater Mystic Essence",
    [11137] = "Vision Dust",
    [11138] = "Small Glowing Shard",
    [11139] = "Large Glowing Shard",
    [11174] = "Lesser Nether Essence",
    [11175] = "Greater Nether Essence",
    [11176] = "Dream Dust",
    [11177] = "Small Radiant Shard",
    [11178] = "Large Radiant Shard",
    [14343] = "Small Brilliant Shard",
    [14344] = "Large Brilliant Shard",
    [16202] = "Lesser Eternal Essence",
    [16203] = "Greater Eternal Essence",
    [16204] = "Illusion Dust",
    [20725] = "Nexus Crystal",
}

-- Quality -> upper item level -> material ID, min, max, armor, weapon.
local rules = {
    [2] = {
        { 15, {
            { 10940, 1, 2, 0.8, 0.2 },
            { 10938, 1, 2, 0.2, 0.8 },
        } },
        { 20, {
            { 10940, 2, 3, 0.75, 0.2 },
            { 10939, 1, 2, 0.2, 0.75 },
            { 10978, 1, 1, 0.05, 0.05 },
        } },
        { 25, {
            { 10940, 4, 6, 0.75, 0.15 },
            { 10998, 1, 2, 0.15, 0.75 },
            { 10978, 1, 1, 0.1, 0.1 },
        } },
        { 30, {
            { 11083, 1, 2, 0.75, 0.2 },
            { 11082, 1, 2, 0.2, 0.75 },
            { 11084, 1, 1, 0.05, 0.05 },
        } },
        { 35, {
            { 11083, 2, 5, 0.75, 0.2 },
            { 11134, 1, 2, 0.2, 0.75 },
            { 11138, 1, 1, 0.05, 0.05 },
        } },
        { 40, {
            { 11137, 1, 2, 0.75, 0.2 },
            { 11135, 1, 2, 0.2, 0.75 },
            { 11139, 1, 1, 0.05, 0.05 },
        } },
        { 45, {
            { 11137, 2, 5, 0.75, 0.2 },
            { 11174, 1, 2, 0.2, 0.75 },
            { 11177, 1, 1, 0.05, 0.05 },
        } },
        { 50, {
            { 11176, 1, 2, 0.75, 0.2 },
            { 11175, 1, 2, 0.2, 0.75 },
            { 11178, 1, 1, 0.05, 0.05 },
        } },
        { 55, {
            { 11176, 2, 5, 0.75, 0.22 },
            { 16202, 1, 2, 0.2, 0.75 },
            { 14343, 1, 1, 0.05, 0.03 },
        } },
        { 60, {
            { 16204, 1, 2, 0.75, 0.22 },
            { 16203, 1, 2, 0.2, 0.75 },
            { 14344, 1, 1, 0.05, 0.03 },
        } },
        { 99999, {
            { 16204, 2, 5, 0.75, 0.22 },
            { 16203, 2, 3, 0.2, 0.75 },
            { 14344, 1, 1, 0.05, 0.03 },
        } },
    },
    [3] = {
        { 25, {
            { 10978, 1, 1, 1, 1 },
        } },
        { 30, {
            { 11084, 1, 1, 1, 1 },
        } },
        { 35, {
            { 11138, 1, 1, 1, 1 },
        } },
        { 40, {
            { 11139, 1, 1, 1, 1 },
        } },
        { 45, {
            { 11177, 1, 1, 1, 1 },
        } },
        { 50, {
            { 11178, 1, 1, 1, 1 },
        } },
        { 55, {
            { 14343, 1, 1, 1, 1 },
        } },
        { 60, {
            { 14344, 1, 1, 0.995, 0.995 },
            { 20725, 1, 1, 0.005, 0.005 },
        } },
        { 99999, {
            { 14344, 1, 1, 0.995, 0.995 },
            { 20725, 1, 1, 0.005, 0.005 },
        } },
    },
    [4] = {
        { 45, {
            { 11177, 2, 4, 1, 1 },
        } },
        { 50, {
            { 11178, 2, 4, 1, 1 },
        } },
        { 55, {
            { 14343, 2, 4, 1, 1 },
        } },
        { 60, {
            { 20725, 1, 1, 1, 1 },
        } },
        { 99999, {
            { 20725, 1, 2, 1, 1 },
        } },
    },
}

-- Eligibility is estimated from the same equipment slots and quality
-- bands as Aux, not the current character's Enchanting skill.
function Module:GetDisenchantInfo(item)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local instant = (C_Item and C_Item.GetItemInfoInstant)
        or GetItemInfoInstant
    local _, _, quality, level = UI:SafeCall(getInfo, item)
    local _, _, _, slot = UI:SafeCall(instant, item)
    if not self:IsNumber(quality) or not self:IsNumber(level)
        or level <= 0 or not self:IsString(slot) then return nil end
    local column, tiers = slots[slot], rules[quality]
    if not column or not tiers then return nil end
    local results
    for _, tier in ipairs(tiers) do
        if level <= tier[1] then
            results = tier[2]
            break
        end
    end
    -- Last band is open-ended, just as in Aux.
    results = results or tiers[#tiers][2]
    local distribution, total = {}, 0
    local scope = self:GetMarketKey()
    for _, row in ipairs(results) do
        local id, minimum, maximum = row[1], row[2], row[3]
        local probability = row[column]
        local price = scope and self:GetPrice(id, names[id], scope)
        if not self:IsNumber(price) or price < 0 then price = 0 end
        total = total + probability * (minimum + maximum) / 2 * price
        distribution[#distribution + 1] = {
            itemID = id, name = names[id],
            minimum = minimum, maximum = maximum,
            probability = probability,
        }
    end
    return math.floor(total + 0.5), distribution
end
