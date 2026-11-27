"""Items, weapons, ammo, armor, meds, grenades, attachments for HOLLOW FRONT (generic real-world names)."""

ITEMS, WEAPONS, AMMO, ARMOR, MEDS, GRENADES, ATTACH = [], [], [], [], [], [], []

def item(id, name, short, cat, w, h, kg, price, rarity, stack=1, model=None, desc="", **extra):
    d = dict(id=id, name=name, shortName=short, category=cat, width=w, height=h, weightKg=kg, basePrice=price,
             rarity=rarity, maxStack=stack, description=desc)
    if model: d["modelId"] = model
    d.update(extra)
    ITEMS.append(d)
    return id

# ---------------- Ammo (caliber, name, dmg, armorDmg, pen, frag, speed, tracer, price, rarity)
AMMO_TABLE = {
    "9x19":    [("pst", "Pst gzh", 54, 30, 2, .15, 1.0, False, 80, "common"), ("ap", "AP 6.3", 46, 48, 3, .05, 1.05, False, 260, "uncommon"), ("t", "Green Tracer", 50, 34, 2, .1, 1.0, True, 120, "common")],
    ".45":     [("fmj", "FMJ", 66, 32, 2, .1, 1.0, False, 140, "common"), ("ap", "AP", 58, 50, 3, .05, 1.0, False, 380, "uncommon")],
    ".50ae":   [("jhp", "JHP", 98, 30, 2, .2, 1.0, False, 600, "uncommon"), ("fmj", "FMJ", 85, 52, 3, .05, 1.0, False, 900, "rare")],
    "4.6x30":  [("fmj", "FMJ SX", 43, 40, 3, .05, 1.0, False, 220, "uncommon"), ("ap", "AP SX", 35, 60, 4, .02, 1.05, False, 600, "rare")],
    "5.7x28":  [("ss190", "SS190", 47, 50, 4, .05, 1.0, False, 420, "rare"), ("l191", "L191 Tracer", 50, 40, 3, .1, 1.0, True, 260, "uncommon")],
    "5.45x39": [("ps", "PS", 50, 36, 3, .1, 1.0, False, 110, "common"), ("bp", "BP", 42, 50, 5, .05, 1.02, False, 420, "rare"), ("t", "T gs Tracer", 48, 38, 3, .1, 1.0, True, 140, "common"), ("igolnik", "PPBS Igolnik", 37, 70, 6, .02, 1.08, False, 1600, "epic")],
    "5.56x45": [("m855", "M855", 54, 40, 3, .1, 1.0, False, 160, "common"), ("m855a1", "M855A1", 49, 54, 5, .05, 1.03, False, 600, "rare"), ("m995", "M995", 42, 68, 6, .02, 1.07, False, 1500, "epic")],
    "7.62x39": [("ps", "PS", 57, 38, 3, .1, 1.0, False, 140, "common"), ("bp", "BP", 52, 56, 5, .05, 1.02, False, 520, "rare"), ("hp", "HP", 80, 20, 1, .3, 0.95, False, 120, "common")],
    "7.62x51": [("m80", "M80", 80, 55, 4, .1, 1.0, False, 400, "uncommon"), ("m61", "M61", 70, 72, 6, .03, 1.03, False, 1800, "epic"), ("bcp", "BCP FMJ", 85, 45, 3, .15, 0.98, False, 300, "uncommon")],
    "7.62x54r":[("lps", "LPS gzh", 81, 52, 4, .1, 1.0, False, 420, "uncommon"), ("snb", "SNB", 75, 70, 6, .03, 1.03, False, 1700, "epic"), ("t46m", "T-46M Tracer", 82, 48, 4, .1, 1.0, True, 380, "uncommon")],
    "9x39":    [("sp5", "SP-5", 71, 40, 4, .1, 1.0, False, 500, "rare"), ("bp", "BP", 58, 62, 6, .03, 1.0, False, 1300, "epic")],
    "12g":     [("buck", "7mm Buckshot", 160, 22, 1, .0, 1.0, False, 90, "common"), ("slug", "Magnum Slug", 120, 48, 3, .0, 1.0, False, 300, "uncommon"), ("ap20", "AP-20 Slug", 95, 70, 5, .0, 1.05, False, 900, "rare")],
    ".338":    [("fmj", "FMJ", 120, 80, 6, .05, 1.0, False, 3000, "legendary")],
}
for cal, rows in AMMO_TABLE.items():
    for (tag, nm, dmg, admg, pen, frag, spd, tr, price, rar) in rows:
        cid = cal.replace(".", "").replace("x", "x")
        iid = item(f"item.{cid}_{tag}", f"{cal} {nm}", nm.split()[0][:6], "ammo", 1, 1, 0.012, price, rar, stack=60 if cal != "12g" else 20,
                   desc=f"{cal} round. Penetration {pen}.")
        AMMO.append(dict(id=f"ammo.{cid}_{tag}", itemId=iid, caliber=cal, damage=dmg, armorDamage=admg, penetration=pen,
                         fragmentationChance=frag, speedMultiplier=spd, tracer=tr))
# Grenade fragments (used by the frag grenade damage path)
AMMO.append(dict(id="ammo.fragment", itemId="item.frag", caliber="fragment", damage=40, armorDamage=25, penetration=2, fragmentationChance=0, speedMultiplier=1, tracer=False))

# ---------------- Weapons (id, name, short, class, cal, rpm, modes, mv, rv, rh, ergo, moa, range, mag, w, h, kg, price, rarity, mount)
W = [
 ("glock17", "Glock 17 9x19 pistol", "G17", "pistol", "9x19", 450, ["single"], 375, 430, 280, 82, 9, 50, 17, 2, 1, .7, 18000, "common", "glock"),
 ("m1911", "M1911A1 .45 pistol", "M1911", "pistol", ".45", 400, ["single"], 250, 520, 300, 78, 8, 45, 7, 2, 1, 1.1, 22000, "common", "m1911"),
 ("deagle", "Desert-pattern .50 AE pistol", "D-50", "pistol", ".50ae", 250, ["single"], 470, 900, 500, 60, 7, 60, 7, 2, 1, 2.0, 65000, "rare", "deagle"),
 ("p226", "Swiss-pattern P226 9x19", "P226", "pistol", "9x19", 400, ["single"], 370, 410, 260, 84, 8, 50, 15, 2, 1, .9, 24000, "common", "p226"),
 ("mp5", "MP5 9x19 submachine gun", "MP5", "smg", "9x19", 800, ["single", "burst", "auto"], 400, 40, 160, 72, 6, 100, 30, 3, 2, 2.5, 38000, "uncommon", "mp5"),
 ("vector", "Vector-style .45 SMG", "Vector", "smg", ".45", 1100, ["single", "burst", "auto"], 290, 30, 140, 60, 7, 80, 25, 3, 2, 3.0, 85000, "rare", "picatinny"),
 ("ump45", "UMP-style .45 SMG", "UMP", "smg", ".45", 600, ["single", "auto"], 300, 55, 190, 62, 6.5, 90, 25, 3, 2, 2.3, 42000, "uncommon", "picatinny"),
 ("p90", "P90-style 5.7 PDW", "PDW90", "smg", "5.7x28", 900, ["single", "auto"], 715, 45, 120, 74, 4, 150, 50, 3, 2, 2.6, 78000, "rare", "picatinny"),
 ("mp7", "MP7 4.6x30 PDW", "MP7", "smg", "4.6x30", 950, ["single", "auto"], 735, 40, 110, 80, 4, 150, 40, 2, 2, 1.9, 74000, "rare", "picatinny"),
 ("ak74n", "AK-74N 5.45x39 assault rifle", "AK-74N", "assaultRifle", "5.45x39", 650, ["single", "auto"], 880, 140, 320, 44, 3.4, 350, 30, 5, 2, 3.4, 42000, "uncommon", "ak"),
 ("akm", "AKM 7.62x39 assault rifle", "AKM", "assaultRifle", "7.62x39", 600, ["single", "auto"], 715, 180, 380, 40, 3.8, 300, 30, 5, 2, 3.3, 39000, "uncommon", "ak"),
 ("m4a1", "M4A1 5.56x45 carbine", "M4A1", "assaultRifle", "5.56x45", 800, ["single", "auto"], 880, 110, 260, 52, 2.8, 400, 30, 5, 2, 3.0, 68000, "rare", "ar15"),
 ("hk416", "416-style 5.56x45 rifle", "416", "assaultRifle", "5.56x45", 850, ["single", "auto"], 890, 100, 240, 50, 2.5, 420, 30, 5, 2, 3.5, 95000, "epic", "ar15"),
 ("asval", "AS VAL 9x39 integrally suppressed rifle", "VAL", "assaultRifle", "9x39", 900, ["single", "auto"], 295, 60, 180, 58, 4, 200, 20, 4, 2, 2.5, 110000, "epic", "val"),
 ("sks", "SKS 7.62x39 carbine", "SKS", "dmr", "7.62x39", 400, ["single"], 735, 200, 300, 48, 2.5, 400, 10, 6, 1, 3.8, 28000, "common", "sks"),
 ("svd", "SVD 7.62x54R marksman rifle", "SVD", "dmr", "7.62x54r", 300, ["single"], 830, 300, 400, 30, 1.6, 800, 10, 6, 2, 4.3, 120000, "epic", "svd"),
 ("mk14", "Mk 14 EBR 7.62x51", "Mk14", "dmr", "7.62x51", 700, ["single"], 850, 260, 360, 34, 1.5, 700, 20, 5, 2, 5.1, 140000, "epic", "picatinny"),
 ("fal", "FAL-pattern 7.62x51 battle rifle", "FAL", "battleRifle", "7.62x51", 650, ["single", "auto"], 820, 230, 420, 36, 2.2, 600, 20, 6, 2, 4.3, 98000, "rare", "fal"),
 ("scarh", "SCAR-H-style 7.62x51 battle rifle", "SCAR-H", "battleRifle", "7.62x51", 600, ["single", "auto"], 790, 210, 390, 42, 1.9, 600, 20, 5, 2, 3.6, 130000, "epic", "scar"),
 ("mosin", "Mosin-pattern 7.62x54R bolt-action", "Mosin", "sniper", "7.62x54r", 50, ["bolt"], 865, 420, 500, 28, 2, 900, 5, 6, 1, 4.0, 22000, "common", "mosin"),
 ("m700", "M700 7.62x51 bolt-action", "M700", "sniper", "7.62x51", 50, ["bolt"], 850, 380, 450, 36, 0.8, 1000, 5, 6, 1, 4.1, 85000, "rare", "picatinny"),
 ("axmc", "AXMC-style .338 sniper rifle", "AXMC", "sniper", ".338", 45, ["bolt"], 900, 600, 600, 30, 0.5, 1500, 10, 6, 2, 6.5, 360000, "legendary", "picatinny"),
 ("m870", "870-pattern 12ga pump shotgun", "870", "shotgun", "12g", 70, ["pump"], 410, 600, 500, 48, 30, 40, 6, 5, 1, 3.6, 26000, "common", "m870"),
 ("saiga12", "Saiga-12 12ga semi-auto shotgun", "S-12", "shotgun", "12g", 300, ["single"], 400, 560, 480, 42, 28, 40, 8, 5, 2, 3.8, 46000, "uncommon", "ak"),
 ("pkm", "PKM-style 7.62x54R machine gun", "PKM", "lmg", "7.62x54r", 700, ["auto"], 825, 150, 420, 18, 4, 500, 100, 6, 2, 8.0, 240000, "legendary", "pkm"),
 ("rpk16", "RPK-16-style 5.45x39 LMG", "RPK", "lmg", "5.45x39", 700, ["single", "auto"], 900, 120, 300, 30, 3.2, 400, 95, 6, 2, 4.9, 150000, "epic", "ak"),
]
SLOTS = {"pistol": ["muzzle", "magazine", "tactical"], "smg": ["muzzle", "handguard", "stock", "magazine", "optic", "tactical"],
         "assaultRifle": ["muzzle", "barrel", "handguard", "stock", "pistolGrip", "magazine", "optic"],
         "battleRifle": ["muzzle", "handguard", "stock", "pistolGrip", "magazine", "optic"],
         "dmr": ["muzzle", "handguard", "stock", "magazine", "optic"], "sniper": ["muzzle", "stock", "optic"],
         "shotgun": ["muzzle", "stock", "optic", "tactical"], "lmg": ["muzzle", "stock", "optic"]}
for (wid, name, short, cls, cal, rpm, modes, mv, rv, rh, ergo, moa, rng, mag, w, h, kg, price, rar, mount) in W:
    iid = item(f"item.{wid}", name, short, "weapon", w, h, kg, price, rar, model=f"weapon.{wid}", desc=f"{name}. Chambered in {cal}.")
    WEAPONS.append(dict(id=f"wpn.{wid}", itemId=iid, weaponClass=cls, caliber=cal, fireRateRPM=rpm, fireModes=modes, muzzleVelocity=mv,
                        recoilVertical=rv, recoilHorizontal=rh, ergonomics=ergo, accuracyMOA=moa, effectiveRange=rng, magazineCapacity=mag,
                        slots=SLOTS[cls], mount=mount, suppressed=(wid == "asval")))

# ---------------- Armor & helmets (id, name, short, class, dur, material, zones, w, h, kg, price, rarity, cat)
A = [
 ("vest_aramid2", "Militia soft vest (class 2)", "Soft", 2, 40, "aramid", ["thorax"], 3, 3, 2.0, 12000, "common", "armor"),
 ("vest_aramid3", "Patrol aramid vest (class 3)", "Patrol", 3, 50, "aramid", ["thorax", "stomach"], 3, 3, 3.2, 26000, "uncommon", "armor"),
 ("vest_steel4", "Steel plate carrier (class 4)", "Steel", 4, 55, "steel", ["thorax", "stomach"], 3, 3, 9.5, 52000, "uncommon", "armor"),
 ("vest_ceramic4", "Ceramic plate carrier (class 4)", "Ceramic", 4, 60, "ceramic", ["thorax", "stomach"], 3, 3, 6.8, 70000, "rare", "armor"),
 ("vest_pe5", "Polyethylene assault armor (class 5)", "PE-5", 5, 65, "polyethylene", ["thorax", "stomach"], 3, 3, 7.4, 160000, "epic", "armor"),
 ("vest_ti5", "Titanium heavy armor (class 5)", "Ti-5", 5, 80, "titanium", ["thorax", "stomach", "arms"], 4, 4, 10.5, 210000, "epic", "armor"),
 ("vest_ceramic6", "Directorate heavy armor (class 6)", "Dir-6", 6, 85, "ceramic", ["thorax", "stomach", "arms"], 4, 4, 13.0, 380000, "legendary", "armor"),
 ("helmet_basic", "Steel combat helmet (class 2)", "Steel", 2, 25, "steel", ["head"], 2, 2, 1.2, 9000, "common", "helmet"),
 ("helmet_aramid3", "Aramid ballistic helmet (class 3)", "Aramid", 3, 35, "aramid", ["head"], 2, 2, 1.1, 28000, "uncommon", "helmet"),
 ("helmet_pe4", "Polyethylene high-cut helmet (class 4)", "PE-4", 4, 40, "polyethylene", ["head"], 2, 2, 1.0, 75000, "rare", "helmet"),
 ("helmet_ti5", "Titanium visor helmet (class 5)", "Ti-5", 5, 50, "titanium", ["head", "face"], 2, 2, 2.6, 180000, "epic", "helmet"),
]
for (aid, name, short, cls, dur, mat, zones, w, h, kg, price, rar, cat) in A:
    iid = item(f"item.{aid}", name, short, cat, w, h, kg, price, rar, model=f"armor.{aid}", desc=f"Class {cls} {mat}.")
    ARMOR.append(dict(id=f"armor.{aid}", itemId=iid, armorClass=cls, maxDurability=dur, material=mat, zones=zones))

# ---------------- Containers / gear
item("item.rig_light", "Light chest rig", "Rig-L", "rig", 3, 3, 0.6, 9000, "common", gridWidth=4, gridHeight=2)
item("item.rig_assault", "Assault chest rig", "Rig-A", "rig", 3, 3, 1.0, 26000, "uncommon", gridWidth=4, gridHeight=3)
item("item.rig_armored", "Armored rig (class 3)", "Rig-AR", "rig", 3, 3, 3.5, 60000, "rare", gridWidth=5, gridHeight=2)
item("item.backpack_small", "Day pack", "Pack-S", "backpack", 3, 3, 0.8, 8000, "common", gridWidth=4, gridHeight=4)
item("item.backpack_medium", "Patrol backpack", "Pack-M", "backpack", 4, 4, 1.3, 24000, "uncommon", gridWidth=5, gridHeight=5)
item("item.backpack_large", "Raid ruck", "Pack-L", "backpack", 5, 5, 2.1, 62000, "rare", gridWidth=6, gridHeight=7)
item("item.headset", "Active hearing headset", "Ears", "headset", 2, 2, 0.4, 26000, "uncommon", desc="Amplifies footsteps.")
item("item.facecover", "Balaclava", "Bala", "faceCover", 1, 1, 0.1, 3000, "common")
item("item.gasmask", "Gas mask GP-9", "GasMask", "faceCover", 2, 2, 0.9, 28000, "rare", desc="Needed in the Halden chemical zone.")
item("item.knife", "Field knife", "Knife", "melee", 1, 2, 0.3, 4000, "common")
item("item.axe", "Tactical axe", "Axe", "melee", 1, 3, 1.1, 18000, "uncommon")
item("item.secure_pouch", "Secure pouch", "Pouch", "container", 2, 2, 0, 0, "exotic", fleaBanned=True)
item("item.case_ammo", "Ammo case", "AmmoC", "container", 2, 2, 1, 90000, "rare", gridWidth=6, gridHeight=6, accepts=["ammo", "magazine"])
item("item.case_meds", "Meds case", "MedC", "container", 2, 2, 1, 110000, "rare", gridWidth=6, gridHeight=6, accepts=["medical", "food"])
item("item.case_items", "Item case", "ItemC", "container", 4, 4, 2, 400000, "legendary", gridWidth=8, gridHeight=8)
item("item.case_weapons", "Weapon case", "WpnC", "container", 5, 2, 4, 300000, "epic", gridWidth=5, gridHeight=8, accepts=["weapon", "attachment"])
item("item.case_keys", "Key holder", "Keys", "container", 1, 2, 0.2, 120000, "epic", gridWidth=4, gridHeight=4, accepts=["key"])

# ---------------- Meds & food (id, name, short, w, h, kg, price, rarity, pool, uses, time, cures, restores, grants, energy, water)
M = [
 ("bandage", "Field bandage", "Bndg", 1, 1, .05, 900, "common", 0, 1, 2.5, ["lightBleed"], False, {}, 0, 0),
 ("hemostat", "Hemostatic injector", "Hemo", 1, 1, .1, 4800, "uncommon", 0, 1, 3, ["heavyBleed"], False, {}, 0, 0),
 ("splint", "Aluminium splint", "Splint", 1, 1, .2, 2500, "common", 0, 1, 5, ["fracture"], False, {}, 0, 0),
 ("painkiller", "Painkillers", "Pills", 1, 1, .05, 1800, "common", 0, 4, 2, [], False, {"painkiller": 240}, 0, 0),
 ("medkit_small", "Small medkit", "MedS", 1, 1, .2, 3500, "common", 100, 1, 3, ["lightBleed"], False, {}, 0, 0),
 ("medkit_medium", "Medium medkit", "MedM", 2, 1, .4, 9000, "uncommon", 220, 1, 3, ["lightBleed", "heavyBleed"], False, {}, 0, 0),
 ("medkit_large", "Large trauma kit", "MedL", 2, 2, .8, 22000, "rare", 450, 1, 4, ["lightBleed", "heavyBleed", "fracture"], False, {}, 0, 0),
 ("surgical", "Surgical kit", "Surg", 2, 1, 1.0, 28000, "rare", 0, 3, 16, [], True, {}, 0, 0),
 ("stim_stamina", "Adrenal stimulant", "Adr", 1, 1, .05, 18000, "rare", 0, 1, 2, ["pain"], False, {"stimulant": 120, "painkiller": 120}, -5, -10),
 ("stim_regen", "Regen stimulant", "Regen", 1, 1, .05, 36000, "epic", 120, 1, 2, [], False, {"stimulant": 60}, -10, -15),
 ("water", "Water bottle", "Water", 1, 2, .6, 1200, "common", 0, 1, 4, ["dehydration"], False, {}, 0, 60),
 ("ration", "Ration pack", "Ration", 1, 2, .5, 1600, "common", 0, 1, 5, ["hunger"], False, {}, 60, -5),
 ("energy_drink", "Energy drink", "Drink", 1, 1, .3, 1400, "common", 0, 1, 3, [], False, {}, 15, 30),
]
for (mid, name, short, w, h, kg, price, rar, pool, uses, t, cures, restores, grants, en, wa) in M:
    cat = "food" if mid in ("water", "ration", "energy_drink") else "medical"
    iid = item(f"item.{mid}", name, short, cat, w, h, kg, price, rar)
    MEDS.append(dict(id=f"med.{mid}", itemId=iid, hpPool=pool, uses=uses, useTime=t, cures=cures, restoresDestroyed=restores, grants=grants, energy=en, hydration=wa))

# ---------------- Grenades
for (gid, name, short, kind, fuse, radius, dmg, price) in [
    ("frag", "F-1 fragmentation grenade", "F-1", "frag", 3.5, 9, 60, 9000), ("flash", "Flashbang", "Flash", "flash", 2.0, 14, 0, 5000),
    ("smoke", "Smoke grenade", "Smoke", "smoke", 1.5, 5, 0, 3500), ("impact", "Impact grenade", "Impact", "impact", 5, 6, 50, 14000)]:
    iid = item(f"item.{gid}", name, short, "grenade", 1, 1, .5, price, "uncommon" if gid != "smoke" else "common")
    GRENADES.append(dict(id=f"gren.{gid}", itemId=iid, kind=kind, fuse=fuse, radius=radius, damage=dmg))

# ---------------- Attachments (id, name, slot, fits, provides, conflicts, mods, kg, price, rarity)
AT = [
 ("ak_brake", "AK muzzle brake", "muzzle", ["ak"], None, None, {"recoil": -0.12, "ergonomics": -1}, .1, 6000, "common"),
 ("ak_supp", "AK suppressor", "muzzle", ["ak"], None, None, {"recoil": -0.08, "ergonomics": -4, "suppressor": True, "velocity": -0.02}, .5, 32000, "rare"),
 ("ar_comp", "AR compensator", "muzzle", ["ar15", "scar", "picatinny"], None, None, {"recoil": -0.1}, .1, 8000, "common"),
 ("ar_supp", "5.56 suppressor", "muzzle", ["ar15", "picatinny"], None, None, {"recoil": -0.07, "ergonomics": -3, "suppressor": True}, .45, 38000, "rare"),
 ("762_supp", "7.62 suppressor", "muzzle", ["scar", "fal", "svd", "mosin", "picatinny", "sks", "pkm"], None, None, {"recoil": -0.08, "ergonomics": -5, "suppressor": True}, .7, 52000, "epic"),
 ("pistol_supp", "9mm/.45 pistol suppressor", "muzzle", ["glock", "p226", "m1911", "mp5", "picatinny"], None, None, {"recoil": -0.05, "suppressor": True}, .2, 18000, "uncommon"),
 ("long_barrel", "Long barrel", "barrel", ["ak", "ar15"], None, None, {"accuracy": -0.15, "velocity": 0.05, "ergonomics": -4}, .4, 16000, "uncommon"),
 ("short_barrel", "Short barrel", "barrel", ["ak", "ar15"], None, None, {"accuracy": 0.15, "velocity": -0.06, "ergonomics": 4}, .2, 12000, "uncommon"),
 ("ak_rail", "AK rail handguard", "handguard", ["ak"], ["foregrip", "tactical", "optic"], None, {"ergonomics": 4}, .3, 14000, "uncommon"),
 ("ar_rail", "AR M-LOK handguard", "handguard", ["ar15"], ["foregrip", "tactical"], None, {"ergonomics": 6}, .25, 18000, "uncommon"),
 ("smg_rail", "SMG rail handguard", "handguard", ["mp5", "picatinny"], ["foregrip", "tactical"], None, {"ergonomics": 3}, .2, 10000, "common"),
 ("dmr_rail", "Marksman rail", "handguard", ["svd", "picatinny", "fal", "scar", "sks"], ["foregrip", "tactical"], None, {"ergonomics": 3}, .4, 22000, "uncommon"),
 ("vgrip", "Vertical foregrip", "foregrip", ["picatinny"], None, None, {"recoil": -0.04, "ergonomics": 3}, .1, 6000, "common"),
 ("angled", "Angled foregrip", "foregrip", ["picatinny"], None, None, {"recoil": -0.02, "ergonomics": 6}, .08, 9000, "uncommon"),
 ("ak_stock", "AK polymer stock", "stock", ["ak"], None, None, {"recoil": -0.18, "ergonomics": 2}, .3, 9000, "common"),
 ("ar_stock", "AR adjustable stock", "stock", ["ar15", "picatinny", "mp5", "scar"], None, None, {"recoil": -0.2, "ergonomics": 3}, .25, 12000, "common"),
 ("heavy_stock", "Heavy precision stock", "stock", ["ar15", "ak", "svd", "picatinny", "fal", "mosin", "m870", "pkm", "sks"], None, ["angled"], {"recoil": -0.28, "ergonomics": -5}, .8, 28000, "rare"),
 ("folding", "Folding stock", "stock", ["ak", "fal", "m870"], None, None, {"recoil": -0.1, "ergonomics": 6}, .2, 11000, "uncommon"),
 ("grip_ergo", "Ergonomic pistol grip", "pistolGrip", ["ak", "ar15", "scar", "fal"], None, None, {"ergonomics": 5}, .07, 5000, "common"),
 ("mag_ak60", "60-round AK drum", "magazine", ["ak"], None, None, {"magazineCapacity": 60, "ergonomics": -8}, .9, 30000, "rare"),
 ("mag_ar40", "40-round AR magazine", "magazine", ["ar15"], None, None, {"magazineCapacity": 40, "ergonomics": -3}, .3, 9000, "uncommon"),
 ("mag_ext9", "Extended 9mm magazine", "magazine", ["glock", "p226", "mp5"], None, None, {"magazineCapacity": 33, "ergonomics": -3}, .2, 7000, "uncommon"),
 ("mag_762_25", "25-round 7.62x51 magazine", "magazine", ["scar", "fal", "picatinny"], None, None, {"magazineCapacity": 25, "ergonomics": -2}, .35, 14000, "uncommon"),
 ("red_dot", "Red dot sight", "optic", ["picatinny", "ar15", "scar", "mp5", "m870", "ak", "val", "pkm", "sks", "fal"], None, None, {"zoom": 1.2, "ergonomics": -1}, .15, 12000, "common"),
 ("holo", "Holographic sight", "optic", ["picatinny", "ar15", "scar", "mp5", "ak", "val", "m870"], None, None, {"zoom": 1.3, "ergonomics": -1}, .3, 22000, "uncommon"),
 ("acog4", "4x combat scope", "optic", ["picatinny", "ar15", "scar", "fal", "ak", "pkm", "sks"], None, None, {"zoom": 4, "ergonomics": -3}, .5, 34000, "rare"),
 ("pso", "PSO 4x sniper scope", "optic", ["svd", "ak", "mosin", "sks"], None, None, {"zoom": 4, "ergonomics": -3}, .6, 26000, "uncommon"),
 ("scope8", "8x precision scope", "optic", ["picatinny", "mosin", "svd", "fal", "scar"], None, None, {"zoom": 8, "ergonomics": -5}, .8, 60000, "epic"),
 ("nv_scope", "Night-vision scope", "optic", ["picatinny", "ak", "svd", "mosin"], None, None, {"zoom": 3.5, "nightVision": True, "ergonomics": -6}, 1.0, 140000, "legendary"),
 ("thermal", "Thermal scope", "optic", ["picatinny", "ak", "svd", "scar"], None, None, {"zoom": 2.5, "thermal": True, "ergonomics": -6}, 1.0, 260000, "legendary"),
 ("flashlight", "Tactical flashlight", "tactical", ["picatinny", "glock", "p226", "m1911", "m870"], None, None, {"light": True}, .15, 7000, "common"),
 ("laser", "Laser/light module", "tactical", ["picatinny", "glock", "p226", "m1911"], None, None, {"light": True, "laser": True, "ergonomics": -1}, .2, 19000, "uncommon"),
]
for (aid, name, slot, fits, provides, conflicts, mods, kg, price, rar) in AT:
    iid = item(f"item.att_{aid}", name, name.split()[0][:7], "attachment", 1 if slot != "stock" else 2, 1, kg, price, rar)
    d = dict(id=f"att.{aid}", itemId=iid, name=name, slot=slot, fits=fits, mods=mods, weightKg=kg)
    if provides: d["provides"] = provides
    if conflicts: d["conflicts"] = [f"att.{c}" for c in conflicts]
    ATTACH.append(d)

# ---------------- Loot / barter / valuables / keys / intel
for (iid, name, short, cat, w, h, kg, price, rar, extra) in [
 ("bolts", "Box of bolts", "Bolts", "barter", 1, 1, .4, 2500, "common", {"maxStack": 5}),
 ("wires", "Copper wires", "Wires", "barter", 1, 1, .3, 3200, "common", {"maxStack": 5}),
 ("battery", "Car battery", "Batt", "barter", 2, 2, 12, 18000, "uncommon", {}),
 ("fuel", "Fuel canister", "Fuel", "barter", 2, 3, 10, 22000, "uncommon", {}),
 ("filter", "Water filter cartridge", "Filter", "barter", 1, 2, .5, 14000, "uncommon", {}),
 ("circuit", "Circuit board", "PCB", "barter", 1, 1, .1, 9000, "uncommon", {}),
 ("gpu", "Graphics card", "GPU", "valuable", 2, 1, .9, 180000, "legendary", {}),
 ("gold_chain", "Gold chain", "Chain", "valuable", 1, 1, .1, 32000, "rare", {}),
 ("watch", "Officer's watch", "Watch", "valuable", 1, 1, .1, 48000, "rare", {}),
 ("cash", "Bundle of old euros", "Euros", "valuable", 1, 1, .1, 15000, "uncommon", {"maxStack": 10}),
 ("lab_sample", "Sealed biological sample", "Sample", "valuable", 1, 1, .2, 60000, "epic", {}),
 ("lab_data", "Halden lab drive", "Drive", "valuable", 1, 1, .1, 90000, "epic", {}),
 ("tools", "Toolset", "Tools", "barter", 2, 2, 2.4, 16000, "uncommon", {}),
 ("tape", "Duct tape", "Tape", "barter", 1, 1, .2, 2400, "common", {"maxStack": 5}),
 ("gunpowder", "Gunpowder tin", "Powder", "barter", 1, 1, .5, 6000, "uncommon", {"maxStack": 5}),
 ("antiseptic", "Antiseptic bottle", "Antisep", "barter", 1, 1, .2, 3000, "common", {"maxStack": 5}),
 ("bio_sample", "Biological sample", "Bio", "barter", 1, 1, .2, 12000, "uncommon", {}),
 ("charge", "Breaching charge", "Charge", "barter", 1, 2, 1.5, 40000, "rare", {"desc": "Opens the sea wall breach at Grey Harbor."}),
 ("flare", "Signal flare", "Flare", "barter", 1, 1, .3, 8000, "uncommon", {}),
 ("radio_part", "Military radio module", "Radio", "barter", 2, 1, 1.0, 26000, "rare", {}),
]:
    d = dict(extra)
    stack = d.pop("maxStack", 1)
    desc = d.pop("desc", "")
    item(f"item.{iid}", name, short, cat, w, h, kg, price, rar, stack=stack, desc=desc)

KEYS = [("key_barn", "Kessel barn key"), ("key_customs", "Customs office key"), ("key_freighter", "Freighter captain's key"),
        ("key_dam", "Dam control room key"), ("key_sawmill", "Sawmill office key"), ("keycard_s9", "Station Nine service keycard"),
        ("keycard_vault", "Iron Vault red keycard"), ("keycard_lab", "Halden lab keycard"), ("key_fuel", "Fuel depot key")]
for k, name in KEYS:
    item(f"item.{k}", name, name.split()[0][:6], "key", 1, 1, .02, 25000 if "card" not in k else 90000, "rare" if "card" not in k else "epic")

QUEST_ITEMS = [("dogtag_unit", "Dog tag (Ghostline's unit)", "Engraved: 4th Recon Det."), ("convoy_schedule", "Directorate convoy schedule", ""),
               ("beacon_logs", "Beacon transmitter logs", ""), ("ostrova_codes", "Armory access codes", ""), ("tower_drive", "Station Nine broadcast drive", ""),
               ("kreel_ledger", "Kreel's ledger", "Payments from 'Halden Holdings'."), ("halden_evidence", "Halden experiment evidence", ""),
               ("unit_letter", "Letter from Sergeant Brandt", ""), ("ferryman_manifest", "Ferryman's cargo manifest", ""), ("wolf_collar", "Wolfhound's collar tag", "")]
for q, name, desc in QUEST_ITEMS:
    item(f"item.{q}", name, "Quest", "quest", 1, 1, .05, 0, "exotic", desc=desc, fleaBanned=True)

INTEL = [("doc_halden1", "Halden memo #1"), ("doc_halden2", "Halden memo #2"), ("doc_halden3", "Halden incident report"),
         ("doc_radio", "Radio operator's notes"), ("doc_directorate", "Directorate orders")]
for d, name in INTEL:
    item(f"item.{d}", name, "Doc", "info", 1, 1, .05, 20000, "rare")
