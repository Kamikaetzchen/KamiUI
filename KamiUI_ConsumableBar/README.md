# KamiUI - Consumable Bar

Optional addon, requiring Account. Enable it in the addon list.
The current character's active Consumables profile supplies one secure item
button per selected preparation item ID (even if it belongs to multiple
categories). Potions, Runes, Recovery and Explosives are excluded from
the bar only. Selected items above the character's level are hidden
without removing them from profiles. Retired scrolls and non-XP food
IDs are ignored without deleting saved selection IDs.
Profile definitions remain account-wide; the active profile label is saved
per player GUID. No profile or inventory data is duplicated. Select, switch, rename or
delete profiles in Account to update the bar; an empty selection hides it.

The Account Consumables pane has three character-specific filter tabs:
**Best available** (default) shows the strongest level-eligible items in
each explicit rank family, retaining ties and selected usable lower ranks;
**All usable** shows all level-eligible ranks; **All consumables** also
shows items above the character's level. Distinct buff families and
mixed effects are not collapsed into a single stat. No automatic profile
changes or upgrades are performed. Level eligibility does not guarantee
phase availability, class, profession or weapon compatibility.

Food rows are grouped by their stat and sorted by strength. Ordinary
food is limited to items whose use spell grants 5% extra experience
from kills; the compact item caption includes the bonus. Alcohol
(Rumsey Rum) and Dragonbreath Chili are exempt as independent buffs.
The 52 distinct nutritious use-spell descriptions were checked against
Forever data; the XP metadata is kept separate from aura IDs/amounts.
The two movement-speed foods retain separate aura IDs because their
speed benefits apply in Westfall and Hyjal respectively.

Weapon enhancements first, Well Fed food second, then other preparation
items. Within each group, sort by ascending cached AH unit price from the
optional Auctions module, unknown prices last, ties alphabetical then by
ID. No empty reserved slots; multiple selected weapon enhancements remain
visible. Refresh on profile edits, login,
level-up, relevant item info and AH close; never trigger a market query. Current
character bag quantities exclude the bank. Missing items remain visible
but dimmed. Native item cooldowns and item tooltips are displayed.
Unmodified left-click uses the item; modified clicks do not consume it
and use native chat-link/dressing-room handling where applicable.
After an unmodified weapon enhancement click, active item targeting opens
the native CharacterFrame through ShowUIPanel outside combat. Native slots
and confirmations handle the enchant itself. The targeting checks do not
verify equipment compatibility; the panel can open without a valid target.

The existing chamfered metallic frame is tinted green (#33CC55) when the
corresponding buff is active and red (#FF3333) otherwise. This is always
shown, including outside groups/raids and in combat, independently of
stock or cooldown. No icon, layout or protected button attribute changes
are needed for status updates. Only confirmed effects turn green.

The shared catalogue and `BuffStatus.lua` map every preparation item to
its Forever aura or temporary enchant ID. Static food uses its actual
persistent aura; dynamic Well Fed uses the triggered aura ID and exact
actual stat amount (AuraData points, or the matching live English aura
tooltip line when points are unavailable); the eating/drinking spell is
not the buff. Equivalent foods, both Firewaters, and Elixir of Sages /
Elixir of the Whale share status, without treating merely overlapping
stats or different strengths as interchangeable. Natural flasks use their
own distinct aura IDs, regardless of zone. Weapon enhancements require
the corresponding temporary enchant ID and positive remaining time on
at least one equipped weapon. Permanent enchants and Shaman imbues do
not count; sharp and blunt +8 damage enchants retain distinct IDs.
Leveling mappings are based on the owner's 2026-12-30 Forever SQL exports.
Mapping references: [Forever item/spell data](https://www.wowhead.com/forever),
[weapon enchant API](https://warcraft.wiki.gg/wiki/API:C_Item.GetWeaponEnchantInfo),
[native temporary enchant API](https://warcraft.wiki.gg/wiki/API:C_PaperDollInfo.GetTemporaryEnchantmentInfo).

Player UNIT_AURA updates refresh only aura-backed buttons; equipment
and player inventory events refresh weapon buttons. A one-second weapon
status ticker catches application/expiry without event delivery, only
while a weapon enhancement is displayed. Profile refresh and entering
the world read existing buffs and enchants; unknown/unreadable data
remains red rather than falsely reporting an active buff. The ticker
stops when no weapon buttons remain. No permanent frame OnUpdate.

30 x 30 maximum button size, 1-unit spacing and shared chamfered
metallic slot art; up to 12 full-size buttons per 400-unit row. The first
button is 2 units above the expanded Damage Meter's left edge.
Larger selections scale the entire row proportionally to fit that width
without wrapping or dropping entries. The bar does not move when the meter is collapsed. No independent
movement or visibility settings. All protected layout and action updates
are deferred until out of combat; bag counts and cooldowns remain live.

Manual /use and ShowUIPanel tests confirmed native targeting and application
in Forever. Automatic native CharacterFrame opening with a Whetstone was confirmed in-game by the owner. Other enhancements and broader taint validation remain pending. The 0.2.0
buff status is covered by mocked regression tests; the owner confirmed
red/green frames in Forever. Confirm exact aura points/tooltip values and
remaining enchant cases in game.
