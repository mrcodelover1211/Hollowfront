from items import ITEMS, WEAPONS, ARMOR, ATTACH, AMMO, MEDS, GRENADES

by_id = {i["id"]: i for i in ITEMS}
RANK = ["common", "uncommon", "rare", "epic", "legendary", "exotic"]

def loyalty_for(it):
    r = RANK.index(it["rarity"])
    return min(4, 1 + max(0, r - 0) // 1) if r <= 3 else 4

def offer(iid, loyalty, limit=None, price=None, barter=None, quest=None):
    d = dict(itemId=iid, loyalty=loyalty)
    if limit: d["limit"] = limit
    if price: d["price"] = price
    if barter: d["barter"] = barter
    if quest: d["questUnlock"] = quest
    return d

def lvl(it):  # rarity → loyalty level
    return {"common": 1, "uncommon": 1, "rare": 2, "epic": 3, "legendary": 4, "exotic": 4}[it["rarity"]]

LOY = [dict(level=2, minPlayerLevel=5, minRep=0.15, minSpent=300000),
       dict(level=3, minPlayerLevel=15, minRep=0.35, minSpent=1200000),
       dict(level=4, minPlayerLevel=25, minRep=0.6, minSpent=3000000)]

mara_stock = [offer(w["itemId"], lvl(by_id[w["itemId"]]), limit=3) for w in WEAPONS if by_id[w["itemId"]]["rarity"] != "legendary"]
mara_stock += [offer(a["itemId"], lvl(by_id[a["itemId"]]), limit=600 if by_id[a["itemId"]]["rarity"] in ("common", "uncommon") else 120) for a in AMMO if a["itemId"] in by_id and a["id"] != "ammo.fragment"]
mara_stock += [offer(a["itemId"], lvl(by_id[a["itemId"]]), limit=4) for a in ATTACH if by_id[a["itemId"]]["rarity"] not in ("legendary",)]
mara_stock += [offer(g["itemId"], 1 if g["id"] != "gren.impact" else 2, limit=6) for g in GRENADES]
mara_stock += [offer("item.pkm", 4, limit=1, barter=[dict(itemId="item.gpu", count=1), dict(itemId="item.ostrova_codes", count=0)]) ]
mara_stock[-1]["barter"] = [dict(itemId="item.gpu", count=1)]

doc_stock = [offer(m["itemId"], lvl(by_id[m["itemId"]]), limit=10) for m in MEDS]
kreel_stock = [offer(a["itemId"], lvl(by_id[a["itemId"]]), limit=2) for a in ARMOR]
kreel_stock += [offer(i, l, limit=3) for i, l in [("item.rig_light", 1), ("item.rig_assault", 1), ("item.rig_armored", 2), ("item.backpack_small", 1),
                                                   ("item.backpack_medium", 2), ("item.backpack_large", 3), ("item.headset", 2)]]
rook_stock = [offer(i, l, limit=1) for i, l in [("item.key_barn", 1), ("item.key_customs", 1), ("item.key_fuel", 1), ("item.key_dam", 2), ("item.key_sawmill", 2),
                                                ("item.keycard_s9", 3), ("item.flare", 1), ("item.radio_part", 2)]]
rook_stock.append(offer("item.charge", 2, limit=1, barter=[dict(itemId="item.gunpowder", count=3), dict(itemId="item.wires", count=2)]))
rook_stock.append(offer("item.keycard_vault", 4, limit=1, quest="quest.rook_09"))
sela_stock = [offer(i, l, limit=2) for i, l in [("item.facecover", 1), ("item.gasmask", 2), ("item.case_ammo", 2), ("item.case_meds", 2), ("item.case_keys", 3),
                                                ("item.case_weapons", 3), ("item.case_items", 4), ("item.tools", 1), ("item.tape", 1), ("item.bolts", 1),
                                                ("item.wires", 1), ("item.filter", 2), ("item.fuel", 1), ("item.battery", 2), ("item.knife", 1), ("item.axe", 2)]]

TRADERS = [
 dict(id="mara", name="Mara Vos", title="Quartermaster", description="Ex-army quartermaster running guns out of a converted ferry. Dry as gunpowder.",
      buys=["weapon", "ammo", "attachment", "grenade", "magazine"], buyRate=0.52, markup=1.15, loyalty=LOY, stock=mara_stock, restockMinutes=90, portraitColor="#8C5A2B"),
 dict(id="doc", name="Doc Ilyin", title="Field medic", description="Stayed behind when everyone else ran. Pays for samples. Knows more about Halden than he says.",
      buys=["medical", "food", "barter", "valuable"], buyRate=0.55, markup=1.1, loyalty=LOY, stock=doc_stock, restockMinutes=60, portraitColor="#3C6E5A"),
 dict(id="rook", name="Rook", title="Signals", description="Sounds like a kid on the radio. Isn't. Sells keys, intel and maps.",
      buys=["key", "info", "barter", "valuable"], buyRate=0.5, markup=1.25, loyalty=LOY, stock=rook_stock, restockMinutes=120, portraitColor="#3B4F7A"),
 dict(id="kreel", name="Bastian Kreel", title="Fixer", description="Smooth, well-dressed, always has what you need. Offers insurance. Who pays him?",
      buys=["armor", "helmet", "rig", "backpack", "headset", "faceCover", "valuable"], buyRate=0.6, markup=1.2, loyalty=LOY, stock=kreel_stock, restockMinutes=90,
      insuranceRate=0.08, portraitColor="#5A2F4A"),
 dict(id="sela", name="Sela Ward", title="Tailor & mechanic", description="Fixes anything with a motor or a seam. Sells cases and hideout parts.",
      buys=["barter", "container", "faceCover", "melee", "valuable"], buyRate=0.5, markup=1.15, loyalty=LOY, stock=sela_stock, restockMinutes=120, portraitColor="#6E6A3A"),
]

def pool(cats, maxr="epic", minr="common"):
    lo, hi = RANK.index(minr), RANK.index(maxr)
    return [i for i in ITEMS if i["category"] in cats and lo <= RANK.index(i["rarity"]) <= hi and i["category"] != "quest" and i["id"] != "item.secure_pouch"]

def table(id, rolls, items, weight_fn=None, stacks=None, empty=0):
    entries = []
    for it in items:
        w = (weight_fn or (lambda x: [40, 20, 7, 2, 0.6, 0.2][RANK.index(x["rarity"])]))(it)
        e = dict(itemId=it["id"], weight=w)
        if it["maxStack"] > 1: e["count"] = [max(1, it["maxStack"] // 6), max(2, it["maxStack"] // 2)]
        entries.append(e)
    d = dict(id=id, rolls=rolls, entries=entries)
    if empty: d["emptyWeight"] = empty
    return d

LOOT = [
 table("loot.jacket", [0, 2], pool(["key", "barter", "valuable", "medical", "ammo"], "rare"), empty=30),
 table("loot.weapon_crate", [2, 4], pool(["weapon", "ammo", "attachment", "grenade"], "epic")),
 table("loot.medbox", [1, 3], pool(["medical", "food"], "epic")),
 table("loot.safe", [1, 3], pool(["valuable", "key"], "legendary", "uncommon")),
 table("loot.filing", [1, 3], pool(["info", "barter", "key", "valuable"], "rare"), empty=10),
 table("loot.pc", [0, 2], [by_id[i] for i in ["item.circuit", "item.gpu", "item.wires", "item.doc_radio", "item.doc_directorate"]], empty=20),
 table("loot.duffle", [2, 4], pool(["barter", "food", "medical", "ammo", "valuable", "grenade"], "rare")),
 table("loot.loose", [1, 1], pool(["barter", "food", "ammo", "medical"], "uncommon")),
 table("loot.lab", [1, 3], [by_id[i] for i in ["item.lab_sample", "item.lab_data", "item.bio_sample", "item.doc_halden1", "item.doc_halden2", "item.doc_halden3", "item.keycard_lab", "item.stim_regen", "item.stim_stamina"]]),
 table("loot.armory", [2, 5], pool(["weapon", "attachment", "armor", "helmet", "ammo", "grenade"], "legendary", "rare")),
 table("loot.toolbox", [1, 3], pool(["barter"], "rare")),
]
# Quest-item drops live in specific spots so they're findable.
LOOT += [dict(id=f"loot.quest_{q}", rolls=[1, 1], entries=[dict(itemId=f"item.{q}", weight=1)]) for q in
         ["dogtag_unit", "convoy_schedule", "beacon_logs", "ostrova_codes", "tower_drive", "kreel_ledger", "halden_evidence", "unit_letter", "ferryman_manifest", "wolf_collar"]]

def cost(*pairs): return [dict(itemId=f"item.{a}", count=b) for a, b in pairs]
FACILITIES = [
 dict(id="generator", name="Generator", description="Powers the other stations.", needsPower=False, levels=[
     dict(level=1, credits=50000, items=cost(("fuel", 1), ("wires", 2)), minutes=20, bonus="Power for crafting stations"),
     dict(level=2, credits=180000, items=cost(("fuel", 2), ("circuit", 2)), requires={"workbench": 1}, minutes=90, bonus="Crafting 10 % faster"),
     dict(level=3, credits=500000, items=cost(("battery", 2), ("circuit", 4)), requires={"intel": 1}, minutes=240, bonus="Crafting 20 % faster")]),
 dict(id="stash", name="Stash", description="More room for your gear.", needsPower=False, levels=[
     dict(level=1, credits=120000, items=cost(("bolts", 3)), minutes=30, bonus="Stash 10×38"),
     dict(level=2, credits=400000, items=cost(("tools", 2), ("tape", 4)), minutes=120, bonus="Stash 10×48"),
     dict(level=3, credits=1200000, items=cost(("tools", 3), ("battery", 1)), minutes=360, bonus="Stash 10×60")]),
 dict(id="medstation", name="Medical station", description="Craft medical supplies.", needsPower=True, levels=[
     dict(level=1, credits=60000, items=cost(("antiseptic", 3)), requires={"generator": 1}, minutes=30, bonus="Craft bandages and medkits"),
     dict(level=2, credits=220000, items=cost(("bio_sample", 2), ("circuit", 1)), minutes=120, bonus="Craft hemostats and surgical kits"),
     dict(level=3, credits=600000, items=cost(("lab_sample", 1)), requires={"intel": 2}, minutes=300, bonus="Craft stimulants")]),
 dict(id="workbench", name="Workbench", description="Craft ammo and attachments.", needsPower=True, levels=[
     dict(level=1, credits=80000, items=cost(("tools", 1), ("bolts", 2)), requires={"generator": 1}, minutes=30, bonus="Craft common ammo"),
     dict(level=2, credits=260000, items=cost(("gunpowder", 3), ("tools", 1)), minutes=150, bonus="Craft AP ammo and attachments"),
     dict(level=3, credits=700000, items=cost(("circuit", 3), ("gunpowder", 5)), requires={"generator": 2}, minutes=360, bonus="Craft high-tier ammo")]),
 dict(id="water", name="Water filter", description="Clean water over time.", needsPower=True, levels=[
     dict(level=1, credits=40000, items=cost(("filter", 1)), requires={"generator": 1}, minutes=20, bonus="Craft water"),
     dict(level=2, credits=150000, items=cost(("filter", 2), ("tape", 2)), minutes=90, bonus="Water + energy drinks")]),
 dict(id="intel", name="Intel center", description="Cheaper insurance, faster quest scanning.", needsPower=True, levels=[
     dict(level=1, credits=150000, items=cost(("circuit", 2), ("radio_part", 1)), requires={"generator": 1}, minutes=60, bonus="Insurance −5 %, flea fee −10 %"),
     dict(level=2, credits=450000, items=cost(("gpu", 1), ("radio_part", 1)), minutes=240, bonus="Insurance −10 %, intel crafts")]),
 dict(id="range", name="Shooting range", description="Test weapons in the hideout.", needsPower=False, levels=[
     dict(level=1, credits=60000, items=cost(("bolts", 2)), minutes=20, bonus="Practice range unlocked")]),
 dict(id="rest", name="Rest area", description="Better rest = faster recovery.", needsPower=False, levels=[
     dict(level=1, credits=50000, items=cost(("tape", 2)), minutes=20, bonus="Health regenerates between raids"),
     dict(level=2, credits=200000, items=cost(("tools", 1), ("battery", 1)), minutes=90, bonus="Skill XP +5 %")]),
 dict(id="pouch", name="Secure pouch upgrade", description="Sela can stitch you a bigger secure pouch.", needsPower=False, levels=[
     dict(level=1, credits=300000, items=cost(("tape", 5), ("bolts", 3)), minutes=60, bonus="Pouch 3×2"),
     dict(level=2, credits=900000, items=cost(("tools", 2), ("gold_chain", 2)), requires={"stash": 1}, minutes=240, bonus="Pouch 3×3")]),
]

RECIPES = [
 dict(id="r.bandage", facility="medstation", level=1, inputs=cost(("antiseptic", 1)), output="item.bandage", count=3, minutes=10),
 dict(id="r.medkit_s", facility="medstation", level=1, inputs=cost(("antiseptic", 2)), output="item.medkit_small", count=2, minutes=25),
 dict(id="r.medkit_m", facility="medstation", level=2, inputs=cost(("antiseptic", 2), ("bio_sample", 1)), output="item.medkit_medium", count=1, minutes=40),
 dict(id="r.hemostat", facility="medstation", level=2, inputs=cost(("bio_sample", 1)), output="item.hemostat", count=2, minutes=35),
 dict(id="r.surgical", facility="medstation", level=2, inputs=cost(("tools", 1), ("antiseptic", 3)), output="item.surgical", count=1, minutes=90),
 dict(id="r.stim", facility="medstation", level=3, inputs=cost(("lab_sample", 1)), output="item.stim_regen", count=2, minutes=120),
 dict(id="r.545ps", facility="workbench", level=1, inputs=cost(("gunpowder", 1), ("bolts", 1)), output="item.545x39_ps", count=60, minutes=30),
 dict(id="r.9pst", facility="workbench", level=1, inputs=cost(("gunpowder", 1)), output="item.9x19_pst", count=60, minutes=20),
 dict(id="r.545bp", facility="workbench", level=2, inputs=cost(("gunpowder", 2), ("bolts", 2)), output="item.545x39_bp", count=60, minutes=60),
 dict(id="r.m855a1", facility="workbench", level=2, inputs=cost(("gunpowder", 2), ("wires", 1)), output="item.556x45_m855a1", count=60, minutes=60),
 dict(id="r.m61", facility="workbench", level=3, inputs=cost(("gunpowder", 3), ("circuit", 1)), output="item.762x51_m61", count=40, minutes=120),
 dict(id="r.supp", facility="workbench", level=2, inputs=cost(("tools", 1), ("bolts", 3)), output="item.att_ar_supp", count=1, minutes=90),
 dict(id="r.frag", facility="workbench", level=2, inputs=cost(("gunpowder", 1), ("bolts", 1)), output="item.frag", count=2, minutes=45),
 dict(id="r.water", facility="water", level=1, inputs=cost(("filter", 1)), output="item.water", count=4, minutes=60),
 dict(id="r.drink", facility="water", level=2, inputs=cost(("filter", 1)), output="item.energy_drink", count=3, minutes=60),
 dict(id="r.intel", facility="intel", level=2, inputs=cost(("circuit", 1)), output="item.doc_radio", count=1, minutes=90),
 dict(id="r.charge", facility="workbench", level=2, inputs=cost(("gunpowder", 3), ("wires", 2)), output="item.charge", count=1, minutes=120),
]

BOSSES = [
 dict(id="ferryman", name="The Ferryman", faction="raider", weapon="wpn.saiga12", armorClass=5, health=1.6, guards=3, guardKind="raider", behaviour="anchor",
      loot=["item.key_freighter", "item.ferryman_manifest", "item.gold_chain"], spawnChance=0.6, bark="Toll's due, friend."),
 dict(id="wolfhound", name="Wolfhound", faction="raider", weapon="wpn.svd", armorClass=4, health=1.5, guards=3, guardKind="raider", behaviour="hunter",
      loot=["item.wolf_collar", "item.key_dam", "item.att_scope8"], spawnChance=0.6, bark="The valley sees you."),
 dict(id="ostrova", name="Commander Ostrova", faction="directorate", weapon="wpn.scarh", armorClass=6, health=1.8, guards=4, guardKind="directorate", behaviour="commander",
      loot=["item.ostrova_codes", "item.keycard_vault", "item.vest_ceramic6"], spawnChance=0.75, bark="Directorate! Hold the line!"),
 dict(id="director", name="Director Halvorsen", faction="directorate", weapon="wpn.pkm", armorClass=6, health=2.0, guards=5, guardKind="directorate", behaviour="commander",
      loot=["item.halden_evidence", "item.lab_data", "item.thermal" if False else "item.att_thermal"], spawnChance=1.0, bark="You should never have come back."),
]
