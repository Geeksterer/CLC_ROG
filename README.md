# CLC Rogue (`CLC_ROG`)

A lightweight, self-contained PvE Rogue combat HUD for **World of Warcraft 3.3.5a (Wrath of the Lich King)** by **Copper**.

Inspired by `CLC_DK`, **CLC Rogue** packs your Energy, Combo Points, spec-aware rotation priority, core maintenance timers, target cast bar, and situational cooldowns into one clean, compact HUD built with raised glass-style buttons—with zero external library dependencies.

---

![CLC_ROG Panel](https://i.imgur.com/JkAMV5g.png)

## Features

* **Automatic Spec Detection:** Automatically detects **Combat**, **Assassination**, or **Subtlety** from your talent trees and adapts the priority queue, maintenance timers, and flanking cooldown loadouts when you swap specs.
* **Raised Glass Button HUD:** Clean, high-contrast square buttons with thin beveled borders, a subtle raised glass sheen, and large **18pt bold yellow** timer readouts for instant readability in 25-man raids.
* **Large Priority Queue + Combo Points:**
  * Side-by-side **Priority Queue** and **Combo Points** squares of matching size.
  * Combo Points display in bold **orange** at `0–3` and shift to **bright yellow** at `4–5` so you never overcap finishers.
  * Priority icon tints **red** when out of melee range, dims while waiting on Energy, and displays a **`POOL`** indicator in Assassination when holding Energy for the Envenom buff window.
* **Spec-Aware Core Priority Engine** *(excludes big situational cooldowns so you control burst timing)*:
  * **Combat:** Tracks Slice and Dice, optional **Expose Armor Duty**, finisher protection guards at 4–5 CP, optional **Rupture** (uncheck for high-ArP pure Eviscerate builds), Eviscerate, and Sinister Strike.
  * **Assassination:** Tracks **Hunger for Blood** with raid-wide bleed detection (automatically prompts Rupture/Mutilate if no bleed is on the target), Slice and Dice, optional **Expose Armor Duty**, **Envenom** buff pooling, and Mutilate.
* **2×2 Maintenance Timer Grid:**
  * **Combat:** Slice and Dice, Rupture *(if enabled)*, and Expose Armor *(if Expose Duty is enabled)*.
  * **Assassination:** Slice and Dice, Hunger for Blood, Envenom buff duration, and Deadly Poison stacks/duration *(plus Expose Armor when Expose Duty is enabled)*.
* **Per-Spec Flanking Cooldown Wings:** Four customizable cooldown slots (2 left, 2 right) saved independently per spec. Active buff durations display first with a highlighted border (including the 20s **Overkill** buff after **Vanish**), then flip to the remaining cooldown timer.
  * *Combat defaults:* Killing Spree, Blade Flurry | Adrenaline Rush, Tricks of the Trade
  * *Assassination defaults:* Cold Blood, Vanish *(Overkill)* | Tricks of the Trade, Feint
* **Full-Width Energy, 1.0s GCD & Target Cast Bar:** Energy bar warns near cap, a slim 1.0s GCD bar runs along the top edge, and the Target Cast Bar highlights gold for Kick-interruptible casts and gray for uninterruptible casts.
* **Rogue-Only & Always Visible:** Stays visible at all times on Rogue characters (in or out of combat) and automatically disables itself on all other classes.
* **Killing Spree Minimap Button:** Draggable minimap button for quick access to full settings and raid toggles.

---

## Download & Installation

### Option 1: Download from Releases (Recommended)

1. On the right side of this GitHub repository page, click **Releases** (or **Latest**).
2. Under **Assets** for the latest release, download the `.zip` file (e.g., `CLC_ROG-v1.0.1.zip`).
3. Extract the `.zip` archive into your WoW AddOns folder:
   `World of Warcraft\Interface\AddOns\`
4. Verify the extracted folder is named **`CLC_ROG`** and contains the addon files directly inside it:
   * `Interface\AddOns\CLC_ROG\CLC_ROG.toc`
   * `Interface\AddOns\CLC_ROG\CLC_ROG.lua`
   * `Interface\AddOns\CLC_ROG\CLC_ROG_Options.xml`
5. Launch WoW (or run `/reload` if already logged in) and make sure **CLC Rogue** is enabled on the character select **AddOns** list.

### Option 2: Download via the Green "Code" Button

1. Near the top right of the repository file list, click the green **`<> Code`** button.
2. Select **Download ZIP** from the dropdown menu.
3. Extract the downloaded archive (usually named `CLC_ROG-main.zip`).
4. **Important:** Rename the extracted folder from `CLC_ROG-main` to **`CLC_ROG`** (WoW will not load the addon if `-main` remains in the folder name).
5. Move the renamed **`CLC_ROG`** folder into:
   `World of Warcraft\Interface\AddOns\`
6. Confirm `CLC_ROG.toc`, `CLC_ROG.lua`, and `CLC_ROG_Options.xml` sit directly inside `Interface\AddOns\CLC_ROG\`, then restart WoW.

---

## How to Use

### Positioning & Locking the HUD
* On first install, the HUD starts **unlocked** with a green border and an `UNLOCKED - Drag to move` label beneath it.
* **Left-click and drag** anywhere on the HUD or its cooldown wings to move it where you want.
* Once positioned, lock it via **Options ? Lock Frame**, **Right-click Minimap Button ? Lock Frame**, or `/clcrog lock`.
* Locking only prevents accidental dragging—the HUD remains visible at all times while playing a Rogue.

### Minimap Button (Killing Spree Icon)
* **Left-Click:** Opens the **CLC Rogue** Interface Options panel.
* **Right-Click:** Opens the quick menu to toggle **Lock Frame**, **Expose Armor Duty**, **Use Rupture (Combat)**, or jump to **Full Settings**.
* **Left-Click & Drag:** Moves the button around the minimap border.

### Slash Commands

| Command | Action |
| :--- | :--- |
| `/clcrog` or `/clcrogue` | Opens the CLC Rogue Options panel |
| `/clcrog unlock` | Unlocks the HUD for dragging |
| `/clcrog lock` | Locks the HUD in place |
| `/clcrog reset` | Resets HUD position to screen center-bottom |

### Options Panel
Open settings via the minimap button, `/clcrog`, or **ESC ? Interface ? AddOns ? CLC Rogue**:
* Toggle individual HUD modules (Cast Bar, Priority Icon, GCD Bar, Combo Points, Energy Bar, Buff & Debuff Timers, Left/Right Cooldown Wings, Minimap Button).
* Toggle **Use Rupture (Combat)** and **Expose Armor Duty** for encounter-specific raid setups.
* Customize all 4 cooldown wing slots independently for each spec.
* Adjust **Scale** (`0.5 – 5.0`) and **Backdrop Opacity** (`0 – 1`).

---

## Changelog

### v1.0.1
* **Visual Overhaul:** Rebuilt all ability, timer, cooldown, and Combo Point squares with a raised glass button style, thin beveled borders, and subtle gloss highlights.
* **Enlarged Layout & Matching Combo Points:** Expanded the HUD footprint and moved Combo Points into a full-size square directly beside the Priority Queue button, scaled to fill the box cleanly.
* **18pt Bold Yellow Timers:** Upgraded all buff, debuff, and cooldown timer readouts to 18pt bold yellow text for rapid glanceability in raids.
* **Locking Visibility Fix:** Fixed an issue where locking the frame hid the HUD out of combat; the HUD now stays visible at all times on Rogue characters and hides only on non-Rogue classes.
* **Dynamic TOC Metadata:** Removed hardcoded version strings from Lua—version and author metadata now pull directly from `CLC_ROG.toc` and display in the Options title (`CLC Rogue by Copper`).

### v1.0.0
* Initial release for World of Warcraft 3.3.5a with Combat and Assassination spec detection, core priority engine, Expose Armor duty support, per-spec cooldown wings, and Killing Spree minimap button.
