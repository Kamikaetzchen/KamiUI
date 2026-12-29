# KamiUI - Consumable Bar

Optional addon, requiring Account. Enable it in the addon list.
The active account-wide Consumables profile supplies one secure item
button per selected item ID (even if it belongs to multiple categories).
No profile or inventory data is duplicated. Select, switch, rename or
delete profiles in Account to update the bar; an empty selection hides it.

Ascending cached AH unit price from the optional Auctions module, unknown
prices last, ties alphabetical then by ID. Refresh on profile edits, login,
relevant item info and AH close; never trigger a market query. Current
character bag quantities exclude the bank. Missing items remain visible
but dimmed. Native item cooldowns and item tooltips are displayed.
Unmodified left-click uses the item; modified clicks do not consume it
and use native chat-link/dressing-room handling where applicable.

24 x 24 buttons, 1-unit spacing and shared neutral chamfered metallic
slot art; 16 per 400-unit row. The first button is 2 units above the
expanded Damage Meter's left edge. More buttons wrap upwards; two rows
fit before Player Auras, larger profiles may require a future layout
decision. The bar does not move when the meter is collapsed. No independent
movement or visibility settings. All protected layout and action updates
are deferred until out of combat; bag counts and cooldowns remain live.

In-game validation pending, including native item use and enchant targeting.
