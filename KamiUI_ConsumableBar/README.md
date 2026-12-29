# KamiUI - Consumable Bar

Optional addon, requiring Account. Enable it in the addon list.
The active account-wide Consumables profile supplies one secure item
button per selected preparation item ID (even if it belongs to multiple
categories). Potions, Runes, Recovery and Explosives are excluded from
the bar only; the Account planner and its selections are unchanged.
No profile or inventory data is duplicated. Select, switch, rename or
delete profiles in Account to update the bar; an empty selection hides it.

Weapon enhancements first, Well Fed food second, then other preparation
items. Within each group, sort by ascending cached AH unit price from the
optional Auctions module, unknown prices last, ties alphabetical then by
ID. No empty reserved slots; multiple selected weapon enhancements remain
visible. Refresh on profile edits, login,
relevant item info and AH close; never trigger a market query. Current
character bag quantities exclude the bank. Missing items remain visible
but dimmed. Native item cooldowns and item tooltips are displayed.
Unmodified left-click uses the item; modified clicks do not consume it
and use native chat-link/dressing-room handling where applicable.
After an unmodified weapon enhancement click, active item targeting opens
the native CharacterFrame through ShowUIPanel outside combat. Native slots
and confirmations handle the enchant itself. The targeting checks do not
verify equipment compatibility; the panel can open without a valid target.

30 x 30 maximum button size, 1-unit spacing and shared neutral chamfered
metallic slot art; up to 12 full-size buttons per 400-unit row. The first
button is 2 units above the expanded Damage Meter's left edge.
Larger selections scale the entire row proportionally to fit that width
without wrapping or dropping entries. The bar does not move when the meter is collapsed. No independent
movement or visibility settings. All protected layout and action updates
are deferred until out of combat; bag counts and cooldowns remain live.

Manual /use and ShowUIPanel tests confirmed native targeting and application
in Forever. Automatic native CharacterFrame opening with a Whetstone was confirmed in-game by the owner. Other enhancements and broader taint validation remain pending.
