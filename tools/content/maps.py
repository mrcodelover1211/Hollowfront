"""Six hand-laid maps built from modular pieces. Coordinates in metres: x east, z south (north = −z)."""
import random

def V(x, z, y=0.0): return dict(x=round(x, 2), y=round(y, 2), z=round(z, 2))

class Map:
    def __init__(s, id, name, desc, size, minutes, ground, groundColor, fog, act=None, minLevel=None, seed=1):
        s.d = dict(id=id, name=name, description=desc, size=dict(x=size[0], y=size[1]), raidMinutes=minutes, groundTexture=ground,
                   groundColor=groundColor, fogColor=fog, blocks=[], buildings=[], zones=[], spawns=[], extracts=[], lootPoints=[],
                   aiSpawns=[], routes={}, switches=[])
        if act: s.d["storyAct"] = act
        if minLevel: s.d["minLevel"] = minLevel
        s.r = random.Random(seed)

    def block(s, kind, x, z, w, h, d, y=0, color=None, tex=None, mat=None, rot=None, solid=None, model=None):
        b = dict(kind=kind, pos=V(x, z, y), size=dict(x=round(w, 2), y=round(h, 2), z=round(d, 2)))
        if color: b["color"] = color
        if tex: b["texture"] = tex
        if mat: b["material"] = mat
        if rot: b["rotY"] = rot
        if solid is not None: b["solid"] = solid
        if model: b["model"] = model
        s.d["blocks"].append(b)

    def building(s, x, z, w, d, h=3.2, floors=1, doors=("s",), tex="red_brick_diff_1k", color=None, name=None, interior=False, loot=(), mat=None):
        b = dict(pos=V(x, z), size=dict(x=w, y=h, z=d), floors=floors, doors=list(doors), wallTexture=tex)
        if color: b["color"] = color
        if name: b["name"] = name
        if interior: b["interiorWalls"] = True
        if mat: b["material"] = mat
        s.d["buildings"].append(b)
        # Loot inside: spread on each floor.
        for i, (cont, table) in enumerate(loot):
            f = i % floors
            s.loot(x + s.r.uniform(-w / 2 + 1.5, w / 2 - 1.5), z + s.r.uniform(-d / 2 + 1.5, d / 2 - 1.5), cont, table, y=f * h)

    def loot(s, x, z, cont, table, y=0, locked=None):
        lp = dict(pos=V(x, z, y), container=cont, table=table)
        if locked: lp["locked"] = locked
        s.d["lootPoints"].append(lp)
        # Visual: a crate/cabinet block (non-solid so it never traps the player).
        size = {"weapon_crate": (1.2, .6, .7), "safe": (.7, .9, .6), "filing": (.6, 1.3, .6), "medbox": (.6, .4, .4), "pc": (.6, .5, .5),
                "jacket": (.5, .1, .4), "duffle": (.8, .4, .4), "body": (1.7, .3, .5), "loose": (.3, .2, .3), "toolbox": (.6, .3, .3)}.get(cont, (.8, .6, .6))
        col = {"weapon_crate": "#4F5A3A", "safe": "#3A3A3E", "filing": "#6A6E72", "medbox": "#B8B8B0", "pc": "#2A2A2E", "jacket": "#3E4A3A",
               "duffle": "#2F3A2A", "body": "#4A3A30", "loose": "#7A6A4A"}.get(cont, "#6B5433")
        s.block("loot_" + cont, x, z, size[0], size[1], size[2], y=y, color=col, solid=False)

    def containers(s, x, z, rows, cols, stack=2, gap=1.6, rot=None):
        colors = ["#7A2E22", "#2E4A6A", "#3F5E3A", "#8A6A2A", "#5A5A5A", "#6A3A5A"]
        for r in range(rows):
            for c in range(cols):
                if s.r.random() < 0.18: continue          # gaps make a maze
                h = s.r.randint(1, stack)
                for k in range(h):
                    cx, cz = (x + c * (2.6 + gap), z + r * (6.2 + gap)) if not rot else (x + r * (6.2 + gap), z + c * (2.6 + gap))
                    s.block("container", cx, cz, 2.5, 2.6, 6.1, y=k * 2.6, color=s.r.choice(colors), mat="thinMetal", rot=rot)

    def trees(s, x, z, w, d, n):
        for _ in range(n):
            tx, tz = x + s.r.uniform(-w / 2, w / 2), z + s.r.uniform(-d / 2, d / 2)
            h = s.r.uniform(7, 13)
            s.block("tree", tx, tz, 0.5, h, 0.5, color="#4A3A2A", mat="wood")

    def hill(s, x, z, w, d, layers, step=0.4, color="#4E5A3A"):
        # Stepped terraces: walkable because each step ≤ 0.45 m.
        for i in range(layers):
            f = 1 - i / layers
            s.block("hill", x, z, w * f, step * (i + 1), d * f, color=color, mat="concrete")

    def road(s, x, z, w, d, color="#3A3A38"):
        s.block("road", x, z, w, 0.03, d, color=color, solid=False)

    def fence(s, x1, z1, x2, z2, h=1.4, color="#6B5A40"):
        if abs(x2 - x1) > abs(z2 - z1): s.block("fence", (x1 + x2) / 2, z1, abs(x2 - x1), h, 0.1, color=color, mat="wood")
        else: s.block("fence", x1, (z1 + z2) / 2, 0.1, h, abs(z2 - z1), color=color, mat="wood")

    def spawn(s, x, z, side, yaw=0): s.d["spawns"].append(dict(pos=V(x, z), side=side, yaw=yaw))
    def extract(s, id, name, kind, x, z, r=6, sides=None, **kw):
        e = dict(id=id, name=name, kind=kind, pos=V(x, z), radius=r, seconds=kw.pop("seconds", 8))
        if sides: e["sides"] = sides
        e.update(kw); s.d["extracts"].append(e)
    def ai(s, kind, x, z, count=1, route=None, boss=None, zone=None):
        a = dict(pos=V(x, z), kind=kind, count=count)
        if route: a["route"] = route
        if boss: a["boss"] = boss
        if zone: a["zone"] = zone
        s.d["aiSpawns"].append(a)
    def route(s, id, pts): s.d["routes"][id] = [V(x, z) for x, z in pts]
    def zone(s, id, name, x, z, r, hot=False, gas=False):
        zd = dict(id=id, name=name, center=V(x, z), radius=r)
        if hot: zd["hot"] = True
        if gas: zd["gasMask"] = True
        s.d["zones"].append(zd)
    def switch(s, id, name, x, z): s.d["switches"].append(dict(id=id, name=name, pos=V(x, z)))
    def scatter_loot(s, cx, cz, w, d, n, cont="loose", table="loot.loose"):
        for _ in range(n): s.loot(cx + s.r.uniform(-w / 2, w / 2), cz + s.r.uniform(-d / 2, d / 2), cont, table)

MAPS = []

# ===================================================== 1. KESSEL FARMLANDS (starter, 400 × 400)
m = Map("map.kessel", "Kessel Farmlands", "Fields, barns and a grain silo on the peninsula's soft edge. Low-tier loot, a good place to relearn the basics.",
        (400, 400), 25, "brown_mud_leaves_diff_1k", "#4A4A32", "#8A8A80", act=1, seed=11)
m.road(0, 0, 8, 400); m.road(0, 60, 400, 7)
# farmhouse cluster (centre-west)
for i, (x, z) in enumerate([(-60, 40), (-80, 70), (-45, 80)]):
    m.building(x, z, 10, 8, floors=2 if i == 0 else 1, doors=("s", "e"), tex="red_brick_diff_1k", name="Farmhouse",
               loot=[("jacket", "loot.jacket"), ("medbox", "loot.medbox"), ("duffle", "loot.duffle")], interior=i == 0)
# barns by the silo (quest: dog tag)
m.building(-30, -30, 18, 26, h=6, doors=("s", "n"), tex=None, color="#6A3020", name="Big barn", mat="wood",
           loot=[("toolbox", "loot.toolbox"), ("duffle", "loot.duffle")])
m.building(-5, -45, 14, 10, h=5, doors=("w",), color="#6A3020", name="Small barn", mat="wood", loot=[("jacket", "loot.jacket")])
m.loot(-28, -36, "duffle", "loot.quest_dogtag_unit")
m.block("silo", -40, -20, 8, 12, 8, color="#8A8A82", tex="rusty_metal_diff_1k", mat="metal")
# External staircase: 30 steps × 0.4 m up the east side to a catwalk on the silo roof.
for i in range(30): m.block("floor", -34.5, -6 - i * 0.6, 1.4, 0.4 * (i + 1), 0.62, color="#55524C")
m.block("floor", -36, -23.5, 4, 12.0, 3, color="#55524C")
# fuel depot (east)
m.building(95, -70, 16, 12, doors=("w",), tex="rusty_metal_diff_1k", name="Depot office", loot=[("filing", "loot.filing"), ("safe", "loot.safe")])
for i in range(4): m.block("tank", 115, -90 + i * 9, 6, 5, 6, color="#8C8C80", mat="metal", tex="rusty_metal_diff_1k")
m.loot(100, -60, "toolbox", "loot.toolbox", locked="item.key_fuel")
# fields with tree lines and fences
m.trees(-150, -120, 60, 200, 45); m.trees(150, 100, 80, 160, 40); m.trees(60, -160, 200, 30, 30)
m.fence(-120, 20, -20, 20); m.fence(20, 100, 140, 100); m.fence(30, -10, 30, -120)
for x in range(-160, 170, 40): m.block("haybale", x + m.r.uniform(-8, 8), 140 + m.r.uniform(-10, 10), 2, 1.5, 2, color="#B8A060", mat="foliage")
m.hill(150, -150, 70, 60, 6)
m.scatter_loot(0, 0, 300, 300, 18)
m.loot(-70, 45, "weapon_crate", "loot.weapon_crate")
m.zone("silo", "Silo barns", -30, -30, 40, hot=True); m.zone("depot", "Fuel depot", 100, -75, 30)
m.spawn(-170, 170, "south", 0.6); m.spawn(170, 170, "south", -0.6); m.spawn(0, 185, "south", 0)
m.spawn(-170, -170, "north", 2.5); m.spawn(170, -150, "north", -2.5)
m.extract("ext.k_gate", "North road gate", "alwaysOpen", 0, -192, sides=["south"])
m.extract("ext.k_ford", "River ford", "alwaysOpen", -190, 60, sides=["north", "south"])
m.extract("ext.k_tractor", "Tractor ride (paid)", "paid", 120, 160, r=5, cost=4000)
m.extract("ext.k_south", "South fields", "alwaysOpen", 0, 192, sides=["north"])
m.extract("ext.k_culvert", "Culvert (may be available)", "random", 185, -10, chance=0.6)
m.route("farm_loop", [(-60, 30), (-20, -10), (-20, -60), (40, -40), (40, 30)])
m.route("depot", [(80, -60), (110, -100), (130, -60)])
m.ai("raider", -50, 50, 3, route="farm_loop"); m.ai("raider", 100, -70, 2, route="depot"); m.ai("raider", -30, -30, 3)
m.ai("raider", 120, 120, 2); m.ai("rivalOperator", -150, -100, 2); m.ai("rivalOperator", 150, 0, 2)
MAPS.append(m)

# ===================================================== 2. GREY HARBOR (large, 560 × 520)
m = Map("map.harbor", "Grey Harbor", "A frozen cargo port: container mazes, cranes, warehouses and a docked freighter full of high-value loot. The Ferryman collects his toll here.",
        (560, 520), 30, "concrete_floor_diff_1k", "#5A5A58", "#7A8088", act=2, minLevel=5, seed=22)
m.block("sea", 0, -230, 560, 0.05, 60, color="#1E2A33", solid=False)
m.block("seawall", 0, -200, 560, 3, 2, color="#55524C")
m.block("pier", 60, -170, 40, 1.2, 60, color="#4A4740")
m.containers(-180, -120, 6, 10, stack=3); m.containers(20, -60, 5, 8, stack=3); m.containers(-140, 60, 4, 8, stack=2, rot=90)
for i, x in enumerate([-60, 60, 160]):        # cranes: legs + boom + climbable step tower
    for dx in (-6, 6):
        for dz in (-6, 6): m.block("crane_leg", x + dx, -150 + dz, 1, 30, 1, color="#B8862A", mat="metal")
    m.block("crane_boom", x, -165, 4, 2, 70, y=30, color="#B8862A", mat="metal")
    # Climbable stair tower beside the crane: 22 steps to an 8.8 m platform.
    for st in range(22): m.block("floor", x + 9, -130 - st * 0.7, 1.4, 0.4 * (st + 1), 0.72, color="#B8862A", mat="metal")
    m.block("floor", x + 4, -146.5, 12, 8.8, 3, color="#B8862A", mat="metal")
# Freighter: multi-deck hull with interior
m.block("hull", 60, -175, 24, 9, 90, color="#3A2A22", tex="rusty_metal_diff_1k", mat="metal", solid=False)
m.building(60, -175, 20, 80, h=3.0, floors=3, doors=("s", "n"), tex="rusty_metal_diff_1k", name="Freighter", mat="metal", interior=True,
           loot=[("weapon_crate", "loot.weapon_crate"), ("safe", "loot.safe"), ("duffle", "loot.duffle"), ("medbox", "loot.medbox"), ("filing", "loot.filing"), ("weapon_crate", "loot.armory")])
m.loot(60, -210, "safe", "loot.quest_ferryman_manifest", y=6)
m.loot(56, -140, "safe", "loot.safe", y=6, locked="item.key_freighter")
# warehouses, customs office, fish market
for i, (x, z) in enumerate([(-200, 150), (-120, 160), (100, 140), (190, 120)]):
    m.building(x, z, 30, 22, h=7, doors=("s", "n"), tex="concrete_floor_diff_1k", color="#6A6A66", name="Warehouse",
               loot=[("duffle", "loot.duffle"), ("toolbox", "loot.toolbox"), ("weapon_crate", "loot.weapon_crate")])
m.building(180, -20, 22, 14, floors=3, doors=("w", "s"), name="Customs office", interior=True,
           loot=[("filing", "loot.filing"), ("pc", "loot.pc"), ("safe", "loot.safe"), ("jacket", "loot.jacket")])
m.loot(184, -24, "filing", "loot.quest_beacon_logs", y=6.4, locked="item.key_customs")
m.building(-40, 120, 26, 16, h=5, doors=("s", "e", "w"), color="#5A6E6A", name="Fish market", loot=[("medbox", "loot.medbox"), ("loose", "loot.loose")])
m.block("rail", -240, 50, 4, 0.2, 380, color="#3A3530", solid=False)
for i in range(6): m.block("wagon", -240, -100 + i * 22, 3, 3.5, 16, color="#5A3A2A", mat="thinMetal")
m.scatter_loot(0, 0, 450, 400, 25)
m.zone("freighter", "Freighter", 60, -175, 50, hot=True); m.zone("customs", "Customs", 180, -20, 30, hot=True)
m.spawn(-260, 240, "west", 0.8); m.spawn(-260, 0, "west", 1.5); m.spawn(260, 240, "east", -0.8); m.spawn(260, 60, "east", -1.4)
m.extract("ext.h_boat", "Smuggler boat (paid)", "paid", -150, -195, r=6, cost=12000)
m.extract("ext.h_rail", "Rail yard", "alwaysOpen", -250, -150, sides=["east"])
m.extract("ext.h_breach", "Sea wall breach", "conditional", 230, -195, requiresItem="item.charge")
m.extract("ext.h_gate", "Port gate", "alwaysOpen", 260, 240, sides=["west"])
m.extract("ext.h_south", "Southern fence (may be available)", "random", 0, 255, chance=0.5)
m.route("docks", [(-60, -140), (60, -140), (160, -140), (160, -60), (-60, -60)])
m.route("warehouses", [(-200, 130), (-120, 130), (100, 120), (190, 100)])
m.ai("boss", 60, -175, 1, boss="ferryman"); m.ai("raider", -100, -80, 4, route="docks"); m.ai("raider", 0, 140, 3, route="warehouses")
m.ai("raider", 180, -20, 3); m.ai("directorate", -200, 150, 2); m.ai("rivalOperator", -200, -50, 2); m.ai("rivalOperator", 200, 200, 3)
MAPS.append(m)

# ===================================================== 3. RIDGELINE VALLEY (large, open, 600 × 600)
m = Map("map.ridgeline", "Ridgeline Valley", "A mountain valley with a village, a sawmill, a hydro dam and a radio relay on the peak. Long sightlines — Wolfhound's hunting ground.",
        (600, 600), 35, "brown_mud_leaves_diff_1k", "#3E4A32", "#9AA0A8", act=2, minLevel=8, seed=33)
m.hill(-150, -180, 160, 160, 14, step=0.42, color="#5A5E52")          # radio peak
m.block("tower", -150, -180, 2, 30, 2, y=5.9, color="#8A8A8A", mat="metal")
m.block("relay_hut", -140, -180, 4, 3, 4, y=5.9, color="#6A6A62")
m.hill(200, 200, 180, 140, 8, color="#4A5A3A"); m.hill(-220, 180, 140, 160, 7, color="#4A5A3A")
m.road(0, 0, 9, 600); m.road(-60, -260, 300, 8)
# village
for i in range(9):
    x, z = -40 + (i % 3) * 28, 40 + (i // 3) * 26
    m.building(x, z, 10, 9, floors=1 + (i % 2), doors=("s",), tex="red_brick_diff_1k", name="Village house",
               loot=[("jacket", "loot.jacket"), ("medbox", "loot.medbox")])
m.building(30, 90, 12, 18, h=8, doors=("s",), color="#7A7A70", name="Church", loot=[("safe", "loot.safe")])
# sawmill (vehicle extract)
m.building(170, -40, 34, 20, h=8, doors=("w", "e"), color="#6B5433", mat="wood", name="Sawmill", loot=[("toolbox", "loot.toolbox"), ("duffle", "loot.duffle")])
m.building(150, -70, 10, 8, doors=("s",), color="#6B5433", mat="wood", name="Sawmill office", loot=[("filing", "loot.filing")])
m.loot(150, -72, "filing", "loot.quest_convoy_schedule", locked="item.key_sawmill")
for i in range(8): m.block("logs", 190 + (i % 4) * 5, -10 + (i // 4) * 6, 4, 1.5, 12, color="#5A4030", mat="wood")
# hydro dam with interior
m.block("dam_wall", 110, -100, 120, 25, 12, color="#7A7A72", tex="concrete_floor_diff_1k")
m.block("reservoir", 110, -150, 140, 0.05, 80, color="#22303A", solid=False)
m.building(110, -40, 30, 16, floors=2, doors=("s", "n"), tex="concrete_floor_diff_1k", name="Dam interior", interior=True,
           loot=[("medbox", "loot.medbox"), ("pc", "loot.pc"), ("safe", "loot.safe"), ("weapon_crate", "loot.weapon_crate")])
m.switch("dam_power", "Dam power breaker", 100, -36)
m.trees(-200, 0, 150, 300, 120); m.trees(220, -200, 140, 160, 70); m.trees(0, 230, 300, 100, 60)
m.scatter_loot(0, 0, 500, 500, 20)
m.zone("village", "Village", -10, 70, 60); m.zone("dam", "Hydro dam", 110, -60, 45, hot=True); m.zone("peak", "Radio peak", -150, -180, 50)
m.spawn(-280, 280, "south", 0.7); m.spawn(280, 280, "south", -0.7); m.spawn(-280, -100, "west", 1.6); m.spawn(280, -260, "east", -2.2)
m.extract("ext.r_tunnel", "Dam tunnel", "conditional", 170, -100, requiresSwitch="dam_power")
m.extract("ext.r_pass", "Mountain pass", "alwaysOpen", -60, -292, sides=["south", "east"])
m.extract("ext.r_truck", "Sawmill logging truck", "vehicle", 200, -60, r=6, cost=8000, departsAt=900)
m.extract("ext.r_south", "Valley road south", "alwaysOpen", 0, 292, sides=["west", "east"])
m.extract("ext.r_cabin", "Hunter's cabin (may be available)", "random", -270, 60, chance=0.5)
m.route("hunt", [(-100, -100), (-150, -140), (-60, -200), (0, -120), (60, 0), (-40, 60)])
m.route("village", [(-40, 40), (16, 40), (16, 92), (-40, 92)])
m.ai("boss", -60, -150, 1, boss="wolfhound", route="hunt"); m.ai("raider", -10, 70, 4, route="village"); m.ai("raider", 170, -40, 3)
m.ai("directorate", 110, -40, 3); m.ai("rivalOperator", 220, 200, 3); m.ai("rivalOperator", -220, 180, 2); m.ai("raider", -150, -180, 2)
MAPS.append(m)

# ===================================================== 4. STATION NINE (medium, vertical, 300 × 300)
m = Map("map.station9", "Station Nine", "The broadcast tower complex: studios, server rooms and offices stacked over an underground car park. Close quarters, many floors.",
        (300, 300), 25, "concrete_floor_diff_1k", "#4A4A48", "#606870", act=3, minLevel=12, seed=44)
m.building(0, 0, 40, 36, h=3.4, floors=8, doors=("s", "n", "e", "w"), tex="concrete_floor_diff_1k", color="#6E7278", name="Broadcast tower", interior=True,
           loot=[("pc", "loot.pc"), ("filing", "loot.filing"), ("safe", "loot.safe"), ("medbox", "loot.medbox"), ("jacket", "loot.jacket"),
                 ("pc", "loot.pc"), ("weapon_crate", "loot.weapon_crate"), ("filing", "loot.filing")])
m.block("antenna", 0, 0, 3, 60, 3, y=27.2, color="#AA3333", mat="metal")
m.loot(10, -20, "pc", "loot.quest_tower_drive", y=3.4 * 3)
m.loot(-12, 10, "filing", "loot.quest_kreel_ledger", y=3.4 * 5, locked="item.keycard_s9")
m.loot(14, 14, "pc", "loot.pc", y=3.4 * 6, locked="item.keycard_s9")
m.building(-80, 40, 30, 24, h=4, floors=2, doors=("e", "s"), color="#5A5E64", name="Studios", interior=True, loot=[("pc", "loot.pc"), ("duffle", "loot.duffle"), ("jacket", "loot.jacket")])
m.building(80, -50, 26, 20, h=3.4, floors=3, doors=("w",), color="#5A5E64", name="Offices", interior=True, loot=[("filing", "loot.filing"), ("safe", "loot.safe"), ("pc", "loot.pc")])
m.block("parking_ramp", 0, 90, 12, 0.03, 40, color="#2A2A2A", solid=False)
m.building(0, 110, 60, 30, h=3, doors=("n", "s"), color="#3A3A3A", name="Car park", loot=[("duffle", "loot.duffle"), ("toolbox", "loot.toolbox")])
for i in range(10): m.block("car", -40 + i * 9, 60 + (i % 2) * 8, 2, 1.5, 4.5, color=["#5A2A2A", "#2A3A5A", "#4A4A4A"][i % 3], mat="thinMetal")
m.containers(80, 60, 3, 4, stack=2)
m.scatter_loot(0, 0, 250, 250, 12)
m.zone("tower", "Broadcast tower", 0, 0, 30, hot=True)
m.spawn(-140, 140, "south", 0.7); m.spawn(140, 140, "south", -0.7); m.spawn(-140, -140, "north", 2.4); m.spawn(140, -140, "north", -2.4)
m.extract("ext.s_ramp", "Parking ramp", "alwaysOpen", 0, 145, sides=["north"])
m.extract("ext.s_heli", "Roof helicopter", "alwaysOpen", 0, 0, r=6, storyOnly=True)
m.extract("ext.s_tunnel", "Service tunnel", "conditional", -140, 0, requiresItem="item.keycard_s9")
m.extract("ext.s_north", "North fence", "alwaysOpen", 0, -145, sides=["south"])
m.extract("ext.s_van", "Courier van (paid)", "paid", 140, 0, cost=9000)
m.route("perimeter", [(-60, -60), (60, -60), (60, 60), (-60, 60)])
m.ai("directorate", 0, 0, 4); m.ai("directorate", -80, 40, 3, route="perimeter"); m.ai("directorate", 80, -50, 3)
m.ai("raider", 0, 110, 3); m.ai("rivalOperator", -120, -100, 2); m.ai("rivalOperator", 120, 100, 2)
MAPS.append(m)

# ===================================================== 5. IRON VAULT (medium, hard, 360 × 360)
m = Map("map.ironvault", "Iron Vault", "The Directorate armory base: barracks, a motor pool, the command building and an underground vault with the best weapons in the zone.",
        (360, 360), 25, "concrete_floor_diff_1k", "#4E4E4A", "#6A6E70", act=4, minLevel=18, seed=55)
for x in range(-170, 171, 20): m.block("wall", x, -170, 20, 4, 1, color="#4A4A46", tex="concrete_floor_diff_1k")
for i in range(6):
    m.building(-110 + (i % 3) * 35, -100 + (i // 3) * 30, 24, 12, doors=("s",), color="#555A50", name="Barracks",
               loot=[("jacket", "loot.jacket"), ("weapon_crate", "loot.weapon_crate"), ("medbox", "loot.medbox")])
m.building(0, -40, 36, 28, h=3.6, floors=3, doors=("s", "e", "w"), color="#3E4248", name="Command building", interior=True,
           loot=[("filing", "loot.filing"), ("safe", "loot.safe"), ("pc", "loot.pc"), ("weapon_crate", "loot.armory")])
m.building(40, -60, 18, 14, h=3, doors=("s",), color="#2E2E30", name="Vault entrance", loot=[("weapon_crate", "loot.armory"), ("weapon_crate", "loot.armory"), ("safe", "loot.safe")])
m.loot(44, -64, "weapon_crate", "loot.armory", locked="item.keycard_vault"); m.loot(36, -64, "safe", "loot.safe", locked="item.keycard_vault")
m.building(-70, 40, 40, 26, h=6, doors=("e", "w", "s"), color="#4A4A44", name="Motor pool", loot=[("toolbox", "loot.toolbox"), ("duffle", "loot.duffle")])
for i in range(6): m.block("apc", -110 + i * 14, 80, 3, 2.6, 7, color="#3E4A36", mat="metal")
for (x, z) in [(-150, -150), (150, -150), (150, 150), (-150, 150)]: m.block("watchtower", x, z, 4, 8, 4, color="#5A5048", mat="wood")
m.containers(80, 40, 3, 5, stack=2)
m.hill(130, 120, 60, 60, 5)
m.scatter_loot(0, 0, 300, 300, 14)
m.zone("command", "Command", 0, -40, 40, hot=True); m.zone("vault", "Vault", 40, -60, 20, hot=True)
m.spawn(-170, 160, "south", 0.7); m.spawn(170, 160, "south", -0.7); m.spawn(0, 172, "south", 0)
m.extract("ext.i_gate", "Motor pool gate", "conditional", -130, 70, noBackpack=True)
m.extract("ext.i_pipe", "Drainage pipe", "alwaysOpen", 170, -40, sides=["south"])
m.extract("ext.i_truck", "Armored truck (paid)", "paid", -20, 165, cost=20000)
m.extract("ext.i_breach", "Fence breach (may be available)", "random", -170, -60, chance=0.45)
m.route("patrolA", [(-120, -120), (120, -120), (120, 0), (-120, 0)])
m.route("patrolB", [(-100, 20), (0, 20), (60, 60), (-60, 100)])
m.ai("boss", 0, -40, 1, boss="ostrova"); m.ai("directorate", -80, -90, 4, route="patrolA"); m.ai("directorate", -70, 40, 4, route="patrolB")
m.ai("directorate", 40, -60, 3); m.ai("directorate", 100, 100, 3); m.ai("rivalOperator", -140, 120, 3)
MAPS.append(m)

# ===================================================== 6. HALDEN COMPLEX (final, large, 560 × 560)
m = Map("map.halden", "Halden Complex", "The petrochemical plant where it all began: refinery towers, pipe bridges, control rooms, labs and a chemical zone that needs a gas mask.",
        (560, 560), 35, "concrete_floor_diff_1k", "#3E3A34", "#6A5A4A", act=5, minLevel=24, seed=66)
for i in range(10):
    x, z = -180 + (i % 5) * 70, -160 + (i // 5) * 90
    m.block("refinery", x, z, 10, 28 + (i % 3) * 8, 10, color="#7A7468", tex="rusty_metal_diff_1k", mat="metal")
    m.block("pipe", x + 35, z, 60, 1.5, 1.5, y=8, color="#8A6A3A", mat="metal")
for i in range(6): m.block("pipe_bridge", -150 + i * 60, 40, 3, 1, 120, y=6, color="#8A6A3A", mat="metal")
m.building(0, -80, 40, 30, h=3.6, floors=2, doors=("s", "n", "e"), color="#4A4A48", name="Main control room", interior=True,
           loot=[("pc", "loot.pc"), ("filing", "loot.filing"), ("safe", "loot.safe"), ("medbox", "loot.medbox")])
m.building(80, -120, 34, 26, h=3.4, floors=2, doors=("w",), color="#D8D8D0", name="Underground lab", interior=True,
           loot=[("medbox", "loot.lab"), ("pc", "loot.lab"), ("filing", "loot.lab"), ("safe", "loot.lab")])
m.loot(84, -124, "safe", "loot.quest_halden_evidence", y=3.4, locked="item.keycard_lab")
m.zone("chem", "Chemical zone", 150, 100, 70, hot=True, gas=True)
for i in range(12): m.block("drum", 120 + (i % 4) * 12, 80 + (i // 4) * 14, 0.6, 0.9, 0.6, color="#A8A020", mat="thinMetal")
m.building(150, 100, 30, 20, h=5, doors=("w", "s"), color="#5A5A40", name="Chemical storage", loot=[("weapon_crate", "loot.armory"), ("medbox", "loot.lab")])
m.building(-160, 160, 40, 24, h=7, doors=("n", "e"), color="#555550", name="Maintenance hall", loot=[("toolbox", "loot.toolbox"), ("duffle", "loot.duffle")])
m.building(-60, 150, 20, 14, floors=2, doors=("n",), color="#555550", name="Admin", interior=True, loot=[("filing", "loot.filing"), ("pc", "loot.pc")])
m.containers(100, 180, 3, 6, stack=2)
m.block("crater", -40, -200, 50, 0.05, 50, color="#1E1A16", solid=False)
m.scatter_loot(0, 0, 450, 450, 20)
m.zone("control", "Control room", 0, -80, 35, hot=True); m.zone("lab", "Lab", 80, -120, 30, hot=True)
m.spawn(-260, 260, "south", 0.7); m.spawn(260, 260, "south", -0.7); m.spawn(0, 270, "south", 0)
m.extract("ext.x_gate", "South gate", "alwaysOpen", 200, 270, sides=["south"])
m.extract("ext.x_rail", "Rail spur", "alwaysOpen", -270, 0, sides=["south"])
m.extract("ext.x_heli", "Evac helicopter (paid)", "paid", 0, 240, cost=30000)
m.extract("ext.x_sewer", "Sewer outflow (may be available)", "random", 270, -100, chance=0.5)
m.route("plant", [(-150, -120), (-10, -120), (60, -40), (-60, 0), (-150, 40)])
m.route("chem", [(110, 70), (180, 80), (180, 130), (120, 130)])
m.ai("boss", 0, -80, 1, boss="director"); m.ai("directorate", -100, -100, 4, route="plant"); m.ai("directorate", 80, -120, 4)
m.ai("directorate", 150, 100, 3, route="chem"); m.ai("directorate", -160, 160, 3); m.ai("rivalOperator", -200, 0, 3); m.ai("rivalOperator", 200, 180, 3)
MAPS.append(m)
