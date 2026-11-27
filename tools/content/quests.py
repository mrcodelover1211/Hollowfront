QUESTS = []

def ob(kind, text, **kw):
    d = dict(kind=kind, text=text)
    d.update(kw)
    return d
def kill(text, n, map=None, target="any", **kw): return ob("kill", text, count=n, map=map, target=target, **kw)
def extract(map, n=1): return ob("extract", f"Extract from {MAPNAME[map]}" + (f" ({n}×)" if n > 1 else ""), count=n, map=map)
def survive(map, n=1): return ob("survive", f"Survive and extract from {MAPNAME[map]}" + (f" ({n}×)" if n > 1 else ""), count=n, map=map)
def fir(item, n, text): return ob("findInRaid", text, count=n, target=item)
def hand(item, n, text): return ob("handIn", text, count=n, target=item)
def visit(map, marker, pos, text, r=8): return ob("visit", text, map=map, target=marker, pos=dict(x=pos[0], y=0, z=pos[1]), radius=r)
def boss(bid, text): return ob("killBoss", text, target=bid)
def switch(map, sid, text): return ob("useSwitch", text, map=map, target=sid)
def hideout(fac, lvl, text): return ob("hideoutLevel", text, target=fac, count=lvl)

MAPNAME = {"map.kessel": "Kessel Farmlands", "map.harbor": "Grey Harbor", "map.ridgeline": "Ridgeline Valley", "map.station9": "Station Nine",
           "map.ironvault": "Iron Vault", "map.halden": "Halden Complex"}

def q(id, trader, act, title, desc, objectives, xp, credits, items=None, requires=None, flags=None, rep=None, start=None, end=None,
      choices=None, cutscene=None, story=False, minLevel=None, requiresFlags=None, blockedByFlags=None):
    d = dict(id=id, trader=trader, act=act, title=title, description=desc, objectives=objectives,
             rewards=dict(xp=xp, credits=credits, items=[dict(itemId=i, count=c) for i, c in (items or [])], rep=rep or {trader: 0.03}, flags=flags or []))
    if requires: d["requires"] = requires
    if requiresFlags: d["requiresFlags"] = requiresFlags
    if blockedByFlags: d["blockedByFlags"] = blockedByFlags
    if minLevel: d["minLevel"] = minLevel
    if start: d["dialogueStart"] = [dict(speaker=s, text=t) for s, t in start]
    if end: d["dialogueEnd"] = [dict(speaker=s, text=t) for s, t in end]
    if choices: d["choices"] = choices
    if cutscene: d["cutscene"] = cutscene
    if story: d["story"] = True
    QUESTS.append(d)

K, H, R, S, I, X = "map.kessel", "map.harbor", "map.ridgeline", "map.station9", "map.ironvault", "map.halden"

# ---------------------------------------------------------------- ACT 1 — Back in the Zone
q("quest.mara_01", "mara", 1, "Back in the Zone", "Mara wants proof you still know which end of a rifle goes bang.",
  [survive(K)], 1500, 20000, [("item.545x39_ps", 60)], story=True, cutscene="first_extract",
  start=[("Mara Vos", "Ghostline. Thought the zone ate you."), ("Mara Vos", "Farmlands. In, out, alive. Then we talk business.")],
  end=[("Mara Vos", "Still breathing. Good. Breathing customers pay.")])
q("quest.doc_01", "doc", 1, "First Aid", "Doc's shelves are empty. Bring bandages and medkits found in the zone.",
  [fir("item.bandage", 2, "Hand in 2 bandages (found in raid)"), fir("item.medkit_small", 1, "Hand in a small medkit (found in raid)")], 1200, 15000, [("item.painkiller", 2)],
  requires=["quest.mara_01"], start=[("Doc Ilyin", "Half the zone bleeds to death because nobody carries a bandage. Help me fix that.")])
q("quest.mara_02", "mara", 1, "Pest Control", "Raiders have been hitting Mara's supply drops on the Farmlands.",
  [kill("Eliminate raiders on Kessel Farmlands", 5, K, "raider")], 2500, 30000, [("item.att_ak_brake", 1)], requires=["quest.mara_01"])
q("quest.mara_03", "mara", 1, "Old Unit", "A survivor saw a 4th Recon tag near the Kessel barns. Find it.",
  [fir("item.dogtag_unit", 1, "Find your unit's dog tag in the barn (found in raid)"), extract(K)], 3000, 25000, requires=["quest.mara_02"], story=True,
  start=[("Mara Vos", "Someone sold one of your unit's tags to a scav. Said he found it by the silo barns.")],
  end=[("Ghostline", "Brandt's tag. He was carrying the radio."), ("Mara Vos", "Then somebody heard him. Talk to Rook.")])
q("quest.sela_01", "sela", 1, "Spare Parts", "Sela needs bolts and wire to get the hideout generator running.",
  [hand("item.bolts", 3, "Hand in 3 boxes of bolts"), hand("item.wires", 2, "Hand in 2 copper wires")], 1500, 18000, [("item.fuel", 1)], requires=["quest.mara_01"])
q("quest.sela_02", "sela", 1, "Lights On", "Build the hideout generator.",
  [hideout("generator", 1, "Build the Generator (level 1)")], 2000, 20000, requires=["quest.sela_01"])
q("quest.doc_02", "doc", 1, "Fuel Depot", "The Kessel fuel depot hides Doc's old medical cache.",
  [visit(K, "fuel_depot", (95, -70), "Locate the cache at the fuel depot"), survive(K)], 2200, 22000, [("item.medkit_medium", 1)], requires=["quest.doc_01"])
q("quest.kreel_01", "kreel", 1, "Insurance Policy", "Kreel wants to show you how his business works. Bring him something worth insuring.",
  [fir("item.gold_chain", 1, "Hand in a gold chain (found in raid)")], 2000, 10000, [("item.backpack_medium", 1)], requires=["quest.mara_02"],
  start=[("Bastian Kreel", "Everything you carry out there is a bet. I simply help you win more often.")])
q("quest.rook_01", "rook", 1, "Static", "Rook heard Brandt's call sign in the noise. Plant a receiver on the Kessel silo.",
  [visit(K, "silo_top", (-40, -20), "Place a receiver at the grain silo", 6), extract(K)], 3500, 30000, requires=["quest.mara_03"], story=True,
  flags=["act2"], cutscene="beacon",
  start=[("Rook", "Heyyy, Ghostline! Big fan. Also, your sergeant's beacon is still pinging. Kind of a big deal.")],
  end=[("Rook", "Got it. The signal's coming from the coast. Grey Harbor."), ("Rook", "Welcome to Act Two, I guess. That's a joke. Mostly.")])

# ---------------------------------------------------------------- ACT 2 — Signals
q("quest.rook_02", "rook", 2, "Harbor Lights", "Find where the beacon's relay sits in Grey Harbor.",
  [visit(H, "crane_relay", (60, -120), "Find the relay on the big crane", 6), survive(H)], 4500, 45000, requires=["quest.rook_01"], requiresFlags=["act2"], story=True)
q("quest.mara_04", "mara", 2, "Container Maze", "Clear the raiders running the container stacks.",
  [kill("Eliminate raiders on Grey Harbor", 8, H, "raider")], 5000, 50000, [("item.att_holo", 1)], requires=["quest.rook_01"])
q("quest.doc_03", "doc", 2, "Samples", "Doc pays well for sealed biological samples — and won't say why.",
  [fir("item.bio_sample", 3, "Hand in 3 biological samples (found in raid)")], 4000, 60000, requires=["quest.doc_02"], rep={"doc": 0.05},
  start=[("Doc Ilyin", "Don't ask what they're for. I'm not sure I want to say it out loud.")])
q("quest.rook_03", "rook", 2, "Customs Paperwork", "The customs office holds shipping logs mentioning Brandt's beacon.",
  [fir("item.beacon_logs", 1, "Find the beacon logs in the customs office"), extract(H)], 5500, 55000, [("item.key_freighter", 1)], requires=["quest.rook_02"], story=True)
q("quest.mara_05", "mara", 2, "The Ferryman", "The Ferryman controls the docked freighter and taxes everything that floats.",
  [boss("ferryman", "Eliminate The Ferryman"), fir("item.ferryman_manifest", 1, "Recover the Ferryman's manifest")], 9000, 120000, [("item.case_ammo", 1)],
  requires=["quest.rook_03"], story=True,
  start=[("Mara Vos", "The Ferryman's been selling Directorate rifles. My rifles. Fix that.")])
q("quest.sela_03", "sela", 2, "Hull Breach", "Sela wants scrap from the freighter's engine room.",
  [hand("item.tools", 2, "Hand in 2 toolsets"), hand("item.battery", 1, "Hand in a car battery")], 4000, 40000, requires=["quest.sela_02"])
q("quest.kreel_02", "kreel", 2, "Premium Client", "Kreel wants a body-armor delivery for 'a client'.",
  [hand("item.vest_steel4", 1, "Hand in a steel plate carrier")], 5000, 50000, [("item.helmet_aramid3", 1)], requires=["quest.kreel_01"])
q("quest.rook_04", "rook", 2, "High Ground", "The beacon's second relay is up in Ridgeline Valley. Get to the radio peak.",
  [visit(R, "radio_peak", (-150, -180), "Reach the radio relay on the peak", 8), survive(R)], 6500, 65000, requires=["quest.mara_05"], story=True)
q("quest.mara_06", "mara", 2, "Hunting Party", "Wolfhound's hunters are picking off Mara's couriers on the mountain road.",
  [boss("wolfhound", "Eliminate Wolfhound"), fir("item.wolf_collar", 1, "Bring back Wolfhound's collar tag")], 10000, 140000, [("item.att_acog4", 1)], requires=["quest.rook_04"])
q("quest.doc_04", "doc", 2, "Dam Infirmary", "There was a field infirmary in the hydro dam. Turn the power back on and search it.",
  [switch(R, "dam_power", "Restore power at the dam"), visit(R, "dam_infirmary", (110, -40), "Search the dam infirmary", 6)], 6000, 70000, [("item.surgical", 1)], requires=["quest.doc_03"])
q("quest.rook_05", "rook", 2, "Convoy", "Brandt's beacon is riding in a Directorate convoy. Find the schedule at the sawmill.",
  [fir("item.convoy_schedule", 1, "Find the convoy schedule at the sawmill office"), extract(R)], 8000, 90000, requires=["quest.rook_04"], story=True,
  flags=["act3"], cutscene="convoy",
  end=[("Rook", "Convoy goes to Station Nine. The broadcast tower."), ("Rook", "Why would the Directorate need a TV station? Oh. Oh no.")])
q("quest.sela_04", "sela", 2, "Workbench", "Set up a workbench so you can stop buying everything from Mara.",
  [hideout("workbench", 1, "Build the Workbench (level 1)")], 3500, 30000, requires=["quest.sela_02"])

# ---------------------------------------------------------------- ACT 3 — The Tower
q("quest.rook_06", "rook", 3, "Station Nine", "Get inside the broadcast tower and find the studio servers.",
  [visit(S, "server_room", (10, -20), "Reach the server room", 5), survive(S)], 9000, 100000, [("item.keycard_s9", 1)], requires=["quest.rook_05"], requiresFlags=["act3"], story=True)
q("quest.rook_07", "rook", 3, "Broadcast Drive", "The tower drive holds Directorate transmissions from under Halden.",
  [fir("item.tower_drive", 1, "Find the broadcast drive"), extract(S)], 11000, 130000, requires=["quest.rook_06"], story=True,
  end=[("Rook", "They're still running experiments under Halden. Two years after the blast."), ("Rook", "And look who signs the invoices: Halden Holdings. Paid through... Kreel.")])
q("quest.doc_05", "doc", 3, "What Doc Knows", "Doc finally talks — if you bring him the Halden memos.",
  [hand("item.doc_halden1", 1, "Hand in Halden memo #1"), hand("item.doc_halden2", 1, "Hand in Halden memo #2")], 8000, 90000, requires=["quest.rook_06"], story=True,
  end=[("Doc Ilyin", "I was on the medical team. We were told it was a solvent leak."), ("Doc Ilyin", "It wasn't. They wanted it to spread.")])
q("quest.mara_07", "mara", 3, "Tower Sweep", "Directorate guards are thick in Station Nine. Thin them out.",
  [kill("Eliminate Directorate soldiers on Station Nine", 8, S, "directorate")], 10000, 110000, [("item.att_ar_supp", 1)], requires=["quest.rook_06"])
q("quest.kreel_03", "kreel", 3, "The Ledger", "Kreel's ledger is in his ferry cabin... no, wait. It's in his Station Nine office.",
  [fir("item.kreel_ledger", 1, "Find Kreel's ledger in Station Nine")], 9000, 0, requires=["quest.rook_07"], story=True, rep={"kreel": -0.1},
  start=[("Rook", "Kreel keeps an office in the tower. Don't tell him I told you."), ("Rook", "Actually tell him. I want to see his face.")])
q("quest.kreel_04", "kreel", 3, "Kreel's Offer", "Confront Kreel with the ledger.",
  [hand("item.kreel_ledger", 1, "Show Kreel the ledger")], 12000, 150000, requires=["quest.kreel_03"], story=True, cutscene="betrayal",
  choices=[dict(id="keep", text="Keep working with Kreel (cheaper insurance, Doc won't trust you)", setsFlags=["kreel_kept", "act4"], rep={"doc": -0.25, "kreel": 0.2}),
           dict(id="expose", text="Expose Kreel to the crew (insurance costs more, Doc trusts you)", setsFlags=["kreel_exposed", "act4"], rep={"doc": 0.2, "kreel": -0.3})])
q("quest.sela_05", "sela", 3, "Gas Masks", "Halden's chemical zone needs masks. Sela can modify them.",
  [hand("item.gasmask", 2, "Hand in 2 gas masks"), hand("item.filter", 2, "Hand in 2 filter cartridges")], 7000, 80000, [("item.gasmask", 1)], requires=["quest.sela_03"])
q("quest.doc_06", "doc", 3, "Medical Station", "Doc wants a proper medical station in the hideout.",
  [hideout("medstation", 2, "Upgrade the Medical station to level 2")], 6000, 60000, requires=["quest.doc_04"])
q("quest.mara_08", "mara", 3, "Rooftop", "Clear the Station Nine rooftop for a future helicopter extraction.",
  [visit(S, "rooftop", (0, 0), "Reach the tower rooftop", 6), kill("Eliminate enemies on Station Nine", 5, S)], 9000, 100000, requires=["quest.mara_07"])

# ---------------------------------------------------------------- ACT 4 — Iron Vault
q("quest.rook_08", "rook", 4, "Iron Vault", "Scout the Directorate armory base.",
  [visit(I, "command", (0, -40), "Scout the command building", 8), survive(I)], 12000, 140000, requires=["quest.kreel_04"], requiresFlags=["act4"], story=True)
q("quest.mara_09", "mara", 4, "Motor Pool", "Destroy... well, rob the Directorate motor pool.",
  [visit(I, "motor_pool", (-70, 40), "Reach the motor pool", 8), kill("Eliminate Directorate soldiers on Iron Vault", 10, I, "directorate")], 13000, 160000,
  [("item.att_mag_ar40", 2)], requires=["quest.rook_08"])
q("quest.rook_09", "rook", 4, "Ostrova", "Commander Ostrova carries the armory access codes.",
  [boss("ostrova", "Eliminate Commander Ostrova"), fir("item.ostrova_codes", 1, "Take the armory access codes")], 18000, 250000, [("item.case_keys", 1)],
  requires=["quest.rook_08"], story=True, flags=["act5"], cutscene="breach",
  end=[("Rook", "Codes are good. Halden's doors open for us now."), ("Mara Vos", "Then we go in heavy. All of us.")])
q("quest.doc_07", "doc", 4, "Antidote", "Doc thinks he can synthesize a counter-agent from Directorate lab samples.",
  [fir("item.lab_sample", 2, "Hand in 2 sealed lab samples (found in raid)")], 12000, 150000, [("item.stim_regen", 2)], requires=["quest.doc_05"], blockedByFlags=["kreel_kept"])
q("quest.kreel_05", "kreel", 4, "Business as Usual", "Kreel wants a 'gift' for Halden Holdings: Directorate armor.",
  [hand("item.vest_pe5", 1, "Hand in a polyethylene assault armor")], 12000, 200000, [("item.case_items", 1)], requires=["quest.kreel_04"], requiresFlags=["kreel_kept"])
q("quest.sela_06", "sela", 4, "Intel Center", "Build an intel center to track the Directorate.",
  [hideout("intel", 1, "Build the Intel center")], 9000, 90000, requires=["quest.sela_04"])
q("quest.mara_10", "mara", 4, "Vault Run", "The underground vault has Directorate prototypes. Mara wants one.",
  [visit(I, "vault", (40, -60), "Enter the underground vault", 6), survive(I)], 15000, 200000, [("item.hk416", 1)], requires=["quest.mara_09"])

# ---------------------------------------------------------------- ACT 5 — Halden
q("quest.rook_10", "rook", 5, "Into Halden", "The final raid. Reach the control rooms under Halden.",
  [visit(X, "control_room", (0, -80), "Reach the main control room", 8), survive(X)], 20000, 250000, requires=["quest.rook_09"], requiresFlags=["act5"], story=True)
q("quest.doc_08", "doc", 5, "The Lab", "Find what they made down there.",
  [visit(X, "lab", (80, -120), "Search the underground lab", 6), fir("item.halden_evidence", 1, "Recover the Halden experiment evidence")], 22000, 300000,
  requires=["quest.rook_10"], story=True)
q("quest.mara_11", "mara", 5, "The Director", "Director Halvorsen runs Halden. End it.",
  [boss("director", "Eliminate Director Halvorsen")], 25000, 400000, requires=["quest.rook_10"], story=True)
q("quest.rook_11", "rook", 5, "Signal Fire", "You hold the evidence. Broadcast it to the world from Station Nine — or sell it and own the zone.",
  [hand("item.halden_evidence", 1, "Hand over the Halden evidence")], 40000, 500000, requires=["quest.doc_08", "quest.mara_11"], story=True,
  choices=[dict(id="broadcast", text="Broadcast the evidence to the world", setsFlags=["ending_broadcast", "game_complete"], rep={"rook": 0.3, "doc": 0.3}),
           dict(id="power", text="Sell it and become the zone's new power", setsFlags=["ending_power", "game_complete"], rep={"kreel": 0.4, "mara": 0.1})])
q("quest.sela_07", "sela", 5, "Home", "Make the hideout worth coming back to.",
  [hideout("stash", 2, "Upgrade the Stash to level 2"), hideout("rest", 1, "Build the Rest area")], 12000, 150000, requires=["quest.sela_06"])
q("quest.mara_12", "mara", 5, "Blackout", "After everything — the zone still needs clearing. Survive a Blackout raid in Halden.",
  [survive(X, 1), kill("Eliminate Directorate soldiers in Halden", 15, X, "directorate")], 30000, 500000, [("item.axmc", 1)], requires=["quest.rook_11"])
