-- Isolate the native-window hook from the full Character UI for testing.
local source = assert(io.open("KamiUI_Characters/Characters.lua")):read("*a")
local predicate = assert(source:match(
    "(local function IsEquipmentSpellTargeting%(%)%s.-\nend)"))
local redirect = assert(source:match(
    "(local function InstallEquipmentTargetRedirect%(%)%s.-\nend)"))
local script = predicate .. "\n" .. redirect
    .. "\nreturn InstallEquipmentTargetRedirect"
local targeting, enchanting, combat, cancelOnHide, blockHide
local callbacks, timer, shown, calls
local function Reset()
    targeting, enchanting, combat = false, false, false
    cancelOnHide, blockHide = false, false
    shown, calls, callbacks, timer = true, 0, {}, nil
    Module = { Show = function() calls = calls + 1 end }
    UI = {
        SafeCall = function(_, f, ...) if f then return f(...) end end,
        CanAccessValue = function() return true end,
        RegisterEvent = function(_, event, f) callbacks[event] = f end,
    }
    CharacterFrame = {
        IsShown = function() return shown end,
        HookScript = function(_, _, f) callbacks.OnShow = f end,
    }
    C_Spell = { TargetSpellIsEnchanting = function() return enchanting end }
    SpellIsTargeting = function() return targeting end
    SpellCanTargetItem = function() return false end
    InCombatLockdown = function() return combat end
    C_Timer = { After = function(_, f) timer = f end }
    HideUIPanel = function()
        if blockHide then return end
        shown = false
        if cancelOnHide then targeting = false end
    end
    ShowUIPanel = function() shown = true end
    local install = assert((loadstring or load)(script))()
    install()
end
local function ShowNative()
    shown = true
    callbacks.OnShow()
    if timer then
        local f = timer
        timer = nil
        f()
    end
end
Reset()
ShowNative()
assert(shown and calls == 0)
targeting, enchanting = true, true
ShowNative()
assert(not shown and calls == 1)
combat = true
ShowNative()
assert(shown and calls == 1)
Reset()
targeting, enchanting, blockHide = true, true, true
ShowNative()
assert(shown and calls == 0)
Reset()
targeting, enchanting, cancelOnHide = true, true, true
ShowNative()
assert(shown and calls == 0 and not targeting)
targeting, cancelOnHide = true, false
ShowNative()
assert(shown and calls == 0)
print("Equipment-target redirect tests passed")
