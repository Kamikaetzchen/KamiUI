local Module = KamiUI:GetModule("ItemRating")

-- SixtySim reference: level 60, raid buffs, three-minute boss fight.
-- Raw rating points, normalized to Agility = 1.
local SIM_WEIGHTS = {
    ITEM_MOD_AGILITY_SHORT = 1.00,
    ITEM_MOD_STRENGTH_SHORT = 0.91,
    ITEM_MOD_HIT_RATING_SHORT = 0.08,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 0.71,
    ITEM_MOD_CRIT_RATING_SHORT = 0.77,
    ITEM_MOD_HASTE_RATING_SHORT = 0.46,
    ITEM_MOD_ATTACK_POWER_SHORT = 0.37,
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT = 0.37,
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 0.13,
}

-- Local defaults: calibrate hit and expertise against complete gearsets.
-- Weapon DPS remains a local estimate, not a measured SixtySim weight.
local defaults = Module:NewWeightTable(SIM_WEIGHTS, {
    ITEM_MOD_HIT_RATING_SHORT = 0.50,
    ITEM_MOD_EXPERTISE_RATING_SHORT = 0.87,
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 14 * 0.37,
    ITEM_MOD_WEAPON_DAMAGE_SHORT = 14 * 0.37,
})

Module:RegisterProfile("DRUID", "cat", {
    label = "Feral Cat",
    order = 1,
    assumptions = "Level 60 / raid buffs / boss DPS",
    shortLabel = "Cat",
    weights = defaults,
    references = {
        {
            id = "sixtysim",
            label = "SixtySim",
            date = "2026-12-18",
            description = "Level 60, raid buffs, 1 boss / 3 min",
            url = "https://sixtysim.com/guides/druid/feral/stats/",
            weights = SIM_WEIGHTS,
        },
    },
})
