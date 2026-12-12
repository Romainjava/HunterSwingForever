# Hunter Swing Forever by Illusion

An Auto Shot and melee swing timer built for hunters on **WoW Classic Forever** (`Interface 16001`).

The goal of the addon is simple: make tracking your ranged and melee rhythm feel smooth, readable, and pleasant — especially for **Survival Hunters** and melee weaving — while staying completely out of your way if you prefer a lighter HUD. Every extra module (melee bar, ready animations, range bands, ammo readout, vendor pins) is optional and can be toggled off at any time.

The addon is **heavily customizable**, and the maintainer is open to any feedback, suggestions, or feature requests — feel free to drop a comment directly on the **CurseForge** addon page or open an issue on GitHub.

---

## Highlights

- **Ready to play out of the box**: fresh installs start with a clean single-bar Auto Shot HUD (weapon icon, ammo %, countdown), a reactive range pill above, and a stacked melee swing bar that switches to **MELEE READY** with the **Twin Blades** animation the instant your next melee hit is up.
- **Auto Shot rhythm learned from your own shots**: green while you can move, red for the exact stand-still window (median of your last nine shots, with latency, haste, jump-shot, and 0.5 s retry handling).
- **Dedicated Melee bar for Survival & weaving (optional)**:
  - Choose between **Two bars** (stacked above or below Auto Shot) or **One bar — MELEE READY** (or turn melee tracking off completely).
  - Configurable height, width, countdown, melee weapon icon, off-hand swing indicator, *Raptor Strike* queue highlight, out-of-reach dimming, and 5 visibility modes (**While I swing**, **While I swing, then MELEE READY**, **In melee range in combat**, **Always in combat**, **Always**).
  - **9 custom ready animations**: *Double pulse*, *Letter glow*, *Text aura*, *Soul Burst*, *Arcane Reveal*, *Impact*, *Twin Blades*, *Ascension*, and *Celestial*, with adjustable duration and a **Test glow** button.
- **Reactive 20 Hz Forever range check (optional)**:
  - Instant bands: **MELEE** (*Wing Clip* reach), **DEAD ZONE**, **8–35 yd** brackets, **MAX RANGE** (*Hawk Eye* / *Sniper Shot* aware), **SNIPER** with 3 gold charge pips, **HUNTER'S MARK**, and **OUT OF RANGE**.
  - 5 indicator styles (**Pill badge**, **Full strip**, **Side wing**, **Mini gauge**, **Classic text**) and 7 placements including **Detached (drag)**.
  - Optional **Stop melee in DZ** guard (`autoRangedCombat` safely restored outside Melee/Dead Zone and on logout).
- **Two-tab `/hsf` options window**:
  - **Quick Setup**: live clickable visual preview cards for bar layouts and range styles, melee mode toggle, and common options.
  - **Customize**: searchable sidebar, live pinned **Swinging** / **Ready** snapshots, 4 layouts (*Clean*, *Standard*, *Horizontal*, *Vertical*), 4 border styles (*Fine*, *Black outline*, *Outline + hard shadow*, *Separate blocks*) with border thickness and shadow offset, 16 bundled fonts plus automatic **LibSharedMedia** support, full colour palette, idle visibility & opacity, and an explicit **Save** button (Edit Mode style — experiment or reset safely without losing your saved setup).
- **2 saved configs + Share (Export / Import)**: keep two separate setups (for example Survival and Marksmanship), switch with `/hsf 1` or `/hsf 2`, and share settings with other hunters via copy-paste strings (screen positions stay local).
- **Ammo & vendor pins (optional)**: ammo left as percentage or count (quiver/pouch aware), plus 139 faction-coloured ammo vendors on the world map and minimap (including read-only OpenMap integration).

---

## Commands

| Command | Effect |
|---|---|
| `/hsf` | Open or close the options window |
| `/hunterswing` | Alias of `/hsf` |
| `/hsf 1` / `/hsf 2` | Switch between your two saved configs |
| `/hsf move` | Toggle bar dragging (or `/hsf lock` / `/hsf unlock`) |
| `/hsf reset` | Reset the bar and range badge position to screen centre |
| `/hsf welcome` | Re-open the Classic vs Clean style chooser |
| `/hsf range` | Print current range check state |
| `/hsf moving` | Print the active movement detection source |
| `/hsf timing` | Print recent shot gaps and learned stand-still time |
| `/hsf probe` | Print target health / shots-to-kill diagnostic info |

Settings are stored in the `HunterSwingForeverDB` SavedVariable. The bar displays on Hunters; `/hsf` and slash commands work on any class. You can also open settings from **Options → AddOns → Hunter Swing Forever**.

---

## Feedback & Suggestions

Have an idea to make swing tracking even more comfortable, a layout tweak, or a bug to report?
Leave a comment directly on the **CurseForge** page of **Hunter Swing Forever by Illusion** — every suggestion is welcome!

---

## Credits & Notes

- **Zero required dependencies**: bundled fonts are under the SIL OFL 1.1 and vendor data comes from pfQuest / Wowhead Classic facts (see `NOTICE.md`).
- **Auto Shot timing**: the stand-still window adapts automatically to your real latency from the median of your last 9 shots (using `0.5 s + ping` until 3 shots are measured).
