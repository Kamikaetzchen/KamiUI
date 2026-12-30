# KamiUI Modules

KamiUI is split into a shared core and independent feature addons.
All feature addons require the KamiUI core. Consult their TOC files for
additional dependencies, optional integrations and current versions.

| Addon | Scope |
| --- | --- |
| KamiUI | Shared utilities, character identity, UI components, media, events, scheduling and consumable catalogue |
| KamiUI_Account | Account-wide character overview, XP, item level, gold, professions, Bags/Bank shortcuts, item finder and Aux AH valuation; daily account gold OHLC history and persistent role-based Consumables planner with character-level rank filters and stat-grouped XP food |
| KamiUI_ActionBars | Action bars, pet/stance bars, micro menu and bag bar |
| KamiUI_Auras | Player buffs/debuffs and individual temporary weapon enchant bars |
| [KamiUI_Auctions](KamiUI_Auctions/README.md) | AH Browse, item detail and commodity price tiers, player-initiated buyouts, local autocomplete, full-scan observations and price History; integrated single-commodity sniper with Strict toggle and optional purchase debug; manual Sell posting, sellable inventory list and pricing warnings; active/sold owned auctions with delivery countdown, account-wide Wishlist with price/expiry reminders; cancellation planned |
| KamiUI_Bags | Unified inventory and bank, Bagnon-style; 12-column inventory and 16-column bank with 32-unit slots, Consumables above the main grid, separate reagent/keyring rows, fixed Gear and Equipment Sets, compact collapsible categories including Tools |
| KamiUI_Characters | Character equipment, live pet details, account-wide snapshots and Auto Equip |
| KamiUI_Chat | Chat frames, tabs and chat styling |
| [KamiUI_ConsumableBar](KamiUI_ConsumableBar/README.md) | Secure character-selected profile consumables with live red/green buff frames, weapon/food priority and cached AH price sorting, fixed above the Damage Meter |
| KamiUI_Cooldowns | Blizzard cooldown viewer integration and Warrior Battle Shout reminder |
| KamiUI_DamageMeter | Blizzard damage meter styling and layout |
| KamiUI_InfoPanel | Location, XP, bags, durability, gold and session gold rates, profession cooldowns, performance and clock |
| KamiUI_ItemRating | Editable Druid, Shaman, Warrior and Hunter equipment scores and comparisons; per-character tooltip visibility |
| KamiUI_Loot | Loot window styling and item slots |
| KamiUI_Minimap | Minimap styling, layout and overlays |
| KamiUI_Nameplates | Friendly and hostile nameplates with per-character visibility |
| KamiUI_ObjectiveTracker | Objective tracker styling and controls, tracked recipe shortcuts to Professions |
| KamiUI_Professions | Live crafting, cached recipes and character profession cooldown snapshots |
| KamiUI_Quests | Native quest list, detail and NPC quest panels |
| KamiUI_RadialMenu | Q/E consumable wheels with per-character favorites |
| KamiUI_RareAlert | Database-free rare NPC detection, sound and screen alert |
| KamiUI_SpellMetrics | Spell tooltip and action-bar damage/resource estimates |
| [KamiUI_SwingTimer](KamiUI_SwingTimer/README.md) | Native Forever swing timers and Hunter Summon Hawk duration tracker |
| KamiUI_ThreatMeter | Threat display and threat meter |
| KamiUI_Timers | Native aura and totem timer bars |
| KamiUI_Tooltips | Unit, item, spell and hyperlink tooltips |
| KamiUI_UnitFrames | Player, target, pet, focus, secondary, party and raid frames; /kami raid test visual preview |
| KamiUI_WorldMap | World map styling and customization |
| KamiUI_XPBar | Custom experience bar and max-level visibility |

Account requires Characters and Bags and optionally integrates Professions
and InfoPanel. Bags and Tooltips may optionally use Characters for
account-wide item and character information. ItemRating also optionally
uses Characters. Cooldowns optionally depends on Blizzard_CooldownViewer;
its Battle Shout reminder requires manual CDM enablement and tracking.
