# KamiUI Auctions

Integrated Aux-style auction browser and player-initiated buyouts.
No external service or Aux dependency. Single-commodity sniping is
integrated into Browse. Sell supports manual commodity and single-item
buyout posting. Auctions shows the current character's active and sold
listings; cancellation remains available in the native AH.

## Current behavior

- Open at an auctioneer, or use /kami auctions show (History also works
  outside the auction house). Bottom tabs: Browse, Sell, Auctions,
  History and Wishlist. All five tabs are operational.
  Browse, History, Sell and item tooltips share a linear RGB gradient
  for the displayed rounded percentage of Usual: blue at 25%, green
  at 62.5%, yellow at 100%, orange at 137.5%, red at 175%. Clamp outside
  the endpoints; unknown references remain muted.
  The shared dark-metallic frame, buttons, tabs and search input
  use a class-independent gold tint (#FFD700),
  matching the gold currency suffix. The shared four-unit scrollbar
  inherits that tint with reduced brightness; its clickable rectangle
  extends two units on each side without widening the artwork.
- Wishlist: account-wide manual item name, ID or hyperlink input,
  maximum unit price (e.g. 70g), optional local expiry (YYYY-MM-DD,
  inclusive). Exact names resolve through cached client data and the
  current market catalogue; unknown/ambiguous names require retry or
  ID/link. Click a row to edit price/date, X to remove. Expired entries
  remain inactive until edited or removed; one persisted chat reminder
  on login, opening the tab or a successful scan. Last observed prices
  are historical and scoped to the current market, highlighted when
  within the cap. A completed manual Browse or combined search checks
  fresh native observations before local ranges; one message per
  matching price identity, at or below target. Browse minima may be
  bids; the alert says so. A completed full scan checks its observed
  buyouts per unit, even if some individual listings stayed unreadable;
  abandoned/partial passes do not notify. No alerts from exact searches
  that bypass Browse directly into details, ordinary detail queries,
  sniping, failed/cancelled searches, imports or History. A subsequent
  manual scan can alert again. No additional queries, background
  polling or purchasing.
- Native AH button beside the header close glyph reveals the original
  Blizzard window; Hide AH returns to KamiUI. Default on a new AH
  visit is parked offscreen with zero alpha, not Hide(): Forever's
  native OnHide closes the AH and unregisters its events. Restore
  the standard Blizzard top-left panel position, alpha 1 and screen
  clamping on reveal or AH close. Raise the native window on reveal.
  Compare parked offsets with a small tolerance for frame-scale
  rounding; never save an already parked anchor for restoration.
  Keep the native root shown and its events intact during the visit.
  Closing KamiUI via X or Escape calls C_AuctionHouse.CloseAuctionHouse
  when a visit is active; offline History simply hides. Stop sniping,
  prevent new query work/quote confirmation while closing, and let
  AUCTION_HOUSE_CLOSED reconcile pending purchases/posts and restore
  the native layout. Never issue another close from the CLOSED event.
  Do not switch while a KamiUI query or purchase is pending, or
  return from native mode while a known native dialog/multisell or
  readiness gate is active. Native mode pauses KamiUI searches and
  buys and discards stale live results on mode switches. The native
  close button still closes the actual AH. This is not a replacement
  for all native selling or cancellation cases, and events remain shared.
- Auctions: query current-character owned listings on tab entry or
  Refresh, through the shared query manager and request budget. Show
  rarity-colored names, quantity, active/sold status, total bid/buyout,
  native incoming gold for sold rows, and remaining time. Count down
  from native timeLeftSeconds; use an explicitly bounded band when
  only that is available. Hover for estimated local delivery/expiration
  time. Sold rows are sorted first, then by exact remaining time.
  The summary totals known incoming amounts; missing amounts are
  identified. No persistent sale ledger or inferred sales. Clear data
  on AH close/native switch; cancellation stays in the native AH.
- Sell: select an item in the scrollable carried-inventory list on
  the left, or Shift-left-click an eligible live bag slot while on Sell.
  The list uses native sell eligibility and available post quantity,
  groups commodities by native ItemKey and keeps individual equipment
  slots separate. Only supported postable carried items appear; bank,
  cached inventory, tokens and special unsupported items are excluded.
  Refresh local inventory on bag/lock/item-data changes; selection alone
  starts an exact-key market query, never enumeration. Normalize
  documented absent ItemKey fields to zero, accept the native non-token
  nil/false result, prefer C_Item.GetItemInfo and use the container
  hyperlink/name even if vendor metadata is not cached. Keep native
  sell validity, identity and available quantity checks. Failed selection
  reports the precise eligibility stage; hover the inventory counter for
  rejection counts. Missing vendor price still requires explicit override. Shift-click in
  read-only displays can select an unambiguous matching carried item.
  Materials support native available quantity and Max; non-commodities
  are one item with buyout only. Choose quantity, price per unit and
  native duration (default middle duration). Show a scrollable flat
  market table with ten visible rows, Price, Qty and % Usual columns,
  alternating backgrounds and a selected-source highlight. All tiers
  are reachable. A pinned Usual row offers the 100% historical reference
  (no fabricated quantity); unavailable references are disabled.
  One Match Price / Undercut toggle sits between Refresh and Clear.
  Click a market or Usual row to match its price or subtract 1c for
  commodities / 1s otherwise. Toggle recalculates the same base price;
  manual edits detach the source. Never produce a nonpositive price.
  Both modes change only the price input, retaining posting warnings.
  Show vendor value,
  historical Usual Price, suggested
  matching price, gross total and native deposit. Suggest the first
  tier not below vendor and not a tiny commodity tier (at most two
  units with the next tier at least 50% higher). Autofill the filtered
  suggestion using the selected pricing mode only when the input is
  empty and vendor value is known; no recommendation when all
  tiers are filtered. A possible bait flag is a heuristic, not proof.
  Vendor pays more, below-filtered-price or unknown-vendor warnings
  require a second click on the unchanged plan. Require a complete
  market query at most 60s old, live slot/link/key/GUID (when
  readable), quantity, deposit funds, market and native readiness.
  Restricted PostCommodity/PostItem and ConfirmPostCommodity/
  ConfirmPostItem run only on separate manual clicks, never timers.
  Reserve request budget for confirmation. The native warning popup
  is dismissed only for our pending post; use Confirm Post in Sell.
  Success is an AUCTION_HOUSE_AUCTION_CREATED event, not an API
  return. Generic errors, timeouts and AH closure are ambiguous;
  check owned auctions before reopening, no automatic retry.
  Clear selection on outcome or leaving Sell. Native AH remains
  available for bids, special items, multisell and cancellation.
  Initial posting remains unverified in game. The Forever duration
  labels are 2, 8 and 24 hours (default 8); selected duration uses
  the persistent pressed-button texture, not a text prefix.
- Browse opens Search history by default at a new AH visit; accepted
  searches switch to results. The Search history / Results button
  switches between results and recorded search expressions. Bookmarks (left) and non-bookmarked
  recent searches (right) have independent scroll positions. Both show
  up to 19 complete 21-unit rows, extending into the hidden chart and
  Buy bar space, with individual counters below. Format and cache the
  history rows in memory when opening the view or changing a bookmark;
  scrolling only draws the active column from its cached rows. Left-click
  reruns a search, right-click moves it between lists. Both sort by
  recency order (no timestamps). Migrate old timestamps to ordinal
  values once, preserving bookmarks and order. Exact terms display as
  [Item Name] in rarity color when known, otherwise muted; free-text
  terms are gray. Click guidance remains in tooltips. Store the last 100
  non-bookmarked unique expressions and
  retain bookmarks across reloads. Preserve /exact and combined terms.
  Only accepted manual searches are recorded, not typing, sniper scans,
  full scans or Sell price checks. No request until replay or Search.
  History of observed item prices remains a separate unchanged tab.
  Earlier searches cannot be reconstructed from price observations.
- A fixed 960 x 550 window for all tabs. Browse and History have a
  permanent compact sidebar: one-line required/item level and % of Usual
  ranges, minimum-quality dropdown, Usable checkbox, conditional bag slots,
  and a scrollable expandable category tree. Search/Apply commits filters;
  Browse and History controls are independent. Reset clears filters; X clears
  the name. No price range in the new UI; old price-filter bookmarks are
  retained but require review and explicit Search before replay.
  Browse uses native category/level/usable plus local item level, quality,
  rounded % of Usual and capacity. History filters are local, using saved
  or readable item metadata, including local item usability (not the AH
  usability query). Unknown required values do not match. Offline History
  may load native category definitions without opening the AH.
  A sortable Required Level or Slots column appears in the relevant
  categories; missing values remain unknown. Bag capacity uses the native
  Browse API, saved capacity or local English tooltip in History.
  No requests on filter selection. Filtered exact and semicolon searches
  use Browse, not direct or batch key shortcuts. Save filter identity and
  replay; item-click search clears Browse filters; reset before sniping.
- Browse/History display 14 whole 21-unit result rows. The visible range
  counter sits at the right of the status line; filter context moves to
  the search row with a full-text hover. The search clear action uses the
  shared red close glyph. Compact chart spacing retains a separate footer
  for purchase notices and controls.
- Browse/History show a compact 14-UTC-day price line chart for the selected
  item, with real observation gaps, colored point quality, dashed current
  Usual and hover details. No history values are synthesized. Purchase
  notices remain visible; the sidebar extends to the bottom, and the
  sniper/buy footer aligns with the right-hand results and chart.
  Cancel/Unlock share a dedicated position beside Strict, away from Buy;
  totals use the remaining width. Sniper quantity, strict logic and
  hardware actions are unchanged. Sell and Auctions use the full width.
- Completed Browse results are copied once and wait up to 8 seconds for
  missing native item metadata before local filtering and price recording.
  Late item-key/item-info/extra-info events repair still-visible summary
  rows without another AH query; unknown filtered rows excluded after
  the deadline require a fresh search. Do not modify detail/purchase rows.
- Enter English item names, separated by semicolons. Inline completion
  is always active for the final term from two typed characters.
  Tab/Enter/Search accept the selected suffix and append /exact;
  further typing replaces it, Escape cancels. A bare term is free-text
  Browse; /exact explicitly requests a full name. No checkbox, dropdown
  or additional server requests while typing. The catalogue is learned,
  not exhaustive. Up to 50 distinct terms per expression.
- With KamiUI Auctions visible at an auctioneer, plain right-click
  searches only Auctions result/History rows. Elsewhere use Shift-left-
  click: shared live Bags/Bank slots, cached Bags/Bank, Account Items,
  Professions output/reagent item icons, Character equipment (live
  and cached) and its equipment flyout. Shared display slots also
  support the shortcut when they have an item link or resolvable ID.
  Switch to Browse and search the English name/exact, preserving full
  link names and existing ambiguity handling. A busy query/purchase
  or uncertain query is not interrupted; click again when ready
  (reopen AH if uncertain). Outside the visible AH, in combat, with
  focused chat, extra modifiers or cursor/spell targeting, keep
  existing item interactions. Shift-left-click selects for sale while
  on Sell; otherwise it searches. Native container OnClick is never
  replaced or invoked from addon Lua. Read-only PreClick eligibility
  and PostClick hooks run the shortcut after native dispatch and dismiss
  only the clicked slot's stack-split popup when handled. A separate
  right-click shield while native AH is parked prevents hidden native
  post queries and passes left clicks/mouse motion through. No right
  click search or selection in bags. If passthrough setup fails, leave
  the shield hidden; avoid native bag right-clicks while parked in
  that case. Native mode restores normal inventory actions. No global
  native or chat hyperlink hook. No purchase or post is initiated
  by the shortcut. In-game taint and passthrough tests are pending.
- Combined searches group confirmed known exact keys into one
  SearchForItemKeys request; unresolved exact and free-text terms use
  serialized Browse jobs. Batch replies must contain only requested
  distinct keys. Return one combined summary row per native ItemKey;
  selecting a row opens its details. Stop on query errors, retaining
  completed results. No automatic detail drilldown for combined queries.
  The native batch behavior and omission of unavailable keys require
  live verification.
- Exact name with one locally validated native ItemKey uses direct
  detail search, including known random-suffix equipment. Unknown or
  ambiguous exact names use Browse and match the full displayed name
  locally. If no match is returned, try the base before the final
  " of " once and still require the full name. Never infer suffix IDs.
  Equal names with distinct keys show the four-field signature;
  select a row to query that specific key. Back is shown only when
  returning to a multi-key summary is useful. Single-match/direct
  details have no Back button or extra variant-discovery request;
  use a new free-text search to discover variants.
- Browse summaries show one row per item key. A single resolved Exact
  match automatically opens details; click a summary for other searches. Complete commodity pages are grouped by identical unit
  prices, sorted ascending. Equipment remains in native buyout buckets
  (no bid-only rows yet). Displayed quantities include own listings.
  Only complete live detail results can authorize purchases; Back
  returns to a multi-key summary and invalidates the purchase snapshot.
  Result icons use the shared item-slot quality decoration, and the
  list has alternating subtle row backgrounds and thin gold top/bottom
  dividers. Use the mouse wheel or the
  shared styled vertical scrollbar, with a
  proportional thumb and no page buttons. Select a detail or History row
  to inspect recent daily history. Uncached names may appear as IDs.
  Click any column header to sort locally; click again to reverse.
  Browse defaults to ascending price, History to ascending name.
  Missing prices/values sort last in both directions. Gold, silver
  and copper suffixes use their respective colors, not the amounts.
  Distinct browse/detail status messages explain the two native
  requests used for automatic single-match drilldown.
- Full scan requests ReplicateItems manually, waits for the buffer to
  settle, reads it in time-budgeted chunks (about 6ms, up to 1500
  listings per chunk) and aggregates buyout tiers. Collect distinct
  item-key candidates independently of price groups. Stabilize by
  count only: same-count replicate events may be item-cache updates
  and must not interrupt reading. Collect unreadable indices and
  retry only those in time-budgeted rounds for up to 60 seconds,
  stopping early if strict reads gain less than 0.1% of the entire
  buffer per rolling ~10s (one-second samples). Request missing item
  metadata once per ID per pass. Then run up to two bounded fallback
  passes over unresolved indices only, still preferring hasAllInfo.
  For incomplete rows require a valid ID, positive integer count
  and buyout, and an actual matching link/name or a native name for
  known non-gear class. Never infer a missing variant name or accept
  an unconfirmed zero buyout. Optional icon/quality and owner fields
  do not gate historical prices; incomplete rows do not learn ItemKeys.
  Never aggregate an index twice. A changed count or a mismatch in sampled
  raw item ID, stack count or buyout triggers a bounded local reread
  (up to two) of the existing client buffer, never a new server request.
  Samples are bounded (16) and cannot prove snapshot immutability.
  Never combine quantities across buffer generations.
  On repeated changes or local processing timeout, save the most
  readable single pass as partial observations with no daily reference
  prices; its quantity represents only observed listings. A successful
  stable reread replaces the abandoned pass. Accept daily references
  at 75% or greater readable listing coverage per item ID; store the
  fraction with the reference. Name/suffix groups share their item ID's
  coverage estimate, not exact variant coverage. Unknown unread IDs
  disqualify all references. No auction IDs are exposed by
  this API, so exact delta reconciliation is not possible. The status
  line shows elapsed time, server wait, settling count, reading
  progress, metadata retry, fallback, local reread and saving stages.
  Full-scan diagnostics are collected automatically for manual scans
  in session memory (latest scan only, bounded to 2000 lines).
  Open /kami auctions scanlog to select and copy the log immediately,
  even after closing the AH. The chat shows only one terminal summary
  with the command; periodic status remains in the AH. A new accepted
  scan replaces the previous log and clears its visible copy. Reload
  and logout discard diagnostics. On login remove the two legacy
  diagnostic SavedVariables fields; normal market data still persists.
  The trace contains:
  elapsed phase transitions, ReplicateItems pcall result, native
  throttle/replicate event counts, buffer count changes, 10s progress,
  bounded samples and totals of read failures by reason, phase times,
  distinct missing item IDs, retry stop reason, initial incomplete/pending
  counts, fallback input and recovery percentage, late complete vs
  usable incomplete rows, final rejection reasons, complete/estimated
  references saved, retained better references, and partial group counts.
  At stable scan completion, log the top 20 unresolved item IDs by
  listing count, with current readable and previous missing counts.
  Report entirely unreadable IDs and overlap/new/absent IDs relative
  to the preceding same-market stable scan in the same UI session.
  Keep only the latest known-ID histogram in memory, not individual
  auction rows. Abandoned passes and interrupted scans do not replace
  the baseline; reload/logout discard it.
  An ID absent from the next missing set may simply be absent from
  that market snapshot. No new item metadata requests for diagnostics.
  Native events are shared
  observations, not unique request IDs; the API exposes no download
  percentage or auction IDs. No per-listing success logs or additional
  server requests during local rereads. Purchase/debug settings and
  normal searches unchanged. The local account-wide 900-second cooldown
  starts at each submission. After 180 seconds without any native
  activity, with an unchanged readable buffer and native readiness,
  abort and permit one manual Retry full scan. Consume the session-only
  permit on submission; a late replicate update revokes it. A silent
  retry also stops after 180 seconds, but retains the full cooldown.
  Reload/logout discard the permit, not the persisted cooldown. Other
  addons may have used the server cooldown; silence and readiness do
  not prove that the server did not receive the request.
- One active query at a time; require native readiness and at most
  100 local attempts (including browse, pagination and replicate) per
  rolling minute. No fixed minimum request interval. The Forever
  generated API documentation states 100 calls/minute for detailed
  SendSearchQuery/SendSellSearchQuery; the native burst and refill
  policy is not established. The local ceiling is intentionally shared
  across request types, not a claim about their server limits.
  Request more browse pages before recording results. Process matching
  explicit new-results events on the deferred pump without the generic
  400/600 ms settling guard. Retain the guard for ordinary updates.
  Ignore synchronous generic cache-clear notifications; an
  unconfirmed nonempty browse fallback must match the requested name.
  Do not accept an empty cache as a result without a receive signal or
  server acknowledgement and an update.
  A full scan may wait up to 600 seconds for its first reply, plus a
  separate 300-second local read budget (up to 90 seconds per settle
  stage within that budget). Commit of captured data runs in finite
  local batches independent of subsequent buffer changes. Its
  timeout or rejection preserves the cooldown except for the bounded
  manual silent-timeout retry described above. Browse/detail queries
  remain available through their separate result channels. A late
  replicate update revokes an unused retry permit; no request token
  distinguishes a delayed first reply from a reply to the retry.
  Uncertain browse/detail replies still require reopening the AH.
  Exception: one read-only retry after 500ms for a native drop of the
  initial post-purchase-failure detail refresh, only when there is no
  send, acknowledgement or result evidence. Never retry a generic
  rejection, pagination request or ambiguous in-flight query.
  Temporarily log query-error event names, readable arguments/enum
  names and phase/timing in normal chat; return to debug after diagnosis.
  The observed DatabaseError after a price-increase cancellation is
  debug-only if the refresh has not yet been sent. Other errors and
  errors after sending a query retain their diagnostics and handling.
- Browse detail buy bar: right-aligned Available, Total, quantity,
  Buy. Cancel appears at the left while awaiting a commodity quote.
  Show a small red outcome notice above the controls. Preserve quantity
  on same-item refreshes; reset to one for a new search or ItemKey.
  Update button readiness on AUCTION_HOUSE_THROTTLED_SYSTEM_READY;
  keep the periodic update as a fallback for the local rolling cap.
  Commodities use the cheapest eligible available units across tiers,
  excluding rows with own/account items or unreadable ownership.
  Clicking a tier outside active sniping sets the cumulative eligible
  quantity through its unit price. Highlight the actual planned tiers
  for both clicked and manually typed quantities, independent of UI
  sorting; fully allocated rows use full gold highlight and partially
  allocated rows half intensity. Display average unit price (rounded
  up to copper) and total.
  The selection does not authorize or send a purchase. Existing
  preflight, quote ceilings and explicit Buy click remain unchanged.
  Non-commodity purchases lock quantity to one and require a selected
  native auction ID and exact link. A positive bucket quantity may
  exceed one (e.g. recipes); it does not set the purchase quantity.
  Select the cheapest eligible bucket on refresh. No bulk item buys
  or bids. Bucket ownership and exact buyout checks remain mandatory.
  Recheck the native result buffer and available gold on Buy.
  Freeze quantity and displayed total at Buy. Automatically complete
  a commodity quote at or below that total, only while the quote
  remains valid and funds suffice. Confirm immediately from the
  quote event, without a second native readiness/local-cap gate or
  UI redraw. Count the attempt toward subsequent request accounting;
  server throttling remains in force and no sent buy is retried.
  Optional purchase debug reports Preflight, Quote, Confirm, Result
  and Total in milliseconds (unreached stages show "-"). These are
  client-observed intervals ending at the purchase outcome event,
  not pure network latency or refresh duration. Non-commodities use the selected
  exact PlaceBid buyout directly on the click. StartCommoditiesPurchase
  and PlaceBid stay in the hardware click stack, without the query
  pcall wrapper. ConfirmCommoditiesPurchase is unrestricted in the
  generated Forever API and can complete the clicked plan from its
  quote event. Reserve request accounting and arm timeouts before
  submission. Do not disable the clicked button or clear input focus
  before restricted calls; register LeftButtonUp. Owner confirmed a
  successful commodity buy after that change in 0.5.3.
  No automatic initiation or retry. Safe pre-payment rejection and
  explicit item ItemNotFound refresh detail rows, retain quantity and
  select the cheapest eligible row. Only report refreshed prices after
  complete results. Confirmed success also refreshes. An explicit
  COMMODITY_PURCHASE_FAILED after confirmation discards the snapshot,
  refreshes prices and keeps the remaining target; no automatic buy retry.
  Wait 500ms before sending this refresh, then check native readiness
  and request budget (reserve two slots for an active sniper). Late
  error events before the refresh is sent are logged but do not
  reject the unsent query. Other purchase outcomes have no added delay.
  This matches the native Blizzard buy dialog's PriceUnavailable
  treatment, but the Forever server's precise reason is unknown.
  Ambiguous errors/timeouts lock purchases for this session
  and clear offers. Check mail and gold, then use the separate Unlock
  and Confirm unlock control (or reload). Unlock discards the old
  snapshot and refreshes the current detail when identifiable; never
  retries or restarts sniping. Closing the
  AH during submission is also ambiguous. Purchase/quote events have
  no unique request token: do not use other AH addons/native purchase
  controls concurrently. Reveal the native AH using the header
  button for unsupported selling and purchases; closing KamiUI ends
  the auctioneer interaction rather than revealing the original.
  Do not run competing scanners or native searches during
  an Auctions query: native result events have no unique request token.
  Disable Aux/Sniper while testing. Parking preserves native lifecycle
  and does not unregister events or replace OnShow/OnHide.

- Single-commodity sniper: enter exactly one known, confirmed
  item name/exact, a positive target quantity and Max / unit
  (e.g. 20s, 1g25s5c). Start validates the market and key locally,
  rejects ambiguous/unknown keys and non-commodities. Missing money
  denominations become zero; reject invalid syntax, duplicate or
  out-of-order denominations, silver/copper above 99, zero total,
  and more than six digits in a denomination.
  Start/Stop in Browse replaces the placeholder Sniper tab.
  Strict checkbox to the right of Max / unit defaults on and is
  locked for a running session. Off explicitly allows the frozen
  quantity to receive a higher quote up to Max / unit times quantity,
  also checking the native quoted unit value. The quote exposes an
  aggregate/average, not each unit's price. Ordinary buys remain strict.
  Live tier eligibility, funds, quote duration and all ownership,
  one-click and request safeguards still apply.
  Search one key through the existing query manager, never start a
  purchase from a timer. Leave two request slots for buying; refresh
  immediately when ready without a deal, hold a cheap result for
  750ms from the completed snapshot, not button readiness. Poll buy
  controls every 50ms while an idle sniper snapshot is available, in
  addition to native readiness events. Experimental: enable Buy before
  native readiness for valid sniper commodity deals with local budget
  for quote and confirm. The click calls the restricted API directly;
  only the native client may queue it. Unknown readiness fails closed.
  Ordinary purchases retain their readiness gate.
  Sniper local controller and readiness fallback poll at 25ms and
  reply fallback at 50ms. Matching result and native ready events can
  advance a pending wake; obsolete callbacks are ignored. Generic
  cache-clear guards (400ms since update, 600ms since request) remain,
  but wake at their deadline instead of adding a 200ms polling delay.
  No change to request limits, 750ms deal hold or 500ms failure pause.
  Completed search cycles are silent even in debug mode. The temporary
  per-query timing probe was removed after owner measurements showed
  explicit replies and low local processing latency. Keep the
  query-error diagnostics and the per-click purchase trace.
  An in-flight query is drained on Stop. Normal chat output is one
  compact line per purchase attempt, with item, quantity, total on
  success, changed price or failure reason. Use /kami auctions debug
  (or debug on/off) for verbose diagnostics; off by default, session
  only, applied to subsequent clicks. Diagnostics report snapshot-
  to-button, button-to-click, snapshot-to-click and snapshot-to-quote, plus
  expected/quoted totals and quoted/max unit prices in copper. These
  are client timestamps, not the age of an auction on the server.
  Found->Button and Button->Click distinguish button availability
  from native readiness. The Queue line reports readiness at click
  and quote call, plus first observed readiness. AH trace lines record
  relative times, phase and readable event arguments for queue/sent/
  ready/drop and outcomes. Events are shared, not uniquely correlated.
  Quote diagnostics report the native duration in seconds at receipt,
  before confirmation, and at subsequent trace events/outcome. Est is
  a local countdown from the first quote duration, not a server
  guarantee; the native value may reset on submission/outcome. Include
  readable generic UI errors as context only. Gold-delta tracking
  was removed because successful purchases also reported zero at
  the outcome event. The native won notification remains unchanged.
  Consume each complete purchase snapshot once, before the native
  call; do not delay the first click. Report quote/confirm call counts,
  extra click callbacks while pending (disabled-button clicks do not
  fire callbacks), and unexpected quote events after confirmation.
  Buy purchases at most remaining quantity and eligible supply,
  rechecking the native tiers and freezing the displayed total.
  Confirm only within the selected strict or average total ceiling
  and quoted unit cap; the native quote does not expose individual
  prices. Only confirmed
  success decrements remaining quantity. Stop on completion,
  uncertain outcome, query failure, editing the search, manual search,
  full scan, returning to Back, leaving Browse or closing the window/AH.
  The maximum and target are fixed while running. Stopping does not
  undo a purchase already initiated by a click. Multi-item watchlists
  remain future work.

## Validation and next iteration

As of 2026-12-10, the owner confirmed repeated manual commodity
purchases, partial fills and target completion, including continued
sniping after explicit purchase failures and price-increase rejections.
Native quote/confirm queueing is observed in the client. A failed
matching-price quote still had 29 seconds of native validity remaining;
the server's precise rejection reason and reservation semantics are
unknown. Do not treat competition or local queue ordering as proof of
the server's purchase priority.

With 0.6.8, the sampled explicit searches took 84–123ms from native
send to result, 2–13ms from result to snapshot, and 604–652ms between
calls (five idle searches). Buy enabled in about 1ms on eligible
snapshots. The sample did not exercise the generic fallback guard.
The strict-mode over-cap rejections worked; non-strict successful
higher-price acceptance still needs an in-game test. The search timing
probe is removed in 0.6.9; purchase/error debug remains available.

Further latency tuning is deferred unless a new issue is measured.
Keep native throttling, manual purchase initiation, price/funds
validation and snapshot ownership intact. See the repository roadmap
for remaining validation, price charts, multi-item watchlists and
owned-auction validation and remaining Sell validation, including the
vendor-price and possible bait-listing warnings implemented in 0.8.0.

## Database

Since 0.19.2, Auctions uses separate `KamiUIAuctionsDB` SavedVariables
(`KamiUI_Auctions.lua`). Runtime schema 1 and `Module:GetDatabase()`
remain unchanged. Storage format 1 is a versioned stream of data-only
dictionary tokens and length-prefixed strings in ~64 KiB chunks.
Version 0.19.5 introduces storage format 2: small root/market headers
plus 1024 stable hash buckets per price, ItemKey or block collection.
Only modified buckets are queued for encoding (unchanged catalogue
observations are skipped); never execute packed data or discard fields.
Prepare queued work on the main thread in best-effort 0.25 ms slices
outside combat and instances, pausing during AH jobs, sniper, purchases,
posting and Aux import. Generation changes restart interrupted buckets.
On logout/reload finish any pending buckets synchronously and write
small metadata headers. The previous snapshot is replaced only upon
success; unreadable data is preserved. Upgrade format 1 or readable
legacy `KamiUIDB.auctions` automatically without discarding history.
The first upgrade may need to prepare all buckets. Do not remove a
legacy table until the successful save. If both databases exist, prefer
the packed one and keep the legacy copy. An oversized legacy Lua file
that cannot load requires offline conversion first.
WoW still writes the complete SavedVariables file on logout/reload.
No change to market retention, ItemKey identities, or auction actions.

Market key is region, Forever
ruleset, player faction; no unknown shared bucket. If identification
fails, Browse works without saving prices. Neutral AH identification is
not implemented; avoid scanning neutral AHs during this phase.

Native ItemKeys are also saved in each market's itemKeys catalogue,
indexed by lowercased display name and the four-field signature
(itemID, itemLevel, itemSuffix, battlePetSpeciesID). Keep all observed
variants, independent of price history; identical observations overwrite
one catalogue entry. Browse learns resolved native keys. Full scans
stage distinct identities before price aggregation, including bid-only
listings, and validate names using MakeItemKey/GetItemKeyInfo. Reconstruct
equipment candidates from the actual link suffix and detailed item level;
other ordinary items use zero level/suffix where supported. Do not invent
keys when required link/metadata is absent. Reconstructed non-commodity
keys are marked inferred until a matching native detailed result confirms
them; an empty direct result falls back to exact Browse. Native keys
take precedence over an identical inferred key. Legacy price entries
without validated keys still recover only commodity keys. Existing databases
gain this optional field lazily without discarding history (schema 1).
Exact known identities, including random-suffix equipment, are
revalidated locally before direct search; ambiguous names use Browse.
Full names rely on native GetItemKeyInfo and observed market data.
Historical price keys remain
item ID and English display name (including random suffix), so same-name
gear variants may share an estimate. Never use that estimate as a listing
identity or buying authorization.

Each observed item stores latest unit low, listed buyout quantity,
timestamp and source (browse/full/partial), plus daily observed low/high
and the quantity-weighted 25th percentile of observed unit prices
for complete detail results or eligible full-scan groups. Split each UTC
day into six four-hour blocks. Keep the highest-coverage reference per
block (newest at equal coverage); the rounded median of observed blocks
is the daily reference. The weakest contributing coverage classifies
the daily point; the tooltip shows its block count and minimum coverage.
Persist only the active day's block samples per market and discard them
on rollover/login while retaining daily medians and block counts.
On upgrade, seed the current day only from a timestamped native sample;
older daily points and imported history are unchanged. A new valid native
reference supersedes an imported point; no fabricated sample times.
Late samples for a finalized day update lows/highs but not its reference.
Browse lows do not modify references. Usual = EMA (alpha 0.25) replayed oldest to newest
over at least three reference days in the preceding 14 UTC days,
excluding today. Seed with the oldest price; missing days are skipped
and round only the final value to copper. Estimated references (~)
participate like complete ones, while observed lows (*) do not.
No usual value until enough observations exist. Thirty days of
points per updated item; inactive records expire after 90 days.
Unobserved items are not overwritten with zero. These are asking
prices, not confirmed sales or a guarantee of liquidity.

Module:GetPrice(itemID, displayName, optionalScope) returns latest,
usual, seenAt, quantity, referenceDayCount, source. The name is required
for variant-aware estimates. No existing Account/Aux integration is
changed yet.

## Next phases

- Validate native detail search, pagination, complete depth, local
  column sorting and the new purchase state machine; add filters and
  richer charts.
- Targeted watchlist with absolute and relative ceilings, quantities and
  budget. Automatically focus a validated deal, never automatically
  buy; retire vanished offers; uncertain purchase outcomes must lock
  retries until reconciled with server events.
- Validate Sell posting and owned listings; implement cancellation.
- Optional tooltip lines: current/last seen, historical usual, percent,
  today's observed low, vendor sell/buy, disenchant distribution and
  expected value, crafting costs, Waylaid Crate fill bundle costs.
  Initial disenchant estimates use Aux's Classic equipment-slot,
  quality and item-level rules. The owner accepts unverified Forever
  exceptions and missing material prices as zero. Expected value uses
  current KamiUI material prices before AH fees. Revisit the rules
  in February 2027 when more Forever-specific data may be available.
  Crate bundles need verified Forever item/quantity/reward data, live
  or clearly stale prices, cheapest complete alternative and optional
  owned-stock deduction. Missing reagent prices must not count as zero.
- Account/Bags/Bank/Professions/Tooltips integration via the shared price
  API, and optional explicitly validated Aux history migration.

## Validation

Test on the Forever English client (16001). In-game behavior is not
verified at initial commit. In particular check AH open/close/reopen,
normal and paged search results, item cache, rate limit/cooldown and
server timeouts, market key, full scan indexing and buyout units,
partial scan handling, reload persistence, daily reference calculation
and native AH availability. Avoid competing AH queries during tests.

## Aux migration and shared prices

Enable auxForever for one login, close the AH, then run
`/kami auctions importaux`. It reads only version-3 local history for
exactly the current market, in bounded batches. Disable Aux after
completion and reload to persist KamiUI prices normally. Missing names,
invalid and out-of-window rows are skipped; no synthetic auction IDs or
quantities. Local calendar day labels map to UTC day indices (approximate
at midnight); absent observation times have day precision. Import daily
market values or lows as provisional reference points, filling only
missing references. Any own observation takes precedence, including a
later estimated reference. The existing EMA ages imported values out.
No live purchase authorization, catalogue keys or scan cooldown changes.
`GetItemPrices(item)` accepts full links or plain IDs; `GetLatestPrice(item)`
returns copper and age in calendar days for Professions. Tooltips show
`AH Price: 33s39c (155% of 21s50c)` per item when both prices exist,
preferably immediately after the native Sell Price. Holding Shift over
an identified live/cached Bags or Bank stack scales both money values
and labels the count; releasing Shift restores the unit price.
Unknown counts and AH listing buckets retain the unit price. Auctions row tooltips omit the
redundant unit/observed price, Usual and Observed lines; the table and
selected-row details retain their information. No Aux runtime
dependency after migration. Test import, reload, repeat protection,
market mismatch, suffix variants, tooltip duplication and crafting costs.

### Item row interactions (0.20.1)

Browse, History, Auctions, Wishlist and Sell inventory item rows support native modified left-clicks (chat links and dressing room, respecting client bindings). Modified clicks never fall through to ordinary selection. Right-click an item in Auctions or Wishlist to perform the same exact-name search as Browse/History. Missing links use cached item information when available. Sell price-tier controls remain unchanged.
