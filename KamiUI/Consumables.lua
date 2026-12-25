local UI = KamiUI

-- Initial role-based reference catalogue. Profiles are suggestions, not
-- validated buff stacks. Keep shared item metadata in one place; use native
-- item data for the displayed name, icon and tooltip whenever available.
UI.Consumables = {
    items = {
        [13452] = { name = "Elixir of the Mongoose", category = "Elixir" },
        [9187] = { name = "Elixir of Greater Agility", category = "Elixir" },
        [12451] = { name = "Juju Power", category = "Juju" },
        [12460] = { name = "Juju Might", category = "Juju" },
        [12820] = { name = "Winterfall Firewater", category = "Consumable" },
        [13928] = { name = "Grilled Squid", category = "Food" },
        [12404] = { name = "Dense Sharpening Stone", category = "Weapon enhancement" },
        [18262] = { name = "Elemental Sharpening Stone", category = "Weapon enhancement" },
        [13512] = { name = "Flask of Supreme Power", category = "Flask" },
        [13454] = { name = "Greater Arcane Elixir", category = "Elixir" },
        [13447] = { name = "Elixir of the Sages", category = "Elixir" },
        [13510] = { name = "Flask of the Titans", category = "Flask" },
        [13445] = { name = "Elixir of Superior Defense", category = "Elixir" },
        [13453] = { name = "Elixir of Brute Force", category = "Elixir" },
        [13511] = { name = "Flask of Distilled Wisdom", category = "Flask" },
        [20007] = { name = "Mageblood Potion", category = "Potion" },
        [13931] = { name = "Nightfin Soup", category = "Food" },
        [13444] = { name = "Major Mana Potion", category = "Potion" },
        [13446] = { name = "Major Healing Potion", category = "Potion" },
        [12662] = { name = "Demonic Rune", category = "Rune" },
        [20749] = { name = "Brilliant Wizard Oil", category = "Weapon enhancement" },
        [20748] = { name = "Brilliant Mana Oil", category = "Weapon enhancement" },
    },
    profiles = {
        {
            id = "melee",
            label = "Melee DPS",
            items = { 13452, 9187, 12451, 12460, 12820, 13928, 12404, 18262, 13446 },
        },
        {
            id = "ranged",
            label = "Ranged DPS",
            items = { 13452, 9187, 13928, 20007, 13444, 13446 },
        },
        {
            id = "caster",
            label = "Caster DPS",
            items = { 13512, 13454, 13447, 20007, 13931, 20749, 13444, 12662 },
        },
        {
            id = "tank",
            label = "Tank",
            items = { 13510, 13445, 13453, 13452, 12451, 13928, 13446 },
        },
        {
            id = "healer",
            label = "Healer",
            items = { 13511, 13447, 20007, 13931, 20748, 13444, 12662 },
        },
    },
}
