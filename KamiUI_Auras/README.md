# KamiUI - Auras

Regular helpful and harmful auras continue to use Blizzard's protected
AuraContainer. Forever supports multiple temporary enchants on one
equipped weapon, so the weapon rows use the existing purple Kami Facet
bars, separate from the native aura groups.

The [Forever 1.60.1 API](https://wowlua.dev/api/C_Item/GetWeaponEnchantInfo)
takes a WeaponSlot enum (main hand 0, off hand 1, ranged 2) and returns
a list with hasEnchant, enchantType, timeLeft (ms), charges, enchantID
and enchantIconID. Temporary (2) and Imbue (3) entries with positive time
are shown separately; permanent/none entries are excluded. The native
PaperDoll temporary-enchant reader supplements the list, deduplicated
by equipped slot and enchant ID. Old clients without the multi-enchant
API retain the native weapon rows.

Names use enchant metadata when available, otherwise a comparison of
item tooltips with/without the enchant ID or an unambiguous timed line
from the actual inventory tooltip. Known consumables supply fallback
names and icons. Unknown metadata uses the slot and enchant ID or a
question-mark icon rather than assigning the wrong name or weapon icon.
Names requiring tooltip inspection resolve outside combat. Hover shows
the equipped weapon tooltip. The custom rows do not expose Blizzard's
secure right-click cancellation; ordinary auras retain it.

Weapon and player inventory events re-read the enchant list. A single
quarter-second visual ticker runs only while enchant bars are visible,
updates their remaining duration, and re-reads on expiry. Equipment
changes discard previous slot timers; removed effects hide their rows.
No per-frame weapon OnUpdate or continuously running API poll is needed.

The mocked regression covers simultaneous effects, native deduplication,
separate icons/names, renewal, expiry, both hands and missing metadata.
Live Forever tooltip naming, combat behavior and all effect families
still require owner verification.
