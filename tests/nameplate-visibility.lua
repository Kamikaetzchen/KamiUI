-- Run from repository root with Lua (or texlua).
local f = assert(io.open("KamiUI_Nameplates/Nameplates.lua"))
local source = f:read("*a")
f:close()
local start = assert(source:find("local visibilityCVars = ", 1, true))
local finish = assert(source:find("function Module:Initialize()", start, true))
local visibility = source:sub(start, finish - 1)
local db = {characters = {
    A = {nameplateShowEnemies = "0", nameplateShowFriends = "1",
        nameplateShowFriendlyNPCs = "1", nameplateShowAll = "0"},
}}
local cvars = {nameplateShowAll = "1", nameplateShowEnemies = "1",
    nameplateShowFriendlyPlayers = "0", nameplateShowFriendlyNPCs = "0"}
local guid, combat = "A", true
local UI = {
    GetCharacterGUIDKey = function() return guid end,
    GetDatabase = function() return db end,
    SafeCall = function(_, fn, ...) return fn(...) end,
    CanAccessValue = function() return true end,
}
local save
local env = setmetatable({
    UI = UI,
    GetCVar = function(name) return cvars[name] end,
    SetCVar = function(name, value)
        assert(not combat and cvars[name] ~= nil)
        cvars[name] = value
        save(nil, name) -- synchronous CVAR_UPDATE during restore
    end,
    InCombatLockdown = function() return combat end,
}, {__index = _G})
local function session()
    local restore
    restore, save = assert(load(visibility .. "\nreturn RestoreVisibility, SaveVisibility",
        "visibility", "t", env))()
    return restore
end
local restore = session()
restore()
assert(cvars.nameplateShowEnemies == "1")
combat = false
restore()
assert(cvars.nameplateShowEnemies == "0")
assert(cvars.nameplateShowFriendlyPlayers == "1")
assert(cvars.nameplateShowFriendlyNPCs == "1")
assert(cvars.nameplateShowAll == "0")
env.SetCVar("nameplateShowFriendlyPlayers", "0")
assert(db.characters.A.nameplateShowFriendlyPlayers == "0")
guid = "B"
restore = session()
cvars.nameplateShowEnemies = "1"
cvars.nameplateShowAll = "1"
restore()
assert(cvars.nameplateShowFriendlyNPCs == "0") -- first-time default
env.SetCVar("nameplateShowFriendlyPlayers", "1")
assert(db.characters.B.nameplateShowFriendlyPlayers == "1")
guid = "A"
restore = session()
restore()
assert(cvars.nameplateShowFriendlyPlayers == "0")
assert(cvars.nameplateShowFriendlyNPCs == "1")
assert(cvars.nameplateShowEnemies == "0")
assert(cvars.nameplateShowAll == "0")
assert(not source:find('SetOption("nameplateShowFriendlyNpcs"', 1, true))
print("Nameplate character visibility regression passed")
