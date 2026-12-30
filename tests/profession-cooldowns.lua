local db, events, queue = {}, {}, {}
local current = "Player-1-AAAA"
local now = 1000000
local live = 171
local rank = 300
local itemCount = 1
local itemDuration = 0
local remaining = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }
local known = {}
local spells = {}
KamiUI = {
    GetDatabase = function(_, key, defaults)
        db[key] = db[key] or defaults
        return db[key]
    end,
    GetCurrentCharacterKey = function() return current end,
    GetCurrentCharacterName = function() return current end,
    CanAccessValue = function() return true end,
    SafeCall = function(_, fn, ...)
        if not fn then return nil end
        local ok, a, b, c, d, e, f, g = pcall(fn, ...)
        if ok then return a, b, c, d, e, f, g end
    end,
    RegisterEvent = function(_, event, callback) events[event] = callback end,
    RegisterCommand = function(_, _, _, callback) queue.command = callback end,
    Print = function() end,
}
function GetServerTime() return now end
function GetTime() return now - 900000 end
function UnitClass() return "Druid", "DRUID" end
function GetProfessions() return 1, 2 end
function GetProfessionInfo(index)
    return "Skill", 1, rank, 300, 0, 0, index == 1 and 165 or 171
end
C_Timer = { After = function(_, fn) queue[#queue+1] = fn end }
C_TradeSkillUI = {
    GetRecipeCooldown = function(id)
        if remaining[id] == "error" then error("unavailable") end
        return remaining[id]
    end,
    GetChildProfessionInfo = function() return { professionID = live } end,
}
C_Spell = { GetSpellCooldown = function(id) return spells[id] end }
C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
C_Item = { GetItemCount = function() return itemCount end }
C_Container = { GetItemCooldown = function()
    return GetTime(), itemDuration, 1
end }
dofile("KamiUI_Professions/Cooldowns.lua")
local cd = KamiUI.ProfessionCooldowns
cd:Initialize()
local recipes = {
    [1] = { name = "Transmute: Arcanite" },
    [2] = { name = "Transmute: Water to Air" },
    [3] = { name = "Transmute: Iron to Gold" },
    [4] = { name = "Transmute: Mithril to Truesilver" },
    [5] = { name = "Transmute: Elemental Fire" },
    [6] = { name = "Healing Potion" },
}
local function expect(n, ready)
    local rows, count = cd:GetEntries()
    assert(#rows == n, "unexpected total " .. #rows)
    assert(count == ready, "unexpected ready " .. count)
    return rows
end
remaining[5] = nil
cd:CaptureRecipes(171, recipes)
local unknown = expect(4, 3)
assert(unknown[4].group == "fire" and unknown[4].remaining == nil)
remaining[5] = 0
cd:CaptureRecipes(171, recipes)
local initial = expect(4, 4)
local shared
for _, row in ipairs(initial) do
    if row.group == "transmute" then shared = row end
end
assert(shared and #shared.recipes == 2)
assert(shared.recipes[1] == "Transmute: Arcanite")
assert(shared.recipes[2] == "Transmute: Water to Air")
remaining[1], remaining[2] = 100, 100
cd:CaptureRecipes(171, recipes)
assert(expect(4, 3)[4].remaining == 100)
live = 0
remaining[1], remaining[2] = nil, nil
known[1] = true
spells[1] = { startTime = 0, duration = 0, isEnabled = true }
cd:RefreshKnown()
assert(expect(5, 4)[5].remaining == 100)
-- Item timer & optional study are based on observed native cooldowns.
known[1225469] = true
spells[1225469] = { startTime = GetTime(), duration = 200, isEnabled = true }
itemDuration = 50
cd:RefreshKnown()
local rows = expect(6, 3)
assert(rows[4].group == "salt" and rows[6].group == "study")
-- Character switch: offline expiry and learned recipe discovery.
current = "Player-1-BBBB"
remaining[7] = "error"
cd:CaptureRecipes(197, { [7] = { name = "Mooncloth" } })
assert(expect(7, 3)[7].remaining == nil)
now = now + 101
rows = expect(7, 5)
assert(rows[1].remaining == 0 and rows[2].remaining == 0)
assert(rows[7].remaining == nil)
-- Empty snapshot and API failures preserve the last valid timer.
current = "Player-1-AAAA"
cd:CaptureRecipes(171, {})
expect(7, 5)
-- A temporarily missing profession/closed UI cannot erase snapshots.
GetProfessions = function() return 1 end
itemDuration = 0 -- salt cooldown has expired on the live character
cd:RefreshKnown()
expect(7, 5)
-- Non-GUID identity cannot create a duplicate record.
current = "Realm::Transient"
cd:CaptureRecipes(171, recipes)
assert(db.professionCooldowns.characters[current] == nil)

-- Match observed duration to the native timer and retain it across
-- refreshes of the same expiry, including shared and offline reads.
current = "Player-1-CCCC"
live = 171
remaining[1], remaining[2] = 100, 100
spells[1] = { startTime = GetTime() - 100, duration = 200,
    isEnabled = true }
spells[2] = nil
cd:CaptureRecipes(171, recipes)
local value, tracked, total = cd:GetRecipeStatus(current, 2,
    recipes[2].name, true)
assert(value == 100 and tracked and total == 200)
spells[1] = nil
now = now + 50
remaining[1], remaining[2] = 50, 50
cd:CaptureRecipes(171, recipes)
value, tracked, total = cd:GetRecipeStatus(current, 2,
    recipes[2].name, false)
assert(value == 50 and tracked and total == 200)
for _, row in ipairs(cd:GetEntries()) do
    if row.key == current and row.group == "transmute" then
        assert(row.remaining == 50 and row.duration == 200)
    end
end
remaining[1], remaining[2] = 400, 400
cd:CaptureRecipes(171, recipes)
value, tracked, total = cd:GetRecipeStatus(current, 2,
    recipes[2].name, false)
assert(value == 400 and tracked and total == nil)

dofile("KamiUI/Palette.lua")
local palette = KamiUI.Palette
local function equalColor(a, b)
    for i = 1, 4 do assert(math.abs(a[i] - b[i]) < 0.00001) end
end
equalColor(palette:GetCooldownColor(49, 49), palette.difficulty.veryHard)
equalColor(palette:GetCooldownColor(36.75, 49), palette.difficulty.hard)
equalColor(palette:GetCooldownColor(24.5, 49), palette.difficulty.normal)
equalColor(palette:GetCooldownColor(0, 49), palette.difficulty.easy)
equalColor(palette:GetCooldownColor(10), palette.difficulty.normal)
equalColor(palette:GetCooldownColor(nil), palette.muted)
local midway = palette:GetCooldownColor(12.25, 49)
assert(midway[1] < palette.difficulty.normal[1])
assert(midway[1] > palette.difficulty.easy[1])
print("Profession cooldown, duration and gradient tests passed")
