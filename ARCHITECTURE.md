# KamiUI architecture

KamiUI targets WoW Forever (current TOC interface 16001; level cap 60).
It consists of a shared core and separate `KamiUI_*` addons. Consult
[MODULES.md](MODULES.md) and the actual TOC files for dependencies and load order.

## Core responsibilities

| Path under KamiUI/ | Responsibility |
| --- | --- |
| Core.lua | Shared utilities, safe API access, character profiles and databases |
| Consumables.lua | Shared static consumable catalogue and stat-sorted display groups |
| CharacterIdentity.lua | Player GUID lookup and session cache |
| Media.lua | Shared texture paths and media helpers |
| Palette.lua | Central semantic colors and opacity values |
| Styles.lua | Shared styling, dimensions and visual state metrics |
| Layout.lua | Central layout constants |
| Components/ | Reusable windows, tabs, buttons, inputs, item slots and other UI elements |
| Components/Metallic.lua | Opt-in metallic textures and anchored nine-/three-slice rendering |
| Events.lua | Shared event dispatch |
| Scheduler.lua | Deferred work and combat-safe scheduling |
| Modules.lua, Commands.lua | Module registration and command handling |

Feature addons should use the existing core APIs rather than reproduce them.
Read current implementations before extending them. Keep style, content,
layout and secure behavior separate.

The Core consumable catalogue is static reference data. Display groups and
stacking relationships are separate; an item can appear in multiple groups.
Account stores user-created named profiles and item-ID selection sets
in `KamiUIDB.account.consumables.profiles` (shared across characters).
The active profile label belongs to each player GUID under
`consumables.characters`; the former global label is a migration default. The planner filter is also
per GUID, independent of the selected profile. Best available (default)
compares explicit like-for-like rank families by stat magnitude at the
character level, preserving ties and usable selected lower ranks. All
usable filters by required level only; All consumables bypasses the filter.
None of these modes mutates profile selections. Food display groups use
separate stat keys for descending strength; the shared food stacking
layer remains unchanged. Ordinary food is restricted to verified
5% kill-XP items. The catalogue records the use-spell ID confirming XP
separately from aura IDs, stat amounts and rank families. XP is a detail
caption, not a modeled stat used by buff-status matching. The 52
distinct nutritious use-spell tooltips were checked against Wowhead's
Forever data; the SQL exports alone do not expose the XP effect.
Retired food IDs are ignored without rewriting profiles. Alcohol and
Dragonbreath Chili are exempt and remain separately stackable.
Westfall Stew and Sweetpaw Jam have distinct zone-specific movement
effects; neither is an equivalent aura for the other.
Rename and delete update all references. No duplicated item selections
or cached bag counts are persisted. The optional ConsumableBar
reads the active Account selection through its public accessor; it never
changes or duplicates profiles. Potions, Runes, Recovery and Explosives
are filtered only on the HUD. Above-level selections are also hidden on
the HUD and omitted from estimated bonuses without removing their IDs.
Unknown legacy item requirements remain visible until cached. The fixed anchor stays unscaled while its
child row scales uniformly to fit. Secure item-ID actions and positioning
are updated out of combat, while counts, cooldowns and buff status refresh
without touching protected attributes. The bar's private BuffStatus
reader uses catalogue aura/enchant IDs for leveling entries and legacy
mappings for the remaining items;
Well Fed requires the exact applied stat amount, not the use spell.
Player aura events drive aura refresh; equipment/inventory events and a
one-second timer while a weapon button is present drive enchant refresh
and expiry. Only the shared metallic slot texture is tinted, green if
confirmed active, red otherwise. Neither status nor timers are persisted.
Weapon enhancements precede Well Fed food, then remaining preparation items;
within each group cached prices come from the Auctions provider, with
unknown prices last. No reserved empty slots. For weapon enhancements,
PostClick opens the native Character window outside combat only when
native item targeting is active. It does not check weapon compatibility.
Do not redirect the panel or introduce protected children into the KamiUI
window. Native item information
supplies names, icons, tooltips and current-character bag counts.
Only explicit alternatives are automatically replaced; uncertain overlaps
and partial conflicts are advisory. Totals estimate the maximum modeled
stat per buff layer and sum across layers, not actual aura application or
class-buff overwrite behavior. Scrolls are retired (old profile IDs are
ignored); short potion bonuses are excluded from totals. Core can
return either full display groups or fixed-column continuation rows;
both use the same persistent item IDs. The expanded reference catalogue
uses WoW Forever client item data (including ForeverDB build
1.60.1.71619 and Wowhead's Forever item records and consumables guide).
Item existence in client data is not proof of current-phase obtainability.
The 2026-12-30 owner SQL exports supply level, aura, food-trigger values
and enchant ID metadata. Neither level eligibility nor client data proves
phase, profession, faction or recipe availability. Major Troll's Blood
Elixir remains intentionally omitted pending Zandalar.
Sources: https://foreverdb.net/consumables and
https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide.

## Character data

`KamiUIDB` is the shared SavedVariables database (Auctions has an
independent packed snapshot). Canonical per-character
identity is the complete player GUID, not realm/name. Forever can temporarily
hide realm names and restrict API values.

- Use `UI:GetCurrentCharacterKey()`; do not construct legacy keys manually.
- The one-time realm/name migration has been retired after the owner
  completed the roster conversion. Keep existing backups and realm metadata;
  no active records are merged or deleted on login. See
  [Characters README](KamiUI_Characters/README.md#character-identity).
- Character menus and InfoPanel tooltips display names without realm suffixes.
  Shared sorting groups bank alts last, puts the current character first
  within its group, then sorts by name. No realm filtering is applied.
- Preserve valid bank snapshots separately from live bag snapshots.
- Item snapshots store the actual instance binding as isBound:
  true = bound, false = unbound, absent = unknown. Use container
  info.isBound and C_Item.IsBound with the equipped ItemLocation.
  Never infer the instance state from the static tooltip bind type.
  Existing snapshots remain valid; login and opening the bank refresh
  the new field. Unknown binding is excluded from AH valuation.
- Read existing character/equipment/XP caches rather than duplicating them.
- Profession cooldowns store small GUID-keyed expiry snapshots in
  `professionCooldowns`; recipe discovery reuses the learned recipe cache.
  Retain optional observed total duration with the active expiry; older
  records without duration remain valid and use a yellow countdown.
  Refresh only tracked recipes and item/spell cooldowns on relevant events.
  Include short transmutes unconditionally; shared groups count once.
  Each group exposes its sorted, deduplicated learned recipe names.
  Read native seconds, not hardcoded durations; missing API data stays
  unknown. The InfoPanel only reads saved timers and refreshes its tooltip.
- Professions exposes `UI:GetProfessionLink(nameOrSkillLineID)` and
  `UI:LinkProfession(nameOrSkillLineID)` for the current character only.
  Resolve learned skills and spellbook entries on demand; prefer native
  links matching the current GUID and skill line. For Alchemy and
  Enchanting, fall back to the verified Forever hyperlink format using
  the unique matching learned spellbook spell ID (no fixed rank IDs).
  Return nil if no reliable link is available. LinkProfession inserts
  into the active chat or opens the last chat without sending; no
  SavedVariables, background scans or offline character link support.
- ObjectiveTracker's normal tracked-recipe rows use the existing row
  click callback to invoke optional `Professions:OpenTrackedRecipe`.
  Only the hardware click may open the native profession, outside
  combat. Resolve the current character's profession from its recipe
  cache or guarded native skill-line lookups; consume a short-lived
  request only when the exact learned recipe appears in the live list.
  Manual navigation cancels it. Recraft rows retain existing behavior.
- Cached inventory and bank bag-bar tooltips use the viewed character's
  existing equipped-bag records, not the live player's item locations.
  Bank snapshots record the equipped bag's container ID and empty slots.
  Legacy bank records can be matched by complete tab order and icons;
  ambiguous or incomplete mappings fall back to tab names.
- Offline data are snapshots, not live server data. Rested XP is an estimate;
  do not present estimated values as authoritative.
- Unknown or inaccessible data must not silently overwrite valid snapshots.

## WoW Forever runtime constraints

- Forever uses modern client APIs (including C_Item, C_Container and
  C_TooltipInfo), but verify the actual supported signatures and events.
- `UI:SafeCall(fn, ...)` forwards all successful API results unchanged,
  including nil holes, false and zero results. A missing function or
  caught error returns a single nil. Use fixed local assignments for
  optional result positions and parentheses when a consumer needs
  exactly one result. This does not bypass secret-value restrictions
  or protected actions.
- Check `UI:CanAccessValue()` / `UI:SafeCall()` as appropriate before
  comparing, formatting or calculating with potentially secret API values.
  Raid health deficits use UnitHealthMissing(unit, false) when health
  is restricted; use C_StringUtil.TruncateWhenZero and WrapString
  to format the secret with a conditional minus sign. Do not compare
  the returned secret string in Lua. The previous missing-HP alpha
  curve hid all live deficits and has been removed. If native string
  helpers fail, use the previously working native FontString
  formatter (may show -0); clear only the label if that also fails.
  Use the native alpha boolean sink for secret death flags; fail
  closed if unavailable.
  Update on HP and unit flags. Empty health backgrounds use readable
  class/reaction colors independently of secret health values.
  Live raid auras use the shared native CustomAuraContainer path in
  UnitAuras.lua. Use HELPFUL|RAID for castable buffs and HARMFUL|RAID
  for personally dispellable debuffs, not Lua aura enumeration or
  secret source-token inspection. Rebind roster changes through the
  existing combat-aware container refresh. Preview-only fake icons
  remain separate and never query live aura APIs.
  A shared one-aura native group owns the full-frame dispel tint
  through AddDispelTypeTexture and HARMFUL|RAID. Use it for raid,
  player, party members and friendly target/focus chains (including
  party targets and pet target). Apply 38% opacity to a separate
  ordinary parent frame on all units, not the native dispel color map:
  live native coloring produced an opaque overlay on the target.
  Dynamic units use native alpha selection on the same wrapper for
  UnitCanAssist (0.38 or 0); unknown states hide the tint.
  Refresh on existing unit changes and the 200 ms range
  dispatcher. Never inspect protected aura buttons, secret dispel
  types or secret texture colors to choose that tint.
  UnitInRange can return two secret booleans. Select range and checked
  validity alpha through native C_CurveUtil and SetAlphaFromBoolean;
  use full opacity if the check is invalid or the native sinks fail.
  No extra range polling loop; reuse the existing 200 ms dispatcher.
- Portrait PvP indicators prefer the native UnitFrameUtil
  UpdateUnitPvPIndicator delegate with fixed icon sizing, allowing
  secret identity display without Lua comparisons. Fall back only to
  readable PvP/faction flags if the delegate is unavailable or fails.
- Raid previews use separate nonsecure, noninteractive frames and plain
  fixture data; never register them with the live unit dispatchers,
  register unit watches, or modify actual secure raid visibility.
  The preview is session-only and closes automatically on joining a
  real raid. It tests visuals, not actual combat restrictions.
- Blizzard compact raid roots (manager and container) are reparented
  to the existing hidden frame sink outside combat. Leave their native
  lifecycle running; a subsequent Show() must not make them visible.
  Recheck on login, world entry, roster and death/recovery events,
  and relevant Blizzard addon loads. Do not override Show/Hide or
  reparent protected raid roots during combat.
- Respect combat lockdown, protected actions and taint restrictions.
  Use the existing keyed `UI:RunOutOfCombat()` scheduler for deferred changes;
  re-evaluate current state rather than replay stale requests.
- Preserve secure button actions, bindings, native cooldowns and existing
  gameplay interactions when changing visuals.
- Avoid frequent full rescans or texture allocation in hot paths; reuse
  cached data and widgets, and refresh on appropriate events.
- Keep account-wide and character-specific settings separate. Item Rating
  stores weights per class/profile and editor selection per class;
  tooltip visibility is per full player GUID for all supported classes.
  Legacy class visibility is copied once per character; empty visibility
  tables must be retained. Do not persist visibility under fallback keys.

## Shared scrollbars

Components:StyleScrollBar resolves the owning metallic window through
the parent chain, with the nearest standalone metallic panel as fallback.
The shared palette owns default width, hit padding and thumb brightness.
Keep four-unit artwork and extend the hit rectangle two units per side.
Character Stats uses explicit top-down pointer geometry and a
proportional thumb, not a native vertical Slider. Scroll content and
thumb use one offset; preserve it on range changes. Drag polling runs
only while the mouse is held; wheel and track clicks use the same
mapping. Keep the shared palette and tint registration. Panel tint
changes refresh registered scrollbar thumb colors only; do not rebuild
their layout or change scroll positions. OnShow restyling resolves the
current parent again, including reparented native pages.

## Auctions

Persist runtime schema 1 in separate `KamiUIAuctionsDB` SavedVariables.
Storage format 2 partitions the three large market collections into
stable 1024 hash buckets, each encoded in format 1 data-only chunks.
Record mutations mark their bucket, including removals and Aux imports;
collection replacement invalidates queued work. Prepare dirty buckets
with a cooperative 0.25 ms main-thread budget outside combat, instances
and active AH work; generation changes restart interrupted traversal.
On logout/reload synchronously finish outstanding buckets and encode
small metadata headers, replace the previous snapshot only on success.
Read format 1 and legacy raw tables; clear legacy only after successful
save. Do not execute packed data or silently replace unreadable storage.
Over-limit legacy files must be converted offline. All price and native
identity semantics stay unchanged.

Browse copies completed results before a bounded local metadata wait;
never resubmit AH requests for item metadata. Native category/level/usable
filters are request inputs; local ranges filter summary rows only after
recording genuine observations. Unknown filter inputs do not match. Late
metadata events repair current summary rows only, not purchase snapshots.
History filtering and graph rendering are local; no live query from History.
Store readable capacity/required level as optional price-item metadata.
Do not treat historical rows as purchase candidates.

The independent Auctions module owns one asynchronous native AH query
at a time. Gate submissions on native readiness and a local rolling
request cap of 100 attempts per minute, without a fixed inter-request
interval. A full scan uses the native 15-minute account-wide
cooldown, reads the 0-based replicate buffer in time-budgeted chunks,
and records local observations separately from daily references. Same-count replicate updates can indicate item metadata
loading, not structural changes; do not interrupt harvest or reset
the count-settle timer. A changed count or raw-row sample mismatch
triggers at most two local rereads, never new ReplicateItems requests
within a read pass. A separate manual retry is allowed once after a
180s silent reply timeout with unchanged readable buffer and native
readiness. The permit is session-only and tied to market/request time;
consume it at submission, revoke it on late replicate updates. Keep the
persisted 900s cooldown from each submission; no automatic retry.
Keep up to 16 distributed samples (item ID, stack count, raw buyout);
check periodically and before commit. Sampling is not proof of
immutability. Retry unresolved indices strictly for up to 60s or
until progress falls below 0.1% of the full buffer per rolling ~10s.
Then run at most two fallback passes over remaining indices; accept
incomplete rows only with validated price/quantity and native identity.
Reject uncertain zero buyouts or unconfirmed gear variants; do not
learn native ItemKeys from incomplete rows. Remove successful indices
once. Sample raw fields even without complete metadata. No unique auction IDs
are exposed; never merge different passes' quantities. On repeated
changes or local timeout, retain the most readable single pass as
partial observations without daily references. For stable fully traversed
buffers, use readable/(readable+unreadable) listing counts per item ID
to allow estimated references at >=75%; unknown unread IDs disqualify
all. Keep best coverage per four-hour UTC block, newest at equal
coverage; compute one rounded median per day from occupied blocks only.
Use minimum contributing coverage for its quality label, and persist
the block count. Only the active day per market retains sample tables;
finalized medians are not replaced by late observations. Existing daily
references remain valid; a timestamped native current-day point can seed
its block on upgrade. Daily medians of lower quartiles feed a prior-14-day
EMA (alpha .25, at least three distinct days, exclude today). Missing days do not generate observations. Estimated references
are not live quotes or purchase authorization. Stable captured data
can be committed independently of subsequent native updates. A full
scan has separate 600s reply and 300s read budgets; the silent 180s
check may end the reply phase early. Settling is bounded
within the read budget. Render phase and progress at the normal UI
update cadence rather than refreshing the whole UI per chunk.
Temporary manual-full-scan traces report elapsed phases, native event
counts, buffer changes, bounded failure samples/totals and commit
counts; never infer request identity or server download progress.
Diagnostics include raw sample checks, initial incomplete counts,
fallback recovery counts/percentage and final rejection reasons.
At stable full-scan completion, log top 20 missing item IDs, their
readable and unresolved listing counts, and compare the entire missing
ID histogram with the previous same-market stable scan in the current
UI session. Keep one histogram in memory only; do not replace it on
interrupted/abandoned scans or issue additional metadata requests.
Purchase handling is unchanged. Keep the latest manual full-scan log
in session memory, bounded to 2000 lines. Replace it on the next scan
and clear any visible copy; finalize on success, failure or AH close.
Capture full-scan query errors in the same trace; leave normal query/
purchase logging unchanged. Only the terminal summary is printed to
chat. A separate copyable /kami auctions scanlog window reads the
current session log without owning or closing the AH interaction.
Reload/logout discard both diagnostic tables. On login remove legacy
lastFullScanLog and lastFullMissingIDs SavedVariables fields; preserve
all price, catalogue, history and cooldown data.
Persist full native ItemKeys in a separate market-scoped catalogue;
do not collapse variants into historical price identities. Replicate
snapshots stage candidates from actual item links and local item levels
before price aggregation; native name validation is required. Inferred
non-commodity keys remain provisional until a matching native detail
result; empty direct results fall back to Browse. Exact
names with one known ItemKey can skip Browse after local validation,
including random-suffix equipment. Exact mode resolves unknown or
ambiguous names via Browse with full-name filtering and a bounded base
name fallback; never guess suffix IDs. Free-text Browse bypasses the
key cache and leaves summary rows selectable. Plain right-click in
Auctions rows and Shift-left-click on external KamiUI item slots
dispatch to search, except Shift-left-click on Sell selects a carried
item. The core resolves Auctions optionally at click time. Never
replace native container OnClick or directly invoke its saved handler:
the former wrapper tainted protected UseContainerItem during Comprehend
Scroll. Preserve the native click stack. Native container buttons keep
numeric lowercase `count` synchronized with readable stack data; style
only the uppercase `Count` FontString. PreClick records eligibility
and PostClick handles the AH shortcut after native execution, dismissing
only the slot's own stack-split popup. Character slots keep native
action handlers and enchant targeting priority. Preserve focused chat,
extra modifiers, cursor/spell targeting and combat. An independent
right-button shield is active only while native AH is parked; it uses
native mouse passthrough for left clicks and does not replace OnClick.
If passthrough fails, hide the shield; the hidden native right-click
query risk remains until native mode is restored. The shortcut requires
the visible, open KamiUI AH and cannot interrupt active operations or
bypass uncertainty guards. No global native item click hook.
Sell enumerates only actual carried slots with native sell eligibility;
deduplicate commodities by native key, retain separate gear locations,
use native available post counts, and revalidate the row identity on
selection. Local enumeration issues no search requests. Normalize
documented absent native key defaults, use the native token truthiness
check, and never require cached vendor metadata for item selection.
Expose eligibility failure reasons without relaxing native validity,
identity or quantity checks. Search history is account-wide user input
in the existing Auctions database, separate from market observations;
deduplicate normalized expressions, retain bookmarks and 100 recent
non-bookmarks. Store an ordinal recency counter instead of wall-clock
timestamps; migrate legacy timestamps once without losing searches.
Wishlist is small account-wide metadata in the same packed root header.
Key by item ID and complete display name (including suffix), store
maximum unit price and optional inclusive local date, never mix market
prices into the preferences. Expired entries stay inactive and their
single reminder flag persists. Stage only fresh matching Browse
observations before local filtering, on the owning job or combined
search session; consume only on successful terminal completion.
Full scan evaluates its retained groups only after commit, not partial
abandoned passes. Direct detail queries, sniper, imports and History
do not trigger. Browse minima may include bids; alerts explicitly
distinguish them from full-scan buyout lows. No network or purchase side
effects. Last observed UI values are read-only current-market history.
Display separate scrollable bookmark/recent lists.
Replay through Search and its existing request guards.
Semicolon expressions
with per-term /exact are serialized through the same query manager.
Batch confirmed known keys with SearchForItemKeys, validate returned
key membership, merge summary results by full signature and retain
completed rows on failure. Inferred keys and free text use Browse.
Back returns only to a multi-key summary and invalidates the
detail purchase snapshot; use free-text search to discover variants.
Manual commodity tier clicks select a cumulative eligible quantity
from the unsorted-by-UI snapshot; highlights follow the actual
PurchasePlan allocation, not visual row order; partial rows use half
the full highlight alpha. No change to native
request ownership, frozen ceilings or protected clicks.
Never treat a browse summary or a historical price as a live auction
or confirmed sale. Market identity is region/ruleset/faction; unknown
scope does not persist data. Player-initiated buys own the AH until quote cancellation or outcome.
Complete live detail data, ownership, price and funds gate the purchase;
freeze the clicked quantity and total ceiling. Strict is the default;
an explicit non-strict sniper session may accept a higher aggregate
quote up to maximum average unit price times frozen quantity, with
native unit cap also enforced. Ordinary buys remain strict. Complete
a commodity quote automatically only within the applicable cap,
with valid duration and funds,
and submit an exact individual auction buyout on the click.
Non-commodity result buckets may contain multiple available units;
lock the requested quantity to one and validate positive live bucket
quantity, native auction ID, exact link, key, ownership and buyout.
Select the cheapest eligible bucket without initiating a transaction. Reserve
the local request budget separately. Restricted StartCommoditiesPurchase
and PlaceBid must remain in the hardware click stack without pcall;
unrestricted ConfirmCommoditiesPurchase completes the clicked plan
immediately on a validated quote event, accounting for the attempt
without a second readiness gate. Native throttling still applies.
Record pending state before submission
but defer button/focus changes until after restricted native calls or
synchronous outcome events. Native ready events refresh the UI.
Safe rejections and explicit COMMODITY_PURCHASE_FAILED refresh the
detail query and retain quantity; changed search or ItemKey resets it.
An explicit failure does not lock or stop sniping; ambiguous outcomes
still do. After explicit commodity failure delay the detail refresh by
500ms before the native readiness/budget gate. Keep query ownership
during the pause; late errors before any refresh send are diagnostic.
Allow one delayed read-only retry for the initial refresh if a native
drop occurs before any send/ack/result evidence; never retry generic
or ambiguous query errors. Preserve the active sniper's two reserved
request slots on refresh. Temporarily print query-error event names
and readable arguments/phase/timing outside debug, except the known
late DatabaseError after a price-increase cancellation before sending
the refresh; that line is debug-only. Never retry a
purchase without a new hardware click. Never claim refreshed results
until complete detail data has arrived. Ambiguous submissions block further buys
until manual reconciliation followed by explicit two-click Unlock or
reload. Unlock discards the snapshot, refreshes the identifiable current
detail, and never retries or restarts sniping.
Owned listings use the same serialized query manager and request budget,
with the dedicated OWNED_AUCTIONS_UPDATED event and full-result guard.
Keep current-character snapshots in memory only, separate from market
observations. Clear on AH close and native-mode switches. Do not infer
sales from missing listings; cancellation is still native-only.
The single-commodity Sniper controller owns a session token and
schedules only direct detail queries through the same query manager.
Reserve two request slots during background scans, hold eligible
results for 750ms from the completed snapshot, and drain in-flight
jobs on Stop. Poll buy controls at 50ms only while an idle sniper
snapshot is available, with native ready events still taking priority.
Sniper controller/request readiness fallbacks poll at 25ms, reply
fallback at 50ms. A matching result or ready event can preempt an
existing fallback wake via a token; retain cache-clear timing and
all native readiness, budget, hold and failure-delay gates. Completed
search cycles do not print diagnostics. Keep query error reports;
shared native send events are observational, not unique request IDs.
Measure button enablement and native readiness separately on clicked
purchases. Sniper commodity Buy may enable when readiness is explicitly false
and local quote/confirm budget permits. The hardware click submits
directly; only the native client may queue it, never a Lua timer or
ready event. Other purchases and searches retain readiness gates.
Normal chat emits one compact purchase outcome line. Optional
session-only /kami auctions debug enables shared throttle and outcome
traces, readable arguments, native quote duration at receipt/before
confirmation/trace events and a local countdown estimate. No gold
delta tracking; never infer an outcome or retry from diagnostics.
Consume a snapshot once before the restricted native call and count
additional click callbacks and unexpected quote events; do not delay
the first click. Preserve the frozen strict/opt-in average total
ceiling and quoted unit ceiling; diagnostics record rejected quotes.
Purchase plans cap eligible units and freeze the target and total.
Only a successful purchase event decrements the session remainder.
No timer or search event may initiate a purchase.
Keep Forever's native AuctionHouseFrame logically shown: its OnHide
closes the AH and unregisters the native notifications. Default to an
offscreen zero-alpha anchor; restore the standard native top-left
panel position using Blizzard layout offsets and frame scale, alpha 1
and screen clamping on reveal or session close. Raise on reveal.
Use tolerant parked-anchor comparison (GetPoint rounds offsets);
never cache parked coordinates as the visible layout. The KamiUI X/Escape hide
calls the native CloseAuctionHouse API once per active visit; offline
History hides locally. A closing flag stops new query work, refresh
requests and quote confirmations until AUCTION_HOUSE_CLOSED owns
cleanup and native restoration. Submitted purchase/post outcomes
retain existing ambiguity handling. The CLOSED event clears ahOpen
before hiding KamiUI, preventing recursive closure. Never replace
native lifecycle scripts or use a hidden parent. Guard frame mutations
against combat, preserve native events, and reapply parking if the
panel manager reanchors the root. Native mode excludes KamiUI jobs
and purchases; require no active KamiUI job/plan before switching,
check known native dialogs/multisell/readiness on return, and invalidate
live snapshots on either switch. This does not establish a unique
native request ID. Retain native fallback for unsupported posting and
cancellation. Sell uses the existing complete exact-key detail query
manager and records observations without creating a purchase snapshot.
Only one post plan owns the AH; exclude competing queries, purchases,
sniping and native reveal. Revalidate actual inventory identity and
available quantity, price, duration, deposit and gold on each click.
Native Post and ConfirmPost calls are restricted; keep both in their
respective hardware-click stacks. A needsConfirmation return is not a
success. Use AUCTION_HOUSE_AUCTION_CREATED for success, explicit
POST_ERROR for rejection, and block queries until reopen on ambiguous
errors/timeouts. No automatic posting or retry. See
[KamiUI_Auctions/README.md](KamiUI_Auctions/README.md) for the schema,
known limitations and implementation phases.

## Validation

Check changed Lua and TOC load order, dependencies, saved-data compatibility,
and relevant normal/combat/offline cases. Use available syntax/static checks
and tests; explicitly distinguish those from actual in-game verification.
The owner tests the addon in the Forever client. Retain existing behavior
unless changing it is the requested task.

### Auction price consumers and migration

Professions and Tooltips optionally resolve Auctions through the core
module registry; use its link/ID price lookup, not raw SavedVariables.
Tooltips use the active native item section during SellPrice processing,
including appended recipe sections. Deduplicate owned price and disenchant
lines by item identity and clear them on tooltip rebuild.
The explicit Aux v3 migration fills missing daily references only and
never replaces native latest observations. Imported points may be daily
lows rather than quartiles; native references always replace them.
Preserve market scope and full suffix names, use no imported live auction
identity, and never query the AH to import. See Auctions README.

### Auction browse quality and usability

Native `SendBrowseQuery` always includes explicit quality filters from the selected minimum (or Poor) through Legendary. Forever returned zero Enchanting recipes with `UsableOnly` alone; including all six qualities restored 43 usable results out of 64. Native browse results are not locally filtered by quality again. History and explicit item-key batch searches retain local quality checks because they do not send native quality filters. Historical usability remains a separate local check.
