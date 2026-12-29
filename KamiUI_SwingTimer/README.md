# KamiUI Swing Timer

The native Forever `PLAYER_SWING` event drives KamiUI's ranged and melee
swing bars above the player frame. Only visible bars participate in the
bottom-to-top stack: ranged, offhand, mainhand, then the Hunter Hawk tracker.

## Summon Hawk tracker (0.2.0)

Hunters who have learned Summon Hawk get one additional 200 × 10 unit row
while at least one hawk is active. Two independently shrinking translucent
green fills share the same row and left edge, with the overlap brighter.
The text shows the earlier and later expiry in seconds (one decimal).
The row shares the existing swing layout and moves as swing bars appear
or disappear; it has no independent positioning controls.

Enabled by default. Toggle **Summon Hawk Tracker** in Options → AddOns →
KamiUI - Swing Timer, or use `/kami swingtimer hawk on` / `off`. The setting
is stored in the shared KamiUI database.

Forever spell data: learned rank IDs
[1293241](https://www.wowhead.com/forever/spell=1293241/summon-hawk),
[1293525](https://www.wowhead.com/forever/spell=1293525/summon-hawk),
[1293526](https://www.wowhead.com/forever/spell=1293526/summon-hawk),
[1293527](https://www.wowhead.com/forever/spell=1293527/summon-hawk);
the triggered [1312637](https://www.wowhead.com/forever/spell=1312637/summon-hawk)
summon lasts 18 seconds. The client allows two simultaneous hawks.

Forever restricts addon access to combat-log summon/death events; there
is no CLEU registration. Successful player casts
(`UNIT_SPELLCAST_SUCCEEDED`) estimate two 18-second expiries, replacing the
earliest on a third cast. The existing update driver renders both.
Successful Dismiss Pet (2641) clears the estimates (November 25 hotfix).
Entering the world and player death reset estimated lifetimes; leaving
combat resets swings only, not the hawks. Learning/unlearning the talent
is checked via `C_SpellBook.IsSpellKnown`.

If `GetTotemInfo` exposes the Hawk slots, readable native snapshots on
`PLAYER_TOTEM_UPDATE` and deferred refreshes can correct the estimates
(including premature disappearance and already-active Hawks after reload).
Native support for Hawks and event order remain unverified in-game. A
secret or incomplete snapshot is ignored; an empty snapshot is not trusted
until Hawks have actually been observed via that API. Otherwise a single
Hawk's early death or manual dismissal cannot reliably be detected and
the estimated timer runs to expiry. No restricted values are decoded.

References:
- [Forever combat-log restrictions](https://github.com/thevariableK/Quantum-Seer/blob/main/notes/research/research_notes/WoW%20Forever%20addon%20API%20research/forever_secret_values.md)
- [Forever Totem API](https://wowaddons.gg/forever-api/Totem)
- [Summon Hawk hotfix history](https://warcraft.wiki.gg/wiki/Summon_Hawk)
