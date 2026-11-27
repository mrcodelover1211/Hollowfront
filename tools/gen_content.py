#!/usr/bin/env python3
"""Generate every content JSON file for HOLLOW FRONT into the app's Resources/Content folder.
Run: python3 tools/gen_content.py   (then: cd HollowFront.swiftpm && swift test — ContentTests validates everything)."""
import json, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "content"))
from items import ITEMS, WEAPONS, AMMO, ARMOR, MEDS, GRENADES, ATTACH
from economy import TRADERS, LOOT, FACILITIES, RECIPES, BOSSES
from quests import QUESTS
from maps import MAPS
from cutscenes import CUTSCENES

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "HollowFront.swiftpm", "Sources", "App", "Resources", "Content")
os.makedirs(OUT, exist_ok=True)

def write(name, obj):
    with open(os.path.join(OUT, name), "w") as f: json.dump(obj, f, indent=1, sort_keys=True)

def table(name, entries): write(name, dict(version=1, entries=entries))

table("items.json", ITEMS); table("weapons.json", WEAPONS); table("ammo.json", AMMO); table("armor.json", ARMOR)
table("meds.json", MEDS); table("grenades.json", GRENADES); table("attachments.json", ATTACH); table("traders.json", TRADERS)
table("quests.json", QUESTS); table("loot.json", LOOT); table("hideout.json", FACILITIES); table("recipes.json", RECIPES); table("bosses.json", BOSSES)
for m in MAPS: write(f"map_{m.d['id'].split('.')[1]}.json", m.d)
for c in CUTSCENES: write(f"cut_{c['id']}.json", c)

# Asset manifest: weapons/armor/props map to optional .usdz files with procedural fallbacks.
assets = [dict(id="tex.concrete", kind="texture", file="Textures/concrete_floor_diff_1k.jpg", source="https://polyhaven.com/a/concrete_floor_02", license="CC0")]
for w in WEAPONS:
    it = next(i for i in ITEMS if i["id"] == w["itemId"])
    length = {"pistol": 0.2, "smg": 0.55, "assaultRifle": 0.85, "battleRifle": 1.0, "dmr": 1.05, "sniper": 1.15, "shotgun": 1.0, "lmg": 1.1}[w["weaponClass"]]
    assets.append(dict(id=f"weapon.{w['id'].split('.')[1]}", kind="model", file=f"Models/weapons/{w['id'].split('.')[1]}.usdz", fallback=f"box:0.05x0.16x{length}"))
for a in ARMOR: assets.append(dict(id=f"armor.{a['id'].split('.')[1]}", kind="model", file=f"Models/armor/{a['id'].split('.')[1]}.usdz", fallback="box:0.4x0.5x0.3"))
assets += [dict(id="prop.crate", kind="model", file="Models/props/crate.usdz", fallback="box:1x1x1"),
           dict(id="prop.barrel_rusty", kind="model", file="Models/props/barrel_rusty.usdz", fallback="cylinder:0.3x0.9")]
write("assets.json", dict(version=1, entries=assets))
n_blocks = sum(len(m.d["blocks"]) for m in MAPS)
print(f"items={len(ITEMS)} weapons={len(WEAPONS)} ammo={len(AMMO)} armor={len(ARMOR)} attachments={len(ATTACH)} quests={len(QUESTS)} maps={len(MAPS)} cutscenes={len(CUTSCENES)} blocks={n_blocks}")
for m in MAPS: print(f"  {m.d['id']}: blocks={len(m.d['blocks'])} buildings={len(m.d['buildings'])} loot={len(m.d['lootPoints'])} ai={sum(a.get('count',1) for a in m.d['aiSpawns'])}")
