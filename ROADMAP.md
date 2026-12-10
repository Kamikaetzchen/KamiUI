# KamiUI roadmap and handoff

Last reviewed: 2026-12-07.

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
- [ ] Professions: selecting a recipe sometimes displays an item as
  "Item <ID>" instead of its name. Selecting another recipe and returning
  restores the correct name. Investigate delayed item data and whether
  the existing GET_ITEM_INFO_RECEIVED detail refresh covers the affected
  item; exact affected recipe/item and root cause are not yet known.

## Auctions

- [ ] Validate initial read-only Browse/History, native AH fallback,
  market identity, complete/partial full scans, pagination and throttling,
  persistent price observations and prior-day usual calculation.
- [ ] Owner confirmed initial Browse summary; full scan timed out at
  60 seconds and locked normal search. Retest extended timeout,
  independent full-scan failure handling, local autocomplete, automatic
  single-item drilldown, pagination, commodity tiers and Back navigation.
- [ ] Owner observed subsequent searches returning zero keys after the
  initial search worked. Retest response-aware browse handling with
  consecutive different and identical queries, genuinely empty results,
  browse after detail, and the shared vertical scrollbar. Owner observed
  the two-stage search status; distinguish item search from price
  loading. Validate clickable numeric/name sorting (missing values last)
  and colored currency suffixes. Retest response latency after removing
  fixed pacing and allowing confirmed replies to skip the generic
  settling guard; verify native throttling and consecutive queries.
- [ ] Verify persistent native ItemKeys, direct known lookup after
  reload, existing price record recovery, variant ambiguity,
  unknown/partial names and Back from direct search. Owner confirmed
  direct Sungrass and Fiery War Axe lookup; retest random-suffix gear,
  ambiguous names and explicit Browse discovery.
- [ ] Owner approved the dark gold Auctions window and controls, but
  found its scrollbar too bright and wide. Retest shared four-unit
  darkened scrollbar tints on Auctions, Characters (including switching
  classes and native pages), ItemRating and neutral windows; verify
  unchanged thumb size, drag/wheel handling and scroll positions.
- [ ] Validate Exact checkbox, inline completion/typing/Tab/Escape,
  free-text Browse, full random-suffix names with cached and unknown
  keys, bounded base-name fallback and explicit same-name key selection.
- [ ] Validate full-scan catalogue reconstruction (including bid-only
  listings and random-suffix gear), name/level validation, native
  confirmation of inferred keys and empty-result Browse fallback.
- [ ] Validate always-on inline completion and /exact acceptance,
  mixed semicolon queries, native batch response membership/pagination,
  deduplicated combined summaries and detail/Back navigation. Retest
  shared rarity decoration and thin gold result separators. Owner
  confirmed fast search and generally working presentation.
- [ ] Validate cursor tooltip and the buy bar with small commodity
  quantities across tiers, quote expiration/change, exact individual
  gear buyout, own offers, insufficient gold, cancellation, success
  refresh and ambiguous error/close handling. No automatic retries.
  Owner reported ADDON_ACTION_BLOCKED at the quote request both
  inside pcall and after switching to direct two-argument calls.
  Owner confirmed successful commodity purchase in 0.5.3 after
  pre-call UI mutations were removed and LeftButtonUp registered.
  Retest one-click quote confirmation within the frozen total, quote
  expiration, changed prices, explicit unavailable gear, ambiguous
  errors, native readiness, red refresh notices, quantity retention
  across refreshes/reset on new search and cheapest-row selection
  independently of sorting.
  Owner confirmed one-click buying but observed about two seconds
  to completion. Retest immediate quote confirmation without the
  additional local readiness gate; compare temporary chat timings
  (preflight, quote, confirm, result, total) and check for server drops.
- [ ] Owner confirmed three immediate-confirm purchases in 0.5.5,
  with zero rounded milliseconds of preflight/confirm and about
  1.2–1.4 seconds total. Retain timing diagnostics during sniper tests.
- [ ] Validate integrated single-commodity sniper: price parsing,
  unknown/ambiguous key, Stop while in flight, request reserve,
  eligible hold, capped partial purchase, decrement only on success,
  target completion, changed offers, tab/AH close and uncertain outcome.
  Owner reported repeated Runecloth price-increase rejections and a
  delay between Buy quantity display and enablement. Retest the 750ms
  result hold, 50ms readiness fallback and expanded snapshot-to-click
  and quote-price diagnostics. Keep the original strict price guard.
  Owner measured 337ms to button readiness and 149ms to click;
  increase snapshot hold to 750ms for a usable click window, without
  changing request readiness or price guards.
  Owner then observed a matching Runecloth quote (218 copper, cap
  250 copper), 330ms to ready, 135ms to click, 317ms to quote and
  COMMODITY_PURCHASE_FAILED 844ms after confirmation. Retest 0.6.3
  two-click unlock, early sniper Buy with native queue diagnostics,
  unchanged price caps, dropped requests and no automatic retry.
  Owner confirmed early Buy (1ms) and native quote/confirm queueing.
  Matching Runecloth quotes produced both failure and success; observed
  confirm queue times were 511ms and 506ms respectively. Success
  followed one deliberate click; multiple quote submissions from rapid
  clicks are not established. In 0.6.4 the owner confirmed two single
  Runecloth purchases, two price-cap rejections and an explicit
  eight-unit failure with 29s of native quote duration remaining,
  one quote/confirm call each and no extra quote event. Gold delta
  was zero even on success. Native quote expiration is not supported
  as the cause of this failure; exclusive reservation semantics and
  server rejection reason remain unknown. The native Blizzard buy
  dialog treats COMMODITY_PURCHASE_FAILED as PriceUnavailable.
  Retest 0.6.5 explicit-failure refresh without stopping sniping,
  retained target, ambiguous-outcome lock, compact purchase messages
  and session-only /kami auctions debug toggle. Keep manual clicks
  and price guards unchanged. Owner confirmed three successful buys
  (20 Runecloth) with compact output. Two explicit purchase failures
  subsequently led to rejected price refreshes and stopped sniping.
  Retest 0.6.6: wait 500ms before sending the failed-purchase refresh;
  log late/rejected query events and readable codes in normal chat.
  One retry only for a native drop without send/response evidence;
  other uncertain queries still require reopening AH. Keep remaining
  quantity and all buy safeguards. Owner confirmed continued sniping
  after several explicit failures and repeated price-increase
  cancellations; four sampled cancellations showed DatabaseError (10)
  99-206ms into the refresh job, before the search was sent. In 0.6.7
  move only this specific ignored event to debug; keep diagnostics for
  actual query rejection and other errors. Confirm normal chat stays
  clean and the debug toggle still exposes the ignored event. Exact
  server-side cause remains unknown. Owner observed continued successes
  including 31 Runecloth and price-increase rejections with some quotes
  still below the configured average cap. Retest 0.6.8 Strict checkbox
  default/lock and opt-in higher quote bounded by quantity times cap,
  including over-cap rejection and ordinary strict buys. Measure
  completed sniper search path/timing via debug after reducing local
  polling and prioritizing native events. Keep generic cache guards,
  request caps, manual clicks, offer hold and failed-purchase pause.
- [ ] Add price history plots, multi-item Sniper watchlists and then
  Sell/owned auctions.
- [ ] Add verified Forever disenchant distribution and expected value,
  vendor prices, crafting costs and Waylaid Crate fill-cost alternatives
  to configurable item tooltips; integrate the core price API with
  Account, Bags, Bank and Professions. Review Aux history migration.
  See module README for acceptance tests and data constraints.

## Targeted in-game validation

- [ ] UnitFrames: verify portrait PvP icons on player, target and party
  with Alliance/Horde/FFA and unflagged units, target changes, PvP
  toggles and restricted identities. Verify no combo-point overlap.

- [ ] Player tooltips: verify equipped iLvl suffix for self, other
  players, delayed inspect results, manual inspect priority, rapid
  mouseover switches and unavailable/restricted values. Verify the
  white label and interpolated numeric color at 20/30/40/50/60/70/80,
  including
  clamping and repeated refresh without a duplicate suffix. Existing
  specialization, guild and item tooltip behavior should be unchanged.

These checks remain open where specific results have not been recorded.
They do not require reopening completed design or implementation work.

- [ ] RaidFrames: owner confirmed the 40-member preview and improved
  name readability. Retest the revised 14/8 bar split, 8-unit corner
  and 18-unit central indicators at 50% alpha, full-name truncation,
  aura alignment, dark class-tinted empty health and absent deficit
  text on dead players (including incoming resurrection),
  other sizes/toggles and automatic close on raid
  join. Role/leader/loot icons now also use live unit state. Owner
  observed original Blizzard raid frames reappearing around death.
  Retest hidden-parent suppression across death, resurrection,
  roster changes and combat; verify no protected-action errors and
  normal KamiUI secure unit clicks.
- [ ] RaidFrames: owner observed a secret health arithmetic error when
  joining a raid and mounting. Owner confirmed live raid frames render
  but full-health restricted deficits show -0 and aura borders are
  too thick. Owner confirmed native zero-truncating string formatting
  restores deficits and hides -0, and half-unit aura borders look
  better in live frames. Retest death/resurrection and combat edge
  cases with readable/restricted HP. Validate
  health/power bars, heal prediction, auras, range, status indicators,
  roster/group changes and secure unit clicks in an actual raid.
  The owner reported GetAuraSlots failing under aura restrictions.
  Verify native raid aura containers update during combat without Lua
  aura scans, show personally castable buffs and dispellable debuffs,
  rebind roster changes and do not intercept secure clicks. Verify
  full-frame personal dispel tint in preview and actual raids,
  including multiple types, undispellable debuffs, combat, removal
  and roster rebinding; ensure labels and HP remain legible.
  Verify range fade on valid ordinary/secret checks and reset to
  full opacity on invalid checks, for raid, party and target chains.
  Owner approved preview dispel colors and range fade, but observed
  an opaque poison overlay on a real friendly target. Retest the
  shared parent-frame opacity fix on target, player, party, raid
  and friendly secondary frames. Check readable text, portraits,
  health/power bars, range fade, hostile switches, removal and combat.
  Verify the 50-unit upward anchor shift. Existing party/target
  aura icon behavior must remain unchanged.
- [ ] Bags/Bank: check deferred layout after new loot enters visible
  native slots during combat. Verify equipment-set membership changes
  and deduplication. Check explicit profession/utility bonuses versus
  mere requirements. Active item cooldowns are confirmed in Bags;
  Bank cooldown display has not been tested separately.
  Check delayed item data and category precedence for Recipes, Cooking,
  Junk and Gear. Verify Tools classification, compact collapsed width
  and persistence in live/cached Bags; raw rods and reagents must stay
  outside Tools. Bank is unchanged. Native bank purchases and popup styling remain
  separate work. Seal tooltip mismatch occurs with KamiUI disabled;
  no addon workaround is planned.
- [ ] Account: verify Bags/Bank shortcuts for current and cached
  characters, already-open windows, live bank access, missing cached
  inventory, recycled rows, deferred combat switching and 19-column
  Items layout. The owner confirmed the corrected Bank icon
  and shortcut toggle behavior; different targets must still switch
  directly.
- [ ] Account: verify account-wide AH valuation and tooltip binding counts
  after refreshing each character's equipment, bags and bank. Owner
  confirmed a plausible AH total with one bank still unrefreshed. Test
  bound/unbound copies of the same item, random suffix prices, stacks,
  missing prices, unknown legacy binding, absent Aux and search
  independence. Check alignment below the item counter.
- [ ] Auto Equip: retest mounting/dismounting with originally empty
  gloves/boots (Naked set), normal equipped items, empty trinket slots,
  and full bags. The owner observed "That item doesn't go in that slot"
  on dismount; empty-slot pickup and cursor handling were hardened.
  Confirm the temporary gear returns to bags and no unrelated item moves.
- [ ] Item Rating: verify native stat/tooltip fallbacks, especially
  Warrior weapon and defensive stats; Hunter profiles are implemented.
  Verify Bear Balanced's editable defaults, tooltip visibility and
  gear comparisons in game, including native Armor coverage on leather
  and items with bonus armor. No separate Bonus Armor key is assumed.
- [ ] Professions: check live ability use/drag, recipe selection, crafting
  quantities, input focus, X/Escape during combat, reopening before
  combat ends and missing schematic fallback (only when encountered).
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

- [ ] UI controls: verify recycled list rows and disabled checkbox
  states. The owner confirms window toggles, screen-edge clamping and
  position persistence after reload. Checkbox hover is present but
  barely perceptible; revisit its opacity only if requested.
