local UI = KamiUI

-- Display groups are independent of stacking rules. A multi-stat item may
-- appear in several rows, but selection and bonuses are keyed by item ID.
local function Entry(name, groups, layer, stats, classNote)
    return {
        name = name, groups = groups, layer = layer, stats = stats,
        classNote = classNote,
    }
end

local Catalogue = {
    groups = {
        { id = "agi", label = "Agility" },
        { id = "str", label = "Strength" },
        { id = "ap", label = "Attack Power" },
        { id = "int", label = "Intellect" },
        { id = "spi", label = "Spirit" },
        { id = "sta", label = "Stamina" },
        { id = "armor", label = "Armor" },
        { id = "spell", label = "Spell Power" },
        { id = "mp5", label = "Mana Regen" },
        { id = "flask", label = "Flask" },
        { id = "blasted", label = "Blasted Lands" },
        { id = "food", label = "Food" },
        { id = "scroll", label = "Scroll" },
        { id = "weapon", label = "Weapon Enhancement" },
        { id = "potions", label = "Potions" },
        { id = "runes", label = "Runes" },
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
        [13445] = Entry("Elixir of Superior Defense", {"armor"}, "elixir",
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
            "Agility +17; availability and stacking unverified; not totaled."),
        [12404] = Entry("Dense Sharpening Stone", {"weapon"}, "weapon"),
        [12643] = Entry("Dense Weightstone", {"weapon"}, "weapon"),
        [18262] = Entry("Elemental Sharpening Stone", {"weapon"}, "weapon"),
        [20749] = Entry("Brilliant Wizard Oil", {"weapon"}, "weapon"),
        [20748] = Entry("Brilliant Mana Oil", {"weapon"}, "weapon"),
        [13444] = Entry("Major Mana Potion", {"potions"}, "potions"),
        [13446] = Entry("Major Healing Potion", {"potions"}, "potions"),
        [12662] = Entry("Demonic Rune", {"runes"}, "runes"),
        [20520] = Entry("Dark Rune", {"runes"}, "runes"),
    },
    profiles = {
        { id = "melee", label = "Melee DPS", items = {
            13452, 9187, 250328, 250350, 12451, 9206, 250351, 13453,
            12460, 12820, 246948, 9179, 8412, 8410, 250069, 250072, 10309,
            12404, 12643, 18262, 13446,
        } },
        { id = "ranged", label = "Ranged DPS", items = {
            13452, 9187, 250328, 9179, 13447, 250341, 8412,
            250069, 250072, 10309, 13444, 13446,
        } },
        { id = "caster", label = "Caster DPS", items = {
            13512, 13454, 9179, 13447, 250341, 13931, 20749,
            20748, 13444, 12662, 20520,
        } },
        { id = "tank", label = "Tank", items = {
            13510, 13445, 13453, 13452, 9187, 250328, 250350,
            12451, 9206, 250351, 12460, 12820, 246948, 9179,
            8412, 8410, 250069, 250072, 10309, 12404, 12643, 18262, 13446,
        } },
        { id = "healer", label = "Healer", items = {
            13511, 9179, 13447, 250341, 249870, 20748, 13444, 12662, 20520,
        } },
    },
    statOrder = {
        {"agi", "AGI"}, {"str", "STR"}, {"sta", "STA"}, {"int", "INT"},
        {"spi", "SPI"}, {"crit", "Crit", "%"}, {"ap", "AP"},
        {"armor", "Armor"}, {"spell", "SP"}, {"heal", "Healing"},
        {"mp5", "MP5"}, {"health", "HP"}, {"mana", "Mana"},
    },
}

UI.Consumables = Catalogue

-- The documented one-buff categories and straightforward alternatives
-- may replace each other. Mixed-stat overlaps remain advisory until tested.
local exclusiveLayers = { flask = true, food = true, blasted = true }
local exclusiveSets = {
    { [13452] = true, [9187] = true },
    { [12451] = true, [9206] = true },
    { [250351] = true, [9206] = true },
    { [12460] = true, [12820] = true, [246948] = true },
}

function Catalogue:GetConflict(a, b)
    if a == b then return nil end
    local left, right = self.items[a], self.items[b]
    if not left or not right then return nil end
    if (left.layer == "scroll" and right.stats and right.stats.agi)
        or (right.layer == "scroll" and left.stats and left.stats.agi) then
        return "unknown", "Agility scroll stacking unverified."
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

function Catalogue:GetRows(profile)
    local rows = {}
    for _, group in ipairs(self.groups) do
        local row = { label = group.label, items = {} }
        for _, id in ipairs(profile.items) do
            for _, key in ipairs(self.items[id].groups) do
                if key == group.id then
                    row.items[#row.items + 1] = id
                    break
                end
            end
        end
        if #row.items > 0 then rows[#rows + 1] = row end
    end
    return rows
end

function Catalogue:Toggle(profile, selected, itemID)
    local allowed = false
    for _, id in ipairs(profile.items) do
        if id == itemID then allowed = true break end
    end
    if not allowed then return end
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
-- Unmodeled effects (e.g. scrolls and weapon enhancements) are flagged.
function Catalogue:Summarize(profile, selected)
    local totals, layers, chosen = {}, {}, {}
    local warnings, incomplete = 0, false
    for _, id in ipairs(profile.items) do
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
