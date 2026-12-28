# KamiUI - Item Rating

WoW Forever equipment comparisons with fixed, editable stat weights.
Supports Druid (5 profiles), Shaman (4 profiles), Warrior (7 profiles)
and Hunter (4 profiles).
See the TOC for the current version. The shared tooltip visibility and
editor behavior apply to all supported classes, including future profiles.

Druid profiles:

1. **Feral Cat** — SixtySim DPS reference (one boss, one minute).
2. **Bear Threat** — SixtySim TPS reference (one boss, one minute).
3. **Bear Survival** — Pawn Forever endgame Bear scale, mixing defense
   with some threat; NOT a dedicated mitigation simulation.
4. **Bear Balanced** — local Stamina-normalized hybrid tank scale.
5. **Restoration (3 min)** — owner-adjusted healing weights, with
   DoubleZug's Mobalytics three-minute simulation retained as reference.

On a Druid, an equipment tooltip shows all five Item Rating lines
by default, in that order. Individual lines can be hidden without
changing the selected editor profile.
Each line shows its own score and the difference from the equipped slot;
rings and trinkets include both alternative slots. A two-handed weapon
comparison includes the worn offhand.

## Profile editor

Open **Item Rating** in the Character pane, or type
`/kami rating settings`. Classes without registered profiles now show
an explicit unavailable-profile dialog instead of silently doing nothing.
No new class weights are implied by the dialog.

* The dropdown selects the profile whose values you are editing. The
  choice is stored account-wide per class in
  `KamiUIDB.itemRating.editorSpec[classFile]`.
  Click a profile name to edit its weights; click the checkbox next to
  it to show or hide its tooltip line without closing the dropdown.
  The checkbox uses the same square artwork as Characters' Auto Equip.
  Closing the editor (including Escape) also closes its dropdown.
  All available profiles are visible by default. Hidden profiles remain
  editable, and every rating can be hidden. Visibility is saved per
  character GUID and profile in
  `KamiUIDB.itemRating.hiddenProfilesByCharacter`, independently of
  account-wide weight overrides and editor selection. On first access,
  each character copies the old class-wide hidden profiles (if any);
  subsequent changes never affect other characters. Without a readable
  or cached player GUID, no visibility changes are saved.
  Level restrictions still apply; Reset Defaults changes weights only.
* **Current** contains the actual editable weights. Each profile stores
  independent overrides under
  `KamiUIDB.itemRating.profiles[classFile][profileID]`.
* The read-only source column (SixtySim, Pawn Forever or Mobalytics)
  displays reference values. **Use** copies only published weights to
  Current; reference cells shown as `--` stay unchanged.
* **Reset Defaults** resets only the selected profile.
* Every value is **per raw stat point** from `C_Item.GetItemStats`.
  Combat ratings are not displayed-percentage units.
* More sources can be added to a profile's `references` array; the
  editor creates a source column and Use button for each.
* Feral Cat's old v0.5.x override migration remains intact.

## Sources and assumptions

### Feral Cat

SixtySim, 17 Nov 2026, raid-buffed level 60, tuned 9/32/10,
one boss / one minute, **1 Agility = 1 point**.

https://sixtysim.com/guides/druid/feral/stats/

Source weights: Agility 1.00, Strength 0.99, Hit 0.89, Expertise 0.87,
Crit 0.72, Haste 0.46, AP/Feral AP 0.41, Armor Pen 0.13.
Cat's **Weapon DPS and flat Weapon Damage = 5.74** are a separate
provisional approximation (14 AP x 0.41), not SixtySim values.

### Bear Threat

SixtySim, 17 Nov 2026, raid-buffed level 60, one boss / one minute,
**1 Agility = 1 point**. Threat (TPS) only; not a survival metric.

https://sixtysim.com/guides/druid/feral-tank/stats/

Source weights: Expertise 5.72, Strength 1.68, Hit 1.43, Crit 1.41,
Agility 1.00, Haste 0.91, AP/Feral AP 0.76, Armor Pen 0.33.
The source produces slightly negative Dodge and Defense threat weights;
this addon intentionally uses zero for those, and zero for Stamina.
**Weapon DPS and flat Weapon Damage = 10.64** use a provisional
14 AP x 0.76 estimate; they are not published SixtySim coefficients.

### Bear Survival

Pawn Forever, endgame Bear (`max` scale), generated from GearQuest
Forever. This mixes mitigation and threat, so the numbers cannot be
compared directly against the SixtySim Threat score.

https://github.com/turlockmike/pawn-forever/blob/main/PawnForever/Weights.lua

Source weights: Stamina 1.00, Defense 0.85, Dodge Rating 0.70,
Agility 0.55, Weapon DPS 4.90, Expertise 0.60, Hit 0.40,
Strength 0.35, Armor 0.10, Crit 0.25, Haste 0.10,
AP/Feral AP 0.18, Intellect 0.05, Spirit 0.02 and MP5 0.05.
Pawn's percentages were converted to raw Forever ratings
(Dodge /12, Expertise /10, Hit /10, Crit /14, Haste /10).
Flat Weapon Damage defaults to a provisional 4.90, but is not
an explicit Pawn source column value.

### Bear Balanced

Owner-approved local heuristic (Dec 7, 2026), **1 Stamina = 1 point**.
Designed for dungeon and pre-raid tank gearing, assuming uncapped
offensive ratings. Fixed editable weights per raw point:

Stamina 1.00, Agility 0.65, Strength 0.50, Armor 0.18,
Defense Skill 0.90, Dodge Rating 0.50, Hit 0.85, Expertise 1.80,
Crit 0.40, Haste 0.30, AP/Feral AP 0.25, Armor Pen 0.10,
Weapon DPS 5.00 and flat Weapon Damage 5.00 (local approximation).
Unlisted stats default to zero.

This is not a normalized blend of the two source profiles or a measured
TPS/mitigation model. No dynamic caps or armor multipliers. There is no
external reference column for this custom scale; Reset Defaults restores
the agreed weights. Bear Threat and Bear Survival retain their own
source columns, weights, IDs and saved visibility.

Armor uses the existing native RESISTANCE0_NAME field, with no separate
Bonus Armor field. Bonus armor is included only to the extent the API
reports it there; confirm using actual Forever items before adding any
separate stat or fallback to avoid double counting.

### Restoration (3 min)

DoubleZug, Mobalytics, 15 Nov 2026, three-minute fully raid-buffed
level-60 Restoration simulation in approximately Phase 1 gear.
**1 Healing Power = 1 point**.

https://mobalytics.gg/wow-forever/classes/restoration-druid-guide-doublezug

Source normalized values: Healing Power 1.00, Spirit 2.53,
MP5 2.81, Intellect 1.65, Crit **11.43 per 1%**, Haste
**4.26 per 1%**. Forever raw rating conversion gives
Crit **11.43 / 14 = 0.8164 per rating** and Haste
**4.26 / 10 = 0.426 per rating**.

Default weights (Dec 28, 2026), manually adjusted by the owner:
Healing Power and general Spell Power 1.00, Spirit 2.00, Intellect
1.25, MP5 2.50, Crit Rating 0.80, Haste Rating 0.50.
These are local gearing preferences favoring healing throughput
relative to mana stats, not new simulation results. The original
Mobalytics reference remains unchanged. Reset Defaults restores the
manual weights; existing saved overrides are preserved.

General Spell Power (bonus to damage and healing) is mapped to
Healing Power at weight 1. If WoW's item API supplies both general
Spell Power and a separate Healing value for the same item, we count
only the stronger weighted amount, not both. Pure Spell Damage is not
automatically assigned a Healing weight.

## Limitations

* **These are heuristic, benchmark-based scores, not guaranteed DPS,
  TPS, mitigation or HPS increases.** They do not consider stat caps,
  current equipment, real fight length, talent deviations, procs or
  set-bonus effects.
* Different profile scores have different units; compare items **within**
  the same profile only, never Cat against Resto.
* Items whose important value is an unscored effect show
  `Unscored effect` when there are no recognised numeric stats.
* Native `C_Item.GetItemStats` must expose a stat for it to be scored,
  except the English/German original-tooltip fallbacks for flat weapon
  damage and selected Shaman/Warrior weapon or defensive stats.
* Item Rating does not use dynamic talents, forms, Kings aura reads,
  live Crit/AP proxies, or a rotation model. The assumed raid setup
  is already reflected in each source.
* Support for additional classes requires registering profiles and
  their weights. The editor automatically includes the new profile.

## Shaman profiles (0.8.0)

Leveling (Enhancement, level 20 solo, 5 Nov 2026) is listed first below
level 60 and hidden at level 60 in both tooltips and the editor. The
other three profiles remain available at all levels. The selected editor
profile falls back to the first available one without deleting overrides.
Leveling uses a fixed AP-normalized reference, not dynamic level scaling.
Its local weapon DPS estimate (14 AP per DPS) is not a SixtySim weight.

Enhancement and Elemental use the 22 Nov 2026 one-boss, one-minute
benchmarks; Restoration uses the same date's one-boss, three-minute
single-target benchmark. All weights are per raw point. Main-hand speed
is measured in seconds from the original item tooltip, with EN/DE
fallback parsing for weapon DPS as needed. School-specific damage and
spell penetration rely on native item-stat keys. General Spell Power
and Spell Damage aliases are scored only once for Shaman DPS profiles.
Healing profiles retain the existing exclusive healing-power rule.
Unpublished weights are zero by default and absent from source columns.

References: https://sixtysim.com/guides/shaman/leveling/stats/ and the
corresponding enhancement, elemental and restoration stat pages.
The leveling source predates November talent changes; all benchmarks
are estimates from their respective gear and talent setups. Raw stat
availability in the Forever client still determines scoring.

## Warrior profiles (0.10.0)

Seven fixed, independently editable profiles. Leveling and Tank Leveling
assume Protection with a one-handed weapon and shield, and disappear at
60. The former values HP5 and Spirit for solo downtime; the latter
assumes a healer and emphasizes shield mitigation, avoidance, stamina and
threat. Both are local heuristic weights, not level-specific simulations.
Pawn Forever Protection leveling (retrieved Dec 1, 2026) is a reference;
the raw percentage conversions match the module's existing divisors.

Raid Threat, Arms and Fury use SixtySim's Nov 28, 2026 level-60,
raid-buffed, one-boss one-minute benchmarks. Source weights remain
available; negative threat weights are omitted by the nonnegative
engine. Default Hit is increased for uncapped Prot and Arms gear
(0.85 and 1.14 respectively); caps are not evaluated dynamically.
Flat weapon damage defaults are local estimates, not simulator outputs.
Main-hand speed is a local linear use of the published derivative.
Fury distinguishes explicit off-hand weapon DPS; generic one-hand
items use main-hand scoring/comparison, as before. Ranged weapon DPS
does not count as melee DPS. Incompatible weapons are not scored for
shield, two-hand or dual-wield profiles.

Prot Survival is a local defensive-only projection of Pawn max weights,
with a small Strength contribution to block and explicit health.
It is not a simulation of TMI, damage taken or effective health.
Block Value is weighted even below Shield Slam due to mitigation.

Prot Balanced defaults to a 50/50 blend. Normalize the Threat and
Survival default weight tables to 1000 each using the same fixed
reference gear vector, then combine the normalized coefficients.
The vector uses Kovarel Horde pre-raid listed gear totals (Nov 20):
141 Strength, 34 Agility, 250 Stamina, 6280 Armor, 69 Defense,
30 Hit, 14 Crit, 21 bonus Block Value and 11 Expertise; approximate
40 weapon DPS and 2.0 speed. Unlisted stats are zero for this partial
benchmark. These assumptions set the scale only. Use 40/60 or 60/40
reference columns to bias the profile; all weights remain editable.
The three presets are derived from defaults, not live user overrides.
No extra slider or dynamic coupling in this version.

Native item fields take priority; Warrior-only EN/DE tooltip fallbacks
cover weapon DPS/speed, base armor, shield block value and health
regeneration where missing. Native stat keys and tooltip formats
must still be verified in the client. Existing Druid and Shaman scoring
is unchanged. Default visibility behavior remains unchanged.

References:
- https://sixtysim.com/guides/warrior/protection/stats/
- https://sixtysim.com/guides/warrior/arms/stats/
- https://sixtysim.com/guides/warrior/fury/stats/
- https://github.com/turlockmike/pawn-forever/blob/main/Pawn_Forever/Weights.lua
- https://kovarel.com/wow-forever/bis/warrior/protection
- https://www.icy-veins.com/wow-forever/protection-warrior-leveling/
- https://mobalytics.gg/wow-forever/classes/regen-troll-warrior-spirit-stacking-guide

## Hunter profiles (0.11.0)

Leveling, Beast Mastery, Marksmanship and Survival. Leveling is hidden
at 60. Each has editable Current, SixtySim and Pawn Forever columns.
Leveling uses the agreed offensive BM solo/dungeon heuristic (Agility 1,
ranged DPS 7.5, RAP .45, Intellect .5, MP5 .6, Spirit .2, Stamina .1).
The SixtySim reference is normalized from the Nov 5 level-20 BM solo
simulation; endgame uses the Nov 28 one-minute single-boss benchmarks.
Pawn uses BM leveling and the respective max scales, retrieved Dec 2.
Reference values are sparse; only published supported stats are copied.
Pawn rating conversions follow existing fixed Forever divisors.
Endgame ranged DPS defaults use 14 x RAP (4.76 BM/MM, 2.8 Survival)
as a heuristic; Survival melee DPS 5 is provisional. Hit defaults
assume uncapped gear; scoped melee/ranged weights are local estimates
unless published. No dynamic caps or level scaling.

Hunter-only editor fields distinguish ranged AP, melee/ranged DPS, and
scoped hit/crit. Native stats take priority; passive scoped EN/DE
tooltip lines and legacy missile-weapon percentage bonuses are fallback
inputs. An explicit scoped tooltip can disambiguate an equal generic API alias;
unresolved equal generic/scoped bonuses use the stronger contribution
rather than double counting (ambiguous equal independent bonuses may
be underestimated). The Hunter editor labels melee DPS explicitly.
No scoring changes intended for existing classes. Test actual Forever
item keys, tooltip variants and weapon comparisons in game.

Sources: https://sixtysim.com/guides/hunter/ and
https://github.com/turlockmike/pawn-forever/blob/main/Pawn_Forever/Weights.lua
