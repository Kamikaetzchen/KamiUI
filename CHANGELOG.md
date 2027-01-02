# Changelog

## 2027-01-02

- Core 0.8.1: keep native container button stack counts numeric and
  separate from the styled Count FontString. Restore merchant refund
  arithmetic and refresh native counts when stack contents change;
  preserve the existing custom-slot count alias.

## 2026-12-30

- Bags 0.9.12: show full equipped-bag item tooltips in cached inventory
  and bank bag bars using existing item snapshots. Save the container IDs
  of bank bags; reconstruct older ordered snapshots only when complete
  and matching. Preserve the native live tooltips and safe text fallbacks.

- Professions 0.6.0 / ObjectiveTracker 0.2.0: click tracked normal
  recipes to open the current character's crafting page at the exact
  recipe, including across profession switches. Reveal the selected row
  by expanding its category, clearing obstructing search text and
  scrolling into view; keep the existing tracking checkbox and hover.
  No opening in combat, recraft routing or automatic crafting.

- Core 0.8.0 / Account 0.10.0 / ConsumableBar 0.3.1: group
  preparation food by stat, strongest first, and label the 5% kill-XP
  bonus. Validate 52 distinct nutritious use spells; keep 101 XP foods
  and retire nine non-XP foods without deleting saved selection IDs.
  Keep Rumsey Rum and Dragonbreath Chili separate. Distinguish the
  zone-specific movement effects of Westfall Stew and Sweetpaw Jam.

- Core 0.7.0 / Account 0.9.0 / ConsumableBar 0.3.0: extend the
  Forever catalogue with leveling elixirs, stat food, Rumsey Rum ranks
  and temporary weapon enhancements using the owner's SQL exports.
  Add per-character Best available (default), All usable and All
  consumables planner filters; equal ranks and distinct effects remain
  available, manually chosen lower ranks are retained. The HUD hides
  only selected items above the character's level and refreshes on
  level-up. Retire scrolls without removing saved profile IDs.
  Share exact aura/enchant IDs and correct wizard/mana oil values.

- Account 0.8.2 / ConsumableBar 0.2.1: active consumable profile is
  character-specific; definitions remain account-wide. Migrate the former
  global selection without losing profiles and repair references on rename
  or deletion.
- Nameplates 0.3.6: save the actual Forever friendly-player visibility
  CVar and master visibility alongside enemy and NPC switches. Do not
  override the saved NPC preference during style setup.
- Auras 0.3.0: render simultaneous temporary weapon enchants and imbues
  as separate purple duration bars, deduplicate native data, and refresh
  on equipment changes and expiry with one active visual timer. The new
  weapon bars retain inventory tooltips but not native secure cancellation.
