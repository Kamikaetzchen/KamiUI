# KamiUI roadmap and handoff

Last reviewed: 2026-12-10 (Auctions/Tooltips; other sections retained).

Track outstanding work only. See DESIGN.md, ARCHITECTURE.md, module
documentation and Git history for implemented behavior and decisions.
A planned test is not a confirmed bug.

## GearScore interoperability and shared Inspect service

- [ ] Investigate the installed Forever GearScore addon's exact version,
  source and license (candidate: https://github.com/EfkaBz/GearScore-Forever).
  Verify its formula, quality/slot weights, class-specific rules, rounding,
  incomplete equipment handling and addon-message protocol (prefix,
  payload, channels, identity, request/response and sharing behavior).
- [ ] Extract the existing Tooltips Inspect scheduler and player-data cache
  into Core, preserving Spec/Item Level behavior, external NotifyInspect
  detection, throttling, GUID validation and native Inspect compatibility.
  Coordinate requests, INSPECT_READY, timeouts and ClearInspectPlayer;
  avoid redundant inspections and keep cached data provenance/freshness.
- [ ] Add an optional standalone KamiUI_GearScore module using the shared
  Core service. Match the reference addon's scores and receive compatible
  shared GearScore/Item Level/Spec data; support optional outbound sharing.
  Reuse sufficiently fresh shared data without inspecting where appropriate.
  Treat remote data as unverified, validate payloads and rate-limit messages.
- [ ] Integrate GearScore into player tooltips, own character/native inspect
  views and the native LFG/Group Finder where supported, without requiring
  Tooltips to be enabled. Keep ItemRating independent and unchanged.
- [ ] Validate against the reference addon with identical gear, mixed-addon
  groups, sharing disabled, stale/missing data, cross-realm identity,
  reload, combat, native Inspect and rapid mouseover. A/B test with the
  external GearScore addon enabled/disabled. The earlier raid-frame tooltip
  issue predates its installation; do not assume it has the same root cause.
  Goal: replace the external addon without losing interoperability.

## Consumable Bar and equipment targeting

- [x] Owner confirmed character-specific active Consumable profile,
  Nameplates visibility and simultaneous weapon-enchant Aura bars in game.
- [ ] Verify remaining ConsumableBar profile cases: shared definitions,
  rename/delete fallback, empty profiles,
  weapon enhancements first, Well Fed food second, remaining items by price,
  unknown-price ordering within groups, no empty reserved slots, inventory count,
  cooldown, modified clicks, combat-deferred layout, excluded combat
  categories, single-row scaling and restoration of full-size buttons,
  fixed position across Damage Meter collapse and bottom inset changes.
  Manual /use plus ShowUIPanel(CharacterFrame) worked; automatic native
  panel opening with a Whetstone was confirmed in-game by the owner.
  Verify other enhancements, application/overwrite confirmation, cancellation, no compatible
  weapon, no item, modified clicks, combat and absence of taint.
- [x] Owner confirmed red/green metallic buff frames in Forever.
- [ ] Verify remaining 0.2.0 buff status cases on the English Forever
  client: existing buffs at login/reload, apply/remove/expire in and out of
  combat, identical and differently ranked food, separate alcohol/procs,
  equivalent firewaters and spirit elixirs, natural flasks inside/outside
  their bonus zones, weapon swaps, off-hand and expired/replaced oils or
  stones, profile switches (including combat deferral), empty selection.
  Mocked regression covers catalogue mapping completeness, exact
  strength, safe unreadable values, live texture-only status and ticker
  expiry/cancellation; native aura points and tooltip values remain to
  be verified in game.
- [ ] Verify Characters 0.8.5 native equipment-targeting workflow after
  removing the 0.8.4 redirect (protected pickup errors reported in game).
  Check oils, stones, armor kits and ordinary character window combat use.
  Keep permanent enchanting on KamiUI equipment slots: the updated
  equipment-targeting regression checks the Shift replacement path;
  ConsumableBar regression covers native temporary-enchant panel opening.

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

## WoWDB integration

- [ ] Verify Characters 0.7.0 export v2: existing bag/bank indexes, counts,
  duplicate items, worn bags, absent cache and re-export after acquiring,
  moving or removing gear. Use last bank snapshot without age checks.

- [ ] Verify Characters 0.6.0 live export beside the close button, full
  selection/copy, GUID, all occupied and empty slots, enchants in item
  strings, combat and incomplete-data rejection, cached character view,
  and repeated import into WoWDB. No background sync client.

## Swing Timer

- [ ] Verify SwingTimer 0.2.1 ranged Haste probe on a hunter in Forever:
  Rapid Fire and Deadly Aspects application/fade mid-swing; delayed
  cast-time updates, no Aimed/Sniper learned, secret cast times,
  weapon changes, correct dynamic red wind-up and authoritative next
  PLAYER_SWING. Confirm Auto Shot keeps firing during Aimed/Sniper,
  no manufactured clipping, and unchanged melee/Hawk behavior.

- [ ] Verify Summon Hawk 0.2.0 in Forever: all learned ranks, two
  independent 18-second countdowns, third-cast replacement, native
  summon slot visibility and early dismissal/death, reloading with
  active Hawks, settings persistence, and gapless ranged/melee layout.
  Confirm the existing non-Hunter swing behavior remains unchanged.

## Open investigations

- [ ] Verify Philosopher's Stone appears in Tools in live and cached Bags.

- [ ] Chat: investigate local channel numbering starting at 5 and
  unexpected French trade channels using the owner's in-game output
  of `/dump {GetChannelList()}`. No confirmed KamiUI bug.
- [ ] Professions: selecting a recipe sometimes displays an item as
  "Item <ID>" instead of its name. Selecting another recipe and returning
  restores the correct name. Investigate delayed item data and whether
  the existing GET_ITEM_INFO_RECEIVED detail refresh covers the affected
  item; exact affected recipe/item and root cause are not yet known.

## Auctions

- [ ] Verify Auctions 0.19.2 packed SavedVariables in Forever: legacy
  migration, login/reload/logout, full scan, price history and cooldown
  persistence, corrupted snapshot preservation and normal AH actions.
  Offline codec and full-data migration round-trip verified. Owner
  confirmed initial in-game login and price history/chart after offline
  migration; reload/logout and remaining cases pending.

### Current handoff (2026-12-10)

Single-commodity Sniper is usable in normal play; defer further latency
tuning unless a new bottleneck is measured. Owner verified repeated
Runecloth purchases, partial quantities and target completion, and
continued sniping after explicit purchase failures and price changes.
Early Buy and native quote/confirm queueing work in the sampled client.
A failed matching-price quote still had 29s of native validity left;
the server's rejection reason, reservation semantics and cross-player
priority remain unknown. Late DatabaseError (10) after quote
cancellation was observed before the refresh was sent; the known
ignored case is debug-only.

In 0.6.8, five idle explicit searches showed 84–123ms send-to-result,
2–13ms result-to-snapshot and 604–652ms between calls (about 633ms
average). Eligible Buy enabled in about 1ms; the sample did not
exercise the generic settling guard. Strict mode rejected quotes
over Max / unit. Non-strict acceptance has not been confirmed in game.
0.6.9 removes successful per-query debug lines and their temporary
timing bookkeeping; /kami auctions debug retains purchase traces
and query-error diagnostics. No purchase or scheduling changes.

### Remaining validation

- [ ] Verify 0.19.5 incremental auction storage: automatic format-1
  upgrade, no-change and single-item reload, full-scan dirty queue,
  combat/instance pause, rollover/import/deletions and last-minute
  logout flushing. Offline round-trip and mutation tests; verify actual
  frame times and client persistence in Forever.

- [ ] Verify 0.19.3 Bookmarks / Recent searches: 19 complete rows per
  column, scroll to the final entry, counts and replay/bookmark actions.
- [ ] Verify 0.19.4 smooth saved-search scrolling on a large market:
  mouse wheel and scrollbar redraw only the active cached column;
  reopening/history changes refresh colors and recency.

- [ ] Verify Auctions 0.16.0 native category browser: empty-name Containers
  / Standard Containers / Bag, armor slots, name + category, pagination,
  filtered exact and semicolon queries, empty results, history/bookmarks,
  reset, native switch, item-click search and unchanged purchase guards.
  Owner confirmed category search; cold-cache names resolved only after
  repeat search in 0.16.0.
- [ ] Verify 0.17.0 expandable category tree, all range filters separately
  and combined, native usable/required level, Slots column and sorting,
  unknown metadata and reference handling, 8s bounded metadata wait and
  late event repair, filter history replay, reset, exact/multi searches,
  sniper guard and unchanged detail/purchase behavior.

- [ ] Verify InfoPanel 0.1.11 clock left-click calendar and right-click
  stopwatch toggles, including first load and repeated clicks. Preserve
  local/server time hover and other InfoPanel actions.

- [ ] Verify 0.15.2 Auctions / 0.4.3 Tooltips shared smooth price
  comparison gradient at 25/62.5/100/137.5/175%, clamped endpoints,
  unknown references, reused list rows, pinned Usual and Shift stacks.
  Owner approved the evenly spaced gradient preview.

- [ ] Verify 0.14.2 Sell Match Price / Undercut toggle between Refresh
  and Clear, selected market and pinned Usual row as source (1c/1s),
  noncompounding toggles, retained highlights, manual price edits,
  refreshed tiers, nonpositive results and persistent duration state.
  Owner confirmed flat market list, sellable inventory and the pinned
  100% Usual row layout.
- [ ] Verify 0.11.0 commodity cumulative tier selection, manual quantity
  highlight, average/total, own-item exclusion, UI sorting independence,
  unchanged sniper target and purchase/quote guards. Matches appears
  only for multi-key summaries, with no direct discovery request.
- [ ] Verify 0.11.1 timestamp-free saved searches, legacy timestamp
  migration, recency/cap and preserved bookmarks. Owner approved
  the two-list layout and cumulative commodity quantity selection.
  Check partial gold highlights and manual quantity changes.
- [ ] Verify session-only missing ID diagnostics: top 20 by final
  unresolved listings, current readable counts, overlap with the previous
  stable same-market scan in the same session, no overwrite on abandoned
  passes. Owner's 0.12.3 scan had 357798/365728 readable in 157.09s,
  7930 unresolved across 5964 known IDs (243 entirely unreadable).
  All final rejections were missing names; fallback recovered 1264 late
  complete rows and zero incomplete ones. Broad distribution does not
  establish random failures or cross-scan recurrence. Keep the scan
  algorithm unchanged for now.
- [ ] Verify remaining full scan fallback and Usual Price guards. Owner's
  0.12.0 trace: 340561/349577 readable in 252.70s, no rereads,
  9016 unresolved across 6996 known IDs, 28104 new references
  (706 complete, 27398 estimated). Strict retry gains became tiny
  after ~40s. Cap strict retries at 60s with rolling 0.1%/10s
  progress threshold; run two final bounded fallback passes over
  unresolved indices. Validate useful incomplete price/identity fields,
  reject ambiguous variants/zero buyouts, check recovery/rejection
  counters and ensure no duplicate counts or incomplete key learning.
  Verify 75% per-ID coverage, unknown-ID and abandoned-pass guards,
  per-block quality precedence, chronological EMA with alpha .25,
  missing-day handling and legacy reference retention. Preserve
  600s reply / 300s local read budgets, bounded local rereads and
  900s cooldown, with the single manual silent-timeout exception.
- [ ] Verify 0.15.1 silent full-scan timeout at 180s after the owner
  observed 600s without any native events in 0.15.0. Test manual retry,
  retained cooldown after a second silence, late replicate revocation,
  reload/logout and market changes, active reply up to 600s and
  unchanged normal snapshot processing. No automatic retries.
- [ ] Verify 0.12.4 session-only /kami auctions scanlog: copy works after
  closing the AH; a new accepted scan replaces the old log and clears
  its visible copy. Reload/logout discard log and missing-ID baseline.
  Legacy diagnostic fields are removed on login; verify price history,
  key catalogue, search history and cooldown remain intact.
- [ ] Verify 0.10.0 Sell eligibility: owner saw an empty inventory and
  generic failure even for Runecloth. Correct native token truthiness,
  documented key defaults and item-info fallback; check diagnostic
  rejection counts and explicit failure reason if still empty.
  Confirm 2/8/24h labels and deposit, then post a low-value item.
- [ ] Verify 0.14.1 Browse search history opens by default at each AH
  visit; accepted searches switch to results. Check rarity-colored
  [exact names], muted free-text and unknown names, combined expressions,
  replay, toggle bookmarks, deduplicate repeated searches,
  persist across reload, retain favorites beyond the recent cap, leave
  item-price History unchanged, and do not record background scans.
- [ ] Verify 0.9.1 X/Escape ends the active AH interaction (native
  window closes and normal close sound plays); reopening works,
  offline History hides locally, walking away does not double-close,
  and in-flight quote/query/post handling remains conservative.
  Owner confirmed 0.9.0 only hid KamiUI; session stayed open.
- [ ] Verify 0.9.0 native bag click regression: Comprehend Scroll,
  disenchanting/enchant targeting, native item use, drag/split, chat
  links and combat swaps with AH closed. The 0.8.0 OnClick wrapper
  triggered ADDON_ACTION_FORBIDDEN in protected UseContainerItem.
  Native handler restored; verify PostClick shortcut and slot-owned
  stack-split dismissal, and parked right-button shield passthrough
  (especially normal left click, targeting, tooltip and drag).
- [ ] Verify 0.10.0 Sell: Shift-left-click selection, scrollable carried
  inventory (commodity grouping, exact gear slots, native quantities,
  bank exclusion, inventory changes), commodity quantity/
  Max and single-item buyout, exact-key queries and complete price tiers,
  vendor/Usual/suggested prices, low-tier heuristic, manual override,
  60s refresh, native duration and deposit, changed slot/GUID/quantity,
  insufficient funds, restricted posting and server confirmation,
  explicit success/error and ambiguous outcome lock. Confirm no
  competing purchases/queries or hidden native Sell query. Test with
  low-value items first; native fallback remains available.
- [ ] Verify 0.9.2 native AH header toggle: restore standard top-left
  position and opacity, tolerate rounded parking coordinates, repeat
  reveal/hide and close/reopen without anchor drift. Owner confirmed
  native mode previously left the frame at RIGHT + 2000.0002441406
  with alpha 1; manual repositioning revealed it. Test with Aux off.
  Default invisible and
  non-interactive, native won notifications, native posting/cancel,
  no competing KamiUI requests, fresh search after return, native
  panel reanchors, separate bag right-click shield and passthrough, combat restore,
  AH close/reopen and native close button; KamiUI X/Escape now
  ends the actual interaction (0.9.1).
  Forever's native OnHide closes the session; parking must not fire it.
- [ ] Verify 0.9.0 right-click exact search only in Auctions rows
  (Browse/History) and Shift-left-click in live/cached Bags and Bank,
  Account Items, Professions output/reagent icons, live/cached
  Character equipment and flyout. Check tab switch, random suffixes,
  ambiguous names, empty slots, busy queries/purchases, focused chat,
  other modifiers, enchant targeting, cursor/drag, combat and ordinary
  native right-click posting/use. No global native item hook.
- [ ] Verify 0.6.9 quiet idle searches with debug on, clicked purchase
  diagnostics and query-error reporting. Test Strict default/lock,
  non-strict higher aggregate quote within the frozen quantity cap,
  over-cap rejection and ordinary strict buys.
- [ ] Verify 0.12.3 non-commodity bucket buyouts: cheapest eligible recipe
  bucket with Qty > 1 is selected; purchase quantity stays locked to
  one, exact price and ownership are revalidated, and one click buys
  one item. Confirm the next refresh and normal gear/commodity buys.
- [ ] Exercise remaining purchase lifecycle cases: exact gear buyouts,
  own/account listings, insufficient funds, expired/unavailable quotes,
  cancellation, ambiguous outcomes and two-click Unlock, Stop/close
  while in flight, one bounded dropped-refresh retry, and request
  budget/quantity retention across refreshes. No automatic purchases.
- [ ] Recheck Browse/History and native fallback, full-scan cooldown and
  independent timeout handling, complete/partial pagination and
  throttling, market identity, persistent observations and prior-day
  Usual Price; validate mixed semicolon/batch membership and genuinely
  empty or consecutive different/identical results.
- [ ] Verify persistent native ItemKeys and recovery after reload,
  full-scan catalogue reconstruction (including bid-only and
  random-suffix gear), name/level validation, ambiguous or unknown
  exact names, native confirmation/fallback, inline completion
  (Tab/Enter/Escape, /exact), multi-key Matches navigation and local sorting.
  Known direct Sungrass and Fiery War Axe lookup already worked.
- [ ] Recheck cursor tooltips, cheapest-row selection, rarity-colored
  Browse/History/Sell names, widened Item column without Usual / unit,
  retained percent sorting, shared rarity decoration, thin gold result
  separators and four-unit scrollbar
  tint/drag/wheel across Auctions and other affected windows.

### Next features

- [ ] Multi-item Sniper watchlist: separate item keys, price ceilings,
  target quantities and remaining quantities; schedule through the
  existing one-query manager and shared request budget. Preserve a
  manual click for every purchase. Evaluate UI and scan allocation.
- [ ] Verify 0.19.1 compact Browse/History layout: 14 full rows, status
  counter, filter-context hover, shared red clear button, chart labels
  and spacing for simultaneous purchase/sniper notices and totals.
- [ ] Verify 0.19.0 daily reference median: six UTC blocks, coverage and
  latest tiebreak within a block, equal weighting despite frequent sniping,
  even/odd median rounding, legacy/imported points, midnight/reload,
  minimum coverage and block count in chart, unchanged Usual and lows.
  Verify full-height sidebar, aligned footer, Back label, and Cancel/Unlock
  and totals/warning spacing in the narrower right-hand footer.
- [ ] Verify 0.18.0 fixed-size AH, persistent independent sidebars, compact
  filters, conditional slots/required level, quality dropdown and checkbox,
  offline History metadata, legacy price bookmark review, widened Sell/
  Auctions, 14-day chart gaps/quality/Usual/hover, and warning/Cancel/
  Unlock placement at actual UI scale. Verify purchase/sniper behavior.
  Later: optional plot range selector (1/7/14/30 days).
- [ ] Verify 0.15.0 owned auctions against native AH: current-character
  active/sold rows, quantities, total bids/buyouts and incoming gold,
  exact or band-only times, countdown and delivery tooltip, refresh,
  empty/full/unreadable results and session/native-mode isolation.
  Confirm updates after sales/posts; no inferred historical sales.
- [ ] Owned-auction cancellation; extend Sell after validating
  initial manual posting, suggestions and warnings. Review broader gear
  comparisons, bids/multisell and special items.
  Retain the native AH fallback.
- [ ] Verify Tooltips 0.4.2 Shift stack AH pricing in live and cached
  Bags/Bank: hold before hovering, press/release while hovering,
  both Shift keys, quantity changes and recycled/empty slots, no
  known Usual, single items and AH result buckets. Check line width,
  native money frames and other addon lines remain intact.
- [ ] Verify 0.14.1 Auctions / 0.4.2 Tooltips provisional disenchant
  value and distribution on green/blue/purple equipment, shields,
  non-equipment, bound items and characters without Enchanting.
  Check placement after AH Price, rarity-colored material names, no
  duplicate rows, missing price as zero, and actual material outcomes.
- [ ] February 2027: review available Forever-specific disenchant rules,
  distributions and exceptions against newer evidence; Aux rules are
  provisional until then.
- [ ] Add vendor prices, crafting costs to configurable item tooltips; integrate the core price
  API with Account, Bags and Bank. Professions already uses Auctions.
  See module README for acceptance tests and data constraints.

- [ ] Add a reusable Core copy dialog for diagnostic output and exports,
  based on the Characters WoWDB export dialog. Support multiline text,
  scrolling, selection and copy, plus a developer command to dump API
  tables (including nested fields) without chat truncation. Avoid cycles,
  excessive output and inaccessible values. Reuse for character exports
  where practical; do not require new modules or persistent debug data.

- [ ] Verify Tooltips 0.5.0 Waylaid Crate fill costs in game: native use
  line replacement, two to five or more alternatives, latest unit prices,
  cheapest ties, unknown prices, repeated hovers and unchanged crate AH
  price. Owner confirmed crate rendering, multiple alternatives and ties;
  unknown prices remain unverified. Consider a configuration toggle.
- [ ] Verify Tooltips 0.5.1 Craftsman's Writ required item unit price
  above the native quest-start line, unknown prices and unchanged crate
  and writ AH prices. Assume one required item until contrary evidence.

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
- [ ] Verify Characters 0.5.9 school damage under Modifiers with
  Fire/Frost/Shadow gear, all six schools, equip/buff changes, identical
  school values, cached characters and restricted native stats. Compare
  with Blizzard's Spell Damage hover breakdown.
- [ ] Verify ObjectiveTracker 0.1.7 per-character position, minimized
  state, height mode and collapsed sections across character switches and
  reloads. Check independent migration from legacy account preferences.
- [ ] Verify Bags 0.9.12 cached bag-bar item tooltips in Forever:
  inventory and bank, legacy snapshots, current closed bank, character
  switching, base/empty slots, and live bag tooltips. Offline regression
  covers exact link/ID lookup, legacy fallback and bank snapshot mapping.
- [ ] Bags/Bank: check deferred layout after new loot enters visible
  native slots during combat. Verify equipment-set membership changes
  and deduplication. Check explicit profession/utility bonuses versus
  mere requirements. Active item cooldowns are confirmed in Bags;
  Bank cooldown display has not been tested separately.
  Verify 0.2.55 shared equipment-slot search (Hands, Chest, Finger)
  in live/cached Bags, Bank and Account; preserve name/category matches,
  clearing search and dimming of nonmatches with missing metadata.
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
- [ ] Account: validate the Consumables planner in-game (custom profiles,
  item cache, native tooltips, grouped rows, scrolling and dropdown).
  Check create, rename, duplicate names, delete including last profile,
  identical catalogue and stat sorting, live bag counts including zero, profile/selection persistence
  across reload and login, multi-group item selection, alternative
  replacement and uncertain overlap warnings. Verify mixed elixirs
  (especially Cunning, Ferocity, Grizzly and Sages), class-buff
  overwrite and weapon-hand rules before making stronger stacking claims.
  Expanded catalogue includes health/health regeneration, spell schools,
  healing, flasks (including Natural variants), Blasted Lands, food,
  potions, recovery and utility. Verify item availability
  and current tooltips on the live realm, especially phase-dependent
  items and weapon enhancements. Major Troll's Blood remains excluded.
  Verify 24-unit icons, 30-unit rows, five aligned columns, category
  separators/continuation shading, scrolling and effect captions in-game.
  Automatic AH-price optimization is not planned.
- [x] Owner confirmed the level-18 Shaman's Best available and All usable
  filters show the expected leveling ranks.
- [ ] Verify remaining Account / ConsumableBar leveling cases:
  per-GUID persistence, rank boundaries,
  equivalent food, distinct weapon types, selected lower ranks retained,
  above-level selections hidden only in the HUD/filtered planner, level-up
  refresh, exact new aura/enchant IDs, shield coatings and live availability.
  Automatic rank upgrades intentionally deferred; scroll selections ignored.
  SQL client records do not establish current-phase obtainability.
- [ ] Verify Account 0.10.0 / ConsumableBar 0.3.1 food stat groups in
  Forever: descending strength, continuation rows, compact XP captions
  and empty groups hidden. Confirm ordinary food grants 5% kill XP,
  alcohol/proc stacking, and the two distinct zone-specific movement
  auras. 52 use-spell tooltips verified; Lua regression tests cover
  all 101 retained foods, nine retired IDs, rank filtering and status.
  In-game XP behavior and caption fit remain unverified.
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
- [ ] Verify Professions 0.5.1 header chain button and Shift-click on
  current-character overview cards, open/closed chat, ordinary clicks,
  and hidden link button for offline characters and overview. Owner
  confirmed 0.5.0 Enchanting link after reload and delayed chat insertion.
  Other professions, rank changes and character switches remain unverified;
  manual construction is limited to Alchemy and Enchanting.
- [ ] Verify Professions 0.6.0 / ObjectiveTracker 0.2.0 tracked-recipe
  navigation in game: closed/current/different profession, cached alt
  view, collapsed category and search, untracking via the existing
  checkbox, and combat rejection. Offline regression covers dispatch,
  delayed data, exact selection, scrolling and cancellation; native
  opening and client event order remain unverified.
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

### Auction history import and price consumers

- [ ] Verify 0.13.0 explicit current-market Aux v3 import, reload and
  duplicate guard, native price precedence and suffix identity; confirm
  the 0.3.4 tooltip line and 0.3.18 Professions prices with Aux disabled.
  Owner confirmed the Aux import added 478745 daily references and the
  tooltip displays the imported history; the revised placement was
  approved. Verify native coin frames, missing-sell-price fallback,
  no duplicate rows and the remaining Professions checks. Remove the
  one-time importer only after explicit owner approval. Imported daily
  lows are temporary reference estimates. Account valuation remains
  a separate integration.

- [ ] Account: verify daily gold OHLC snapshots (login, money changes,
  midnight, reload/logout); verify the Gold tab OHLC table; add candlestick history later.
  History measures character cash; mail in transit is not included.


- [ ] Verify Characters 0.7.1 auto-equipment restoration across instance entry/exit and loading screens with Carrot, riding gloves and boots; confirm manual equipment changes remain respected.

- [ ] Verify remaining Nameplates 0.3.6 individual toggles and reload: enemy,
  friendly-player, friendly-NPC and master visibility.
  Forever uses `nameplateShowFriendlyPlayers`, not `nameplateShowFriends`.
  Verify native keybindings and options remain functional, including NPC
  visibility after subsequent zone transitions.
- [ ] Verify remaining Auras 0.3.0 cases: main/offhand (and ranged where
  applicable), same-duration effects,
  refresh, expiry, weapon swaps, combat and reload. Confirm native
  enchant IDs, names and icons; ambiguous metadata must not be mislabelled.
  Custom weapon rows show inventory tooltips, not secure cancellation;
  ordinary helpful/harmful auras retain native behavior.

- [ ] Verify DamageMeter 0.4.6 scrolling with more than eleven sources, mouse wheel, slider drag, view/session changes, percentages and source detail clicks.

- [ ] Investigate intermittent native player tooltip fallback on raid frames (observed in Demonixia). Compare raid-frame hover with and without target and direct world hover, in/out of combat; check accessible unit token, GUID and class data before cache lookup. Existing successful spec/item-level cache TTL is 600 seconds, but fallback returns within 1–2 seconds after clearing target. Consider retaining successful group-member cache entries for group membership via GROUP_ROSTER_UPDATE, without extra inspect requests; do not change tooltip formatting before identifying the cause.
- [ ] Investigate intermittent combat chat taint attributed to KamiUI_Quests: Blizzard ChatFrameUtil.SetLastTellTarget (line 649) attempts string conversion on a secret string in chatEditLastTell during WHISPER MessageEventHandler. Observed during Demonixia phase 2/early phase 3; inspect quest chat hooks/output and reproduce with taint diagnostics when possible. Attribution is not proof of the originating operation.

- [ ] Auctions 0.19.10: verify native minimum-quality filtering and Usable only together and separately; verify unfiltered browse, history and item-key batch quality filtering. The missing native quality mask was confirmed in game (43 usable Enchanting recipes of 64 after adding all qualities).

### Auctions: Wishlist / Price Alerts

- [x] Auctions 0.20.0: account-wide Wishlist with exact price identity, manual name/ID/link input, editable max unit price and optional inclusive local expiry. Expired entries remain inactive; reminder once, persisted across logins.
- [x] Dedicated tab with shared controls, item icon/tooltip, last observed market price, qualifying-price highlight, row edit and close-button removal.
- [x] Check fresh observations once after a successful manual Browse (including an entire combined search) or full scan. Aggregate lowest positive unit price per identity, alert once per operation at or below target. Browse minimum may be a bid; full scan uses buyout. Skip abandoned scans, failures, details (including direct exact detail searches), sniping, imports and History. No extra queries or automatic buying.
- [ ] Verify in game: name/ID/link input and duplicate handling, add/edit/remove and scrolling, offline Wishlist and reload persistence, expiry reminder, single/combined Browse and full-scan alerts (including subsequent scans); no alerts from sniping, detail/history/import or incomplete/aborted queries.

- [ ] Verify Characters 0.8.3 equipment set bank transfers in Forever. Owner confirmed basic transfers, arrows and blue status after opening the bank in 0.8.0. Test immediate batch submission, partial capacity, deposit-only idol exclusion and retrieval of banked idols. Check native bank locations across tabs, duplicate and shared gear, full bags, combat and closing mid-transfer. Confirm arrows hide in cached views, banked sets stay blue after closing and reloading, and a sold piece takes precedence in red.

- [ ] Verify RadialMenu 0.2.5 E-wheel Mana Recovery beside Mana Potions: strongest usable Mage mana gem, Demonic Rune, Dark Rune, Night Dragon's Breath in that order; favorites, stack counts, native cooldowns, no duplicate categories, Warrior/Rogue exclusion and combat submenu fallback. Confirm shared cooldowns and any Forever-specific gem variants in game.

- [ ] Verify Bags 0.9.11 / Core 0.6.9 merchant appearance warning in Forever: unbound BoE with unknown appearance, known alternate source, bound gear, cold item data, native Yes/No/Escape, slot movement, merchant close/reopen, combat, modified clicks and native bag actions. Right-click guard covers KamiUI carried slots only; cursor-drop and other addons/native bags are not covered. Owner diagnostics confirmed the uncollected appearance of an unbound green BoE and isolated the missing guard to Core SafeCall truncating GetItemInfo before bindType (result 14). Core now preserves all returns; mocked regression tests for SafeCall and the guard fail before the fix and pass after it. Owner confirmed the warning popup for the uncollected green BoE in-game. Check the confirmed sale action and remaining cases before marking fully verified; unknown API data does not trigger a warning. The four outdated standalone tests were updated or replaced; all 12 mocked regression scripts now pass.

- [ ] Verify Core 0.6.4 /kdump and KamiUI:Dump in Forever: nested tooltip tables, multiple returns including nil, secret values, cycles, errors, scrolling, Ctrl+C and Escape. Output has explicit depth/size limits; expression evaluation uses the client loadstring API.
