-- Permanent enchanting still uses KamiUI's equipment slots. Temporary
-- weapon consumables use the native CharacterFrame (consumable-bar.lua).
local file = assert(io.open("KamiUI_Characters/Characters.lua"))
local source = file:read("*a")
file:close()
local popups = assert(source:match(
    "(local ENCHANT_REPLACEMENT_POPUPS = {.-\n})"))
local predicate = assert(source:match(
    "(local function ShiftEnchantEquipmentSlot%(slotID%)%s.-\nend)"))
local shift, alt, ctrl, combat, enchanting, equipped, nextPopup
local visible, pickups, confirmed
local hidden = false
UI = {
    SafeCall = function(_, f, ...) if f then return f(...) end end,
    CanAccessValue = function() return true end,
}
function IsShiftKeyDown() return shift end
function IsAltKeyDown() return alt end
function IsControlKeyDown() return ctrl end
function InCombatLockdown() return combat end
C_Spell = { TargetSpellIsEnchanting = function() return enchanting end }
function GetInventoryItemLink(unit, slot)
    assert(unit == "player" and slot == 16)
    return equipped and "item:123"
end
function StaticPopup_FindVisible(which) return visible[which] end
function StaticPopup_OnClick(dialog, button)
    assert(button == 1 and dialog == visible[nextPopup])
    confirmed = confirmed + 1
end
local dialog = { IsShown = function() return not hidden end }
function PickupInventoryItem(slot)
    assert(slot == 16)
    pickups = pickups + 1
    if nextPopup then visible[nextPopup] = dialog end
end
local apply = assert((loadstring or load)(popups .. "\n" .. predicate
    .. "\nreturn ShiftEnchantEquipmentSlot"))()
local function Reset()
    shift, equipped, enchanting = true, true, true
    alt, ctrl, combat, hidden = false, false, false, false
    visible, pickups, confirmed, nextPopup = {}, 0, 0, nil
end
Reset()
shift = false
assert(not apply(16) and pickups == 0)
shift, alt = true, true
assert(not apply(16) and pickups == 0)
alt, ctrl = false, true
assert(not apply(16) and pickups == 0)
ctrl, combat = false, true
assert(not apply(16) and pickups == 0)
combat, enchanting = false, false
assert(not apply(16) and pickups == 0)
enchanting, equipped = true, false
assert(not apply(16) and pickups == 0)
Reset()
assert(apply(16) and pickups == 1 and confirmed == 0)
for _, which in ipairs({ "REPLACE_ENCHANT", "REPLACE_TRADESKILL_ENCHANT" }) do
    Reset()
    nextPopup = which
    assert(apply(16) and pickups == 1 and confirmed == 1)
    -- An already open popup is not implicitly confirmed or replaced.
    assert(apply(16) and pickups == 1 and confirmed == 1)
end
Reset()
nextPopup = "UNRELATED_POPUP"
assert(apply(16) and pickups == 1 and confirmed == 0)
Reset()
nextPopup, hidden = "REPLACE_ENCHANT", true
assert(apply(16) and pickups == 1 and confirmed == 0)
print("Permanent equipment targeting tests passed")
