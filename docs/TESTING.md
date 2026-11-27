# HOLLOW FRONT — iPad test checklist

The pure-Swift Core (97 unit tests, including full headless raids on all six maps) is verified on Linux.
**The iPad app layer (RealityKit / SwiftUI / AVFoundation) has never been compiled** — no Mac was available.
Expect a handful of compile errors on the first build; paste them back and they'll be fixed.

## 0. Open the project
1. Copy the repo folder to the iPad (iCloud Drive, Files, or the *Working Copy* git app).
2. In **Swift Playgrounds** (4.5+, iPadOS 18), open **`HollowFront.swiftpm`**.
   - If Playgrounds says the package/manifest is invalid or it can't find `HollowCore`, open **`HollowFrontSingle.swiftpm`** instead (same game, Core compiled into the app target).
3. Tap ▶︎ Run. Landscape only.

If the build fails: note the **file name + line + message** for the first ~10 errors and send them.

## 1. First launch
- [ ] Intro cutscene plays: helicopter over dark sea, Halden fire on the horizon, subtitles + spoken voices, crash flash, title card “HOLLOW FRONT”.
- [ ] Hold anywhere ~1.2 s skips the cutscene.
- [ ] Main menu shows a slowly drifting 3D view of the farmlands behind the menu.
- [ ] Level 1, 75,000 VC; stash contains AK-74N, Glock, ammo, meds, rig, backpack, vest, helmet.

## 2. Stash & loadout
- [ ] Drag the AK-74N from the stash onto **PRIMARY**; rig, backpack, armor, helmet onto their slots.
- [ ] Drag ammo stacks into the rig grid; double-tap an item to quick-move it. **Rotate** toggle changes drop orientation.
- [ ] Tap-select an item, tap an empty cell elsewhere → it moves there (alternative to dragging).
- [ ] **SORT** repacks the stash. **SPLIT** splits a stack. **INSURE** charges credits and shows “INSURED”.
- [ ] Put a medkit in the **secure pouch**.

## 3. Shooting range (Hideout → build Shooting range, ~20 min real time; or use Training mode below)
- [ ] Touch: left half = move stick (edge = sprint, small push = quiet walk), right half = look, big **FIRE** button shoots and can be dragged to aim.
- [ ] Rifle recoil climbs, ADS zooms, RELOAD (tap) / check magazine (hold), MODE switches single/auto, SWAP to pistol.
- [ ] Hitting dummies shows **green X** (penetrated), **white X** on armored dummies when blocked, **red X** on kill. Dummies reset after ~4 s.
- [ ] Gunshots are positional (turn your head — sound pans); impacts behind walls sound muffled.
- [ ] FPS counter top-left. Target ≥ 55 on Medium; switch Settings → Quality → Low if lower.

## 4. First raid — Kessel Farmlands (Deploy → Kessel → Standard → Day)
- [ ] Raid timer counts down; compass at the top; **GEAR (hold)** opens the map with your spawn-side extracts.
- [ ] Walk into buildings through doorways; climb stairs in the 2-storey farmhouse; climb the silo staircase.
- [ ] **USE ●** appears near containers → loot screen; items reveal one by one (search); TAKE ALL / double tap / drag into your rig.
- [ ] Raiders patrol, hear your gunshots, take cover, shoot back, sometimes throw grenades. Kill one and search the body.
- [ ] Get shot: red flash, body bar turns yellow/red, bleeding icon. **MEDS** (tap) auto-uses the right item; **MEDS (hold)** opens the body diagram — tap a part, tap a med.
- [ ] Leg fracture stops sprinting until a splint or painkillers.
- [ ] Stand in an extract (green on the map): **EXTRACTING 8…** counts down; getting hit resets it; extraction → first-extraction cutscene → post-raid screen.
- [ ] Dying shows KILLED IN ACTION with killer name, ammo and the hit log; gear is lost except the pouch; insured items may arrive in the Mailbox later (main menu, top right).

## 5. Meta loop
- [ ] Traders: buy/sell with each of the five; loyalty level shows; limited stock refreshes on a timer.
- [ ] Quests tab per trader: accept “Back in the Zone”, extract from Kessel, hand in found-in-raid items, COMPLETE → rewards + next quests unlock.
- [ ] Flea market (unlocks at level 5): buy offers, list an item, fee rises with greedy prices; sales resolve over real time.
- [ ] Gunsmith: install a brake / rail / grip / optic; stats change; conflicting parts are greyed out; removing the rail also removes the grip. Save a preset; “BUY N MISSING”.
- [ ] Hideout: build Generator, then Workbench / Medical; start a craft, close the app, reopen later → it finished.
- [ ] Settings: sensitivities, gyro aim, invert Y, quality, subtitles, voices, colorblind hit markers. **Edit HUD layout**: drag/pinch buttons, SAVE; they stay moved in the next raid.
- [ ] Force-quit and relaunch: everything persists (save file: Files app is not needed; it's in the app's Documents folder).

## 6. Story & other maps
- [ ] Act progression: Kessel → Grey Harbor (Ferryman boss on the freighter) → Ridgeline Valley (Wolfhound; dam power switch opens the dam tunnel extract; logging truck leaves at 15:00) → Station Nine (8-storey tower) → Iron Vault (Ostrova; motor-pool gate needs no backpack) → Halden (gas mask in the chemical zone; Director boss).
- [ ] Kreel quest offers the KEEP / EXPOSE choice; insurance price changes accordingly.
- [ ] Final quest choice plays one of the two endings. **Story** menu replays seen cutscenes.
- [ ] Modes: Lockdown/Blackout need a minimum gear value; Blackout forces night (use the **LIGHT** button); Training keeps your gear on death.
- [ ] Weather: rain particles, fog shortens visibility for you and the AI.

## 7. Controllers
- [ ] Gamepad: L-stick move, R-stick look, R2 fire, L2 ADS, A jump, B crouch, X reload, Y swap, R1 use, L1 meds, Menu inventory, L3 sprint.
- [ ] Keyboard/mouse: WASD, mouse look, LMB fire, RMB ADS, Shift sprint, Alt walk, C crouch, Space jump, R reload, Q swap, F use, H meds, Tab inventory.

## Known risky spots (most likely to need fixes)
1. **Package.swift** uses `#if canImport(AppleProductTypes)` so it also builds on Linux. If Playgrounds rewrites or rejects it → use `HollowFrontSingle.swiftpm`.
2. **RealityView `.virtual` camera + per-frame `SceneEvents.Update`** — the whole game ticks from there. If the screen stays black, the camera entity isn't being picked up.
3. **Textures** are looked up by name (`concrete_floor_diff_1k`). If floors are flat grey, resources were flattened differently than expected (harmless).
4. **ParticleEmitterComponent rain preset**, **SpotLight shadows** and **transparent UnlitMaterial** are iOS 18 APIs used without a fallback.
5. **Drag & drop** in grids uses `.draggable` / `.dropDestination` with a String payload; tap-select-then-tap-cell is the fallback.
6. **AVAudioEngine** HRTF on older iPads may be expensive; if audio crackles, lower the player-node count in `GameAudio` (24 → 12).
7. **Performance on A12X**: Grey Harbor / Ridgeline have ~1,000 blocks. Chunks are culled by draw distance (Quality: Low 120 m / Medium 180 m / High 260 m).
8. **FPS cap**: RealityView doesn't expose a frame-rate cap, so there is no FPS cap setting yet.
9. **HDRI image-based lighting** is not used (lighting is directional + fill + sky dome) — the Poly Haven HDRI pipeline is ready but RealityKit's IBL resource API wasn't verified without a device.
10. No real 3D models are bundled yet except a test crate; weapons, characters and props are procedural stand-ins. Drop `.usdz` files into `Resources/Models/<category>/` with the names in `Content/assets.json` and they replace the stand-ins automatically.
