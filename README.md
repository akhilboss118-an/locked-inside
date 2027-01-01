# LOCKED INSIDE

<p align="center">
  <img src="assets/ui/key_art_poster.jpg" alt="Locked Inside" width="420" />
</p>

A low-poly psychological horror escape game built with **Godot 4.7** (`GL Compatibility`), designed for Android mobile, desktop, and web browsers.

## Story & Features
- **Choose 1 of 3 Playable Characters** (all native Mixamo-rigged):
  - **Ananya** — *The Reporter* (`Sharp Eye`: detects evidence from farther away)
  - **Meera** — *The Runner* (`Silent Steps`: 35% quieter footsteps, +12% sprint speed)
  - **Kavya** — *The Mechanic* (`Resourceful`: reveals 2 Study Safe digits, longer battery & stamina)
- **Difficulty Modes:** `EASY` (5 chances, relaxed), `MEDIUM` (4 chances, balanced default), and `HARD` (3 chances, classic).
- **7-Shot Cinematic Introduction** (~30s): Isolated street arrival → candle-lit lunch table → ambush → corridor carry → locked bedroom → wake-up realization.
- **4-Floor Mansion:** Basement (Boiler Room & Wine Cellar), Ground Floor, Upper Floor, and Attic Loft — connected via stairs and a baked 344-polygon NavigationMesh.
- **4 Connected Escape Objectives:**
  1. Crowbar (Kitchen) → Pry Front Door boards
  2. Fuse Cartridge (Dining Hall) → Basement Boiler Breaker Box
  3. Safe Code (Master Bedroom) → Study Safe → Main Door Key
  4. Bolt Cutters (Basement Boiler Room) → Exterior Yard Gate → Phone Booth
- **4 Evidence Clues & Waypoints:** Opening the Main Front Door reveals live `◆` markers (room, floor, distance, and `↑`/`↓` arrows) for all remaining clues plus a full Case File `[J]` checklist.
- **Stealth & Audio:** Hiding spots (wardrobes, lockers, crawlable beds), crouching, 1-item-in-hand + `DROP [X]`, quiet walking vs noise-lure running/bumps, throwable glass bottles, and **31 ElevenLabs SFX, soundtrack loops, and voice lines**.
- **3 Cinematic Endings & Save System:** `Full Justice` (4/4 proof), `Weak Case` (0–3/4 proof), and `Captured` (dining-table invitation reveal), plus `New Game` / `Continue` JSON persistence.

## Controls
- **Desktop / Web:** `WASD` Move · Mouse Look (click canvas) · `E` Interact · `C` Crouch · `Shift` Sprint · `F` Flashlight · `G` Throw Bottle · `X` Drop Item · `J` Case File · `Esc` Pause
- **Mobile / Touch:** Left Virtual Joystick · Right-Side Drag Look · On-Screen Thumb Action Buttons

## Downloads
- **Play Online (Web):** https://locked-inside-game.vercel.app
- **Windows (`.exe`) & Android (`.apk`):** https://github.com/akhilboss118-an/locked-inside/releases/tag/v1.0.0
  - `LockedInside.exe` — Standalone Windows x86_64 build (embedded `.pck`, double-click to play)
  - `LockedInside.apk` — Android `arm64-v8a` build (`~34 MB`)

## Building from Source
1. Open the project in **Godot 4.7.2**.
2. Use the presets in `export_presets.cfg`:
   - `Android` → `build/LockedInside.apk` (`arm64-v8a` debug-signed)
   - `Web` → `build/web/index.html` (single-threaded HTML5/WebGL2, `~7.4 MB` `.pck`)
   - `Windows Desktop` → `build/LockedInside.exe` (x86_64 standalone with embedded `.pck`)

## Credits
See [assets/CREDITS.md](assets/CREDITS.md) for CC0, MIT, CC BY 4.0, and audio attributions.
