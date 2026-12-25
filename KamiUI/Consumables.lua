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
        { id = "food", label = "Food" },
        { id = "scroll", label = "Scroll" },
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
        [250069] = Entry("Flank au Poivre", {"food"}, "food", { agi = 20 }),
        [250072] = Entry("Swiftstrike Steak", {"food"}, "food", { agi = 20 }),
        [13931] = Entry("Nightfin Soup", {"food"}, "food", { spell = 22 }),
        [249870] = Entry("Sage's Tea", {"food"}, "food", { heal = 44 }),
        [10309] = Entry("Scroll of Agility IV", {"scroll"}, "scroll", nil,
            "Overlaps Agility buffs; stacking unverified; not totaled.", "+17 AGI"),
        [12404] = Entry("Dense Sharpening Stone", {"weapon"}, "weapon", { weaponDamage = 8 }),
        [12643] = Entry("Dense Weightstone", {"weapon"}, "weapon", { weaponDamage = 8 }),
        [18262] = Entry("Elemental Sharpening Stone", {"weapon"}, "weapon", { meleeCrit = 2 }),
        [20749] = Entry("Brilliant Wizard Oil", {"weapon"}, "weapon", { spell = 36, spellCrit = 1 }),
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
        [13932] = Entry("Poached Sunscale Salmon", {"food"}, "food", { ap = 40 }),
        [13934] = Entry("Mightfish Steak", {"food"}, "food",
            { ap = 40 }),
        [250067] = Entry("Bat Hachee", {"food"}, "food",
            { int = 20 }),
        [13935] = Entry("Baked Salmon", {"food"}, "food",
            { spell = 28 }),
        [250070] = Entry("Bear Bruscitti", {"food"}, "food",
            { str = 20 }),
        [286152] = Entry("Plated Armorfish", {"food"}, "food",
            { armor = 150 }),
        [13928] = Entry("Grilled Squid", {"food"}, "food",
            { crit = 1 }),
        [249876] = Entry("Wicked Smoothie", {"food"}, "food",
            { spi = 20 }),
        [21151] = Entry("Rumsey Rum Black Label", {"food"}, "alcohol",
            { sta = 15 }, "Separate alcohol buff; can be combined with Well Fed."),
        [12217] = Entry("Dragonbreath Chili", {"food"}, "utility",
            nil, "Separate proc; can be combined with Well Fed.", "Fire proc"),
        [10310] = Entry("Scroll of Strength IV", {"scroll"}, "scroll",
            nil, "Overlaps Strength buffs; stacking unverified; not totaled.", "+17 STR"),
        [10308] = Entry("Scroll of Intellect IV", {"scroll"}, "scroll",
            nil, "Overlaps Arcane Intellect; stacking unverified; not totaled.", "+16 INT"),
        [10307] = Entry("Scroll of Stamina IV", {"scroll"}, "scroll",
            nil, "Overlaps Power Word: Fortitude; stacking unverified; not totaled.", "+16 STA"),
        [10306] = Entry("Scroll of Spirit IV", {"scroll"}, "scroll",
            nil, "Overlaps Divine Spirit; stacking unverified; not totaled.", "+15 SPI"),
        [10305] = Entry("Scroll of Protection IV", {"scroll"}, "scroll",
            nil, "Armor buff stacking unverified; not totaled.", "+240 Armor"),
        [20750] = Entry("Wizard Oil", {"weapon"}, "weapon", { spell = 24 }),
        [20747] = Entry("Lesser Mana Oil", {"weapon"}, "weapon", { mp5 = 8 }),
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
        [250081] = Entry("Clam Linguine", {"food"}, "food", { sta = 20 }),
        [250068] = Entry("Savory Turtle Stew", {"food"}, "food", { sta = 20 }),
        [250071] = Entry("Steaming Stag Steak", {"food"}, "food", { str = 20 }),
        [250066] = Entry("Soaring Pamplona", {"food"}, "food", { int = 20 }),
        [13933] = Entry("Lobster Stew", {"food"}, "food", { spell = 28 }),
    },
    itemOrder = {
        13452, 9187, 250328, 250350, 12451, 250351, 9206, 13453, 12460, 12820,
        246948, 9179, 13447, 13445, 13454, 250341, 13512, 13510, 13511, 8412,
        8410, 250069, 250072, 250070, 250071, 13934, 13932, 250081, 250068, 250067, 250066,
        249876, 13928, 286152, 13935, 13933, 13931, 249870, 21151, 12217, 10309,
        12404, 12643, 18262, 20749, 20748, 13444, 13446, 12662, 20520, 250337,
        250338, 250348, 250347, 250335, 250329, 3826, 250336, 250333, 250343, 21546, 9264,
        17708, 6373, 13513, 13506, 274273, 274274, 274275, 274276, 8411, 8423,
        8424, 10310, 10308, 10307, 10306, 10305, 20750, 20747, 250943, 250937,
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
    },
}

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

local scrollStats = {
    [10309] = "agi", [10310] = "str", [10308] = "int",
    [10307] = "sta", [10306] = "spi", [10305] = "armor",
}

function Catalogue:GetConflict(a, b)
    if a == b then return nil end
    local left, right = self.items[a], self.items[b]
    if not left or not right then return nil end
    if (scrollStats[a] and right.stats and right.stats[scrollStats[a]])
        or (scrollStats[b] and left.stats and left.stats[scrollStats[b]]) then
        return "unknown", "Scroll stacking with this buff is unverified."
    end
    if (a == 5206 and b == 247755) or (a == 247755 and b == 5206) then
        return "unknown", "Physical damage buff stacking unverified."
    end
    if left.layer == right.layer then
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
    if item.layer ~= "food" and item.layer ~= "alcohol" then return nil end
    local parts = {}
    for _, stat in ipairs(self.statOrder) do
        local value = item.stats and item.stats[stat[1]]
        if value then
            parts[#parts + 1] = "+" .. value .. (stat[3] or "") .. " " .. stat[2]
        end
    end
    return #parts > 0 and table.concat(parts, " / ") or nil
end

function Catalogue:GetRows(columns)
    local rows = {}
    for groupIndex, group in ipairs(self.groups) do
        local row = { label = group.label, items = {} }
        for _, id in ipairs(self.itemOrder) do
            for _, key in ipairs(self.items[id].groups) do
                if key == group.id then
                    row.items[#row.items + 1] = id
                    break
                end
            end
        end
        local rank = {}
        for index, id in ipairs(row.items) do rank[id] = index end
        table.sort(row.items, function(a, b)
            local left, right = self.items[a].stats or {}, self.items[b].stats or {}
            local av, bv = left[group.id] or 0, right[group.id] or 0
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
-- Unmodeled effects (e.g. scrolls) are flagged. Weapon bonuses estimate one enhancement per stat.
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
