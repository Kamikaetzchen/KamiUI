local UI = KamiUI

-- Display groups are independent of stacking rules. A multi-stat item may
-- appear in several rows, but selection and bonuses are keyed by item ID.
local function Entry(name, groups, layer, stats, classNote, detail)
    return {
        name = name, groups = groups, layer = layer, stats = stats,
        classNote = classNote, detail = detail,
    }
end

local Catalogue = {
    groups = {
        { id = "agi", label = "Agility" },
        { id = "str", label = "Strength" },
        { id = "ap", label = "Attack Power" },
        { id = "physical", label = "Physical Damage" },
        { id = "int", label = "Intellect" },
        { id = "spi", label = "Spirit" },
        { id = "sta", label = "Stamina" },
        { id = "health", label = "Health" },
        { id = "hp5", label = "Health Regen" },
        { id = "armor", label = "Armor" },
        { id = "spell", label = "Spell Power" },
        { id = "school", label = "Spell School" },
        { id = "heal", label = "Healing" },
        { id = "mp5", label = "Mana Regen" },
        { id = "flask", label = "Flask" },
        { id = "blasted", label = "Blasted Lands" },
        { id = "food:str", label = "Food: Strength", stat = "str" },
        { id = "food:agi", label = "Food: Agility", stat = "agi" },
        { id = "food:sta", label = "Food: Stamina", stat = "sta" },
        { id = "food:int", label = "Food: Intellect", stat = "int" },
        { id = "food:spi", label = "Food: Spirit", stat = "spi" },
        { id = "food:ap", label = "Food: Attack Power", stat = "ap" },
        { id = "food:crit", label = "Food: Crit", stat = "crit" },
        { id = "food:spell", label = "Food: Spell Power", stat = "spell" },
        { id = "food:heal", label = "Food: Healing", stat = "heal" },
        { id = "food:mp5", label = "Food: Mana Regen", stat = "mp5" },
        { id = "food:armor", label = "Food: Armor", stat = "armor" },
        { id = "food:speed", label = "Food: Speed", stat = "speed" },
        { id = "food:other", label = "Food: Other" },
        { id = "alcohol", label = "Alcohol", stat = "sta" },
        { id = "weapon", label = "Weapon Enhancement" },
        { id = "potions", label = "Potions" },
        { id = "runes", label = "Runes" },
        { id = "recovery", label = "Recovery" },
        { id = "utility", label = "Utility" },
        { id = "explosives", label = "Explosives" },
    },
    items = {
        [13452] = Entry("Elixir of the Mongoose", {"agi"}, "elixir",
            { agi = 25, crit = 2 }),
        [9187] = Entry("Elixir of Greater Agility", {"agi"}, "elixir",
            { agi = 25 }),
        [250328] = Entry("Elixir of Cunning", {"agi", "int"}, "elixir",
            { agi = 25, int = 25 }, "Arcane Intellect overlap; test overwrite."),
        [250350] = Entry("Elixir of Ferocity", {"agi", "str"}, "elixir",
            { agi = 18, str = 18 }),
        [12451] = Entry("Juju Power", {"str"}, "elixir", { str = 30 }),
        [9206] = Entry("Elixir of Greater Strength", {"str"}, "elixir",
            { str = 25 }),
        [250351] = Entry("Elixir of the Grizzly", {"str"}, "elixir",
            { str = 25, crit = 2 }),
        [13453] = Entry("Elixir of Brute Force", {"str", "sta"}, "elixir",
            { str = 18, sta = 18 }, "Fortitude overlap; test overwrite."),
        [12460] = Entry("Juju Might", {"ap"}, "elixir", { ap = 40 }),
        [12820] = Entry("Winterfall Firewater", {"ap"}, "elixir", { ap = 35 }),
        [246948] = Entry("Distilled Firewater", {"ap"}, "elixir", { ap = 35 }),
        [9179] = Entry("Elixir of Greater Intellect", {"int"}, "elixir",
            { int = 25 }, "Overlaps Arcane Intellect."),
        [13447] = Entry("Elixir of the Sages", {"int", "spi"}, "elixir",
            { int = 18, spi = 18 },
            "Divine Spirit removed the entire elixir in an in-game test."),
        [13445] = Entry("Elixir of Greater Defense", {"armor"}, "elixir",
            { armor = 450 }),
        [13454] = Entry("Greater Arcane Elixir", {"spell"}, "elixir",
            { spell = 35 }),
        [250341] = Entry("Greater Mageblood Elixir", {"mp5"}, "elixir",
            { mp5 = 20 }),
        [13512] = Entry("Flask of Supreme Power", {"flask"}, "flask", { spell = 150 }),
        [13510] = Entry("Flask of the Titans", {"flask"}, "flask", { health = 1200 }),
        [13511] = Entry("Flask of Distilled Wisdom", {"flask"}, "flask", { mana = 2000 }),
        [8412] = Entry("Ground Scorpok Assay", {"blasted"}, "blasted",
            { agi = 25 }),
        [8410] = Entry("R.O.I.D.S.", {"blasted"}, "blasted", { str = 25 }),
        [250069] = Entry("Flank au Poivre", {"food:agi"}, "food", { agi = 20 }),
        [250072] = Entry("Swiftstrike Steak", {"food:agi"}, "food", { agi = 20 }),
        [13931] = Entry("Nightfin Soup", {"food:spell"}, "food", { spell = 22 }),
        [249870] = Entry("Sage's Tea", {"food:heal"}, "food", { heal = 44 }),
        [12404] = Entry("Dense Sharpening Stone", {"weapon"}, "weapon", { weaponDamage = 8 }),
        [12643] = Entry("Dense Weightstone", {"weapon"}, "weapon", { weaponDamage = 8 }),
        [18262] = Entry("Elemental Sharpening Stone", {"weapon"}, "weapon", { meleeCrit = 2 }),
        [20749] = Entry("Brilliant Wizard Oil", {"weapon"}, "weapon", { spell = 36, heal = 36, spellCrit = 1 }),
        [20748] = Entry("Brilliant Mana Oil", {"weapon"}, "weapon", { heal = 30, mp5 = 15 }),
        [13444] = Entry("Major Mana Potion", {"potions"}, "potions"),
        [13446] = Entry("Major Healing Potion", {"potions"}, "potions"),
        [12662] = Entry("Demonic Rune", {"runes"}, "runes"),
        [20520] = Entry("Dark Rune", {"runes"}, "runes"),
        [250337] = Entry("Elixir of the Owl", {"int"}, "elixir",
            { int = 25, crit = 2 }, "Overlaps Arcane Intellect."),
        [250338] = Entry("Elixir of Sages", {"spi"}, "elixir",
            { spi = 25, crit = 2 }, "Overlaps Divine Spirit."),
        [250348] = Entry("Elixir of the Whale", {"spi"}, "elixir",
            { spi = 25, crit = 2 }, "Overlaps Divine Spirit."),
        [250347] = Entry("Elixir of Greater Spirit", {"spi"}, "elixir",
            { spi = 18 }, "Overlaps Divine Spirit."),
        [250335] = Entry("Elixir of Greater Fortitude", {"health"}, "elixir",
            { health = 400 }),
        [250329] = Entry("Elixir of the Phalanx", {"health", "armor"}, "elixir",
            { health = 400, armor = 500 }),
        [3826] = Entry("Troll's Blood Elixir", {"hp5"}, "elixir",
            { hp5 = 12 }),
        [250336] = Entry("Elixir of Wicked Regeneration", {"hp5", "mp5"}, "elixir",
            { hp5 = 9, mp5 = 10 }),
        [250333] = Entry("Greater Cleric's Elixir", {"heal"}, "elixir",
            { heal = 40 }),
        [250343] = Entry("Elixir of Nature Power", {"school"}, "elixir",
            { nature = 40 }, nil, "+40 Nature SP"),
        [21546] = Entry("Elixir of Holy Power", {"school"}, "elixir",
            { holy = 40 }, nil, "+40 Holy SP"),
        [9264] = Entry("Elixir of Shadow Power", {"school"}, "elixir",
            { shadow = 40 }, nil, "+40 Shadow SP"),
        [17708] = Entry("Elixir of Frost Power", {"school"}, "elixir",
            { frost = 15 }, nil, "+15 Frost SP"),
        [6373] = Entry("Elixir of Fire Power", {"school"}, "elixir",
            { fire = 10 }, nil, "+10 Fire SP"),
        [13513] = Entry("Flask of Chromatic Resistance", {"flask"}, "flask",
            { resist = 25 }),
        [13506] = Entry("Flask of Petrification", {"flask"}, "flask",
            nil, "Short effect; not totaled."),
        [274273] = Entry("Flask of Natural Accuracy", {"flask"}, "flask",
            { sta = 30, hit = 2 }, "Additional 2% hit only in Hyjal, Hyjal Summit and Barrow Deeps; included when selected."),
        [274274] = Entry("Flask of Natural Aggression", {"flask"}, "flask",
            { sta = 30, crit = 2 }, "Additional 2% crit only in Hyjal, Hyjal Summit and Barrow Deeps; included when selected."),
        [274275] = Entry("Flask of Natural Precision", {"flask"}, "flask",
            { sta = 30, expertise = 2 }, "Additional 2% dodge/parry reduction only in Hyjal, Hyjal Summit and Barrow Deeps; included when selected."),
        [274276] = Entry("Flask of Natural Swiftness", {"flask"}, "flask",
            { sta = 30, haste = 2 }, "Additional 2% haste only in Hyjal, Hyjal Summit and Barrow Deeps; included when selected."),
        [8411] = Entry("Lung Juice Cocktail", {"blasted"}, "blasted",
            { sta = 25 }),
        [8423] = Entry("Cerebral Cortex Compound", {"blasted"}, "blasted",
            { int = 25 }),
        [8424] = Entry("Gizzard Gum", {"blasted"}, "blasted",
            { spi = 25 }),
        [13932] = Entry("Poached Sunscale Salmon", {"food:ap"}, "food", { ap = 40 }),
        [13934] = Entry("Mightfish Steak", {"food:ap"}, "food",
            { ap = 40 }),
        [250067] = Entry("Bat Hachee", {"food:int"}, "food",
            { int = 20 }),
        [13935] = Entry("Baked Salmon", {"food:spell"}, "food",
            { spell = 28 }),
        [250070] = Entry("Bear Bruscitti", {"food:str"}, "food",
            { str = 20 }),
        [286152] = Entry("Plated Armorfish", {"food:armor"}, "food",
            { armor = 150 }),
        [13928] = Entry("Grilled Squid", {"food:crit"}, "food",
            { crit = 1 }),
        [249876] = Entry("Wicked Smoothie", {"food:spi"}, "food",
            { spi = 20 }),
        [21151] = Entry("Rumsey Rum Black Label", {"alcohol"}, "alcohol",
            { sta = 15 }, "Separate alcohol buff; can be combined with Well Fed."),
        [12217] = Entry("Dragonbreath Chili", {"food:other"}, "utility",
            nil, "Separate proc; can be combined with Well Fed.", "Fire proc"),
        [20750] = Entry("Wizard Oil", {"weapon"}, "weapon", { spell = 24, heal = 24 }),
        [20747] = Entry("Lesser Mana Oil", {"weapon"}, "weapon", { mp5 = 10, heal = 20 }),
        [250943] = Entry("Major Frenzy Potion", {"potions"}, "potions",
            nil, nil, "+80 AP"),
        [250937] = Entry("Major Spellblasting Potion", {"potions"}, "potions",
            nil, nil, "+47 SP"),
        [250949] = Entry("Major Mender's Potion", {"potions"}, "potions",
            nil, nil, "+88 Healing"),
        [13455] = Entry("Greater Stoneshield Potion", {"potions"}, "potions",
            nil, nil, "+2000 Armor"),
        [13442] = Entry("Mighty Rage Potion", {"potions"}, "potions",
            nil, nil, "+60 STR / Rage"),
        [250955] = Entry("Potion of Beast Slaying", {"potions"}, "potions",
            nil, nil, "+180 AP vs Beast"),
        [250954] = Entry("Potion of Elemental Purging", {"potions"}, "potions",
            nil, nil, "+105 SP vs Elem."),
        [20002] = Entry("Greater Dreamless Sleep Potion", {"potions"}, "potions"),
        [241650] = Entry("Major Discolored Healing Potion", {"potions"}, "potions"),
        [250953] = Entry("Dragonfire Potion", {"potions"}, "potions"),
        [250951] = Entry("Caustic Smog Potion", {"potions"}, "potions"),
        [250950] = Entry("Potion of Venomous Blood", {"potions"}, "potions"),
        [13461] = Entry("Greater Arcane Protection Potion", {"potions"}, "potions"),
        [13457] = Entry("Greater Fire Protection Potion", {"potions"}, "potions"),
        [13456] = Entry("Greater Frost Protection Potion", {"potions"}, "potions"),
        [13460] = Entry("Greater Holy Protection Potion", {"potions"}, "potions"),
        [13458] = Entry("Greater Nature Protection Potion", {"potions"}, "potions"),
        [13459] = Entry("Greater Shadow Protection Potion", {"potions"}, "potions"),
        [20008] = Entry("Living Action Potion", {"potions"}, "potions"),
        [5634] = Entry("Free Action Potion", {"potions"}, "potions"),
        [3387] = Entry("Limited Invulnerability Potion", {"potions"}, "potions"),
        [2459] = Entry("Swiftness Potion", {"potions"}, "potions"),
        [9036] = Entry("Magic Resistance Potion", {"potions"}, "potions"),
        [9224] = Entry("Elixir of Demonslaying", {"utility"}, "utility",
            nil, "Short situational effect; not totaled."),
        [9088] = Entry("Gift of Arthas", {"utility"}, "utility",
            nil, "Shadow resistance and damage-taken debuff; not totaled."),
        [247755] = Entry("Elixir of Minor Force", {"physical"}, "physical",
            { physical = 1 }, "Stacking unverified.", "+1 physical dmg"),
        [5206] = Entry("Bogling Root", {"physical"}, "physical",
            { physical = 1 }, "Quest item; availability and stacking unverified.", "+1 physical dmg (10 min)"),
        [12457] = Entry("Juju Chill", {"utility"}, "utility"),
        [12455] = Entry("Juju Ember", {"utility"}, "utility"),
        [12459] = Entry("Juju Escape", {"utility"}, "utility"),
        [12450] = Entry("Juju Flurry", {"utility"}, "utility"),
        [11951] = Entry("Whipper Root Tuber", {"recovery"}, "recovery"),
        [11952] = Entry("Night Dragon's Breath", {"recovery"}, "recovery"),
        [7676] = Entry("Thistle Tea", {"recovery"}, "recovery"),
        [14530] = Entry("Heavy Runecloth Bandage", {"recovery"}, "recovery"),
        [10646] = Entry("Goblin Sapper Charge", {"explosives"}, "explosives"),
        [15993] = Entry("Thorium Grenade", {"explosives"}, "explosives"),
        [18641] = Entry("Dense Dynamite", {"explosives"}, "explosives"),
        [18588] = Entry("Ez-Thro Dynamite II", {"explosives"}, "explosives"),
        [250081] = Entry("Clam Linguine", {"food:sta"}, "food", { sta = 20 }),
        [250068] = Entry("Savory Turtle Stew", {"food:sta"}, "food", { sta = 20 }),
        [250071] = Entry("Steaming Stag Steak", {"food:str"}, "food", { str = 20 }),
        [250066] = Entry("Soaring Pamplona", {"food:int"}, "food", { int = 20 }),
        [13933] = Entry("Lobster Stew", {"food:spell"}, "food", { spell = 28 }),
    },
    itemOrder = {
        13452, 9187, 250328, 250350, 12451, 250351, 9206, 13453, 12460, 12820,
        246948, 9179, 13447, 13445, 13454, 250341, 13512, 13510, 13511, 8412,
        8410, 250069, 250072, 250070, 250071, 13934, 13932, 250081, 250068, 250067, 250066,
        249876, 13928, 286152, 13935, 13933, 13931, 249870, 21151, 12217,
        12404, 12643, 18262, 20749, 20748, 13444, 13446, 12662, 20520, 250337,
        250338, 250348, 250347, 250335, 250329, 3826, 250336, 250333, 250343, 21546, 9264,
        17708, 6373, 13513, 13506, 274273, 274274, 274275, 274276, 8411, 8423,
        8424, 20750, 20747, 250943, 250937,
        250949, 13455, 13442, 250955, 250954, 20002, 241650, 250953, 250951, 250950,
        13461, 13457, 13456, 13460, 13458, 13459, 20008, 5634, 3387, 2459,
        9036, 9224, 9088, 247755, 5206, 12457, 12455, 12459, 12450, 11951,
        11952, 7676, 14530, 10646, 15993, 18641, 18588,
    },
    statOrder = {
        {"agi", "AGI"}, {"str", "STR"}, {"sta", "STA"}, {"int", "INT"},
        {"spi", "SPI"}, {"crit", "Crit", "%"}, {"meleeCrit", "Melee Crit", "%"}, {"spellCrit", "Spell Crit", "%"},
        {"hit", "Hit", "%"}, {"expertise", "Dodge/Parry reduction", "%"}, {"haste", "Haste", "%"}, {"weaponDamage", "Weapon dmg"}, {"ap", "AP"},
        {"armor", "Armor"}, {"physical", "Physical dmg"}, {"spell", "SP"}, {"heal", "Healing"},
        {"mp5", "MP5"}, {"hp5", "HP5"}, {"health", "HP"}, {"mana", "Mana"},
        {"nature", "Nature SP"}, {"holy", "Holy SP"}, {"shadow", "Shadow SP"},
        {"frost", "Frost SP"}, {"fire", "Fire SP"}, {"resist", "All Resist"},
        {"speed", "Movement speed", "%"},
    },
}

-- Forever database export (2026-12-30; client data, not phase availability). Existing entries retain
-- their display groups and advisory notes; these records add level and
-- exact buff identity. Rank families compare like-for-like effects only.
-- ID, name, level, layer, group, stats, aura, enchant, dynamic food aura,
-- rank family, strength, optional detail, verified XP-granting use spell.
-- Food XP is confirmed by the Forever use-spell tooltip, not inferred
-- from the aura's stat effects. The 52 distinct nutritious use spells
-- were checked against https://www.wowhead.com/forever/spell=<spellID>.
-- Legacy 19705/19710, Dirge's Chops and Filet o' Flank have no XP bonus.
local leveling = {
    { 5997, "Elixir of Minor Defense", 1, "elixir", "armor", { armor = 50 }, 673, nil, nil, "elixir:armor", 50 },
    { 247755, "Elixir of Minor Force", 1, "elixir", "utility", nil, 1245249 },
    { 2454, "Elixir of Minor Strength", 1, "elixir", "str", { str = 4 }, 2367, nil, nil, "elixir:str", 4 },
    { 247754, "Minor Arcane Elixir", 1, "elixir", "spell", { spell = 5 }, 1245244, nil, nil, "elixir:spell", 5 },
    { 3382, "Minor Troll's Blood Elixir", 1, "elixir", "hp5", { hp5 = 2 }, 3219, nil, nil, "elixir:hp5", 2 },
    { 2457, "Elixir of Minor Agility", 2, "elixir", "agi", { agi = 4 }, 2374, nil, nil, "elixir:agi", 4 },
    { 2458, "Elixir of Minor Fortitude", 2, "elixir", "health", { health = 27 }, 2378, nil, nil, "elixir:health", 27 },
    { 250344, "Elixir of Minor Spirit", 5, "elixir", "spi", { spi = 3 }, 1250974, nil, nil, "elixir:spi", 3 },
    { 250330, "Minor Cleric's Elixir", 5, "elixir", "heal", { heal = 10 }, 1250922, nil, nil, "elixir:heal", 10 },
    { 250339, "Minor Mageblood Elixir", 5, "elixir", "mp5", { mp5 = 3 }, 1250942, nil, nil, "elixir:mp5", 3 },
    { 3383, "Elixir of Wisdom", 10, "elixir", "int", { int = 3 }, 3166, nil, nil, "elixir:int", 3 },
    { 3388, "Lesser Troll's Blood Elixir", 15, "elixir", "hp5", { hp5 = 6 }, 3222, nil, nil, "elixir:hp5", 6 },
    { 3389, "Elixir of Lesser Defense", 16, "elixir", "armor", { armor = 150 }, 3220, nil, nil, "elixir:armor", 150 },
    { 6373, "Elixir of Fire Power", 18, "elixir", "utility", nil, 7844 },
    { 3390, "Elixir of Lesser Agility", 18, "elixir", "agi", { agi = 8 }, 3160, nil, nil, "elixir:agi", 8 },
    { 3391, "Elixir of Ogre Strength", 20, "elixir", "str", { str = 8 }, 3164, nil, nil, "elixir:str", 8 },
    { 3825, "Elixir of Lesser Fortitude", 25, "elixir", "health", { health = 120 }, 3593, nil, nil, "elixir:health", 120 },
    { 250353, "Elixir of Lesser Intellect", 25, "elixir", "int", { int = 6 }, 1250988, nil, nil, "elixir:int", 6 },
    { 250345, "Elixir of Lesser Spirit", 25, "elixir", "spi", { spi = 6 }, 1250976, nil, nil, "elixir:spi", 6 },
    { 250342, "Lesser Arcane Elixir", 25, "elixir", "spell", { spell = 15 }, 1250971, nil, nil, "elixir:spell", 15 },
    { 250331, "Lesser Cleric's Elixir", 25, "elixir", "heal", { heal = 20 }, 1250924, nil, nil, "elixir:heal", 20 },
    { 250340, "Lesser Mageblood Elixir", 25, "elixir", "mp5", { mp5 = 6 }, 1250944, nil, nil, "elixir:mp5", 6 },
    { 3826, "Troll's Blood Elixir", 26, "elixir", "hp5", { hp5 = 12 }, 3223, nil, nil, "elixir:hp5", 12 },
    { 8949, "Elixir of Agility", 27, "elixir", "agi", { agi = 15 }, 11328, nil, nil, "elixir:agi", 15 },
    { 17708, "Elixir of Frost Power", 28, "elixir", "utility", nil, 21920 },
    { 8951, "Elixir of Defense", 29, "elixir", "armor", { armor = 250 }, 11349, nil, nil, "elixir:armor", 250 },
    { 9155, "Arcane Elixir", 37, "elixir", "spell", { spell = 20 }, 11390, nil, nil, "elixir:spell", 20 },
    { 9179, "Elixir of Greater Intellect", 37, "elixir", "int", { int = 25 }, 11396, nil, nil, "elixir:int", 25 },
    { 9187, "Elixir of Greater Agility", 38, "elixir", "agi", { agi = 25 }, 11334, nil, nil, "elixir:agi", 25 },
    { 13447, "Elixir of the Sages", 38, "elixir", "utility", nil, 17535 },
    { 9088, "Gift of Arthas", 38, "elixir", "utility", nil, 11371 },
    { 21546, "Elixir of Holy Power", 40, "elixir", "utility", nil, 1310077 },
    { 9264, "Elixir of Shadow Power", 40, "elixir", "utility", nil, 11474 },
    { 20007, "Mageblood Elixir", 40, "elixir", "mp5", { mp5 = 12 }, 24363, nil, nil, "elixir:mp5", 12 },
    { 9224, "Potion of Demon Slaying", 40, "elixir", "utility", nil, 11406 },
    { 13445, "Elixir of Greater Defense", 43, "elixir", "armor", { armor = 450 }, 11348, nil, nil, "elixir:armor", 450 },
    { 250332, "Cleric's Elixir", 45, "elixir", "heal", { heal = 30 }, 1250925, nil, nil, "elixir:heal", 30 },
    { 246948, "Distilled Firewater", 45, "elixir", "utility", nil, 17038 },
    { 13453, "Elixir of Brute Force", 45, "elixir", "utility", nil, 17537 },
    { 250334, "Elixir of Fortitude", 45, "elixir", "health", { health = 200 }, 1250928, nil, nil, "elixir:health", 200 },
    { 250354, "Elixir of Intellect", 45, "elixir", "int", { int = 10 }, 1250989, nil, nil, "elixir:int", 10 },
    { 250346, "Elixir of Spirit", 45, "elixir", "spi", { spi = 10 }, 1250978, nil, nil, "elixir:spi", 10 },
    { 250349, "Elixir of Strength", 45, "elixir", "str", { str = 10 }, 1250984, nil, nil, "elixir:str", 10 },
    { 12820, "Winterfall Firewater", 45, "elixir", "utility", nil, 17038 },
    { 13452, "Elixir of the Mongoose", 46, "elixir", "utility", nil, 17538 },
    { 13454, "Greater Arcane Elixir", 47, "elixir", "spell", { spell = 35 }, 17539, nil, nil, "elixir:spell", 35 },
    { 9206, "Elixir of Greater Strength", 48, "elixir", "str", { str = 25 }, 11405, nil, nil, "elixir:str", 25 },
    { 250328, "Elixir of Cunning", 55, "elixir", "utility", nil, 1250918 },
    { 250350, "Elixir of Ferocity", 55, "elixir", "utility", nil, 1250985 },
    { 250335, "Elixir of Greater Fortitude", 55, "elixir", "health", { health = 400 }, 1250931, nil, nil, "elixir:health", 400 },
    { 250347, "Elixir of Greater Spirit", 55, "elixir", "spi", { spi = 18 }, 1250979, nil, nil, "elixir:spi", 18 },
    { 250343, "Elixir of Nature Power", 55, "elixir", "utility", nil, 1250972 },
    { 250338, "Elixir of Sages", 55, "elixir", "utility", nil, 1250941 },
    { 250336, "Elixir of Wicked Regeneration", 55, "elixir", "utility", nil, 1250932 },
    { 250351, "Elixir of the Grizzly", 55, "elixir", "utility", nil, 1250986 },
    { 250337, "Elixir of the Owl", 55, "elixir", "utility", nil, 1250940 },
    { 250329, "Elixir of the Phalanx", 55, "elixir", "utility", nil, 1250920 },
    { 250348, "Elixir of the Whale", 55, "elixir", "utility", nil, 1250981 },
    { 250333, "Greater Cleric's Elixir", 55, "elixir", "heal", { heal = 40 }, 1250926, nil, nil, "elixir:heal", 40 },
    { 250341, "Greater Mageblood Elixir", 55, "elixir", "mp5", { mp5 = 20 }, 1250948, nil, nil, "elixir:mp5", 20 },
    { 13513, "Flask of Chromatic Resistance", 50, "flask", "flask", nil, 17629 },
    { 13511, "Flask of Distilled Wisdom", 50, "flask", "flask", nil, 17627 },
    { 13506, "Flask of Petrification", 50, "flask", "flask", nil, 17624 },
    { 13512, "Flask of Supreme Power", 50, "flask", "flask", nil, 17628 },
    { 13510, "Flask of the Titans", 50, "flask", "flask", nil, 17626 },
    { 274273, "Flask of Natural Accuracy", 55, "flask", "flask", nil, 1293740 },
    { 274274, "Flask of Natural Aggression", 55, "flask", "flask", nil, 1293741 },
    { 274275, "Flask of Natural Precision", 55, "flask", "flask", nil, 1293742 },
    { 274276, "Flask of Natural Swiftness", 55, "flask", "flask", nil, 1293743 },
    { 21151, "Rumsey Rum Black Label", 0, "alcohol", "alcohol", { sta = 15 }, 25804, nil, nil, "alcohol:sta", 15 },
    { 21114, "Rumsey Rum Dark", 0, "alcohol", "alcohol", { sta = 10 }, 25722, nil, nil, "alcohol:sta", 10 },
    { 20709, "Rumsey Rum Light", 0, "alcohol", "alcohol", { sta = 5 }, 25037, nil, nil, "alcohol:sta", 5 },
    { 2888, "Beer Basted Boar Ribs", 1, "food", "food:str", { str = 1 }, nil, nil, 1248422, "food:str", 1, nil, 1248380 },
    { 5525, "Boiled Clams", 1, "food", "food:sta", { sta = 1 }, nil, nil, 1248406, "food:sta", 1, nil, 1248377 },
    { 6290, "Brilliant Smallfish", 1, "food", "food:ap", { ap = 2 }, nil, nil, 1249519, "food:ap", 2, nil, 1249500 },
    { 2682, "Cooked Crab Claw", 1, "food", "food:int", { int = 1 }, nil, nil, 1248421, "food:int", 1, nil, 1248379 },
    { 12224, "Crispy Bat Wing", 1, "food", "food:int", { int = 1 }, nil, nil, 1248421, "food:int", 1, nil, 1248379 },
    { 6888, "Herb Baked Egg", 1, "food", "food:sta", { sta = 1 }, nil, nil, 1248406, "food:sta", 1, nil, 1248377 },
    { 5472, "Kaldorei Spider Kabob", 1, "food", "food:sta", { sta = 1 }, nil, nil, 1248406, "food:sta", 1, nil, 1248377 },
    { 3663, "Murloc Fin Soup", 1, "food", "food:sta", { sta = 3 }, nil, nil, 1248406, "food:sta", 3, nil, 1248381 },
    { 249865, "Peace Tea", 1, "food", "food:heal", { heal = 2 }, nil, nil, 1249927, "food:heal", 2, nil, 1249920 },
    { 2681, "Roasted Boar Meat", 1, "food", "food:str", { str = 1 }, nil, nil, 1248422, "food:str", 1, nil, 1248380 },
    { 5474, "Roasted Kodo Meat", 1, "food", "food:sta", { sta = 1 }, nil, nil, 1248406, "food:sta", 1, nil, 1248377 },
    { 787, "Slitherskin Mackerel", 1, "food", "food:ap", { ap = 6 }, nil, nil, 1249519, "food:ap", 6, nil, 1249503 },
    { 6890, "Smoked Bear Meat", 1, "food", "food:str", { str = 1 }, nil, nil, 1248422, "food:str", 1, nil, 1248380 },
    { 2680, "Spiced Wolf Meat", 1, "food", "food:agi", { agi = 1 }, nil, nil, 1248420, "food:agi", 1, nil, 1248378 },
    { 5477, "Strider Stew", 1, "food", "food:int", { int = 1 }, nil, nil, 1248421, "food:int", 1, nil, 1248379 },
    { 250079, "Tasty Raptor Bites", 1, "food", "food:int", { int = 1 }, nil, nil, 1248421, "food:int", 1, nil, 1248379 },
    { 249871, "Venomous Smoothie", 1, "food", "food:spi", { spi = 1 }, nil, nil, 1249926, "food:spi", 1, nil, 1249914 },
    { 3726, "Big Bear Steak", 5, "food", "food:str", { str = 3 }, nil, nil, 1248422, "food:str", 3, nil, 1248384 },
    { 3220, "Blood Sausage", 5, "food", "food:str", { str = 3 }, nil, nil, 1248422, "food:str", 3, nil, 1248384 },
    { 250080, "Breakfast Omelette", 5, "food", "food:sta", { sta = 3 }, nil, nil, 1248406, "food:sta", 3, nil, 1248381 },
    { 12213, "Carrion Surprise", 5, "food", "food:sta", { sta = 3 }, nil, nil, 1248406, "food:sta", 3, nil, 1248381 },
    { 5526, "Clam Chowder", 5, "food", "food:sta", { sta = 3 }, nil, nil, 1248406, "food:sta", 3, nil, 1248381 },
    { 2684, "Coyote Steak", 5, "food", "food:agi", { agi = 3 }, nil, nil, 1248420, "food:agi", 3, nil, 1248382 },
    { 2683, "Crab Cake", 5, "food", "food:int", { int = 3 }, nil, nil, 1248421, "food:int", 3, nil, 1248383 },
    { 5479, "Crispy Lizard Tail", 5, "food", "food:sta", { sta = 3 }, nil, nil, 1248406, "food:sta", 3, nil, 1248381 },
    { 3662, "Crocolisk Steak", 5, "food", "food:agi", { agi = 3 }, nil, nil, 1248420, "food:agi", 3, nil, 1248382 },
    { 2687, "Dry Pork Ribs", 5, "food", "food:str", { str = 3 }, nil, nil, 1248422, "food:str", 3, nil, 1248384 },
    { 724, "Goretusk Liver Pie", 5, "food", "food:str", { str = 3 }, nil, nil, 1248422, "food:str", 3, nil, 1248384 },
    { 4592, "Longjaw Mud Snapper", 5, "food", "food:ap", { ap = 10 }, nil, nil, 1249519, "food:ap", 10, nil, 1249506 },
    { 263512, "Pincer Bites", 5, "food", "food:int", { int = 1 }, nil, nil, 1248421, "food:int", 1, nil, 1248379 },
    { 5095, "Rainbow Fin Albacore", 5, "food", "food:spell", { spell = 1 }, nil, nil, 1249520, "food:spell", 1, nil, 1249501 },
    { 1082, "Redridge Goulash", 5, "food", "food:int", { int = 3 }, nil, nil, 1248421, "food:int", 3, nil, 1248383 },
    { 249866, "Royal Tea", 5, "food", "food:heal", { heal = 7 }, nil, nil, 1249927, "food:heal", 7, nil, 1249921 },
    { 263509, "Skywall Souffle", 5, "food", "food:sta", { sta = 1 }, nil, nil, 1248406, "food:sta", 1, nil, 1248377 },
    { 249872, "Slimy Smoothie", 5, "food", "food:spi", { spi = 3 }, nil, nil, 1249926, "food:spi", 3, nil, 1249915 },
    { 250077, "Twice-Spiced Raptor Slice", 5, "food", "food:int", { int = 3 }, nil, nil, 1248421, "food:int", 3, nil, 1248383 },
    { 21072, "Smoked Sagefish", 10, "food", "food:spell", { spell = 4 }, nil, nil, 1249520, "food:spell", 4, nil, 1249504 },
    { 3664, "Crocolisk Gumbo", 15, "food", "food:agi", { agi = 5 }, nil, nil, 1248420, "food:agi", 5, nil, 1248387 },
    { 3665, "Curiously Tasty Omelet", 15, "food", "food:sta", { sta = 5 }, nil, nil, 1248406, "food:sta", 5, nil, 1248386 },
    { 5527, "Goblin Deviled Clams", 15, "food", "food:sta", { sta = 5 }, nil, nil, 1248406, "food:sta", 5, nil, 1248386 },
    { 3666, "Gooey Spider Cake", 15, "food", "food:sta", { sta = 5 }, nil, nil, 1248406, "food:sta", 5, nil, 1248386 },
    { 3727, "Hot Lion Chops", 15, "food", "food:agi", { agi = 5 }, nil, nil, 1248420, "food:agi", 5, nil, 1248387 },
    { 5480, "Lean Venison", 15, "food", "food:str", { str = 5 }, nil, nil, 1248422, "food:str", 5, nil, 1248389 },
    { 12209, "Lean Wolf Steak", 15, "food", "food:agi", { agi = 5 }, nil, nil, 1248420, "food:agi", 5, nil, 1248387 },
    { 249873, "Mrrggl Smrrthle", 15, "food", "food:spi", { spi = 5 }, nil, nil, 1249926, "food:spi", 5, nil, 1249916 },
    { 12214, "Mystery Stew", 15, "food", "food:sta", { sta = 5 }, nil, nil, 1248406, "food:sta", 5, nil, 1248386 },
    { 12210, "Roast Raptor", 15, "food", "food:int", { int = 5 }, nil, nil, 1248421, "food:int", 5, nil, 1248388 },
    { 249867, "Root Tea", 15, "food", "food:heal", { heal = 11 }, nil, nil, 1249927, "food:heal", 11, nil, 1249922 },
    { 1017, "Seasoned Wolf Kabob", 15, "food", "food:agi", { agi = 5 }, nil, nil, 1248420, "food:agi", 5, nil, 1248387 },
    { 3729, "Soothing Turtle Bisque", 15, "food", "food:sta", { sta = 5 }, nil, nil, 1248406, "food:sta", 5, nil, 1248386 },
    { 2685, "Succulent Pork Ribs", 15, "food", "food:str", { str = 5 }, nil, nil, 1248422, "food:str", 5, nil, 1248389 },
    { 4457, "Barbecued Buzzard Wing", 25, "food", "food:int", { int = 10 }, nil, nil, 1248421, "food:int", 10, nil, 1248392 },
    { 250074, "Bear Brisket", 25, "food", "food:str", { str = 10 }, nil, nil, 1248422, "food:str", 10, nil, 1248393 },
    { 274971, "Briny Seafood Stew", 25, "food", "food:spell", { spell = 14 }, nil, nil, 1249520, "food:spell", 14, nil, 1249510 },
    { 249874, "Calcified Smoothie", 25, "food", "food:spi", { spi = 10 }, nil, nil, 1249926, "food:spi", 10, nil, 1249917 },
    { 12217, "Dragonbreath Chili", 25, "utility", "food:other", nil, 15852 },
    { 6038, "Giant Clam Scorcho", 25, "food", "food:sta", { sta = 10 }, nil, nil, 1248406, "food:sta", 10, nil, 1248390 },
    { 250078, "Giant Scrambled Eggs", 25, "food", "food:sta", { sta = 10 }, nil, nil, 1248406, "food:sta", 10, nil, 1248390 },
    { 20074, "Heavy Crocolisk Stew", 25, "food", "food:agi", { agi = 10 }, nil, nil, 1248420, "food:agi", 10, nil, 1248391 },
    { 12215, "Heavy Kodo Stew", 25, "food", "food:sta", { sta = 10 }, nil, nil, 1248406, "food:sta", 10, nil, 1248390 },
    { 13851, "Hot Wolf Ribs", 25, "food", "food:agi", { agi = 10 }, nil, nil, 1248420, "food:agi", 10, nil, 1248391 },
    { 8364, "Mithril Head Trout", 25, "food", "food:ap", { ap = 20 }, nil, nil, 1249519, "food:ap", 20, nil, 1249509 },
    { 274976, "Plain Ol' Paletusk", 25, "food", "food:str", { str = 10 }, nil, nil, 1248422, "food:str", 10, nil, 1248393 },
    { 250073, "Raging Raptor Ribs", 25, "food", "food:int", { int = 10 }, nil, nil, 1248421, "food:int", 10, nil, 1248392 },
    { 12216, "Spiced Chili Crab", 25, "food", "food:int", { int = 10 }, nil, nil, 1248421, "food:int", 10, nil, 1248392 },
    { 3728, "Tasty Lion Steak", 25, "food", "food:agi", { agi = 10 }, nil, nil, 1248420, "food:agi", 10, nil, 1248391 },
    { 249868, "Triage Tea", 25, "food", "food:heal", { heal = 22 }, nil, nil, 1249927, "food:heal", 22, nil, 1249923 },
    { 21217, "Sagefish Delight", 30, "food", "food:spell", { spell = 7 }, nil, nil, 1249520, "food:spell", 7, nil, 1249507 },
    { 13927, "Cooked Glossy Mightfish", 35, "food", "food:ap", { ap = 30 }, nil, nil, 1249519, "food:ap", 30, nil, 1249512 },
    { 13928, "Grilled Squid", 35, "food", "food:crit", { crit = 1 }, nil, nil, 1249523, "food:crit", 1, nil, 1249522 },
    { 13929, "Hot Smoked Bass", 35, "food", "food:crit", { crit = 1 }, nil, nil, 1249523, "food:crit", 1, nil, 1249522 },
    { 12212, "Jungle Stew", 35, "food", "food:agi", { agi = 15 }, nil, nil, 1248420, "food:agi", 15, nil, 1248395 },
    { 12218, "Monster Omelet", 35, "food", "food:sta", { sta = 15 }, nil, nil, 1248406, "food:sta", 15, nil, 1248394 },
    { 13931, "Nightfin Soup", 35, "food", "food:spell", { spell = 22 }, nil, nil, 1249520, "food:spell", 22, nil, 1249513 },
    { 286152, "Plated Armorfish", 35, "food", "food:armor", { armor = 150 }, nil, nil, 1319310, "food:armor", 150, nil, 1319311 },
    { 13932, "Poached Sunscale Salmon", 35, "food", "food:ap", { ap = 40 }, nil, nil, 1249519, "food:ap", 40, nil, 1249515 },
    { 250076, "Raptor Rouladen", 35, "food", "food:int", { int = 15 }, nil, nil, 1248421, "food:int", 15, nil, 1248396 },
    { 18254, "Runn Tum Tuber Surprise", 35, "food", "food:int", { int = 15 }, nil, nil, 1248421, "food:int", 15, nil, 1248396 },
    { 250065, "Savory Stag Sliders", 35, "food", "food:str", { str = 15 }, nil, nil, 1248422, "food:str", 15, nil, 1248397 },
    { 249875, "Spicy Smoothie", 35, "food", "food:spi", { spi = 15 }, nil, nil, 1249926, "food:spi", 15, nil, 1249918 },
    { 17222, "Spider Sausage", 35, "food", "food:sta", { sta = 15 }, nil, nil, 1248406, "food:sta", 15, nil, 1248394 },
    { 6887, "Spotted Yellowtail", 35, "food", "food:spell", { spell = 22 }, nil, nil, 1249520, "food:spell", 22, nil, 1249513 },
    { 249869, "Sunny Tea", 35, "food", "food:heal", { heal = 33 }, nil, nil, 1249927, "food:heal", 33, nil, 1249924 },
    { 18045, "Tender Wolf Steak", 35, "food", "food:agi", { agi = 15 }, nil, nil, 1248420, "food:agi", 15, nil, 1248395 },
    { 16766, "Undermine Clam Chowder", 35, "food", "food:sta", { sta = 15 }, nil, nil, 1248406, "food:sta", 15, nil, 1248394 },
    { 13935, "Baked Salmon", 45, "food", "food:spell", { spell = 28 }, nil, nil, 1249520, "food:spell", 28, nil, 1249516 },
    { 250067, "Bat Hachee", 45, "food", "food:int", { int = 20 }, nil, nil, 1248421, "food:int", 20, nil, 1248400 },
    { 250070, "Bear Bruscitti", 45, "food", "food:str", { str = 20 }, nil, nil, 1248422, "food:str", 20, nil, 1248401 },
    { 250081, "Clam Linguine", 45, "food", "food:sta", { sta = 20 }, nil, nil, 1248406, "food:sta", 20, nil, 1248398 },
    { 250069, "Flank au Poivre", 45, "food", "food:agi", { agi = 20 }, nil, nil, 1248420, "food:agi", 20, nil, 1248399 },
    { 13933, "Lobster Stew", 45, "food", "food:spell", { spell = 28 }, nil, nil, 1249520, "food:spell", 28, nil, 1249516 },
    { 13934, "Mightfish Steak", 45, "food", "food:ap", { ap = 40 }, nil, nil, 1249519, "food:ap", 40, nil, 1249515 },
    { 250075, "Prehistoric Pulled Raptor", 45, "food", "food:int", { int = 20 }, nil, nil, 1248421, "food:int", 20, nil, 1248400 },
    { 249870, "Sage's Tea", 45, "food", "food:heal", { heal = 44 }, nil, nil, 1249927, "food:heal", 44, nil, 1249925 },
    { 250068, "Savory Turtle Stew", 45, "food", "food:sta", { sta = 20 }, nil, nil, 1248406, "food:sta", 20, nil, 1248398 },
    { 20452, "Smoked Desert Dumplings", 45, "food", "food:str", { str = 20 }, nil, nil, 1248422, "food:str", 20, nil, 1248401 },
    { 250066, "Soaring Pamplona", 45, "food", "food:int", { int = 20 }, nil, nil, 1248421, "food:int", 20, nil, 1248400 },
    { 250071, "Steaming Stag Steak", 45, "food", "food:str", { str = 20 }, nil, nil, 1248422, "food:str", 20, nil, 1248401 },
    { 250072, "Swiftstrike Steak", 45, "food", "food:agi", { agi = 20 }, nil, nil, 1248420, "food:agi", 20, nil, 1248399 },
    { 249876, "Wicked Smoothie", 45, "food", "food:spi", { spi = 20 }, nil, nil, 1249926, "food:spi", 20, nil, 1249919 },
    { 733, "Westfall Stew", 5, "food", "food:speed", { speed = 15 }, 1248688, nil, nil, "food:speed:westfall", 15, nil, 1248687 },
    { 267341, "Sweetpaw Jam", 55, "food", "food:speed", { speed = 15 }, 1294007, nil, nil, "food:speed:hyjal", 15, nil, 1294006 },
    { 2862, "Rough Sharpening Stone", 1, "weapon", "weapon", { weaponDamage = 2 }, nil, 40, nil, "weapon:sharp", 2 },
    { 2863, "Coarse Sharpening Stone", 5, "weapon", "weapon", { weaponDamage = 3 }, nil, 13, nil, "weapon:sharp", 3 },
    { 2871, "Heavy Sharpening Stone", 15, "weapon", "weapon", { weaponDamage = 4 }, nil, 14, nil, "weapon:sharp", 4 },
    { 7964, "Solid Sharpening Stone", 25, "weapon", "weapon", { weaponDamage = 6 }, nil, 483, nil, "weapon:sharp", 6 },
    { 12404, "Dense Sharpening Stone", 35, "weapon", "weapon", { weaponDamage = 8 }, nil, 1643, nil, "weapon:sharp", 8 },
    { 3239, "Rough Weightstone", 1, "weapon", "weapon", { weaponDamage = 2 }, nil, 19, nil, "weapon:blunt", 2 },
    { 3240, "Coarse Weightstone", 5, "weapon", "weapon", { weaponDamage = 3 }, nil, 20, nil, "weapon:blunt", 3 },
    { 3241, "Heavy Weightstone", 15, "weapon", "weapon", { weaponDamage = 4 }, nil, 21, nil, "weapon:blunt", 4 },
    { 7965, "Solid Weightstone", 25, "weapon", "weapon", { weaponDamage = 6 }, nil, 484, nil, "weapon:blunt", 6 },
    { 12643, "Dense Weightstone", 35, "weapon", "weapon", { weaponDamage = 8 }, nil, 1703, nil, "weapon:blunt", 8 },
    { 20744, "Minor Wizard Oil", 5, "weapon", "weapon", { spell = 8, heal = 8 }, nil, 2623, nil, "weapon:wizard", 8 },
    { 20746, "Lesser Wizard Oil", 30, "weapon", "weapon", { spell = 16, heal = 16 }, nil, 2626, nil, "weapon:wizard", 16 },
    { 20750, "Wizard Oil", 40, "weapon", "weapon", { spell = 24, heal = 24 }, nil, 2627, nil, "weapon:wizard", 24 },
    { 20749, "Brilliant Wizard Oil", 45, "weapon", "weapon", { spell = 36, heal = 36, spellCrit = 1 }, nil, 2628, nil, "weapon:wizard", 36 },
    { 20745, "Minor Mana Oil", 20, "weapon", "weapon", { mp5 = 5, heal = 10 }, nil, 2624, nil, "weapon:mana", 5 },
    { 20747, "Lesser Mana Oil", 40, "weapon", "weapon", { mp5 = 10, heal = 20 }, nil, 2625, nil, "weapon:mana", 10 },
    { 20748, "Brilliant Mana Oil", 45, "weapon", "weapon", { mp5 = 15, heal = 30 }, nil, 2629, nil, "weapon:mana", 15 },
    { 18262, "Elemental Sharpening Stone", 50, "weapon", "weapon", { meleeCrit = 2 }, nil, 2506 },
    { 3824, "Shadow Oil", 24, "weapon", "weapon", nil, nil, 25, nil, nil, nil, "Shadow Bolt proc" },
    { 3829, "Frost Oil", 30, "weapon", "weapon", nil, nil, 26, nil, nil, nil, "Frostbolt proc" },
    { 228980, "Conductive Shield Coating", 40, "weapon", "weapon", { spell = 24, heal = 24 }, nil, 7602, nil, "weapon:shield", 24 },
    { 232611, "Magnificent Trollshine", 45, "weapon", "weapon", { spell = 36, heal = 36, spellCrit = 1 }, nil, 7644, nil, "weapon:shield", 36 },
    { 23123, "Blessed Wizard Oil", 50, "weapon", "weapon", nil, nil, 2685, nil, nil, nil, "+60 SP vs Undead" },
    { 23122, "Consecrated Sharpening Stone", 50, "weapon", "weapon", nil, nil, 2684, nil, nil, nil, "+100 AP vs Undead" },
}
for _, row in ipairs(leveling) do
    local id = row[1]
    local item = Catalogue.items[id]
    if not item then
        item = Entry(row[2], {row[5]}, row[4], row[6], nil, row[12])
        Catalogue.items[id] = item
        Catalogue.itemOrder[#Catalogue.itemOrder + 1] = id
    elseif row[6] then
        item.stats = row[6]
    end
    item.requiredLevel = row[3]
    item.auraID, item.enchantID, item.foodAuraID = row[7], row[8], row[9]
    item.rankFamily, item.rankStrength = row[10], row[11]
    item.xpUseSpellID = row[13]
    item.xpBonus = item.xpUseSpellID and 5 or nil
    if id == 733 then
        item.classNote = "Movement speed only in Westfall."
    elseif id == 267341 then
        item.classNote = "Movement speed only in Hyjal."
    end
end

UI.Consumables = Catalogue

-- The documented one-buff categories and straightforward alternatives
-- may replace each other. Mixed-stat overlaps remain advisory until tested.
local exclusiveLayers = { flask = true, food = true, blasted = true, alcohol = true }
local exclusiveSets = {
    { [13452] = true, [9187] = true },
    { [12451] = true, [9206] = true },
    { [250351] = true, [9206] = true },
    { [12460] = true, [12820] = true, [246948] = true },
    { [250337] = true, [9179] = true },
    { [250338] = true, [250348] = true, [250347] = true },
}

function Catalogue:GetConflict(a, b)
    if a == b then return nil end
    local left, right = self.items[a], self.items[b]
    if not left or not right then return nil end
    if (a == 5206 and b == 247755) or (a == 247755 and b == 5206) then
        return "unknown", "Physical damage buff stacking unverified."
    end
    if left.layer == right.layer then
        if left.layer == "elixir" and left.rankFamily
            and left.rankFamily == right.rankFamily then
            return "exclusive", "Alternative rank."
        end
        local layer = left.layer
        if exclusiveLayers[layer] then
            return "exclusive", "One buff from this group."
        elseif layer == "potions" or layer == "runes" then
            return "cooldown", "Shared cooldown."
        elseif layer == "weapon" then
            return "unknown", "One enhancement per weapon; hand not assigned."
        end
        for _, set in ipairs(exclusiveSets) do
            if set[a] and set[b] then
                return "exclusive", "Alternative buff."
            end
        end
        if layer == "elixir" then
            local critOverlap
            for stat in pairs(left.stats or {}) do
                if right.stats and right.stats[stat] then
                    if stat ~= "crit" then
                        return "unknown", "Stat overlap; full overwrite untested."
                    end
                    critOverlap = true
                end
            end
            if critOverlap then
                return "partial", "Only one elixir crit bonus expected."
            end
        end
    end
    return nil
end

function Catalogue:GetDetail(item)
    if item.detail then return item.detail end
    if item.layer ~= "food" and item.layer ~= "alcohol"
        and not item.rankFamily then return nil end
    local parts = {}
    for _, stat in ipairs(self.statOrder) do
        local value = item.stats and item.stats[stat[1]]
        if value then
            local label = stat[1] == "speed" and "Speed" or stat[2]
            parts[#parts + 1] = "+" .. value .. (stat[3] or "") .. " " .. label
        end
    end
    if item.xpBonus then
        parts[#parts + 1] = "+" .. item.xpBonus .. "% XP"
    end
    return #parts > 0 and table.concat(parts, " / ") or nil
end

-- Missing client item info is not proof that an item is unusable.
function Catalogue:GetRequiredLevel(id)
    local item = self.items[id]
    if not item then return nil end
    if item.requiredLevel ~= nil then return item.requiredLevel end
    if C_Item and C_Item.GetItemInfo then
        local _, _, _, _, level = UI:SafeCall(C_Item.GetItemInfo, id)
        if UI:CanAccessValue(level) and type(level) == "number" then
            return level
        end
    end
end

function Catalogue:GetPlayerLevel()
    if not UnitLevel then return nil end
    local level = UI:SafeCall(UnitLevel, "player")
    if UI:CanAccessValue(level) and type(level) == "number" and level > 0 then
        return level
    end
end

function Catalogue:IsUsable(id, level)
    if not self.items[id] then return false end
    local required = self:GetRequiredLevel(id)
    return not level or not required or required <= level
end

function Catalogue:GetRows(columns, mode, level, selected)
    local visible, best = {}, {}
    for _, id in ipairs(self.itemOrder) do
        if mode == nil or mode == "all" or self:IsUsable(id, level) then
            visible[id] = true
            local item = self.items[id]
            local family = item.rankFamily
            if family then
                best[family] = math.max(best[family] or 0, item.rankStrength)
            end
        end
    end
    if mode == "best" then
        for id in pairs(visible) do
            local item = self.items[id]
            if item.rankFamily and item.rankStrength < best[item.rankFamily]
                and not (selected and selected[id]) then
                visible[id] = nil
            end
        end
    end
    local rows = {}
    for groupIndex, group in ipairs(self.groups) do
        local row = { label = group.label, items = {} }
        for _, id in ipairs(self.itemOrder) do
            for _, key in ipairs(self.items[id].groups) do
                if visible[id] and key == group.id then
                    row.items[#row.items + 1] = id
                    break
                end
            end
        end
        local rank = {}
        for index, id in ipairs(row.items) do rank[id] = index end
        table.sort(row.items, function(a, b)
            local left, right = self.items[a].stats or {}, self.items[b].stats or {}
            local stat = group.stat or group.id
            local av, bv = left[stat] or 0, right[stat] or 0
            if av ~= bv then return av > bv end
            if av > 0 then
                local ac, bc = 0, 0
                for _ in pairs(left) do ac = ac + 1 end
                for _ in pairs(right) do bc = bc + 1 end
                if ac ~= bc then return ac > bc end
            end
            return rank[a] < rank[b]
        end)
        if #row.items > 0 then
            if columns then
                for first = 1, #row.items, columns do
                    local part = { label = first == 1 and row.label or "",
                        group = group.id, groupIndex = groupIndex,
                        start = first == 1, items = {} }
                    for i = first, math.min(first + columns - 1, #row.items) do
                        part.items[#part.items + 1] = row.items[i]
                    end
                    rows[#rows + 1] = part
                end
            else
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

function Catalogue:Toggle(selected, itemID)
    if not self.items[itemID] then return end
    if selected[itemID] then
        selected[itemID] = nil
        return
    end
    for id in pairs(selected) do
        if self:GetConflict(itemID, id) == "exclusive" then
            selected[id] = nil
        end
    end
    selected[itemID] = true
end

-- This is an estimate of modeled long-duration buffs, not a simulator of
-- aura application order. Same-layer bonuses use the largest value.
-- Unmodeled effects (e.g. procs) are flagged. Weapon bonuses estimate one enhancement per stat.
function Catalogue:Summarize(selected)
    local totals, layers, chosen = {}, {}, {}
    local warnings, incomplete = 0, false
    for _, id in ipairs(self.itemOrder) do
        if selected[id] then
            local item = self.items[id]
            for _, other in ipairs(chosen) do
                local kind = self:GetConflict(id, other)
                if kind == "unknown" or kind == "partial"
                    or kind == "exclusive" then
                    warnings = warnings + 1
                end
            end
            chosen[#chosen + 1] = id
            if item.stats then
                local layer = layers[item.layer] or {}
                layers[item.layer] = layer
                for stat, value in pairs(item.stats) do
                    layer[stat] = math.max(layer[stat] or 0, value)
                end
            elseif item.layer ~= "potions" and item.layer ~= "runes" then
                incomplete = true
            end
        end
    end
    for _, layer in pairs(layers) do
        for stat, value in pairs(layer) do
            totals[stat] = (totals[stat] or 0) + value
        end
    end
    return totals, #chosen, warnings, incomplete
end
