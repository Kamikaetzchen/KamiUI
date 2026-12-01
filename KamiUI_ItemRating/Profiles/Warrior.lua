local Module = KamiUI:GetModule("ItemRating")

-- All weights are per raw stat point. Percent scales from Pawn are
-- converted with the same Forever divisors used by the existing module.
local function Reference(id, label, date, description, url, weights)
    return {
        id = id, label = label, date = date,
        description = description, url = url, weights = weights,
    }
end

local function Register(spec, label, order, assumptions, weights,
    references, setup, leveling)
    Module:RegisterProfile("WARRIOR", spec, {
        label = label,
        shortLabel = label,
        order = order,
        assumptions = assumptions,
        weights = Module:NewWeightTable(weights),
        references = references,
        weaponSetup = setup,
        hideAtLevel = leveling and 60 or nil,
    })
end

local PAWN_URL =
    "https://github.com/turlockmike/pawn-forever/blob/main/Pawn_Forever/Weights.lua"
local SIM_URL = "https://sixtysim.com/guides/warrior/"
local PAWN_LEVELING = {
    ITEM_MOD_STRENGTH_SHORT = 0.4852,
    ITEM_MOD_AGILITY_SHORT = 0.5165,
    ITEM_MOD_STAMINA_SHORT = 2.7,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.2113,
    RESISTANCE0_NAME = 0.12,
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.85,
    ITEM_MOD_DODGE_RATING_SHORT = 7.8 / 12,
    ITEM_MOD_PARRY_RATING_SHORT = 9 / 15,
    ITEM_MOD_BLOCK_RATING_SHORT = 0.6 / 5,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.7,
    ITEM_MOD_CRIT_RATING_SHORT = 4.7113 / 14,
    ITEM_MOD_HIT_RATING_SHORT = 4.7113 / 10,
    ITEM_MOD_HASTE_RATING_SHORT = 1.3304 / 10,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 18.3913 / 10,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 1.75,
    ITEM_MOD_HEALTH_REGEN_SHORT = 0.15,
    ITEM_MOD_HEALTH_SHORT = 0.15,
}
local pawnLeveling = Reference("pawn", "Pawn Forever", "2026-12-01",
    "Protection leveling; mixed tank scale, retrieved Dec 1.",
    PAWN_URL, PAWN_LEVELING)

-- Local starting weights, not a published DPS or downtime simulation.
-- Revenge and rage from avoided/blocked hits make defense useful even
-- solo. HP5 works in combat; Spirit mainly between pulls (non-Troll).
-- Weapon DPS remains important with a shield.
local SOLO = {
    ITEM_MOD_STRENGTH_SHORT = 1,
    ITEM_MOD_AGILITY_SHORT = 0.85,
    ITEM_MOD_STAMINA_SHORT = 0.9,
    ITEM_MOD_SPIRIT_SHORT = 0.65,
    ITEM_MOD_HEALTH_REGEN_SHORT = 1.2,
    ITEM_MOD_HEALTH_SHORT = 0.09,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.5,
    RESISTANCE0_NAME = 0.055,
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.55,
    ITEM_MOD_DODGE_RATING_SHORT = 0.6,
    ITEM_MOD_PARRY_RATING_SHORT = 0.55,
    ITEM_MOD_BLOCK_RATING_SHORT = 0.25,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.65,
    ITEM_MOD_CRIT_RATING_SHORT = 0.8,
    ITEM_MOD_HIT_RATING_SHORT = 1.1,
    ITEM_MOD_HASTE_RATING_SHORT = 0.5,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 1.1,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.15,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 6,
    ITEM_MOD_WEAPON_DAMAGE_SHORT = 2.4,
}
Register("leveling", "Leveling", 1,
    "Protection / 1H + shield / solo / local estimate", SOLO,
    { pawnLeveling }, "shield", true)

-- Dungeon leveling assumes an external healer and multiple opponents.
-- Adjust the Pawn baseline for weapon throughput and shield blocking.
local DUNGEON = {
    ITEM_MOD_STRENGTH_SHORT = 0.9,
    ITEM_MOD_AGILITY_SHORT = 0.8,
    ITEM_MOD_STAMINA_SHORT = 1.6,
    ITEM_MOD_SPIRIT_SHORT = 0.05,
    ITEM_MOD_HEALTH_REGEN_SHORT = 0.15,
    ITEM_MOD_HEALTH_SHORT = 0.16,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.45,
    RESISTANCE0_NAME = 0.10,
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.85,
    ITEM_MOD_DODGE_RATING_SHORT = 0.65,
    ITEM_MOD_PARRY_RATING_SHORT = 0.60,
    ITEM_MOD_BLOCK_RATING_SHORT = 0.24,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.8,
    ITEM_MOD_CRIT_RATING_SHORT = 0.55,
    ITEM_MOD_HIT_RATING_SHORT = 1,
    ITEM_MOD_HASTE_RATING_SHORT = 0.4,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 1.84,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.15,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 4.5,
    ITEM_MOD_WEAPON_DAMAGE_SHORT = 1.8,
}
Register("tankLeveling", "Tank Leveling", 2,
    "Protection / 1H + shield / dungeons / local estimate", DUNGEON,
    { pawnLeveling }, "shield", true)

-- SixtySim Nov 28, one boss, one minute, raid-buffed level 60.
-- Negative avoidance/defense weights are excluded by design.
local THREAT_SOURCE = {
    ITEM_MOD_STRENGTH_SHORT = 1,
    ITEM_MOD_AGILITY_SHORT = 0.27,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.44,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 3.73,
    ITEM_MOD_CRIT_RATING_SHORT = 0.55,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.49,
    ITEM_MOD_HASTE_RATING_SHORT = 0.48,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.19,
    ITEM_MOD_HIT_RATING_SHORT = 0.10,
    ITEM_MOD_BLOCK_RATING_SHORT = 0.01,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3.39,
    KAMI_MAIN_HAND_SPEED = 19.3,
}
local THREAT = Module:NewWeightTable(THREAT_SOURCE, {
    -- The benchmark is at the hit cap. This local default prices
    -- uncapped gear more usefully; still not a dynamic cap calculation.
    ITEM_MOD_HIT_RATING_SHORT = 0.85,
    ITEM_MOD_WEAPON_DAMAGE_SHORT = 1.5,
})
Register("protThreat", "Prot Threat", 3,
    "Level 60 / boss TPS / hit adjusted below cap", THREAT,
    { Reference("sixtysim", "SixtySim", "2026-11-28",
        "Strength = 1; benchmark near hit cap; negative avoidance omitted.",
        SIM_URL .. "protection/stats/", THREAT_SOURCE) }, "shield")

-- Local survival-only projection from Pawn's defensive max weights.
-- Remove offensive contributions, retain small Strength/Block value
-- benefit, and add explicit health. This is not a TMI simulation.
local SURVIVAL = {
    ITEM_MOD_STAMINA_SHORT = 0.9,
    ITEM_MOD_HEALTH_SHORT = 0.09,
    ITEM_MOD_STRENGTH_SHORT = 0.10,
    ITEM_MOD_AGILITY_SHORT = 0.5165,
    RESISTANCE0_NAME = 0.06,
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 0.85,
    ITEM_MOD_DODGE_RATING_SHORT = 7.8 / 12,
    ITEM_MOD_PARRY_RATING_SHORT = 9 / 15,
    ITEM_MOD_BLOCK_RATING_SHORT = 0.6 / 5,
    ITEM_MOD_BLOCK_VALUE_SHORT = 0.7,
}
Register("protSurvival", "Prot Survival", 4,
    "Level 60 / survival-only / local defensive scale", SURVIVAL,
    { Reference("local", "Defensive", "2026-12-01",
        "Local survival-only projection; no direct TPS or DPS.",
        PAWN_URL, Module:NewWeightTable(SURVIVAL)) }, "shield")

-- Fixed gear-only reference: Kovarel Horde pre-raid listed stat totals
-- and equip effects, Nov 20. Weapon DPS/speed are explicit approximations;
-- the listed 21 block value is a known equip bonus, not total block value.
-- Normalize both axes against the SAME vector; this is a score scale,
-- not a percentage of actual TPS or damage taken.
local REFERENCE_GEAR = {
    ITEM_MOD_STRENGTH_SHORT = 141,
    ITEM_MOD_AGILITY_SHORT = 34,
    ITEM_MOD_STAMINA_SHORT = 250,
    RESISTANCE0_NAME = 6280,
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 69,
    ITEM_MOD_HIT_RATING_SHORT = 30,
    ITEM_MOD_CRIT_RATING_SHORT = 14,
    ITEM_MOD_BLOCK_VALUE_SHORT = 21,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 11,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40,
    KAMI_MAIN_HAND_SPEED = 2,
}
local function Score(weights)
    local score = 0
    for stat, amount in pairs(REFERENCE_GEAR) do
        score = score + amount * (weights[stat] or 0)
    end
    return score
end

local threatFactor = 1000 / Score(THREAT)
local survivalFactor = 1000 / Score(SURVIVAL)
local function Blend(survivalShare)
    local weights = {}
    for _, field in ipairs(Module.statFields) do
        local stat = field[1]
        weights[stat] = (1 - survivalShare) * threatFactor
            * (THREAT[stat] or 0) + survivalShare * survivalFactor
            * (SURVIVAL[stat] or 0)
    end
    return weights
end

local MIX_URL = "https://kovarel.com/wow-forever/bis/warrior/protection"
Register("protBalanced", "Prot Balanced", 5,
    "Level 60 / normalized 50:50 default / editable presets", Blend(0.5),
    {
        Reference("balanced", "50/50", "2026-12-01",
            "50% threat / 50% survival; fixed reference gear.",
            MIX_URL, Blend(0.5)),
        Reference("defensive", "40/60", "2026-12-01",
            "40% threat / 60% survival; fixed reference gear.",
            MIX_URL, Blend(0.6)),
        Reference("offensive", "60/40", "2026-12-01",
            "60% threat / 40% survival; fixed reference gear.",
            MIX_URL, Blend(0.4)),
    }, "shield")

local ARMS_SOURCE = {
    ITEM_MOD_STRENGTH_SHORT = 1,
    ITEM_MOD_AGILITY_SHORT = 0.62,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.45,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 1.71,
    ITEM_MOD_HASTE_RATING_SHORT = 1.09,
    ITEM_MOD_CRIT_RATING_SHORT = 0.82,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.25,
    ITEM_MOD_HIT_RATING_SHORT = 0.02,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 7.61,
    KAMI_MAIN_HAND_SPEED = 143.4,
}
Register("arms", "Arms DPS", 6,
    "Level 60 / 2H / boss DPS / hit adjusted below cap",
    Module:NewWeightTable(ARMS_SOURCE, {
        ITEM_MOD_HIT_RATING_SHORT = 1.14,
        ITEM_MOD_WEAPON_DAMAGE_SHORT = 2.3,
    }),
    { Reference("sixtysim", "SixtySim", "2026-11-28",
        "Strength = 1; one boss, one minute; benchmark at hit cap.",
        SIM_URL .. "arms/stats/", ARMS_SOURCE) }, "twoHand")

local FURY_SOURCE = {
    ITEM_MOD_STRENGTH_SHORT = 1,
    ITEM_MOD_AGILITY_SHORT = 0.49,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.45,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 1.71,
    ITEM_MOD_HIT_RATING_SHORT = 0.98,
    ITEM_MOD_HASTE_RATING_SHORT = 0.87,
    ITEM_MOD_CRIT_RATING_SHORT = 0.66,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.21,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 4.70,
    KAMI_OFF_HAND_DPS = 1.53,
    KAMI_MAIN_HAND_SPEED = 92.5,
}
Register("fury", "Fury DPS", 7,
    "Level 60 / dual wield / boss DPS",
    Module:NewWeightTable(FURY_SOURCE, {
        ITEM_MOD_WEAPON_DAMAGE_SHORT = 2,
    }),
    { Reference("sixtysim", "SixtySim", "2026-11-28",
        "Strength = 1; one boss, one minute, separate hand DPS.",
        SIM_URL .. "fury/stats/", FURY_SOURCE) }, "dualWield")
