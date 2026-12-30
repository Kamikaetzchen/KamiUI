# Changelog

## 2026-12-30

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
