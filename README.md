# CLC Rogue (`CLC_ROG`)

A lightweight, self-contained PvE Rogue combat HUD for **World of Warcraft 3.3.5a (Wrath of the Lich King)** by **Copper**.

**Current Version: v1.1.1**

Rebuilt in **v1.1.0** on the modular `CLC_LOCK` architecture with zero external library dependencies—and refined in **v1.1.1** with zero-GC raid pooling, immediate target aura reactivity, and multi-locale poison tracking—**CLC Rogue** combines a **3-slot predictive priority queue**, a **prominent Combo Points display**, a **12-slot per-spec tracker**, **Fan of Knives AoE Mode**, **Boss/TTD detection**, **Missing Poison alerts**, and a **Target Cast Bar with Target-of-Target alerts** into one clean, raid-ready HUD for **Combat**, **Assassination**, and **Subtlety** Rogues.

---

![CLC_ROG Panel](https://i.imgur.com/CxGKHju.png)

## Features

- **Unified Three-Zone HUD (`442×112`):**
  - **Left 3×2 Tracker Grid (Slots 1–6):** Core maintenance buffs, target debuffs, poisons, and utility.
  - **Center Priority Queue + Prominent Combo Points:** A large `72×72` **NOW** primary icon with stacked `34×34` lookahead slots (`2` and `3`), paired directly beside a matching `72×72` **Combo Points** box featuring a full-size scaled numeral, 5-segment pip bar, and gold pulse at `5 CP`.
  - **Right 3×2 Tracker Grid (Slots 7–12):** Offensive/defensive cooldowns, Engineering gloves, combat potions, trinkets, and racials.
  - **3-Tier Additive Pulse Glows:** Color-coded alerts for `READY` (gold), `URGENT` (red), and `PROC` (emerald green).
- **Automatic Dual-Spec Detection:** Automatically detects **Combat**, **Assassination**, or **Subtlety** from your active Dual Spec talent group (with a spellbook fallback) and swaps rotation engines, tracker layouts, and HUD badges automatically.
- **3-Slot Predictive Priority Engine:** Simulates Energy regeneration (`Vitality`, `Overkill`, `Adrenaline Rush`), `Relentless Strikes` refunds, `Cut to the Chase` refreshes, `Improved Slice and Dice` durations, `1.0s` GCD steps, `2.0s` Killing Spree lockouts, and off-GCD abilities (`Cold Blood`, `Shadow Dance`, `Premeditation`). Slot 1 shows `OOR` (red), `POOL` (blue/gold), or dimmed low-energy states while Slots 2 & 3 forecast upcoming weaves:
  - **Combat:** Maintains Slice and Dice, optional **Expose Armor Duty** (TTD-gated), 4–5 CP finisher protection guards, optional TTD-gated **Rupture** (uncheck for pure Eviscerate high-ArP builds), 5-CP Eviscerate, and Sinister Strike.
  - **Assassination:** Maintains **Hunger for Blood** with raid-wide bleed detection (automatically prompts Garrote/Rupture if no bleed is up), Slice and Dice opener/rescue (respects Cut to the Chase), optional **Expose Armor Duty**, **Energy-pooled 4–5 CP Envenom**, and Mutilate.
  - **Subtlety (Full PvE Support):** Handles Stealth and **Shadow Dance** windows (`Premeditation` + `Ambush` burst with accurate Dance expiration across all 3 lookahead slots), Slice and Dice, optional **Expose Armor Duty**, TTD-gated **Rupture**, Eviscerate, and selectable **Hemorrhage** vs. **Backstab** primary builders (automatically maintaining the Hemorrhage debuff when using Backstab).
  - **Optional Major DPS CDs:** Major boss cooldowns (`Killing Spree`, `Blade Flurry`, `Adrenaline Rush`, `Cold Blood`, `Shadow Dance`) stay tracker-only by default, with an opt-in checkbox to weave them into the priority queue on bosses.
- **Fan of Knives AoE Mode:** Casting **Fan of Knives** activates a `4.5s` AoE grace window and switches the bottom phase badge to cyan (`AOE XX%`). The queue holds calm `FOK` standby while still surfacing critical upkeep (`Hunger for Blood`, `Slice and Dice`, and 4–5 CP `Envenom` buff upkeep in Assassination). Casting any single-target builder or finisher exits AoE Mode immediately.
- **12-Slot Categorized Trackers (Saved Per Spec):** Configure all 12 slots independently per spec across 5 categories (*Self Buffs & Procs*, *Target Debuffs & Poisons*, *Offensive Cooldowns*, *Utility & Defensives*, and *Items & Racials*).
  - Supports all ranks and locales for **Deadly Poison (I–IX)** stacks/timer and **Wound Poison (I–VII)** via explicit 3.3.5a spell-ID tables, plus **Master Poisoner**, **Expose Armor** (with 5-stack Sunder Armor fallback), **Vanish → Overkill** buff-to-CD transitions, **Engineering Gloves** (`Hyperspeed Accelerators` and `Hand-Mounted Pyro Rocket`), **Combat Potions** (`Potion of Speed` / `Indestructible Potion` with bag count and combat lockout), **Trinkets 1 & 2**, and **Rogue Racials**.
  - **Out-of-Range Tinting:** Automatically tints `Killing Spree` (10 yd), `Tricks of the Trade` (20 yd friendly), `Kick`, `Dismantle`, and `Shadowstep` red when out of range.
- **25-Man Raid Performance & Reactivity:** Coalesces player and target aura/combat events via a per-frame dirty flag for instant reaction to Deadly Poison stacks, bleeds, and debuff drops while using pooled aura, simulation, and queue tables to eliminate per-tick garbage collection churn.
- **Energy Bar, 1.0s GCD Bar & Execute/Phase Badge:** Wide Energy bar with a configurable Energy Pool/Cap Buffer tick mark and near-cap orange combat warning, slim `1.0s` GCD sweep bar along the top edge, and a spec/execute/AoE phase badge.
- **Target Cast Bar + Target-of-Target Pill:** Auto-hiding cast bar above the HUD (gold for Kick-interruptible casts, cyan for channels, gray for uninterruptible casts) paired with a class-colored **Target-of-Target** pill that flashes urgent red `>> YOU <<` if a boss snaps onto you (e.g., Lich King Defile).
- **Docked Sub-Badges (Missing Poison Alert & Time-To-Die):**
  - **Weapon Poison Alert:** Docked beneath the Energy bar; flashes red when Main-Hand or Off-Hand poison is missing and displays a calm amber heads-up out of combat when `< 5m` remain.
  - **Time-To-Die (TTD) Engine:** Heroism/Bloodlust-adjusted linear regression across 3.3.5a raid bosses and encounter adds (accounting for Lich King's 10% finish, hiding automatically on training dummies or immune/air phases). Also gates short-TTD `Rupture` and `Expose Armor` prompts.
- **Standalone 4-Tab Config Window, Font Picker & Test Mode:** Movable Lua options frame (`General`, `Combat`, `Assassination`, `Subtlety`), live-preview Blizzard font selector (`Friz Quadrata`, `Skurri`, `Arial Narrow`, `Morpheus`) with pure-ASCII UI strings to prevent font mojibake, `/clcrog test` preview mode, visibility rules (`Always`, `Combat`, `Target`), and a draggable **Killing Spree** minimap button.
- **Rogue-Only Guard:** Automatically stays completely dormant on all non-Rogue characters.

---

## Download & Installation

> **Upgrading from v1.0.x?** Delete the old `CLC_ROG` folder completely before installing **v1.1.1** so the retired `CLC_ROG.lua` and `CLC_ROG_Options.xml` files are removed cleanly.

### Option 1: Download from Releases (Recommended)

1. On the right side of this GitHub repository page, click **Releases** (or **Latest**).
2. Under **Assets** for the latest release, download the `.zip` file (e.g., `CLC_ROG-v1.1.1.zip`).
3. Extract the `.zip` archive into your WoW AddOns folder:
   `World of Warcraft\Interface\AddOns\`
4. Verify the extracted folder is named **`CLC_ROG`** and contains all 10 addon files directly inside it:
   - `Interface\AddOns\CLC_ROG\CLC_ROG.toc`
   - `Interface\AddOns\CLC_ROG\Core.lua`
   - `Interface\AddOns\CLC_ROG\UI.lua`
   - `Interface\AddOns\CLC_ROG\BossDetect.lua`
   - `Interface\AddOns\CLC_ROG\Trackers.lua`
   - `Interface\AddOns\CLC_ROG\Rotation.lua`
   - `Interface\AddOns\CLC_ROG\Rot_Combat.lua`
   - `Interface\AddOns\CLC_ROG\Rot_Assa.lua`
   - `Interface\AddOns\CLC_ROG\Rot_Sub.lua`
   - `Interface\AddOns\CLC_ROG\Options.lua`
5. Launch WoW (or run `/reload` if already logged in) and make sure **CLC Rogue** is enabled on the character select **AddOns** list.

### Option 2: Download via the Green "Code" Button

1. Near the top right of the repository file list, click the green **`<> Code`** button.
2. Select **Download ZIP** from the dropdown menu.
3. Extract the downloaded archive (usually named `CLC_ROG-main.zip`).
4. You want the **`CLC_ROG`** folder within the folder you download (WoW will not load the addon if `-main` remains in the folder name).
5. Move the **`CLC_ROG`** folder into:
   `World of Warcraft\Interface\AddOns\`
6. Confirm `CLC_ROG.toc` and all 9 `.lua` modules sit directly inside `Interface\AddOns\CLC_ROG\`, then restart WoW.

---

## How to Use

### Positioning & Locking the HUD
- On first install, the HUD starts **unlocked** with a green border and a `CLC Rogue - Drag to move (/clcrog lock)` banner above it.
- **Left-click and drag** anywhere on the HUD to position it.
- Lock it via **Config → General → Lock Frame (Click-Through)**, **Right-click Minimap Button**, or `/clcrog lock`.
- Locking enables click-through so the HUD never intercepts mouse clicks during combat.

### Minimap Button (Killing Spree Icon)
- **Left-Click:** Opens or closes the **CLC Rogue** configuration window.
- **Right-Click:** Locks or unlocks the HUD frame.
- **Left-Click & Drag:** Moves the button around the minimap border.

### Slash Commands

Both `/clcrog` and `/clcr` are supported:

| Command | Action |
| :--- | :--- |
| `/clcrog config [tab]` | Opens the movable configuration window (optional tab: `general`, `combat`, `assa`, `sub`) |
| `/clcrog test` | Toggles full HUD preview mode (icons, 5 CP, timers, cast bar, TTD, poison alert, pulsing glows) |
| `/clcrog lock` / `unlock` | Locks (click-through) or unlocks HUD dragging |
| `/clcrog scale <0.5-2.0>` | Resizes the HUD frame |
| `/clcrog vis <always\|combat\|target>` | Sets HUD visibility rule |
| `/clcrog minimap` | Shows or hides the Killing Spree minimap button |
| `/clcrog spec` | Prints detected active spec, Dual Spec group, and talent split |
| `/clcrog debug` | Prints a live snapshot of Energy, CP, AoE, Stealth, Boss/TTD, Lust, Deadly Poison, Bleeds, Eng. Gloves, and 3-slot queue reasoning |
| `/clcrog reset` | Resets HUD position and scale to defaults |

### Configuration Window
Open settings via the **Killing Spree** minimap button, `/clcrog config`, or **ESC → Interface → AddOns → CLC Rogue**:
- **General Tab:** Frame lock, minimap toggle, `1.0s` GCD bar, Target Cast Bar & Target-of-Target pill, TTD badge, Missing/Low Poison alert, Visibility rule, live-preview **HUD Font** selector, Tracked Combat Potion, Frame Scale slider, **Expose Armor Duty**, opt-in **Suggest Major DPS CDs in Queue**, Energy Pool/Cap Buffer, Slice and Dice Urgent Refresh, and Rupture Minimum TTD sliders.
- **Combat Tab:** Toggle **Use Rupture in Combat Rotation** and customize all 12 Combat tracker slots.
- **Assassination Tab:** Tune the **Hunger for Blood Refresh** slider and customize all 12 Assassination tracker slots.
- **Subtlety Tab:** Choose your primary combo builder (**Hemorrhage** vs. **Backstab + Hemo Debuff**) and customize all 12 Subtlety tracker slots.

---

## Changelog

### v1.1.1
- **Subtlety Shadow Dance Lookahead Fix:** Separated true Stealth/Vanish state from Shadow Dance so lookahead Slots 2–3 stop suggesting Premeditation/Ambush once `shadowDanceRem` expires.
- **All-Rank & Multi-Locale Poison Tracking:** Replaced max-rank prefix checks with explicit 3.3.5a spell-ID lookup tables for **Deadly Poison (I–IX)** and **Wound Poison (I–VII)**, backed by Rank 1 base-name matching across all client locales.
- **Immediate Target Aura Reactivity:** Handled `UNIT_AURA` for `"target"` alongside `"player"` via a per-frame dirty flag so Deadly Poison stacks, raid bleeds, and debuff drops trigger immediate next-frame tracker and queue updates without 25-man raid event spam.
- **Killing Spree Timing & Zero-GC Optimization:** Tightened Killing Spree's lockout simulation from `2.5s` to `2.0s` (matching 3.3.5a's 5 strikes over `0.0s–2.0s`), pooled buff/debuff/sim/queue tables, and hoisted hot-path helper closures to eliminate per-tick garbage collection churn in 25-man raids.
- **Pure-ASCII UI & Login Banner Polish:** Replaced non-ASCII dashes and guillemets in `Options.lua` and `UI.lua` (`1-6`, `7-12`, `>> YOU <<`, `NO POISONS - APPLY MH & OH`) to prevent mojibake across all 3.3.5a fonts, updated `Core.lua`'s login announcement and slash help to include the Config GUI and minimap controls, and expanded `/clcrog debug` diagnostics.

### v1.1.0
- **Modular Pure-Lua Rewrite (`CLC_LOCK` Architecture):** Split the legacy monolithic addon and XML panel into 9 focused Lua modules (`Core`, `UI`, `BossDetect`, `Trackers`, `Rotation`, `Rot_Combat`, `Rot_Assa`, `Rot_Sub`, `Options`) with zero XML and zero external libraries.
- **Redesigned Three-Zone HUD (`442×112`):** Upgraded to Left/Right 3×2 tracker grids (12 total slots), a 3-slot predictive priority queue (`NOW`, `2`, `3`), a prominent `72×72` Combo Points box with 5-segment pips and 5-CP gold glow, a wide Energy bar with Pool/Cap tick mark, and 3-tier additive pulse glows.
- **3-Slot Predictive Rotation & Full Subtlety PvE Support:** Replaced single-move lookup with an Energy/CP/GCD lookahead simulator across dedicated **Combat**, **Assassination**, and **Subtlety** engines (including Shadow Dance + Premeditation + Ambush windows and opt-in boss cooldown suggestions).
- **Fan of Knives AoE Mode:** Added automatic AoE detection with a `4.5s` grace window, cyan `AOE XX%` badge, and critical buff upkeep (`HfB`, `SnD`, `Envenom` buff) without breaking AoE state.
- **Boss Detection, Lust-Adjusted TTD & Defile Cast Target Alert:** Added 3.3.5a raid boss/encounter-add tables, Heroism/Bloodlust-normalized Time-To-Die regression (gating short-TTD `Rupture` and `Expose Armor`), and a Target-of-Target pill beside the Target Cast Bar that flashes red when targeted.
- **Docked Missing/Low Poison Alert:** Added automatic Main-Hand and Off-Hand weapon poison monitoring beneath the Energy bar.
- **Expanded 12-Slot Tracker Engine:** Added Combat Potions (`Speed` / `Indestructible`), Trinket 1 & 2, Rogue Racials, Wound Poison, Master Poisoner, 5-stack Sunder Armor fallback for Expose Armor, Engineering Gloves (`Hyperspeed Accelerators` & `Pyro Rocket`), and range checks on `Killing Spree`, `Tricks`, `Kick`, `Dismantle`, and `Shadowstep`.
- **Movable 4-Tab Config Window & Test Mode:** Added a standalone Escape-closable tabbed options frame with categorized 2-level slot dropdowns, live-preview Blizzard font selector, visibility modes, and `/clcrog test` preview for all 3 specs.

### v1.0.1
- **Visual Overhaul:** Rebuilt all ability, timer, cooldown, and Combo Point squares with a raised glass button style, thin beveled borders, and subtle gloss highlights.
- **Enlarged Layout & Matching Combo Points:** Expanded the HUD footprint and moved Combo Points into a full-size square directly beside the Priority Queue button, scaled to fill the box cleanly.
- **18pt Bold Yellow Timers:** Upgraded all buff, debuff, and cooldown timer readouts to 18pt bold yellow text for rapid glanceability in raids.
- **Locking Visibility Fix:** Fixed an issue where locking the frame hid the HUD out of combat; the HUD now stays visible at all times on Rogue characters and hides only on non-Rogue classes.
- **Dynamic TOC Metadata:** Removed hardcoded version strings from Lua—version and author metadata now pull directly from `CLC_ROG.toc` and display in the Options title (`CLC Rogue by Copper`).

### v1.0.0
- Initial release for World of Warcraft 3.3.5a with Combat and Assassination spec detection, core priority engine, Expose Armor duty support, per-spec cooldown wings, and Killing Spree minimap button.
