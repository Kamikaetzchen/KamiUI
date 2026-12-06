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

- [ ] Bags/Bank: retest sorting, search, stack counts, active item
  cooldown display, reload, screen-edge behavior and deferred layout
  after new loot enters visible native slots during combat. Verify
  equipment-set membership changes and deduplication. Check explicit
  profession/utility bonuses versus mere requirements.
  Check delayed item data and category precedence for Recipes, Cooking,
  Junk and Gear. Native bank purchases and popup styling remain
  separate work. Seal tooltip mismatch occurs with KamiUI disabled;
  no addon workaround is planned.
- [ ] Characters: verify remaining item-quality rendering edge cases.
- [ ] Item Rating: verify native stat/tooltip fallbacks, especially
  Warrior weapon and defensive stats; Hunter profiles are implemented.
- [ ] Professions: check live ability use/drag, recipe selection, crafting
  quantities, input focus, X/Escape during combat, reopening before
  combat ends and missing schematic fallback (only when encountered).
- [ ] Account: targeted regression checks for the item-finder tab and
  exact XP hover values. Rested XP with Well Rested is confirmed;
  validation without that legacy skill is deferred, not an active task.
- [ ] Battle Shout: verify a buff applied by another Warrior when the
  opportunity arises. The owner confirmed the reminder otherwise works.

## Maintenance

Remove resolved tasks once confirmed. Keep durable rules in DESIGN.md
and ARCHITECTURE.md; record workflow rules in AGENTS.md. Use Git history
for completed work rather than maintaining a second changelog.

- [ ] Hunter Item Rating: the owner confirms the profiles are present.
  Check numeric comparisons against live equipment, both references,
  ranged/melee DPS, ranged AP and scoped hit/crit formats as needed.
  Leveling uses hideAtLevel = 60; defer direct validation until the
  character reaches level 60. Tune weights only with evidence.

- [ ] UI controls: verify recycled list rows, window toggles and combat
  behavior; check checkbox hover and disabled states. The owner approved
  the chamfered appearance, smaller checked indicator and compact
  inventory header widths.
