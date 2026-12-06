# KamiUI roadmap and handoff

Last reviewed: 2026-12-02.

Track outstanding work only. See DESIGN.md, ARCHITECTURE.md, module
documentation and Git history for implemented behavior and decisions.
A planned test is not a confirmed bug.

## Dark-metallic design

- [ ] Design and roll out the remaining HUD modules in focused iterations:
  ActionBars, Minimap, UnitFrames, XPBar, Timers, SwingTimer, Auras,
  Cooldowns, Nameplates and RadialMenu. The owner deferred these until a
  separate design round; no fixed rollout order.
- [ ] Review asset redundancy after integration (mirrored ornaments,
  shared frames, unused accent layers). Preserve legacy assets until
  usage and visual quality are established.
- [ ] Review native quest reward icon styling separately, preserving
  native actions and protected controls.

## Open investigations

- [ ] Rested XP: offline predictions of 150% were observed while live
  values were about 120% at Well Rested 0/5. Stale pre-GUID snapshots
  were a possible explanation, not a proven cause. Compare fresh
  offline snapshots with live values. Do not change the assumed 5%
  per 8h resting or 32h outside without measurements or reliable evidence.
- [ ] RadialMenu: newly received Conjured Water was missing until a
  dungeon loading screen triggered a rescan. Item/tooltip availability
  or event timing is suspected; inspect before fixing. Known drink
  fallback IDs do not cover all conjured drinks.
- [ ] Chat: investigate local channel numbering starting at 5 and
  unexpected French trade channels using the owner's in-game output
  of `/dump {GetChannelList()}`. No confirmed KamiUI bug.

## Targeted in-game validation

These checks remain open where specific results have not been recorded.
They do not require reopening completed design or implementation work.

- [ ] Bags/Bank: live and cached inventory, drag/drop, sorting, search,
  bag-family colors, rarity/quest glow, cooldowns and combat updates.
  Retest combat toggling, dragging, reload and screen-edge behavior
  after the TOP-anchor rollback. Native bank purchases and popup
  styling remain separate work.
  Riding Gear display and dragging between slots confirmed by owner.
  Verify collapse/expand, sorting and mount swaps, cached characters,
  search and deferred combat layout. Per-set sections worked in game
  but were replaced by one compact Equipment Sets section on owner
  feedback. Verify deduplication, riding overlap, saved-set changes,
  gear swaps and native item actions. Combined set swapping
  confirmed by owner. Test expanded Utility Gear classification,
  especially new Forever profession items/enchants, EN/DE tooltip
  bonuses, cache loading and exclusion of mere profession requirements.
  The owner confirmed live Consumables grouping, including campfire
  and first aid kits. The owner showed a Waylaid Crate in the ordinary
  grid after the name-filter change. Verify Sealed Crate and undeciphered
  Mage Scroll: exclusions, ordinary buff scrolls, delayed item names
  and non-English client behavior. Check compact
  inventory headers, their display order and expanded/collapsed height.
  Test Recipes,
  Cooking Ingredients and Junk sections, cached views, category
  precedence, native class/subclass coverage and unknown item data.
  The owner confirmed live Quest Items grouping, including previously
  unmarked items. Verify cached grouping, gold glow, native quest
  flags, quest-start markers, collapse and combat.
  Seal tooltip shows Merchant's Favor even with KamiUI disabled; direct
  item/tooltip API queries return the correct name. No addon workaround.
- [ ] Bags: owner approved compact headers. Verify Consumables above
  the normal grid, reagent/keyring row starts, Gear classification,
  always-expanded Gear and Equipment Sets in live/cached views,
  Owner approved 32-unit slots; verify 16-column Bank window fit,
  cached views, stack counts and 12-column compact category packing
  (including collapse, large counts,
  header width and mixed heights), manual combat weapon/relic swaps
  and newly looted items in visible
  slots. The separate Characters combat strip caused a reload error
  and was removed in favor of native bag buttons. Character flyouts
  remain out-of-combat only.
- [ ] Characters: cached alt class tint and additional item quality
  and quest glow states. Item Rating: verify supported class profiles
  and native stat/tooltip fallbacks, especially Warrior weapon and
  defensive stats. Hunter has no registered rating profiles.
- [ ] Professions: current and cached views, ability use/drag, recipe
  selection, crafting quantities, unlearn confirmation, input focus,
  X/Escape during combat and reopening before combat ends. Live
  location updates and Shift-click equipment enchant replacement
  confirmed by owner. Verify cached recipe detail APIs on an alt with
  a different profession and without a live profession open; check
  output, materials, descriptions, neutral statuses and disabled crafting.
  Check missing schematic fallback and normal live crafting.
- [ ] Native map/quest chrome: pooled navigation, maximize/minimize
  and preserved native actions. Verify QuestFrame greeting titles and
  GossipFrame with quest and conversation options, scroll/recycled rows,
  NPC portrait, repeated interactions and unchanged native actions.
  Background dragging and position persistence were confirmed by the
  owner, as were GossipFrame and corrected QuestFrame greeting clicks.
  Verify greeting text alignment after changing the font anchor; also
  check wheel scrolling, reward controls and dialog transitions.
  Review class tint on compact HUD and native windows.
- [ ] Account: targeted regression checks for the item-finder tab and
  exact XP/rested hover values, including offline snapshots. The owner
  approved the completed character overview design.
- [ ] Battle Shout: specifically verify initial missing buff on combat
  entry and buffs applied by another Warrior if not already covered.
  The owner confirmed the final CDM-only reminder works in game;
  no further implementation is planned.

- [ ] Pet page: verify tab visibility/order and width with and without a
  pet, model, XP, happiness/loyalty/training/diet and pet stats, updates
  during play, cached-character navigation and restricted combat data.

## Maintenance

Remove resolved tasks once confirmed. Keep durable rules in DESIGN.md
and ARCHITECTURE.md; record workflow rules in AGENTS.md. Use Git history
for completed work rather than maintaining a second changelog.

- [ ] Hunter Item Rating: verify four profiles, both references, level-60
  hiding, ranged/melee DPS, ranged AP and scoped hit/crit item formats;
  check comparisons against live equipment and tune heuristic weights.

- [ ] Owner approved the tinted chamfered expand/collapse appearance.
  Verify stable header widths and text positions, reused list rows,
  window toggles and existing combat behavior. Check chamfered checkbox
  checked/unchecked/hover/disabled states and matching Target Macro
  control sizes and mirrored insets.
