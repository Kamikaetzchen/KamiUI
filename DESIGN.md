# KamiUI design direction

## Consumable Bar

The separate fixed HUD preview uses shared chamfered metallic item frames
and masks, up to 30-unit buttons and a 1-unit gap. Start at the left edge
of the expanded Damage Meter, 2 units above it, and fill toward the screen
edge in one row. Scale buttons proportionally when the selected preparation
items would exceed the 400-unit width. The anchor uses the shared expanded meter geometry
and bottom inset, not the live meter frame; collapsing it does not move
the bar. Counts sit at bottom right above native cooldown swipes. Missing
items are dimmed. Tint only the existing metallic slot frame using the
shared item-slot vertex-color helper: green (#33CC55) for confirmed active
buffs, red (#FF3333) otherwise, independent of combat or group. Keep icon,
count, cooldown, mask and geometry unchanged. Weapon enhancements lead
the row, followed by Well Fed
food, then other preparation items; within each group use ascending cached
unit prices with unknown prices last. No empty reserved slots. No drag
handle, independent settings or changes to the ordinary action bars.

## Auctions

Use the shared dark-metallic window, bottom tabs, input and
text-button components. Tint the Auctions window rim, button frames,
tabs and input frame with the gold currency color
(#FFD700), independent of class. The owner approved the dark gold theme.
Keep the dark window fill, text and red close glyph unchanged; button
faces retain the shared gentler tint. Place a compact Native AH / Hide AH
button just left of the header close glyph. Default to the KamiUI view,
with native AH parked rather than closed. Reveal at the standard
Blizzard top-left position, not the center or a cached offscreen
anchor. Disable the toggle during
active KamiUI jobs or purchases and pause KamiUI queries/buys while
native mode is active. The red X and Escape close the actual auctioneer
interaction in either mode, while Native AH only changes presentation.
Offline History closes locally. The scrollbar inherits the window
color through the shared darkened scrollbar style.
Browse, Sell, Auctions, History and Wishlist
share one window and one scanner. Full scan status below the search
field shows elapsed time, server wait, settling, reading percentage,
metadata retry/fallback/reread and saving progress; do not invent a server
download percentage. Detailed scan diagnostics are available through
/kami auctions scanlog in an independent selectable text window,
session-only and replaced on the next scan, with only the terminal
summary in chat. Single-item sniping lives in Browse. Browse/History
show rarity-colored item names, quantity, lowest/unit price and percent
of Usual; omit the redundant Usual / unit column. Use the freed width
for item names. Keep the Usual value in tooltips and selected details.
Usual uses a 25% EMA of earlier daily medians of four-hour block
lower-quartile references; old daily reference values are preserved.
History marks estimated references with ~ and observed lows with *.
Exact Browse automatically opens a single resolved match, groups commodity
price tiers and keeps equipment buckets distinct. Use a shared styled
vertical scrollbar and mouse wheel, without page arrows. Click column
headers to sort locally with visible direction; use independent Browse
and History sort choices. Alternate flat row backgrounds in Browse,
History, Sell and saved-search lists. Hover and gold selection overlays
are separate from the stripe. Color only g/s/c money suffixes.
Use shared item-slot quality decoration in result rows and one-unit
subdued gold top/bottom list dividers, without side borders.
Inline completion always selects the untyped part of known full names
in the final semicolon term. Acceptance appends /exact, Escape cancels;
bare terms use free-text Browse. No Exact checkbox. Fixed 960 x 550
window across all five tabs; a permanent 218-unit sidebar for Browse and
History, with compact one-line ranges, quality dropdown, Usable checkbox,
conditional bag slots, and flat expandable category tree. Independent
History filters are local; no price range. Required Level / Slots columns
are conditional and sortable. Clear-name X, explicit Search/Apply and
Reset. Keep saved searches and bookmarks; legacy price-filter entries
require review before replay. Sell, Auctions and Wishlist use the full width.
Show 14 complete 21-unit result rows, with the range counter in the
status line and filter context in the search row (full text on hover).
Use the shared red close button for clearing the name.
A compact 14-day price line plot replaces the text block: real gaps, colored
point quality, dashed Usual, hover provenance; no synthetic points.
Extend the sidebar to the bottom; align Sniper/Buy footer with results
and chart. Cancel/Unlock occupy a distinct slot beside Strict; preserve
explicit unlock confirmation, visible warnings and nonoverlapping totals. Browse has a Search history / Results toggle beside
the search controls. Open this view on each new AH visit; accepted
searches switch back to results. It has two equal-width
independently scrollable lists: Bookmarks on the left and non-bookmarked
Recent searches on the right. Use the full sidebar-height content area
(no chart or purchase bar), with 19 complete 21-unit rows per column,
matching scrollbar height and an individual range counter below each list.
Left-click repeats; right-click moves
between lists. Display exact terms as rarity-colored [Item Name], with
unknown/ambiguous names and free-text terms in muted gray. Preserve
original expressions for replay, including /exact and combined terms.
Click hints remain in tooltips, not headers. No timestamps are stored.
Plain right-click
only on Auctions rows switches to Browse and starts an exact-name
search with the AH open and visible. Other KamiUI item slots use
Shift-left-click, preserving ordinary right-click and left-click
actions, active chat and spell/cursor targeting. Combined searches
show deduplicated selectable summary rows. Exact names with
one validated known ItemKey bypass Browse for commodities and gear;
unknown or ambiguous exact names filter Browse by full name. Duplicate
display names expose the native key signature for explicit selection.
Show Back only when the current detail came from a multi-key
summary. Remove the direct/single-result Back action. Keep the header
free of market identity;
unimplemented tabs explicitly say so. Anchor item tooltips at the cursor
right with a downward offset. Detail view has a right-aligned bottom buy
bar (Available, Total, quantity, Buy); a temporary Cancel button sits
at its left edge during quote acquisition. A small red notice above
the bar reports safe rejection and refresh completion. Commodities
complete a clicked quote within the frozen price ceiling automatically;
non-commodities use the selected native auction on the click. Retain the
quantity across same-item refreshes, reset for a different search or
ItemKey, and auto-select the cheapest eligible detail row independently
of visible sorting without initiating a transaction. Clicking a commodity
tier fills the quantity with all eligible units at or below its price;
manual quantity changes highlight the actual cheapest allocated tiers.
Partial allocation uses half the gold highlight opacity.
Show average unit price and total. Non-commodities retain single-row
selection and a locked quantity of one even in larger result buckets. The left-hand
Start/Stop and Max / unit controls accept compact gold/silver/copper
input, display validation errors above, and lock the target during
single-commodity sniping. Add one shared Strict checkbox immediately
right of Max / unit, checked by default, locked during a session or
purchase. Tooltip explains that off permits a higher average quote
within the unit cap, not an individual-unit price guarantee. Hold a matching offer briefly for a click;
show eligible supply, remaining target and actual Buy quantity.
Keep the buy target stable during a player-initiated transaction. Remove unavailable deals and block
unresolved purchase retries. Provide a separate two-click Unlock above
the left buy bar after manual mail/gold reconciliation; never reuse
Buy or Start for unlocking. Keep price and derived economic tooltip
values separate from exact live listing/quote data. Successful search
cycles stay silent; normal chat shows compact purchase outcomes,
with verbose purchase/error diagnostics available on demand.

Sell shows a scrollable sellable carried-inventory list on the left
with icons, names, native available quantities and selection highlight.
Group commodity stacks and keep individual gear slots. Hover the
inventory count to inspect eligibility rejection counts; selecting a
rejected bag item gives the specific failure stage. In the middle,
show the selected item and a flat scrollable market table (ten visible
rows) with Price, Qty and % Usual. Pin the historical 100% Usual price
below the actual market tiers. A single Match Price / Undercut toggle
between Refresh and Clear sets the active pricing mode (default Match).
Clicking a market or Usual row copies its price or subtracts one copper
for commodities / one silver otherwise. Highlight the source row even
when undercutting. Switching modes recalculates from the same base;
manual input clears that base. Refuse nonpositive results. The
selected duration retains the existing pressed metallic texture
through mouse leave/up via a separate persistent selection flag.
Wishlist uses three labeled inputs (item, max per unit and optional local
expiry), Add/Save and Cancel, and a flat scrollable table. Click a row
to edit price/date; the shared red close glyph deletes it. Highlight
qualifying historical market lows in green and expired dates in red.
The Auctions tab uses a flat scrollable table with rarity-colored names,
quantity, status, total bid, buyout/incoming amount and remaining time.
Sold rows appear first with green status and incoming amount. Show the
native seconds countdown and estimated delivery time in the item tooltip;
use only a time band if no seconds are available. Show incoming gold
summary, explicit Refresh and no invented completed-sale history.
The right column contains quantity, price per unit, duration, vendor,
Usual Price, suggested price, total and deposit. Select with a normal
left-click on an inventory row or Shift-left-click on a live bag item
while on Sell. External Shift-click is tab-aware; native container
OnClick is untouched. The recommendation
matches the first tier that passes vendor and tiny-tier filters; only
apply an undercut when the owner has selected that pricing mode. Red Vendor pays more and orange possible bait
warnings protect the price choice. Risky or unknown-vendor prices require
a deliberate second click; native confirmation also requires a click.
A possible bait warning is not evidence of a seller's intent.

## Goals

A coherent dark-metallic fantasy MMORPG interface: polished dark gunmetal,
thin silver bevels, crisp angular/chamfered corners, restrained highlights.
Avoid chunky sci-fi outlines, flat blue panels, heavy neon glow and opaque
windows. Optimize for actual in-game sizes rather than an enlarged concept.

Use the same material language throughout the UI, but preserve visual
hierarchy. Window outlines may be a little stronger than inner panels;
slot borders should not overpower item icons. Active states should be
clear without thicker geometry.

The first in-game Characters preview had visibly heavy 8–9 px borders
(measured by the owner on the screenshot) and lost panel transparency.
The revised thin-border assets look substantially more elegant to the
owner. Aim for about 4–5 visible screen pixels at the tested scale, with
lighter inner borders; this is a visual target, not a fixed source-pixel
width or a guarantee at every UI scale.

## Color and alpha

Keep material textures neutral grayscale/gunmetal wherever practical.
Colors belong in `Palette.lua` and are applied with `SetVertexColor()`
or `SetStatusBarColor()`, not separate baked-color variants for every
window. Preserve the existing semantic palette: neutral windows, purple
inventory, green bank, and existing item-quality/quest colors.

Use independent neutral grayscale frame and translucent fill layers.
Tint the metal itself with RGB multiplication at full alpha; source pixel
luminance determines the visible brightness, including tinted reflections.
The owner found separate accent overlays too subtle and inconsistent.
Do not add a colored bevel overlay on top of the base metal. Retain the
old assets for rollback, but leave them unused in the current renderer.
Characters uses the viewed character's class color on all metallic
frames: outer window, model, equipment slots, all tabs and text buttons.
Keep window and slot fills, text, opacity and rarity/quest glows independent.
Use the shared Palette.windowAlpha (80%) for neutral, Bags and Bank
window backgrounds. The owner confirmed improved readability at 80%.
Keep Bags purple (#2C0039), Bank green (#002800), and neutral
black. Chat retains its separate 85% opacity. Metallic rim tints are
independent of background colors and opacity.
Raised text-button faces inherit a gentler tint from their frames.
Use one central class tint strength (RGB blend with white, not alpha).
Shared scrollbars use four-unit artwork and a neutral gray track.
Extend their click/drag rectangle two units on either side.
Multiply the neutral gray thumb RGB by the owning window's frame tint
(gold for Auctions, viewed character class for Characters, neutral gray
without a colored window), retaining 65% opacity. Do not tint the track
or change scrolling behavior. Refresh the thumb when the window tint
changes, including visible and hidden character pages. No per-module
width or thumb color overrides for ordinary scrollbars.

## Modular assets and rendering

The shared kit lives in `KamiUI/Media/dark-metallic/`. See its README
and atlas metadata for dimensions, UVs and alpha conventions.

- Use reusable nine-slice panels and three-slice horizontal controls.
  Keep corner/cap geometry fixed and stretch or tile only suitable edges.
  Do not sample transparent padding beyond the logical asset bounds.
- Use dedicated thin, chamfered three-slice text-button artwork for all
  button states; do not stretch square item slots or full window frames.
  Reuse suitable controls for dropdowns and inputs before adding assets.
  Reuse the shared square checkbox where applicable; retain existing
  radio and native-control styling unless explicitly changed. Keep
  ornaments separate.
- Keep all states of an asset geometrically consistent. Vary lighting,
  tint and opacity, not dimensions.
- Separate empty statusbar borders, neutral backgrounds and rectangular
  grayscale fills; use runtime colors and values. No baked progress,
  text, icons or cooldown overlays.
- Keep icon masks and rarity/quest overlays congruent with chamfered
  slot interiors. Icons should fill the usable interior rather than
  leaving excessive empty padding. Preserve the square legacy slot
  assets and behavior while the metallic variant is being tested.
- Keep original artwork and existing rendering paths available for
  rollback. Add distinct metallic assets when their geometry differs.

## Design iteration

Use existing style references and actual in-game screenshots. First
discuss a focused change and agree on technical constraints. Generate
art only where useful; use deterministic processing for exact pixel
geometry, alpha masks, slice boundaries and TGA export. Validate assets
and update their metadata together. A generated presentation sheet
alone is not a production atlas.

Integrate a small set at a time using shared Components, Styles, Media
and Palette. Test at the real UI scale; expand only once the preview
works. Avoid removing potentially redundant files until actual usage
and visual quality are established. Track current implementation and
open questions in [ROADMAP.md](ROADMAP.md).

### Raised text buttons

Keep thin chamfered rims, but give text buttons a brighter upper face,
a darker lower face and a stronger bevel so they look physically raised.
Hover brightens the face; pressed reverses the vertical lighting to look
recessed. Preserve the geometry and alpha. Apply the frame's RGB tint
also to the face, blended 70% toward that tint from white via
`Palette.buttonFillTintStrength`. Neutral controls remain neutral.
Use the shared metallic button style for the Characters close button;
the character selector uses the existing masked icon frame. Reuse shared
square checkbox artwork instead of adding new toggle assets.

### Inventory, bank and account rollout

Reuse the approved metallic panel, raised text buttons, close button,
icon mask, item slot and tab components without new textures. Inventory
and Bank keep their semantic purple/green backgrounds and frame tints;
special bag families override the normal slot tint using normalized
versions of the existing family colors. Account uses neutral outer
window, tab and close-button frames with a neutral translucent fill.
Only individual character rows use class tints. Preserve native item
interactions, cached snapshots, search dimming, XP bars and
checkboxes. Bags/Bank header search uses the shared metallic input;
match item names, native class/subclass and equipment slot labels
(e.g. Hands, Chest, Finger) through the same shared matcher used by
Account's item finder. Use the instant item-info fallback for cached
items; preserve case-insensitive substring matching and search dimming.
Popup surfaces and native bank purchases remain separate work.

Inventory retains its combined bag grid with a collapsible Utility
section (formerly Utility Gear / Riding Gear). Match AutoEquipment mount and Argent
Dawn items, Drakefire Amulet (16309) and permanent profession enchants
by ID, plus fishing poles
and explicit passive profession, mount, underwater breathing and
reputation bonuses from native English/German item tooltips. Cache
classification per full hyperlink; do not scan tooltips in combat or
treat profession/reputation requirements as bonuses. Unknown effects
are not assumed to be utility gear. Keep each slot's original button,
bag/slot identity and bag-family tint in live and cached views; do not
move physical items or change Bank. Empty categories are hidden and
expansion is saved account-wide using the legacy ridingGearExpanded
key. Respect hidden bags and defer layout in combat.
Live inventory displays a single non-collapsible Equipment Sets section
for all unequipped set items in visible bags. Read native set locations
using C_EquipmentSet.GetItemLocations and EquipmentManager_GetLocationData,
not item IDs alone. Deduplicate by actual slot and retain physical bag
order and original native buttons; no alias buttons or repeated items.
Utility Gear takes precedence for overlapping membership, as approved
by the owner; never show the same slot twice. Next come Equipment Sets,
Quest Items, Consumables, Recipes, Cooking Ingredients and Junk. Remaining equippable Weapons (class 2) and Armor (class 4)
use Gear, below existing classification priorities. Display Consumables
first, then ordinary slots, remaining reagent bag slots and occupied
keyring slots, each grid beginning on a new row. Next display Gear,
Equipment Sets, then compact Quest Items, Cooking, Utility, Tools,
Recipes and Junk. Gear and Equipment Sets are always expanded and full width,
without a collapse control, so native buttons are available for manual
combat swaps when permitted by the client. The owner confirmed manual
idol and weapon swaps, inventory opening and dragging during combat,
bag-family colors, and separate reagent/keyring rows. Consumables also
spans the
full width above the ordinary grid. Use 12 inventory columns and
16 bank columns, both with 32-unit slots and 2-unit spacing. The owner
approved the smaller slots, 16-column bank, compact category widths
and live/cached inventory and bank views in game. Sorting, search,
stack counts and active item cooldowns in Bags were confirmed; Bank
cooldown display was not separately tested. Window toggles, clamping
at screen edges, position persistence after reload and character item
rarity colors were also confirmed.
Compact sections use at least two columns, growing to fit the measured
header (including count and fixed expand icon width) or the expanded
item count, capped at 12. Measure at full width; the square plus/minus
texture does not affect text alignment or width when toggled. Inventory headers have zero horizontal inset,
aligning backgrounds and labels with the slot grid. Other modules
retain the shared inset. Collapsed sections reserve only header width. Pack in order,
wrap when the next section does not fit, and advance by the tallest
section in each row. Empty sections reserve no space. Existing categories retain priority
over physical bag grouping; hidden bags remain hidden. Use 14-unit
headers, 2-unit section gaps and 4-unit gaps before expanded item grids.
Use the shared 6-unit window content gap after Consumables before the
first nonempty uncategorized grid, and before the nonempty reagent
grid when preceded by other content. Keep the 2-unit keyring gap
unless it is the first grid after Consumables. Empty grids reserve
no space. Keep the shared font, slot sizes and saved expansion states.
Do not reparent or rebind buttons. In combat only refresh readable
contents; slots hidden before combat can still receive new loot.
Quest Items uses the same shared slot status as the gold quest glow:
native isQuestItem, nonzero questID, or native item class 12 (Quest).
Class 12 does not imply an active quest or a quest-start marker. Keep
the exclamation mark tied to the native questID and active flag.
Cache readable item-class results by ID, retry unknown data on refresh
and defer new class lookups in combat. Cached inventory and bank can
classify by item ID or link even when native quest flags are absent.
Consumables uses native item class 0 across all subclasses, including
Other, except English names starting with Waylaid Crate or Scroll:
or matching Sealed ... Crate. Supply crates and undeciphered Mage
Comprehension scrolls stay outside Consumables without hardcoded IDs
or tooltip scans. Ordinary Scroll of ... items remain eligible. Read the localized item name via
GetItemInfo; retry unavailable names rather than caching a guess.
The English client is the supported target. The owner confirmed
Waylaid and Sealed Crate exclusions, undeciphered Mage scrolls,
ordinary buff scrolls and quest glow/start markers in game.
Tools uses an explicit item-ID allowlist of reusable profession tools:
Mining Pick, Blacksmith Hammer, Skinning Knife, Arclight Spanner,
Gyromatic Micro-Adjustor, Philosopher's Stone, all five Classic runed
enchanting rods and
Forever's Jewelcrafting Chisel. Utility and exact Equipment Sets
membership retain precedence, so equipped-use utility gear and
manual combat swaps remain available. No generic weapon subclass,
profession requirements, ordinary reagents, unruned rods or recipe
items qualify. Fishing poles remain Utility. Tools starts collapsed
and uses the shared measured compact width (minimum two slots).
Recipes use native
item class 9 across all subclasses; Cooking Ingredients use Trade
Goods class 7/subclass 8 (Cooking/Meat), not every crafting reagent.
Junk uses poor quality (0). Categories are mutually exclusive, hide when
empty; collapsible sections save expansion account-wide. Tools, Recipes
and Junk start collapsed; Quest Items, Consumables and Cooking Ingredients
start expanded. Cached alt inventory uses all categories except
Equipment Sets until exact set membership can be captured without
ambiguous item-ID matching. Bank keeps its existing grid; only its
shared quest glow benefits from the class fallback. A content refresh
only relayouts if category membership changes.

### Character pet page

Add a live-only Pet tab immediately after Character when the current
player has a pet UI. Retain the current window size; use 74-unit bottom
tabs with the Pet tab and 76 without. Use a class-tinted metallic model
panel on the left with XP and companion information beneath it, and
shared stat sections on the right. Keep native pet actions and spellbook
separate. No cached pet data. The owner confirmed the live Pet page works.

### Item Rating editor

Use the shared metallic window, header close button, dropdown button
and popup, input rims and action buttons. Tint the frames with the
logged-in player's class color, like Characters. Keep the existing
scrollbar and use the shared square Auto Equip-style checkbox with a
chamfered checked indicator, not native Blizzard artwork.
Each dropdown row has a separate checkbox for tooltip visibility;
clicking the profile label selects the editor independently. Hidden
profiles remain editable and the checkbox keeps the dropdown open.
Closing the editor, including Escape, closes its dropdown. Store visibility
per character GUID for every supported class, not per class. Preserve
account-wide weights, editor selection per class, source columns and
saved overrides.

### NPC quest and gossip dialogs

Use the same dark-metallic background, class-tinted frame and buttons,
square 3D NPC portrait, gold title and light text for QuestFrame and
GossipFrame. Use Palette.window.neutral for their fill, matching the
Character window; keep text and frame opacity independent. Keep native actions, icons, scroll anchors and status
information. Style greeting title pools after native OnShow and
GossipFrame's active ScrollBox rows after updates and initialization.
Set per-row fixed text color without changing shared parchment fonts
or native row sizes. Hide only native parchment and frame chrome;
do not change gossip selection or quest automation. No polling.
Both NPC dialogs share one saved window position. Drag the title,
portrait or free background, including non-interactive scroll content,
with the left mouse button. Preserve native buttons, scrollbars, wheel
scrolling and panel registration; restore saved anchors after native
panel positioning. Keep the original position until first dragged.
QuestFrame greeting title buttons are siblings of the scroll frame;
keep their frame levels above the scroll and scroll-child drag surfaces.
Do not replace native quest click handlers or change GossipFrame's
working scroll-box row hierarchy. Anchor greeting title text to the
button's LEFT midpoint with the native 20-pixel horizontal offset and
MIDDLE vertical justification. Keep native row heights and text width.
The owner confirmed map, quest and gossip window behavior and alignment.

### Professions rollout

Show selected tracked recipe cooldowns above the requirements, with a
gold label and a shared green/yellow/orange/red duration gradient.
Unknown duration uses yellow; unknown timer uses muted text.
Preserve native categories.
Use saved shared timers for cached characters; update only the visible
selected recipe each second and refresh controls on cooldown transitions.
Block crafting while a known cooldown is running.

Cached recipe selections use the same detail renderer as live recipes.
Query static schematic, result, description and requirements by recipe
spell ID without opening the alt's profession or expanding SavedVariables.
Use the spell description as fallback. If no schematic is available,
show existing cached material IDs with unknown quantities and no craft
cost. Requirements and materials are neutral; do not query or display
the current player's owned counts, craftability, tracking or location
status for an alt. Keep all crafting controls disabled. Direct offline
API availability and cached recipes were confirmed in game by the owner.

Select Enchant normally, then Shift-left-click a live equipment slot
in Characters while an enchanting spell is targeting an item outside
combat. Give this special case priority over the modified item-click
handler. Accept only a newly visible REPLACE_ENCHANT or
REPLACE_TRADESKILL_ENCHANT popup immediately after the native pickup
call; do not modify native popup definitions or trade confirmations.
No timer, saved authorization or tooltip hint. Client support and
synchronous popup creation were confirmed in game by the owner.

While a live recipe with SpellFocus or Area requirements is selected,
poll GetRecipeRequirements every 500 ms. Compare only location
requirement status; refresh the selected recipe details only on a
change, not the recipe list. Inventory-only Totem requirements use the
existing bag/event refresh. The API returns all requirement types;
do not add independent inventory scans. Cancel the ticker when leaving
the recipe, switching to cached/overview views or closing the window.

Use a neutral metallic window and recipe-list panel. Preserve the gold
primary-profession card hierarchy with the existing gold palette, reuse
masked slot artwork for profession icons, abilities, reagents and recipe
results, and use shared raised buttons. Keep existing recipe row behavior,
progress bars and tracking checkbox unchanged.

Text buttons use fixed-size nine-slice caps on the existing 128 x 32
artwork, rather than scaling the rim with control height. A three-pixel
source bevel is approximately 1.31 UI pixels at the shared 7/16 scale.
Keep the frame and fill slice geometry identical; tabs retain their
separate three-slice renderer. Preserve the existing button lighting,
state textures and tint behavior. Inset unlearn buttons four UI pixels
from the overview card's top-right corner.

Metallic edit boxes reuse the exact normal text-button rim and fixed
nine-slice geometry, with a separate flat interior mask tinted using
the existing dark input background color and alpha. Do not apply the
raised face or hover/pressed states to inputs. The Professions search
and quantity fields opt in first. Header controls use equal top and
side insets, with matching 22 x 22 character and close buttons.

### InfoPanel rollout

Place a short hourglass Ready/Total cell between Rested XP and Performance.
Use green when at least one group is ready, yellow for running cooldowns,
neutral gray for unknown/no timers. Hover lists character in class color,
cooldown name and right-aligned remaining time; ready first, unknown last.
Use the same duration gradient as the Professions detail row.
Do not repeat the panel's Ready/Total count in the tooltip.
Include short cooldowns permanently. Indent learned recipe names beneath
shared cooldown groups; count independent groups, not recipes.
No crafting actions or profit calculations in the InfoPanel.

The existing clock cell opens/closes Blizzard's calendar on left-click
and native stopwatch on right-click, using their load-on-demand helpers.
Keep the local/server time tooltip and add click hints. Preserve the clock
icon, width and other cells; no extra minimap button or custom timer.

The top-screen InfoPanel is a wide downward-facing metallic tab. Keep
its existing height, approximately the same total width, text layout
and dark translucent fill. Replace the full-height 60-degree sloping
sides with larger 45-degree chamfers on the lower corners and straight
sides above them. Use a warm gold runtime frame tint and independent
flat fill. Derive the neutral artwork from the existing tab bevel;
stretch only the center. Leave the screen-facing top edge open: the
metal rim covers only the sides, chamfers and lower edge, while the
translucent fill extends to the screen boundary.

### Shared window header controls

Keep header height independent of action size. Use 22 x 22 UI-unit
icon/close buttons, text buttons of the same height, 3 units inset
from the header (4 from the default outer window edge), and 4 units
between actions. Anchor actions at the upper corners rather than
centering vertically in tall headers. Use the same small clock glyph
with a tooltip to identify cached character views, including the
current character's offline bank. Keep Characters level/class subtitle;
Professions uses one title line and removes redundant overview labels.
Preserve the skill rank and character name in the crafting title.

### Action bars

Use the shared cursor-right tooltip anchor for regular, pet and stance
action buttons. Pet and stance buttons retain Blizzard's native tooltip
content; re-anchor both initial hover and native tooltip refreshes.
During pet bar updates, refresh the currently visible, owned GameTooltip
through the native button OnEnter method, matching Blizzard's cooldown
update path. Reapply the cursor anchor through the existing hook.
Do not parse tooltip data, add polling or change secure pet actions.
Live cooldown refresh still needs in-game validation.

Keep pet buttons unlocked like regular action buttons, independently of
Blizzard's lockActionBars setting. Allow native pet action pickup and
drop outside combat only. Empty slots are transparent at rest; reveal
them while dragging a pet action outside combat. Keep the buttons and
their layout intact, changing alpha rather than protected visibility.
Use the existing pet bar update events; no additional grid events or
cursor polling. The owner confirmed unlocked dragging, transparent
empty slots and their reveal during dragging in game. Do not register
CURSOR_UPDATE (unsupported in Forever).

### Compact and native windows

Objective Tracker position, minimized state, height mode and collapsed
sections are per character (canonical GUID). On first visit copy the
former account-wide preferences independently; retain the old values as
a migration template. Subsequent changes affect only the current character.

Use the metallic style for Targets, meter controls, objective tracker
buttons, chat tabs, loot slots, tooltips and map/quest chrome. Keep compact
HUD control sizes and existing meter bar geometry. Preserve native map
and quest actions, anchors, resize grips, and pooled navigation. Use
mouse-transparent art for native map close/maximize/minimize controls;
apply new native skin layout outside combat. The owner deferred the
Minimap, action bars, unit frames, XP bar, timers, swing timer, auras,
cooldown viewers, nameplates and radial menu until a separate design round.

### Battle Shout reminder

Cooldowns owns the Warrior-only Battle Shout reminder. Auras remains
responsible for player/target aura displays. The reminder is a 64-unit,
mouse-transparent metallic icon with a gold rim and pulsing glow,
anchored at 75% of screen width and height from bottom left. It has no
secure action, click or cast behavior.

Read only the native CDM buff icon/bar viewers' public cooldown metadata
and readable isActive state. Battle Shout's observed cooldown entry
links all seven ranks. Show only in combat with the spell learned and
a reliably matched inactive frame; active or unknown states hide it.
Trust a readable inactive state without requiring an earlier positive
observation. The owner confirmed the final CDM-only reminder works in
game. Initial-missing and other-Warrior buff cases have no separately
recorded test results.
UNIT_AURA is only an update signal; coalesce a delayed CDM read to
allow Blizzard's refresh to complete. No direct aura queries, secret
aura payloads, cast detection, cached expiry, duration estimates,
periodic polling or debug commands remain.

In-game tests confirmed alpha-only suppression keeps CDM working,
including buff removal during combat, without observed Lua errors.
Hidden parents prevent buff viewer updates. Preserve native buff
viewer parents and SetAlpha(0); Essential and Utility retain the
hidden parent. Do not call internal layout/tooltip methods or
automatically configure CDM: previous tests reproduced taint.
Keep a read-only configuration hint once per UI session after login
or learning Battle Shout. If disabled, advise enabling CDM and
tracking Battle Shout under Tracked Buffs or Tracked Bars in /cdm;
if tracking cannot be verified, advise checking its assignment.
Stay silent when correctly configured. No settings writes.
The CDM is required for the reminder; there is no timer fallback.

### Class tint experiment

Try the logged-in player's class tint on the newly converted compact
HUD and native windows: Targets, DamageMeter, ThreatMeter, Objective
Tracker, Chat tabs, World Map, quest panels, loot and tooltips. Preserve
semantic action colors (red reset and close glyphs), class/quality
colors in data displays, existing background alpha, and inventory/bank
semantic tints. Centralize the player class tint through Palette:GetPlayerClassTint.
Tooltips now use a separate frame and fill, as described below.

### Player tooltip item level

Append the rounded equipped average item level as " (iLvl N)" to
the existing class-colored player name. Keep the parentheses and iLvl
label white; interpolate only the displayed number through the
GearScore-inspired quality-color anchors in Palette.tooltipItemLevel:
20 gray, 30 white, 40 green, 50 blue, 60 purple, 70 orange, 80 red.
Clamp outside the range. These are provisional absolute equipped-average
anchors, not actual item rarity, maximum single-item levels,
level-relative gear quality or a performance rating. Classic rarity,
stat budgets and useful itemization need not follow item level.
Keep the suffix idempotent on asynchronous refresh. Self uses the second return
of GetAverageItemLevel; other players use C_PaperDollInfo.GetInspectItemLevel
after a matching inspect response. Reuse the specialization inspect
queue, throttle, GUID checks and manual-inspect priority; cache iLvl
independently for ten minutes, with a short miss cache. Update the
visible name line in place when data arrives; never reopen the tooltip.
Unknown/restricted values have no suffix. Keep item tooltips unchanged.

### Context-sensitive tooltip tint

Use the displayed player's class color, including opposing players;
for NPCs use reaction (friendly green, neutral yellow, hostile red).
For item tooltips use native item quality colors. If unit or item
information is unavailable, use neutral metal; other tooltip types
retain the logged-in class tint. Reset on clear/hide. Only tint the
separate grayscale rim, not the dark translucent fill. Use the existing
unit/item post-processing hooks without rebuilding Blizzard tooltips.

### Window spacing

Use six UI pixels from the outer window edge for shared header controls
and primary content, six between the header and content, and six for
nested panel padding where practical. Preserve existing slot dimensions
and gaps (Bags/Bank 2, Character/Account 3). Fixed grids, reserved footer
and scrollbar areas, equipment weapon/checkbox layout and compact HUD
layouts retain their functional geometry rather than forcing every
internal element to the outer inset.

The Account character table uses class-colored names instead of a separate
class column. Show up to two primary profession icons followed by
Cooking, First Aid and Fishing in fixed positions, with cached skill
values and direct links to the existing profession window. The wider
756 UI-pixel Account window also accommodates a 19-column item grid
with the existing 36-unit slots and 3-unit gaps.
A sortable iLvl column between XP and Gold displays the last
measured equipped item level. Its tooltip lists named equipment sets
with right-aligned last measured values, equipped sets in green, and
unknown values as --. Do not repeat the equipped item level in the
tooltip; exclude the naked set.
Group parent/child skill lines to avoid duplicate icons; the professions
column is not sortable. Place Professions after Gold, then the
non-sortable Storage column. Two 32-unit metallic shortcut icons
(standard backpack and INV_Box_01, file ID 132594), separated by
three units,
open Bags or Bank for the row's character GUID through existing
module APIs. Clicking the same displayed storage character closes
that window; a different character switches the view. Profession
shortcuts likewise close the same character's displayed profession,
comparing grouped parent/child IDs; other professions or characters
open normally. Use the actual view state and existing close paths.
Keep a 13-unit gap between Professions and Storage
and a nine-unit right inset. Use live slots only when the target
is the current character and the relevant container is accessible;
otherwise use the existing cached view. Missing alt inventory
snapshots disable that shortcut. Defer the whole character switch
through the core scheduler in combat; preserve scrolling, row
clicks, and native bank interaction. The extra 80 units leave
the Gold, XP track and profession column positions unchanged.

Account XP bars use the shared purple experience and blue rested RGB
colors, both fully opaque, with a 3 UI-pixel height. The rested opacity
is overridden only in Account to avoid blending with its light track.
Reuse the InfoPanel's Well Rested-adjusted offline
projection through its optional public per-character query. The owner
confirmed the calculation for characters with Well Rested. Characters
without Well Rested are not currently available for validation; the
previous discrepancy at rank zero is not considered resolved. Unknown or
mismatched snapshots remain unknown; the current character has a live API
fallback. Keep full rested amounts in tooltips even when the bar is capped
at the next level. Position the bar four UI units above the row bottom.
It spans Character through Gold and shares its right edge with the
separately anchored copper icon. Use an opaque light gray track
(RGB 0.65/0.65/0.67)
so the unfilled portion is visible against the window. Center the 32-unit
profession icons vertically in their own column, with three-unit gaps,
15 units between Gold and the first icon. The Storage column follows
the professions, using the right inset described above.
Show current/maximum skill inside each icon with an outlined,
size-adjusted label. Preserve
row height and icon geometry for max-level characters.

Account numeric columns center fixed-width number blocks (Level two
digits, XP three digits plus percent, iLvl three digits plus one decimal).
Integer portions are right aligned and suffixes have a fixed anchor.
Center all row text vertically regardless of whether XP is shown.
Keep names left aligned and money right aligned. Read the current
character's equipped item level directly for rendering and sorting;
offline characters continue to use their last saved snapshot. Refresh
visible character rows on equipment events and after deferred capture.

Account character rows use individual flat metallic frames with the
displayed character's class tint at the shared class-tint strength and
a neutral translucent fill, reusing the fixed-cap text-button rim and
input fill. Refresh the tint whenever rows are populated or reused;
unknown classes fall back to neutral. Keep profession and item slots
neutral, the close glyph red and the XP/rested colors unchanged. Keep
the existing hover effect within the chamfered fill. After owner feedback, remove the header separator,
increase the row pitch to 43 units (two-unit gap) and inset the gold
amount three more units from the right. Preserve the 41-unit row height,
32-unit profession icons, shortened XP bars, ten visible
rows and mouse-wheel scrolling without a scrollbar or page buttons.
The frame remains visible at max level. The owner approved the revised
character overview appearance and confirmed exact XP values and
responsive item-finder searches. The special location query requires
the complete word equipped or location:equipped; no quotes are needed.

The Items tab displays Total AH Value directly beneath the item counter,
right aligned and independent of search and scrolling. Use AuxForeverAPI
GetLatestPrice with the full saved item link (ID only when no link
exists), in copper per unit, multiplied by the saved stack count.
Calculate before grouping by item ID, so bound copies and random
suffixes are handled individually. Only explicitly unbound instances
with a valid positive finite price contribute. No vendor prices, auction
fees or estimated missing prices. Show -- if Aux is unavailable.
Aux prices refer to the current realm/faction; offline ownership uses
the latest saved snapshots, not a live account inventory.

Account item tooltips retain the native link tooltip and append
actual saved binding counts (bound, unbound, unknown). An item icon
can represent several differently bound copies; do not overwrite
the native bind-type line or claim they share a single bind status.

The fourth Account tab, Consumables, uses a shared metallic profile
dropdown with New, Rename and confirmed Delete actions. All profiles show
 the same catalogue, sorted by the row stat descending with extra bonuses
 breaking ties; non-stat groups retain catalogue order. New profiles start empty.
Show each stat or buff group in five fixed-width columns on 30-unit
scrollable rows, with 24-unit item icons, native tooltips and wrapped
names. Thirteen rows fit the existing window. Longer categories wrap
to continuation rows without repeating the category label; alternating
category shading and a one-unit separator at category boundaries keep
continuations visually grouped. Food has dedicated stat categories
(e.g. Food: Strength, Food: Agility, Food: Stamina), sorted by descending
stat strength with empty categories omitted. Show compact stat and
+5% XP captions beneath item names; the XP is from kills. Keep Alcohol
and Food: Other (independent proc) separate, and never duplicate an item
across food rows. Selected situational items can have short effect captions. Overlay current-character
bag counts (red zero, unknown if unavailable) on icons.
Click to toggle the item; all its appearances share one selection. Green
indicates selected, muted indicates a replaceable alternative, and orange
indicates a possible overlap. Keep partial or uncertain conflicts selected
and explain them in tooltips. Store profile definitions and item selections account-wide, but each
character's last active profile separately. Show estimated bonuses and incomplete/overlap
status below the rows. No live buff tracking, price optimization or
weapon-hand assignment. Potions are selectable together despite the shared
cooldown; all flasks are exclusive, with classic flasks preceding the four
Natural flasks. Well Fed food, alcohol and Dragonbreath Chili use separate
layers. Natural flasks' conditional raid-zone bonuses are explained in
tooltips, not included in the global estimate. The catalogue is not exhaustive.

### Expand and collapse controls

Use the shared chamfered square plus/minus alpha textures for category
headers and window minimize controls. Tint via vertex color to match
the adjacent text; labeled bag buttons use their light text color,
while unlabeled window toggles default to gold. Keep the text separate from the icon
and reserve a fixed width in both states. Icon-only controls use the
square as their border; keep existing click handlers and combat guards.

Shared custom and styled native checkboxes use chamfered outline and
fill masks, including the selected inset square and hover shape.
Keep outer sizes, colors and click behavior. The checked square uses
a 4-unit inset (6 x 6 at the standard 14-unit size), preferred by the
owner to the larger indicator. Radio buttons remain circular. Target Macro uses mirrored 20-unit top controls at
8 units from the respective horizontal edge and 5 from the top, with
matching 14-unit visible artwork centered in each hitbox.

### Raid frame preview

Use /kami raid test [1-40] to show a visual-only raid preview at the
existing raid anchor, in columns of five. Repeating the same size,
using the command without a size while active, or passing off hides
it. Default to 40. Reuse raid frame geometry, group positioning,
aura slots, center status icons and heal-prediction widgets. Mock all
nine Classic classes, roles, leader/assistant/master looter, raid
markers, ready checks, death, resurrection, offline, summon states,
range, buffs/debuffs and incoming heals/absorbs. The owner confirmed
the 40-member preview and approved the role/leadership placement.

Player, target and party portraits show a 14-unit PvP indicator
only while flagged, using faction/FFA artwork. Center it vertically
on the left edge for player and party, and on the right edge for
target, with a three-unit overhang beyond the portrait edge.
Keep combo points unobstructed.
Do not add PvP icons to compact frames without portraits.

Use the same 75 by 25 frame geometry in live and preview: 14-unit
health and 8-unit resource bars, name font 7 and deficit font 6.
Use 8-unit square group indicators at full opacity, entirely inside
the resource bar. Central status icons use 18-unit squares and
0.50 alpha, including markers, death, resurrection, summon, offline
and ready checks. Keep other unit frame indicator settings unchanged.
Use the full health-bar width minus two units for the full display
name; truncate readable names on UTF-8 boundaries without ellipses.
Retain the deficit label over the resource bar and no cast bar.
Hide missing HP for full-health, dead or released players; restore
when injured and alive. For restricted HP use native zero-truncating
string formatting, retaining the native numeric formatter as fallback
(which may display -0).
Tint the entire empty raid health area with the same class color as
the filled bar, darkened (0.04 + 0.60 times the filled RGB,
retaining existing background opacity). This also preserves class
identity at zero health. Share this coloring with preview frames.
Role sits bottom-left, leader/assistant bottom-right, loot master
immediately to its left; use these anchors in live and preview.
Aura icons remain 6 units, up to three per corner, growing inward.
Native live containers use HELPFUL|RAID and HARMFUL|RAID and reuse
the shared compact aura button initializer without hover/click
interception, duration or stack labels. Use 0.5-unit aura borders and
matching icon insets for the 6-unit raid icons; normal aura icons keep
their existing borders. Preview icons are fabricated and use the same
geometry, not real native aura data.
For personally removable debuffs, a separate one-aura native group
with HARMFUL|RAID renders a full-content dispel-color overlay at
38% opacity, above the bars and below the small aura icons and
status indicators. Use the existing opaque native dispel palette;
apply 38% alpha to an ordinary parent frame, also in the preview.
The owner observed a fully opaque green live target overlay when
alpha was supplied through the native color map. Keep opacity
independent of native coloring, and retain readable bars, names,
portrait and values. The first aura in native expiration sort
order supplies the color;
never stack multiple colored overlays. Clear automatically when
no matching aura remains. Preview all four dispel colors irrespective
of the logged-in class; actual units use the native personal filter.
The owner approved the preview tint and range fade. Reuse the same
38% full-content overlay on player, party members and friendly target
and focus chains (including party targets and pet target). Hostile or
unknown reaction never tints; retain ordinary aura icons and secure
clicks. Pet frames themselves retain their previous appearance.
Move the common raid and preview anchor 50 UI units upward without
changing the individual frame geometry or horizontal position.

Range fading uses 45% alpha for a valid out-of-range check and full
opacity otherwise. Apply to raid, party, target, focus, pet and
secondary frames (including party pets/targets). Use native alpha
selection for secret UnitInRange results, including the validity
flag; do not treat unsupported/non-group range checks as definite
out of range. This is the client's general range check, not the
range of a selected healing or offensive spell.

### Auction item prices

Use one shared RGB interpolation for % of Usual in Browse, History,
Sell (including the pinned reference) and item tooltips. Equally spaced
stops: 25% blue (#2992FF), 62.5% difficulty green, 100% difficulty
yellow, 137.5% difficulty orange, 175% difficulty red. Clamp outside
this range and use muted text for unknown references. Color the rounded
displayed percentage only; do not change price calculations.

Show one AH price per item in a tooltip, e.g. 33s39c (155% of 21s50c).
Recipe tooltips display separate output and recipe prices in their native
item sections; deduplicate each item independently.
Hold Shift over a concrete live or cached Bags/Bank stack to show
AH Price (10x): 3g33s90c (155% of 2g15s), using its actual count.
Update only the existing AH price font string on Shift transitions;
never rebuild native or other addon lines. Both money values scale;
the percentage and disenchant value remain per-unit comparisons.
Use unit price for unknown counts, single items and AH result buckets.
Directly beneath, show gold Disenchant Value and indented material
quantity ranges with rarity-colored material names and right-aligned
probabilities for estimated eligible
items, regardless of Enchanting skill. Show the disenchant block even
without an AH price. Use gross expected material value (missing price
counts as zero) and provisional Aux Classic rules.
Prefer placement immediately after the native Sell Price using its
line post-call; append normally if unavailable. Do not rebuild item
tooltip lines or move native money frames. Auctions rows no longer
append redundant price/age lines; keep details in the Auctions view.
Use gold label, shared currency suffix colors and green/red percentage
below/above 100%; omit the comparison when Usual is unknown. Use
KamiUI Auctions for existing Professions AH prices and preserve vendor
selection and missing-price handling.
