# KamiUI - Characters

## WoWDB export (0.7.0)

Export beside the header close button copies a live character snapshot into
an independently selectable text window. Copy JSON with Ctrl+A / Ctrl+C,
then paste into WoWDB Gear Planner. No SavedVariables or network requests.
Only the logged-in character outside combat is supported; incomplete item
reads abort the export rather than silently clearing a slot. The version 1
payload includes GUID, name, class, level, realm, race, build, all 19 planner
slots (explicit nulls for empty slots), item strings, observed primary stats
and form index. Ammo, talents, buffs, and rating profiles are deferred.
Observed stats are not gear-only values. Version 2 additionally exports
item ID/count lists for bags and bank from KamiUIDB for the current GUID.
Refresh bags using the existing module, reuse the last bank snapshot, and
include worn bags without counting contents twice. Null means no cache;
empty lists mean a known empty location. Re-export and paste to update
Current Gear and ownership. No background sync. In-game verification pending.

## Spell school damage

Under Modifiers, retain the native Spell Damage and Spell Healing rows.
Below Spell Damage, show indented, school-colored total bonus damage for
Holy, Fire, Nature, Frost, Shadow and Arcane when the value differs from
Blizzard's displayed minimum. Read the current successful native stat
proxy's bonusDamage/minModifier values; do not sum gear, talents or buffs.
The tooltip shows the total and the extra bonus above Spell Damage.
Hide school rows for cached characters and unavailable/restricted values;
retain the existing deferred native stat refresh and combat guards.

## Enchant replacement

Select an enchant normally, then Shift-left-click a live equipped item
to attempt immediate confirmation of the native replacement dialog.
Only an active enchanting spell outside combat takes this path. Normal
clicks, other modifiers, cached characters and trade confirmations
retain their existing behavior. No timer or persistent authorization.
Only a replacement popup created synchronously by the target click
is accepted, using its native handler. The owner confirmed the behavior
in game.

## Equipment-targeting redirect (0.8.4)

When the native CharacterFrame opens during an active equipment-targeting
spell, wait for the panel manager to finish, hide the native panel through
its normal API and show the live KamiUI Character page. Normal native
window opening and combat behavior are not overridden. If hiding cancels
the spell, restore the native panel and disable the redirect for that
session. Plain left-click targets an equipped item without opening the
equipment flyout, retaining native confirmation; Shift-click replacement
behavior is unchanged. Test oils, stones, armor kits and enchant replacement
in Forever; exact temporary-enchant event behavior is not yet verified.

## Pet page

The Pet tab appears immediately after Character when the current player
has an active pet with a pet UI. It is not shown for cached characters.
Seven tabs use 74 UI-unit widths to fit the 533-unit window; without the
Pet tab, keep the existing 76-unit tabs. Dismissing the pet returns
an open Pet page to Character.

The live, read-only page uses the shared metallic model frame, sections,
and class tint. Show the pet model, name, level, family, XP, happiness
and damage percentage, loyalty, available/total training points, diet,
combat stats, primary attributes and resistances. The Stats scrollbar
uses explicit top-down pointer geometry, a proportional thumb and the
same content offset for dragging, wheel and track clicks. Preserve the
visible offset on range changes; retain the shared tint and hit padding.
Hunter-specific data
may be unavailable for other pet classes. No pet snapshots are saved.
Use Forever's C_PetInfo APIs and GetPetExperience; display unavailable
or restricted values as -- rather than estimating them. Refresh on pet
and stat events; no polling or changes to Blizzard's protected pet UI.

API references: Gethe/wow-ui-source, forever branch, Camelot PaperDollFrame,
PetExpBar and PetInfoDocumentation. The owner confirmed the Pet page
works in game.

## Auto Equip

The per-character **Auto Equip** checkbox at the bottom-left of the
character pane enables context-sensitive equipment swapping. The setting
is saved as `autoEquipEnabled`, and the logic lives in
`AutoEquipment.lua`.

## Priorities

Slot **14** (`Trinket1Slot`) is managed by ONE shared priority system:

1. While mounted, equip **Carrot on a Stick** (11122), if available.
2. Otherwise, in Western/Eastern Plaguelands, Scholomance or Stratholme,
   equip the highest-priority owned Argent Dawn trinket.
3. Outside those conditions (or when Auto Equip is turned off), restore
   the original item only if Auto Equip is still wearing its last swap.

The Argent Dawn priority is: **Mark of the Champion (AP, 23206)**,
**Seal of the Dawn (AP, 13209)**, **Mark of the Champion (spell power,
23207)**, **Rune of the Dawn (spell power, 19812)**, and
**Argent Dawn Commission (12846)**. These all enable Scourgestone drops.
The priority favors Feral's physical damage; an existing Argent Dawn
trinket in slot 13 also counts as satisfying the zone requirement.

The zone check recognizes UI maps **22/23**, Scholomance floors
**306-309** (also **476-479**) and Stratholme floors **317/318**.
It also checks physical instance IDs **289** (Scholomance) and **329**
(Stratholme), and the localized/English zone names as a fallback.
Unrelated dungeons and raids are excluded.

While mounted, the usual glove/boot riding equipment still works:

| Equipment | Identification | Slot |
| --- | --- | --- |
| Carrot on a Stick (+3%) | Item ID 11122 | Trinket 14 |
| Riding Skill gloves (+2%) | Permanent enchant ID 930 | Hands |
| Mithril Spurs boots (+4%) | Permanent enchant ID 464 | Feet |

Gloves and boots are detected through their **equipped item links**,
not through loose enchant materials. If Carrot is already equipped
in slot 13, no second copy is sought for slot 14.

## Safety and restoration

Equipment swaps **never run in combat**. The existing keyed
`UI:RunOutOfCombat()` scheduler rechecks the current zone/mount state
after combat, rather than replaying a stale request.

Auto Equip saves the exact original item link in
`KamiUIDB.characters.data[characterKey].autoEquipment` and tracks
temporary swaps. An originally empty slot is explicitly saved as false;
on restoration, move the temporary item into a verified empty normal
bag slot instead of equipping another item. Require a successful pickup
of the intended item before placing it and cancel failed transfers via
ClearCursor. Full bags leave the swap pending for a later opportunity.
Transitions between Plaguelands, mounted, dismounted and outside
preserve the original, preventing the Argent badge or Carrot from
becoming the permanent restoration target.

After dismounting, Auto Equip checks whether the global cooldown is
active, using the Forever-compatible GCD detection in KamiUI_ActionBars.
After the initial 0.1-second dismount delay, it checks every 0.05
seconds while a GCD is detected and attempts the equipment swap
as soon as the GCD is no longer observed, without an additional
clearance margin. This applies uniformly to all shapeshift forms.

Equipment swaps are also deferred for the full duration of ongoing
spellcasts or channels, including long crafting casts. A GCD may end
long before a 10-second cast ends; Auto Equip waits for the cast to
finish without consuming any of its five swap attempts.

Manual equipment changes are respected. Auto Equip verifies each
swap against the equipped item, and retries transient failures up to
five times at 0.8-second intervals. Early retries may fall within
the 1.5-second shapeshift GCD; subsequent retries can succeed afterward.
A change to a different item is never overwritten. Druid form changes
also trigger an immediate refresh.
The original saved link survives `/reload` and relog while swapping.

## Character equipment slot actions and cooldowns

Equipment slots show their equipped item's cooldown as a native dark swipe
with a visible countdown, including trinkets with on-use or on-equip
cooldowns. Cooldowns refresh after equipment changes, cooldown events, and
combat unlock. Restricted combat timestamps do not trigger arithmetic on
secret values.

Right-click invokes the current equipment slot's native item action through
Blizzard's `InsecureActionButtonTemplate` **outside combat**, rather than
calling the protected `UseInventoryItem()` from addon Lua. This deliberately
keeps the character window unprotected and its navigation operational in
combat. **Use combat trinkets via the action bar or a `/use 13` / `/use 14`
macro**. Left-click pickup, modifier-link and middle-click equipment-set
ignore controls are unchanged outside the AH. With KamiUI Auctions open
and visible, Shift-left-click searches live or cached equipment and
equipment flyout items. Active enchant targeting and focused chat
retain priority. Right-click is disabled when viewing an alt's cached
gear.

### Combat weapon and relic switching

Use the native item buttons in the Bags module's always-expanded Gear
and Equipment Sets sections for manual combat swaps. The character
equipment flyout remains out-of-combat only. The experimental separate
secure combat strip was removed after a reload error and owner feedback.
The owner confirmed manual idol and weapon swapping in combat through
Bags. Newly looted items in combat remain unverified.

## Character identity

WoW Forever can hide the realm name returned by `GetRealmName()`. KamiUI
uses the complete player GUID as canonical identity and caches the last
readable GUID during temporary API restrictions. The existing initial
realm/name fallback remains for the period before the first readable GUID.

The one-time legacy conversion introduced in Core 0.2.5 was retired in
Core 0.2.23 after the owner logged into every character. No automatic
merge of realm/name records runs anymore. Existing GUID records and
`KamiUIDB.characterIdentity.legacyBackup` are retained unchanged.

Character names are displayed without realm suffixes. Realm metadata
is retained, but does not affect shared roster ordering. Bank characters
remain at the bottom and the current character is first within its group.
No realm-based roster filtering is applied.

## Equipped item level and equipment sets

The character cache stores the second return of GetAverageItemLevel as
`equippedItemLevel`. The existing equipment snapshot path schedules a
coalesced capture after equipment changes, set changes, login and refresh;
combat-restricted reads are deferred through the core scheduler. The
`equipmentSetItemLevels` table uses Blizzard's per-character set IDs.
Only a set reporting isEquipped=true receives a new measured item level;
mixed equipment changes only the current item level. Unmeasured sets have
no rating. The name naked (case-insensitive) is excluded from the set
roster, not the current item level. A fully readable enumeration removes
deleted sets and refreshes names. Editing an unequipped set retains its
last measured value until it is next equipped. Account uses these
values for the sortable iLvl column and its equipment-set tooltip.

### Equipment set bank transfers

Open the current character's live bank and the Equipment Sets pane.
The red down arrow deposits carried pieces. The green up arrow withdraws
banked pieces into normal bags. Neither action changes worn equipment.
Shared pieces move with the selected set. Ignored slots stay untouched.
The controls disappear in combat and in cached bank views.

Deposit excludes idols by native armor subclass, including future idols.
If ranged-slot item metadata is unavailable, deposit keeps that item as
a precaution. Withdraw includes the selected set's banked idols.
Status colors still account for idols.

Each click captures native set locations and reserves distinct empty
slots in normal destination bags before starting. If space is limited,
only the number of items that fit is submitted. The addon sends the
prepared moves in the same click without waiting for each bag update.
It still rechecks the exact source location, item key, available GUID,
cursor, lock state and reserved destination before each pickup.
Confirm all submitted moves together on bag updates, with a three-second
timeout for unconfirmed moves. Closing the bank, changing sets, combat,
sorting, a busy cursor, locked items or changed slots can stop transfers.
Successful transfers and intentional skips are silent. Chat reports insufficient
space and transfer errors only, counting confirmed moves. Already moved pieces stay in
their destination. Ambiguous moves are never automatically retried.

The set name is blue when banked pieces complete the set, red when a
piece is missing (including mixed missing and banked sets), and neutral
when carried, equipped or uncertain. The equipped background is unchanged.
The per-character equipmentSetLinks table holds normalized item strings
by set ID and slot, including enchants and suffixes. When Blizzard reports
lost pieces, Characters compares those keys with the last successful
Bags bank snapshot, counting duplicate copies separately. Open the bank
once to refresh old data. Cached positions never drive transfers.
