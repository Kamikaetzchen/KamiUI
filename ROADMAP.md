# KamiUI roadmap and handoff

Last reviewed: 2026-12-06.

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

- [ ] Chat: investigate local channel numbering starting at 5 and
  unexpected French trade channels using the owner's in-game output
  of `/dump {GetChannelList()}`. No confirmed KamiUI bug.

## Targeted in-game validation

These checks remain open where specific results have not been recorded.
They do not require reopening completed design or implementation work.

- [ ] Bags/Bank: retest sorting, search, stack counts, bag-family colors,
  cooldowns, combat opening/closing, dragging, reload, screen-edge
  behavior and deferred layout. Check new loot entering visible native
  slots during combat and manual weapon swaps beyond the confirmed relic
  swap. Verify equipment-set membership changes, deduplication and
  Utility precedence for a slot also belonging to an Equipment Set.
  Check explicit profession/utility bonuses versus mere requirements
  and uncategorized reagent/keyring row starts.
  Check delayed item data and category precedence for Recipes, Cooking,
  Junk and Gear. Native bank purchases and popup styling remain
  separate work. Seal tooltip mismatch occurs with KamiUI disabled;
  no addon workaround is planned.
- [ ] Characters: verify remaining item-quality rendering edge cases.
- [ ] Item Rating: verify native stat/tooltip fallbacks, especially
  Warrior weapon and defensive stats; Hunter profiles are implemented.
- [ ] Professions: check live ability use/drag, recipe selection, crafting
  quantities, unlearn confirmation, input focus, X/Escape during combat,
  reopening before combat ends and missing schematic fallback.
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
  exact XP hover values. Rested XP with Well Rested is confirmed;
  validation without that legacy skill is deferred, not an active task.
- [ ] Battle Shout: specifically verify initial missing buff on combat
  entry and buffs applied by another Warrior if not already covered.
  The owner confirmed the final CDM-only reminder works in game;
  no further implementation is planned.

## Maintenance

Remove resolved tasks once confirmed. Keep durable rules in DESIGN.md
and ARCHITECTURE.md; record workflow rules in AGENTS.md. Use Git history
for completed work rather than maintaining a second changelog.

- [ ] Hunter Item Rating: the owner confirms the profiles are present.
  Check numeric comparisons against live equipment, level-60 hiding,
  both references, ranged/melee DPS, ranged AP and scoped hit/crit
  formats as needed; tune heuristic weights only with evidence.

- [ ] UI controls: verify recycled list rows, window toggles and combat
  behavior; check checkbox hover and disabled states. The owner approved
  the chamfered appearance, smaller checked indicator and compact
  inventory header widths.
