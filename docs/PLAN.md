# HOLLOW FRONT — File plan & JSON schemas

## Layout

```
Hollowfront/
├─ HollowFront.swiftpm/              ← open this in Swift Playgrounds on iPad
│  ├─ Package.swift                  iOS app on Apple platforms; Core-only library + tests on Linux
│  ├─ Sources/
│  │  ├─ HollowCore/                 "Core/" — pure Swift, Foundation only, unit tested on Linux
│  │  │  ├─ Math/        Vec3, Vec2, seeded RNG                                   (M1)
│  │  │  ├─ Content/     ContentDatabase, AssetManifest, ProceduralShape          (M1)
│  │  │  ├─ Items/       Item/Weapon/Ammo/Armor definitions                        (M1, M8)
│  │  │  ├─ Player/      PlayerMovement, stamina, FrameStats                       (M1)
│  │  │  ├─ Ballistics/  Projectile sim, recoil model, magazines                   (M2)
│  │  │  ├─ Health/      BodyParts, StatusEffects, Meds, ArmorResolver             (M3)
│  │  │  ├─ Inventory/   Grid, containers, stacks, weight, secure pouch            (M4)
│  │  │  ├─ Raid/        RaidState, timer, extraction rules, loot tables           (M5)
│  │  │  ├─ AI/          Perception, utility AI, squad tactics                     (M6)
│  │  │  ├─ Economy/     Traders, loyalty, flea market, insurance                  (M7)
│  │  │  ├─ Save/        SaveGame, migrations, atomic writer                       (M7)
│  │  │  ├─ Gunsmith/    Attachment tree, conflicts, presets                       (M8)
│  │  │  ├─ Cutscene/    Timeline model, easing, evaluation                        (M9)
│  │  │  ├─ Quests/      Quest graph, objectives, dialogue, story flags            (M10)
│  │  │  └─ Hideout/     Facilities, crafting, skills, achievements                (M12)
│  │  └─ App/
│  │     ├─ HollowFrontApp.swift, GameSession.swift
│  │     ├─ Game/        "Game/" — RealityKit: arena/map builder, asset library, camera, weapons, AI agents
│  │     ├─ Input/       Touch controls, GameController/keyboard/mouse
│  │     ├─ UI/          "UI/" — SwiftUI HUD + menus
│  │     └─ Resources/
│  │        ├─ Content/  "Content/" — JSON data (schemas below)
│  │        ├─ Textures/ Models/ Audio/ Fonts/ HDRI/
│  │        └─ CREDITS.md
│  └─ Tests/HollowCoreTests/
├─ tools/   SETUP.md, fetch_assets.py, convert_models.py, convert_audio.sh
├─ docs/    PLAN.md (this), later TESTING.md
└─ raw_assets/  (git-ignored downloads)
```

The four folders the brief asks for map to: **Core → `Sources/HollowCore`**, **Game → `Sources/App/Game`**,
**UI → `Sources/App/UI`**, **Content → `Sources/App/Resources/Content`**. Core is a separate target so
it can build on Linux; the app target needs RealityKit, so it can only build on the iPad or a Mac.

## JSON conventions
Every content file is `{ "version": <int>, "entries": [ ... ] }`. IDs are namespaced strings
(`item.`, `wpn.`, `ammo.`, `armor.`, `map.`, `quest.`, `trader.`). The loader never crashes: missing or
bad files are logged as `ContentIssue`s and the game falls back to safe defaults.

### Shipped in M1
| File | Entry fields |
|---|---|
| `items.json` | id, name, shortName, category(weapon/ammo/magazine/armor/helmet/rig/backpack/medical/food/key/valuable/barter/container/attachment/grenade/quest), width, height, weightKg, basePrice, rarity(common…exotic), maxStack, modelId?, description |
| `weapons.json` | id, itemId, weaponClass(pistol/smg/assaultRifle/battleRifle/dmr/sniper/shotgun/lmg), caliber, fireRateRPM, fireModes[single/burst/auto/bolt/pump], muzzleVelocity (m/s), recoilVertical, recoilHorizontal, ergonomics, accuracyMOA, effectiveRange, magazineCapacity |
| `ammo.json` | id, itemId, caliber, damage, armorDamage, penetration(1–6), fragmentationChance, speedMultiplier, tracer |
| `armor.json` | id, itemId, armorClass(1–6), maxDurability, material(aramid/steel/ceramic/polyethylene/titanium), zones[head/face/thorax/stomach/arms] |
| `assets.json` | id, kind(model/texture/material/sound/hdri/font), file, fallback? ("box:WxHxD", "cylinder:RxH", "sphere:R"), source?, license? |

### Planned (added in their milestone; draft shape)
```jsonc
// attachments.json (M8)
{ "id": "att.ak_muzzle_dtk", "itemId": "...", "slot": "muzzle", "parentSlots": ["barrel"],
  "provides": ["muzzle_thread_24x1.5"], "requires": ["muzzle_thread_24x1.5"], "conflicts": ["att.x"],
  "mods": { "recoilVertical": -0.12, "ergonomics": -2, "accuracyMOA": 0, "weightKg": 0.1 }, "modelId": "att.dtk" }

// meds.json (M3)
{ "id": "med.bandage", "itemId": "item.bandage", "uses": 1, "useTime": 2.5,
  "cures": ["lightBleed"], "healHP": 0, "restoresDestroyed": false, "effects": [{ "type": "painkiller", "duration": 0 }] }

// traders.json (M7)
{ "id": "trader.mara", "name": "Mara Vos", "buyRate": 0.55, "currency": "VC",
  "loyalty": [{ "level": 2, "minLevel": 10, "minRep": 0.2, "minSpent": 500000 }],
  "stock": [{ "itemId": "item.ak74n", "loyalty": 1, "price": 45000, "limit": 3 }], "restockMinutes": 120 }

// lootTables.json (M5)
{ "id": "loot.weapon_crate", "rolls": [2, 4], "entries": [{ "itemId": "item.545_ps", "weight": 30, "count": [10, 60] }] }

// maps/kessel_farmlands.json (M5)
{ "id": "map.kessel", "name": "Kessel Farmlands", "size": [400, 400], "raidMinutes": 25, "hdri": "hdri.overcast",
  "terrain": { "heightmap": null, "material": "tex.mud" },
  "blocks": [{ "type": "barn", "pos": [12, 0, -40], "rotY": 90, "size": [18, 8, 30] }],
  "zones": [{ "id": "silo", "rect": [0, 0, 40, 40], "hot": true }],
  "spawns": [{ "pos": [-150, 0, 160], "side": "south" }],
  "extracts": [{ "id": "ext.north_gate", "type": "alwaysOpen", "pos": [0, 0, -190], "radius": 6, "sides": ["south"], "seconds": 8 },
               { "id": "ext.tractor", "type": "paid", "cost": 5000, "pos": [...], "radius": 4 }],
  "lootPoints": [{ "pos": [...], "container": "container.jacket", "table": "loot.jacket" }],
  "aiRoutes": [{ "id": "patrol.farmhouse", "points": [[...], [...]] }] }

// quests.json (M10)
{ "id": "quest.mara_01", "trader": "trader.mara", "act": 1, "title": "Back in the Zone", "requires": [],
  "objectives": [{ "type": "extract", "map": "map.kessel" }, { "type": "findInRaid", "itemId": "item.dogtag_unit", "count": 1 }],
  "rewards": { "xp": 1200, "credits": 15000, "items": [], "rep": { "trader.mara": 0.02 } }, "dialogueId": "dlg.mara_01" }

// cutscenes/intro.json (M9)
{ "id": "cut.intro", "duration": 48, "letterbox": true,
  "camera": [{ "t": 0, "pos": [0, 120, 300], "lookAt": [0, 0, 0], "fov": 55, "ease": "inOutCubic", "shake": 0.2 }],
  "actors": [{ "id": "heli", "kind": "helicopter", "spline": [[...]] }],
  "events": [{ "t": 3, "type": "subtitle", "speaker": "Pilot", "text": "Two minutes. Halden's still burning.", "voice": { "pitch": 0.9 } },
             { "t": 44, "type": "titleCard", "text": "HOLLOW FRONT" }] }

// save.json (M7) — written by Core.SaveStore, not shipped content
{ "schemaVersion": 1, "player": { "level": 1, "xp": 0, "credits": 50000 }, "stash": { ... },
  "traders": { ... }, "quests": { ... }, "hideout": { ... }, "insuranceClaims": [ ... ], "stats": { ... } }
```
