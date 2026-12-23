<p align="center"><img src="media/logo-256.png" alt="Forever Gear Scale logo" width="160"></p>

# Forever Gear Scale

A **WoW Forever** addon that answers "is this piece better for me?" right in the item tooltip.
It is built for **Paladins only**, Holy, Shockadin and Retribution. It reads your **character sheet**, assumes three level-60 builds (Forever's talent API can't be read reliably, so it goes by build): **12/8/31 Seal of Command** for Ret, **35/16/0** for Holy and **21/0/30** for the Shockadin, runs a small model of each on your stats, and tells you how much the item you hover would gain or lose against what you wear. Every row is for a **120 sec fight** with your mana counted. In order:

- **Heal Holy, raid buffs**: healing per second of a Holy paladin raid healing with WoWSims Forever's Holy rotation (Oath of Light, Light's Vigil, Holy Shock, Divine Favor, Holy Light, Flash of Light). See [The Holy model](#the-holy-model).
- **DPS Holy, raid buffs**: the same Holy paladin dealing damage to a **level 63 boss**: melee with Seal of Righteousness, Judgement, Holy Shock, Consecration, Holy Strike, Hammer of Wrath.
- **DPS Shockadin, raid buffs**: WoWSims Forever's *Holy Shock* preset (21/0/30): Seal of Command, Vengeance and Champion of the Light, plus Holy Shock on cooldown, against a **level 63 boss**. See [The Shockadin row](#the-shockadin-row).
- **DPS Ret, own buffs**: only what a Ret paladin gives itself (Blessing of Might, Judgement of the Crusader), against a **mob of your own level**. This is the levelling row.
- **DPS Ret, raid buffs**: the classic raid buffs (Kings, Might, Wisdom, Battle Shout, Strength of Earth, Grace of Air, Windfury, Mark of the Wild, Arcane Intellect, Leader of the Pack, Mana Spring) and debuffs (Judgement of Wisdom, Sunder Armor, Faerie Fire), against a **level 63 boss**. This is the max-level row.

The Holy and Shockadin rows use the raid buffs and debuffs above. Last comes a second dimension, **Effective health** (EH): how much raw melee damage a mob of your level has to swing at you, on average, to kill you. Stamina, armor, Agility, defense, dodge, parry and flat health are each worth their EH.

Buffs you have on you when the tooltip is computed are taken off your sheet first, so both rows are the same whatever you are buffed with.

The weights are **live**: they are worked out from your current stats, so they change as you gear. Hit is worth nothing once you are at the cap, crit is worth less once Vengeance never drops, Intellect is worth more with Champion of the Light, and for Holy, Intellect and mp5 are worth more the sooner you run out of mana. Swaps are scored on the full model, not with linear weights, so a piece that takes you over the hit cap only gets credit for the hit that still counts.

It is the in-game version of the *Gear Scale* web page (Ret Paladin), with the same stat ids, scale and verdict rules. On other classes the addon does nothing.

```
Band of Piety
...
Gear Scale · Paladin                       120 sec fight
  Heal Holy raid buffs  vs Ring 2          +5.1%
  DPS Holy raid buffs                      +1.0%
  DPS Shockadin raid buffs                 +0.4%
  DPS Ret own buffs                        +1.7%
  DPS Ret raid buffs                       +0.3%
  Effective health 0 > 300      +300 EH (+3.0%)
```

Rings and trinkets: each row compares against the slot where the item does best for that row; the slot is named on the first row, and on any other row that picks a different one.

## Install

1. Download this repo (**Code → Download ZIP**, or `git clone`) and put it in the **Interface/AddOns** folder of your **WoW Forever** install. That is the Forever game folder, not the Classic Era or retail one. The folder must be named exactly `ForeverGearScale`: a ZIP download unpacks as `ForeverGearScale-main`, so rename it.
2. Restart the game, or `/reload`. Make sure **Forever Gear Scale** is ticked in the AddOns list on the character screen.
3. Hover any piece of gear.

## Usage

| Command | What it does |
|---|---|
| `/fgs status` | What was read from your character (AP, crit, hit, weapon, spell damage, healing power, mana, regen, health, armor), the buffs taken off, the build used, the DPS of both Ret rows with their split and mana (share of the fight each spell is cast), average Vengeance stacks, the Holy healing per second with its split and the time spent at each mana level, the Holy DPS with its split, and anything it had to guess |
| `/fgs weights` | Ret DPS points per 1 point of each stat (1 AP = 5), live from your stats, own buffs / raid buffs; `*` marks the ones you pinned. Then the Holy healing points (1 healing power = 1), Holy DPS points (1 spell damage = 1) and Shockadin DPS points (1 AP = 5). Then the EH each defensive stat adds |
| `/fgs weight <stat> <points>` | Pins one stat's Ret DPS weight by hand (e.g. `/fgs weight crit 120`). It stops following the model. The Holy rows always follow theirs |
| `/fgs unpin <stat>` | That stat follows the model again |
| `/fgs set target 33` | Mob level (default: your own level). EH uses that level; the DPS model keeps the level gap (a level 30 vs 33 is played as a 60 vs 63) |
| `/fgs set judge 9` | Seconds between Judgements of Command (default: on cooldown, 8 sec with Improved Judgement 2/2; `auto` goes back to it) |
| `/fgs set execute 0.2` | Share of the fight spent under 20% health, where Hammer of Wrath is used (default 0.2) |
| `/fgs build` | The talent builds used (Ret 12/8/31, Holy 35/16/0, Shockadin 21/0/30), each talent's rank and what it does in the model |
| `/fgs set <talent> <rank\|auto>` | Changes one rank of the build: `divinestrength`, `divineintellect`, `improvedseals`, `precision`, `vengeance`, `champion`, `arbiter`, `unsealed` (`auto` = back to the build) |
| `/fgs set uwstacks 2\|3` | Unsealed Wrath: how many Seal of Command stacks you bank before the Seal of Righteousness swing (default 3). `/fgs status` shows the DPS at 2 and at 3 |
| `/fgs set holystrike 0\|1` | Takes Holy Strike out of the rotation, or puts it back (default: in) |
| `/fgs set oath 0.5` | Holy: share of your Holy Light and Flash of Light cast on your Oath of Light target (default 0.1: one raid member in ten; 1 for a tank healer) |
| `/fgs holy on` / `/fgs holy off` | Shows or hides the two Holy rows (default: on) |
| `/fgs shock on` / `/fgs shock off` | Shows or hides the Shockadin row (default: on) |
| `/fgs spells` | The Hammer of Wrath, Holy Strike, Seal of Command, Seal of Righteousness, Consecration and Judgement numbers read from your spellbook (damage, weapon %, cooldown, mana cost), with the tooltip text: paste it in a bug report if a number looks wrong |
| `/fgs reset` | Unpins everything; fight settings and talents back to the build |
| `/fgs export` / `/fgs import <string>` | Copy weights as text: `str=10;agi=8.4;crit=166;…`. Imported stats are pinned. Old 3-axis strings (`str=10/0.3/0;…\|prio=…`) still import; only the DPS number is kept |
| `/fgs eh on` / `/fgs eh off` | Shows or hides the Effective health line (default: on) |
| `/fgs on` / `/fgs off` | Shows or hides the tooltip lines |

Hold **Shift** while hovering to see the 4 stats that move the score most, and how many special effects (on-use, procs) were not scored.

---

## 1. Plan

| # | Step | Status |
|---|---|---|
| 1 | Check the Forever addon API: Interface **16001**, modern `C_*` API with Midnight-era restrictions | ✅ |
| 2 | Stat vocabulary and **Ret weight table** matching the web page (other classes removed in 0.2) | ✅ |
| 3 | **Tooltip parser** (EN + FR) from item tooltip text to stat values | ✅ |
| 4 | **Scoring engine**: DPS score, delta, verdict. Defense and Sustain axes removed in 0.2 | ✅ |
| 5 | ~~Class/spec detection~~ removed in 0.2: Paladin only. Replaced by **reading the character sheet** and a fixed **talent build** (12/8/31, `Data/Build.lua`) | ✅ |
| 6 | **Tooltip hook**: find the equipped item(s) in the slot, compare, write the result | ✅ |
| 7 | Slash commands: pin weights, fight and talent settings, import/export | ✅ |
| 8 | Offline tests with a stubbed game API + CI | ✅ |
| 9 | **In-game check on Forever**: verify API names and tooltip text on the live client (talents: the API gave nothing on Forever, so 0.2 goes by build) | ⏳ needs a game client |
| 10 | **Live DPS weights** from a Ret model (Seal of Command, Holy Strike, Judgement, Hammer of Wrath, Vengeance, Champion of the Light) | ✅ |
| 10c | **Holy rows**: healing per second (WoWSims Forever's Holy rotation, 35/16/0) and Holy DPS, with live weights | ✅ |
| 10d | **Shockadin row** (WoWSims Forever's Holy Shock preset, 21/0/30) on the Ret model, with live weights | ✅ |
| 10b | Check the model's spell numbers (Judgement of Command, Holy Strike, Hammer of Wrath) against Forever logs; they are read from spell tooltips since 0.2 | 🔜 |
| 11 | Settings panel (sliders) instead of slash commands only | 🔜 |
| 12 | French UI strings (the parser already reads French tooltips) | 🔜 |
| 13 | Own repository | ✅ |
| 14 | CurseForge packaging and upload (release ZIPs) | ✅ |

## 2. Architecture

It follows the hand-drawn sequence: **codebase ↔ Blizzard API**.

```mermaid
sequenceDiagram
    participant API as Blizzard API (WoW Forever client)
    participant Hook as Tooltip.lua (event)
    participant Stats as ItemStats.lua + Parser.lua
    participant Prof as Profile.lua + Character.lua + Model.lua
    participant Score as Scoring.lua

    API->>Hook: tooltip shows an item (TooltipDataProcessor post-call)
    Hook->>API: item link, equip slot, GetInventoryItemLink (what you wear)
    Hook->>Stats: input: stats from both gears
    Stats->>API: C_TooltipInfo.GetHyperlink(link) → tooltip lines
    Stats-->>Hook: { str = 18, hit = 1, ... } for each side
    Hook->>Prof: pull: character + weights
    Prof->>API: UnitAttackPower, GetCritChance, GetHitModifier, GetSpellBonusDamage, spell tooltips...
    Prof-->>Hook: live DPS weights, model DPS change for the swap, your pins
    Hook->>Score: compare(equipped, candidate, weights, model DPS change)
    Score-->>Hook: DPS score both sides, delta, verdict, top swings
    Hook->>API: pull UI to put the response (tooltip:AddDoubleLine)
```

### Files (loaded in this order)

| File | Role | Uses the game API? |
|---|---|---|
| `ForeverGearScale.toc`, `ForeverGearScale_Camelot.toc` | Manifest, `## Interface: 16001`. Same file twice, so the client finds it with either suffix rule | — |
| `Compat.lua` | Wraps the Blizzard calls, with fallbacks to older globals: `C_Item.GetItemInfoInstant`, `C_TooltipInfo.GetHyperlink` (or a hidden scan tooltip), `TooltipUtil.GetDisplayedItem`, `issecretvalue` | yes, only here |
| `Data/Stats.lua` | Stat ids and names, the same as the web page | no |
| `Data/Buffs.lua` | **The two DPS rows**: the buffs (spell ids, amounts) of the own-buffs and raid-buffs scenarios, and the boss and mob armor | no |
| `Data/Procs.lua` | **Weapon procs** the model counts (item and enchant ids, stats, duration, procs per minute) | no |
| `Data/Sets.lua` | **Item sets**: how many pieces each bonus needs, by set id (from Wowhead's WoW Forever sets) | no |
| `Data/Build.lua` | **The talent builds**: Ret 12/8/31, Holy 35/16/0 and Shockadin 21/0/30, with ranks, what each one does, max ranks. The models always play a level 60 | no |
| `Data/Presets.lua` | **Fallback Ret DPS weights** (`NS.RET`), the web page's numbers, used only for stats the model doesn't cover | no |
| `Parser.lua` | Tooltip text to stats, English and French, including Forever's "healing done by up to 35 and damage done by up to 12" lines (two stats). Spell damage of one school counts only when it is Holy. Set bonuses are read apart from the item's own stats. Skips flavor text, *Use:* and *Chance on hit:* (counted as "not scored") | no |
| `ItemStats.lua` | Link to stats, with a cache. Removes enchants and gems so the equipped piece isn't favoured by its enchant | through Compat |
| `Model.lua` | **Ret damage model**: attack tables, Seal of Command, Holy Strike, Judgement, Hammer of Wrath, Vengeance stacks. Gives live weights and the exact DPS change of a swap | no |
| `HolyModel.lua` | **Holy model**: healing per second (WoWSims Forever's Holy rotation, mana by stretches) and Holy DPS (Seal of Righteousness rotation), their live weights and exact swap changes | no |
| `Character.lua` | Reads the character sheet and spell tooltips into a model state, with the build's talents. Secret or missing values fall back to the last good reading, then defaults | yes |
| `Scoring.lua` | DPS score, delta, verdict (*Upgrade / Downgrade / Sidegrade*), biggest swings | no |
| `Profile.lua` | Paladin check, then model weights + the Ret table + your pinned stats | yes |
| `Tooltip.lua` | Event hook + rendering. Handles rings and trinkets (best of 2 slots), two-handers (vs main + off hand), empty slots, your own equipped item | yes |
| `Commands.lua` | `/fgs` and import/export | yes |
| `Core.lua` | SavedVariables (`ForeverGearScaleDB`, migrated from 0.1), event wiring (gear, stats, talent changes, Shift key) | yes |

Logic files (`Parser`, `Model`, `HolyModel`, `Scoring`, `Data/*`) never touch the game API, so they are tested offline. Every Blizzard call goes through `Compat.lua` or is guarded with `pcall`. If Forever renames something, it fails quietly instead of throwing Lua errors.

### Scoring rules

- **DPS score** of an item = Σ (stat value × weight), with the live weights.
- **Delta** comes from the model: DPS with the new piece (your sheet − the equipped piece + the candidate) minus DPS now. The tooltip shows it as points (1 AP = 5 pts) and as real DPS with the % of your current DPS. Pinned stats use their weight instead.
- **Verdict**: *Upgrade* or *Downgrade* when the delta is more than 1% of the score (and at least 3 points), otherwise *Sidegrade*. The tooltip does not show the verdict: it shows only the DPS change in % of your current DPS, in green or red.
- **Effective health** line: the item's EH score (Σ stat × EH weight) on both sides, and the exact EH change of the swap with the % of your current EH. It does not change the verdict, which stays DPS. It is hidden when neither item has a defensive stat.
- **Set bonuses**: a swap that breaks or completes a set bonus counts that bonus in every row, and the tooltip names it ("Set bonus lost Lightforge Armor (3)"). Hovering what you wear includes the bonuses you would lose without it. Only plain, permanent stats are scored; procs, bonuses against one creature type and changes to a spell are listed as "not scored". The game doesn't say how many pieces an active bonus needs, so that comes from `Data/Sets.lua`, or from the numbered lines the addon has seen; a set found in neither shows "may change".
- Rings and trinkets are compared with both equipped pieces, and the slot with the best delta is shown ("vs Ring 2"). Hovering what you wear shows what it is worth over an empty slot.

### Scale (weights)

Same anchor as the web page: **1 Attack Power = 5 pts**.

### The Ret model

Each DPS weight is 5 × (DPS gained by 1 point of the stat) ÷ (DPS gained by 1 AP), measured at your current stats. The model covers:

- **Melee attack table** against the mob level (default your level): miss (5% cap vs your level, 8% vs +3, Forever's hit cap), dodge (6.5% vs +3, lowered by **expertise**: "Reduces chance to be Dodged or Parried by x%", as on the Soulforge set; parry is ignored since you attack from behind), glancing blows, crit suppression, weapon skill. Expertise worn is added up from your items, since the sheet has no field for it.
- **White swings** with your weapon DPS and speed, plus Attack Power.
- **Seal of Command**: 7 procs per minute, 70% weapon damage + 20% of spell damage. Slower weapons hit harder per proc, so weapon speed counts on weapon swaps.
- **Unsealed Wrath** (Ret capstone), played as a seal twist: you bank `uwstacks` Seal of Command stacks (one per landed hit), switch to Seal of Righteousness for one landed swing, then back. That swing releases every banked copy, each with Seal of Command's normal proc chance, and adds Righteousness's Holy damage twice (its own and its stored copy, no crit). So you get more Seal of Command procs per minute, which makes weapon DPS, Attack Power and hit a bit more valuable. The mana of each twist is counted (below); the two extra global cooldowns are not.
- **Consecration** on cooldown (8 sec) while you have 10% mana or more, after everything else: 8 ticks of 39 Holy + 4.2% of spell damage (or what your tooltip says), on the **spell** table: spell hit and spell crit (x1.5) count for it.
- **Mana over a 120 sec fight**: what each spell costs (from its tooltip when it can be read; Benediction, Holy Conduit and Sanctified Judgement taken off), your mana pool and your in-combat regen. When you run low, the rotation drops Consecration first (under 10% mana), then the seal twist, then Holy Strike; Judgement goes last since Sanctified Judgement gives most of it back. This is where **Intellect** and **mp5** get their value: a lot when you run dry (own buffs), little with raid regen.
- **Raid row only**: Windfury Totem (20% chance on landed swings, Holy Strike and Judgement for an extra hit with +246 AP, which can proc Seal of Command), Judgement of Wisdom (50% chance per hit for 59 mana) and boss armor after Sunder Armor and Faerie Fire (976). Both rows have Judgement of the Crusader (+161 Holy damage taken, scaled by each spell's coefficient). Own buffs: the armor of a mob of your level.
- **Holy Strike** on cooldown (10 sec): a melee strike (melee hit and crit) for 50% of (normalized weapon damage + 97 to 121 + 42.9% of spell damage) as Holy, +20% with **Sacred Arbiter**. The percent scales the flat part and the spell damage share too, as in Forever's game files.
- **Judgement of Command** on cooldown (10 sec, 8 with **Improved Judgement** 2/2): 194 to 211 Holy + 42.9% of spell damage, on the **melee** table (melee hit and crit, never dodged or parried). The normal damage, not the "if stunned" one, since you rarely fight stunned targets.
- **Hammer of Wrath** on cooldown (6 sec) in the execute phase: 489 to 538 Holy + 42.9% of spell damage, ranged table (your hit and crit), counted as instant (Champion of the Light 5/5). Only from **level 44**, when Forever teaches it, and only if it is in your spellbook.
- **Spell numbers are read from your own spell tooltips**: Hammer of Wrath's damage and cooldown, Holy Strike's weapon %, bonus damage and cooldown, the Judgement of Command damage from Seal of Command, and Seal of Righteousness's per-hit damage (English and French clients). This follows your rank and any Forever change. If none of the spells can be found (another client language, or no spell API), the built-in numbers below are used.
- **Vengeance**: +1% damage per rank per stack, 5 stacks, 30 sec. Every non-periodic hit above can crit and refresh it. The average stack count is solved exactly from your crit chance and hit rate, so crit is worth a lot at low crit and little once the buff never drops.
- **Champion of the Light**: 12% of Intellect per rank as spell damage, so Intellect picks up spell damage's value.
- **Weapon procs** ("Chance on hit"), at their average uptime over the fight: Destiny (+200 Strength, 12 sec), Arcanite Champion (+120 Strength), Ragehammer, Lord General's Sword and Argent Avenger (Attack Power), and Hexcalibur (spell damage). Each has a fixed number of procs per minute (chance per hit = PPM × weapon speed ÷ 60). Every melee hit can trigger it: white swings, Holy Strike, Judgement, Seal of Command and Righteousness hits, Windfury. The numbers come from WoWSims Forever's item database (`Data/Procs.lua`), and the uptimes match its own: Destiny 40% with own buffs, 47% with raid buffs (simulator: 40%, 48%). A weapon's proc comes and goes with the weapon when you compare. **Enchants are not counted**, neither their stats in a comparison nor their procs (Crusader). `/fgs status` shows each proc's uptime.
- Strength = 2 AP, 19.76 Agility = 1% crit, 59.9 Intellect = 1% spell crit, 1 Intellect = 15 mana. Blessing of Kings multiplies every primary stat by 1.1 on top of Divine Strength and Divine Intellect.
- **The build** (`/fgs build`): **Divine Strength** (+2% Strength per rank) and **Divine Intellect** (+2% Intellect per rank) make the Strength and Intellect on an item worth 10% more at 5/5. **Improved Seals** (+3% per rank) raises Seal of Command, Seal of Righteousness and Judgement damage. **Precision** (+1% hit per rank) is already in your sheet's hit, so it only moves you closer to the cap. **Conviction** (+2% crit per rank) is in your sheet's crit as well. **Improved Judgement** (−1 sec Judgement cooldown per rank) sets how often you judge. **Two-Handed Weapon Specialization** (+2% Physical and Holy damage per rank) raises everything the model counts. **Benediction**, **Holy Conduit** and **Sanctified Judgement** cut mana costs, so you run dry later. Ranks follow WoWSims Forever's Unsealed Wrath preset (`050050002-503-05233011201301351`). Your sheet already includes the % talents on what you wear; the model applies them to what an item adds.
- Always computed as a **level 60** against a mob of the same level (or the gap you set with `/fgs set target`), whatever your character's level. A same-level fight has the same attack table at any level, so the weights still fit a levelling character.

Built-in spell values (`Model.CONST`, used only when the tooltips can't be read) are vanilla level-60 or pre-launch guide numbers. If a client's tooltip numbers already include your spell damage, spell damage would be counted twice: compare `/fgs spells` with a tooltip seen without gear. Talent values come from the guides (they disagree on some rank counts): change them with `/fgs set` if your tooltips differ. Forever reworked talents and some spells, so check `/fgs status` against your logs and adjust there. Not modelled: on-use effects, procs other than the weapon ones below, set bonuses, consumables, Consecration on more than one enemy.

Checked against WoWSims Forever (its BiS gear and APL, 120 sec fight): own buffs, our model 382 DPS vs the simulator's 364; raid buffs, 713 vs 761. White, Holy Strike, Hammer of Wrath and Consecration are within 10%; Seal of Command and Judgement within about 25%; Seal of Righteousness comes out low (17 vs 29 and 26 vs 39), so weights lean slightly away from it.

### The Holy model

The two Holy rows play a level 60 with WoWSims Forever's Holy preset talents, **35/16/0** (`55320015022101251-503020005001`), on your character sheet with the raid buffs on (Kings, Wisdom, Mark of the Wild, Arcane Intellect, Mana Spring and the rest of the list above). Spell numbers are Forever's (game files, as WoWSims Forever reads them).

**Talents that change a number** (`/fgs build` lists them all): Healing Light 3/3 (+12% Holy Light, Flash of Light, Holy Shock), Illumination 5/5 (a heal crit gives back 70% of the spell's base cost), Holy Power 5/5 (heal crits x1.75), Reverence 2/2 (30% of Spirit regen goes on while casting), Divine Favor (one sure crit every 2 min), Infusion of Light 2/2 (a Holy Shock crit makes Holy Light 1 sec faster for 15 sec), Oath of Light (on the tank: Holy Light +600, Flash of Light +350, Holy Shock +600), Boundless Light 2/2 (Holy Shock +30% crit off the Oath target), Light's Vigil, Divine Precision 2/2 (+8% Holy spell hit), Divine Intellect 5/5 and Divine Strength 5/5. Spiritual Focus, Precision, Toughness, Sacred Duty and Anticipation are in the build but change nothing here.

**Healing** (WoWSims Forever's Holy preset rotation, raid healing):

| Spell | Heals | Cast, cooldown | Mana |
|---|---|---|---|
| Holy Light (rank 9) | 1580 + 71.4% of healing power | 2.5 sec (1.5 with Infusion of Light) | 660 |
| Flash of Light (rank 6) | 308 + 42.9% | 1.5 sec | 140 |
| Holy Shock (rank 4) | 768 + 42.9% | instant, 10 sec | 325 |
| Light's Vigil (rank 3) | the next Holy Shock on the target heals their party (5) for 704 + 14.3% each, with no cooldown | 1.5 sec, 6 sec | 1070 |

- Oath of Light is on the tank from before the pull. While mana is **above 50%**: Light's Vigil on the tank, Holy Shock on the tank (party heal, cooldown reset), then Holy Shock on a raid member: a 13 sec cycle. **Under 50%**: Holy Shock on a raid member on cooldown, no more Vigil. Filler: **Holy Light above 80% mana, Flash of Light below**. Divine Favor + Holy Light on cooldown.
- The fight is cut in stretches (above 80%, 50 to 80%, under 50%, out of mana) where the rates hold; out of mana, it casts what your regen pays for. So **Intellect** (mana, spell crit), **mp5** and **Spirit** (30% of its regen while casting) are worth what they keep you casting.
- Crit: heals crit for x1.75, Illumination gives mana back on every heal crit, Holy Shock has +30% crit on raid members (Boundless Light), and its crits keep Infusion of Light up.
- Holy Light and Flash land on your Oath target 10% of the time by default (one of ten raid members): `/fgs set oath 1` if you heal the tank.
- Raw healing: overhealing, mana potions, runes and Blessing of Light are not counted.
- Healing power is read with `GetSpellBonusHealing`. The casting regen on the sheet is split into mp5 and Spirit regen (using the regen while not casting), so the Holy rows get Reverence's 30% even if your own talents don't have it.

**Holy DPS** (vs a level 63 boss): white swings with **Seal of Righteousness** (18.8 x weapon speed x 0.85 for a one-hander or x1.2 for a two-hander, + 10% or 12% of spell damage), **Judgement of Righteousness** every 10 sec (178 + 42.9%, recast the Seal after), **Holy Shock** (348 + 42.9%, spell hit and crit), **Consecration**, **Holy Strike** (normalized to 2.4 for a one-hander) and **Hammer of Wrath** in the execute phase, all on cooldown. Mana runs out in this order: Consecration first (under 10%), then Hammer of Wrath, Holy Shock, Holy Strike, Judgement. Exorcism and Holy Wrath are not in it: on Forever they only hit Undead and Demons. No Vengeance, Two-Handed Weapon Specialization or Seal of Command (Ret talents).

**Weights.** Each row's weights are the change of its own value per point, divided by that of its reference stat (WoWSims Forever's choice: **healing power** for healing, **spell damage** for Holy DPS). For a level 60 Holy in WoWSims Forever's default gear (blues), raid buffs, 120 sec fight (`/fgs weights` gives yours):

| Stat | Healing (1 healing power = 1) | Holy DPS (1 spell damage = 1) |
|---|---|---|
| Healing power | 1 | 0 |
| Damage and healing | 1 | 1 |
| Spell damage | 0 | 1 |
| Intellect | 3.4 | 0.89 |
| Spirit | 0.85 | 0.29 |
| mp5 | 4.1 | 1.4 |
| Spell crit 1% | 20 | 1.8 |
| Spell hit 1% | 0 | 4.4 |
| Strength | 0 | 0.91 |
| Agility | 0 | 0.51 |
| Attack Power | 0 | 0.38 |
| Melee hit 1% | 0 | 11.3 |
| Melee crit 1% | 0 | 9.2 |
| Weapon DPS | 0 | 5.3 |

With that gear the healer is out of mana for half of a 120 sec fight, which is why Intellect, mp5 and crit (Illumination) weigh so much: they turn into casts. More mana or regen brings them down.

### The Shockadin row

**The build.** WoWSims Forever's *Holy Shock* preset for Retribution, **21/0/30** (`05025210221001--0523330110130035`), the only Shockadin build simmed on the talents as they are since the hotfix of October 30 (earlier community proposals, such as 31/0/20, use talents that no longer exist). Holy 21: Divine Strength 5, Reverence 2, Improved Seals 5, Purifying Power 2, Divine Favor 1, Holy Conduit 2, Divine Precision 2, Infusion of Light 1, **Holy Shock**. Retribution 30: Benediction 5, Improved Judgement 2, Conviction 3, Sanctified Judgement 3, Vindication 3, Seal of Command 1, Pursuit of Justice 1, Sacred Arbiter 1, Two-Handed Weapon Specialization 3, **Vengeance 3**, **Champion of the Light 5**. No Unsealed Wrath, no Divine Intellect.

**The rotation** (its APL): Seal of the Crusader judged at the pull, then **Judgement** (of Command), **Consecration**, **Seal of Command** kept up, **Holy Strike**, **Divine Favor** when Holy Shock is ready, **Holy Shock**, **Hammer of Wrath** under 20%, all on cooldown (Exorcism only on Undead and Demons). It runs on the Ret model above, with Seal of Command on every swing (no twist) and Holy Shock added:

- Holy Shock: 334 to 362 Holy + 42.9% of spell damage, 10 sec cooldown, 325 mana, **spell** hit and crit (x1.5), +8% spell hit from Divine Precision. Divine Favor makes one in 2 min a sure crit. Its crits count for Vengeance, and Vengeance and Two-Handed Weapon Specialization raise it.
- Out of mana, Holy Shock goes after Judgement, Holy Strike and the Seal. Reverence keeps 30% of Spirit regen while casting.
- Weights on the Ret scale, **1 AP = 5**. Not modelled: the Manual Crowd Pummeler swap of the APL, Vindication, consumables.

**Weights**, for a level 60 in the preset's pre-BiS gear (Destiny, Soulforge set, spell damage enchants), raid buffs, 120 sec fight, next to WoWSims Forever's EP for the preset (theirs: AP = 1, x5 here; full consumables, hit 2% under the cap):

| Stat | This row | WoWSims (x5) | Ret raid row, same gear |
|---|---|---|---|
| Strength | 12.1 | 12.0 | |
| Agility | 8.7 | 9.6 | |
| Intellect | 10.7 | 8.9 | 6.0 |
| Spell damage | 9.3 | 12.4 | 8.0 |
| Melee hit 1% | 234 | 361 | 242 |
| Melee crit 1% | 155 | 210 | 160 |
| Weapon DPS | 70.8 | 70.1 | |
| Spell hit 1% | 51 | 68 | 24 |
| Spell crit 1% | 22 | | 10 |
| mp5 | 6.2 | 0.05 | |

Holy Shock is about 12% of its damage (77 of 641 DPS here): the Shockadin is a melee paladin with a 10 sec nuke. Next to the Ret row, spell damage, Intellect, spell hit and spell crit are worth more; the melee stats about the same.

### Effective health

The second dimension: the raw damage a mob has to swing at you, on average, to kill you from full health. Computed at your **real level**, against a **mob of your level** (or the level set with `/fgs set target`).

**EH = health / (1 − armor reduction) / average damage per swing**

- **Armor** (vanilla formula): reduction = armor / (armor + 400 + 85 × mob level), capped at 75%. Armor is worth a lot more at low level: 1800 armor is 38% vs a level 30 mob.
- **Average damage per swing**, from the mob's attack table (one roll), in normal hits: crit × 2 + crushing × 1.5 + normal hits × 1. Miss, dodge and parry are 0.
  - Mob miss 5% and crit 5%, each moved 0.04% per point of your defense over or under its skill (mob level × 5).
  - Your dodge and parry come from the sheet (`GetDodgeChance`, `GetParryChance`), minus 0.04% per point of skill the mob has over your level.
  - Crushing blows only from mobs 3+ levels above you: 15% at +3. They come from the level gap, not your defense.
  - So **1% dodge removes 1% of the swings from the normal hits**: about +1.1% EH at your level.
- What each stat adds: **Stamina** 15 health (Forever hotfix of December 1, 2026; was 10) · **Agility** 2 armor and 1/20 % dodge · **defense** +0.04% mob miss, dodge and parry, −0.04% mob crit · **dodge %**, **parry %**, **armor**, flat **health** as they are. Health, armor and defense are read from your sheet (`UnitHealthMax`, `UnitArmor`, `UnitDefense`, buffs included).
- EH weights are **raw EH per point**, not on the DPS scale, and live. Example, level 30 with 1500 health, 1800 armor, 4% dodge, 5% parry vs a level 30 mob: EH 2654; 1 Stamina = 26.5, 1 armor = 0.56, 1 Agility = 2.6, 1 defense = 4.8, 1% dodge or parry = 29.
- A swap is computed exactly (health × armor × hit table), not with the linear weights.
- It is an **average**: avoidance makes a long fight last longer, it does not stop three hits in a row. Parry assumes the mob is in front of you, which it is when you level.
- Not in EH: **block** (a blocked hit only loses the block value, which depends on the hit size), **resistances** (magic damage), and talents that scale Stamina or armor. The 12/8/31 build has none of them (no Toughness, no Sacred Duty).

### Forever API notes (checked November 2026)

- Forever is its own game type (client 1.60.x) with TOC **Interface 16001**. In game, `/dump select(4, GetBuildInfo())` should print `16001`. Sources disagree on the TOC suffix (`_Forever` vs. the internal `_Camelot`), so we ship a plain `.toc` plus `_Camelot.toc`.
- It runs the **modern addon API** (Midnight's), not Classic Era's. Use `C_Item.*`, `C_TooltipInfo.*` and `TooltipDataProcessor.AddTooltipPostCall` instead of the old `GetItemInfo` / `OnTooltipSetItem`. The addon still falls back to the old calls when the new ones are missing.
- Combat data can come back as *secret values*. We skip a tooltip when its item link is secret.
- To check in game: `/fgs debug` prints any error from the tooltip hook to chat.

## Development

```sh
# from this folder
lua5.1 tests/run.lua
```

`tests/run.lua` stubs the WoW API (items, equipped slots, character sheet, spellbook, tooltips), loads every file in TOC order, and checks the parser (EN/FR, weapon speed, split healing / damage lines), the Holy model (build, rotation, mana stretches, Oath of Light, healing and Holy DPS weights), the Shockadin row (build, Holy Shock, Divine Favor, weights), the model (Vengeance chain against a simulation, hit cap, crit falloff, Champion of the Light, the build's talents, Unsealed Wrath, weapon speed, Hammer of Wrath only when known), spell tooltip parsing (EN/FR), scoring, reading the character (missing API, secret values), commands, saved-variable migration and the full tooltip flow (upgrade, equipped item, Shift details, rings, two-handers, empty slots). CI (GitHub Actions) runs it on every push and pull request.

### Versions and release tags

Releases follow CurseForge's three release types, read from the git tag name (the same rule the BigWigs packager uses):

| Tag | CurseForge type |
| --- | --- |
| `v0.1.0-alpha.1` | Alpha (contains `alpha`) |
| `v0.1.0-beta.1` | Beta (contains `beta`) |
| `v0.1.0` | Release (anything else) |

The `## Version:` line in both `.toc` files matches the tag without the `v`.

**To cut a release, bump `## Version:` in both `.toc` files and merge to `main`.** No manual tag is needed: `.github/workflows/release.yml` runs on every push to `main`, and when the version has no tag yet it creates `v<version>` on that commit and releases it. Pushes that don't change the version release nothing. Pushing a `v*` tag by hand also works.

The workflow:

1. runs the syntax check and the tests;
2. checks the tag name and that both `.toc` versions match it (`.github/scripts/package.sh`, which you can also run locally);
3. builds `ForeverGearScale-<version>.zip` (a `ForeverGearScale/` folder with the `.toc` files, Lua files, `Data/`, README and LICENSE);
4. creates the tag if it came from a version bump, then a GitHub release with that zip and a changelog built from the commits since the previous tag. Alpha and beta releases are marked as pre-releases;
5. uploads the zip to CurseForge with the matching release type, but only once these are set under *Settings → Secrets and variables → Actions*:
   - secret `CF_API_KEY`: a CurseForge API token (legacy.curseforge.com → Account → API tokens);
   - variable `CF_PROJECT_ID`: the project's numeric id;
   - variable `CF_GAME_VERSION_IDS`: comma-separated CurseForge game version ids for the Forever client.

   Without `CF_PROJECT_ID`, that step is skipped and only the GitHub release is made.

This addon started in the guild website repo ([patriotesazeroth-web](https://github.com/terry-turcotte/patriotesazeroth-web)) and was split out with its history.

## Logo

`media/logo.svg` is the source of the logo, with PNG exports at 512, 256 and 64 px; use `logo-512.png` as the CurseForge project logo. It is original artwork: a balance scale in a cog, with three bars (from the 0.1 versions, which scored DPS, Defense and Sustain). The lettering is [Cinzel](https://github.com/NDISCOVER/Cinzel) (SIL Open Font License), converted to outlines. `media/make_logo.py` regenerates the SVG. The `media/` folder is not included in the release zip.

In the game's AddOns list, both `.toc` files use a game icon (`## IconTexture: Interface\Icons\INV_Misc_Gear_01`), so no Blizzard file is copied into the addon. Clients without `IconTexture` support ignore the line.

## License

[MIT](LICENSE)
