"""Cutscene timelines. Environments are built procedurally by the renderer (see CutsceneEnvironment.swift)."""
def V(x, y, z): return dict(x=x, y=y, z=z)
def cam(t, pos, look, fov=55, ease="inOutQuad", shake=0): return dict(t=t, pos=V(*pos), lookAt=V(*look), fov=fov, ease=ease, shake=shake)
def key(t, pos, yaw=0, pose="stand", ease="linear"): return dict(t=t, pos=V(*pos), yaw=yaw, pose=pose, ease=ease)
def actor(id, kind, keys, color=None, size=None, armband=False):
    a = dict(id=id, kind=kind, keys=keys)
    if color: a["color"] = color
    if size: a["size"] = V(*size)
    if armband: a["armband"] = True
    return a
def sub(t, speaker, text, d=3.5, voice=1.0, radio=False): return dict(t=t, type="radio" if radio else "subtitle", speaker=speaker, text=text, duration=d, voice=voice)
def ev(t, type, **kw): d = dict(t=t, type=type); d.update(kw); return d

VOICE = {"Pilot": 0.85, "Rook": 1.35, "Mara Vos": 1.05, "Doc Ilyin": 0.8, "Bastian Kreel": 0.95, "Sela Ward": 1.15, "Ghostline": 0.9, "Brandt": 0.75,
         "Directorate": 0.7, "Ostrova": 0.9, "Halvorsen": 0.7, "Radio": 1.0}
def S(t, who, text, d=3.5, radio=False): return sub(t, who, text, d, VOICE.get(who, 1.0), radio)

CUTSCENES = []

CUTSCENES.append(dict(id="intro", title="Intro", duration=46, letterbox=True, environment="night_sea", music="drone",
  camera=[cam(0, (0, 60, 260), (0, 20, 0), 50), cam(8, (10, 40, 140), (0, 25, 0), 55, shake=0.15), cam(16, (-6, 34, 40), (0, 30, -400), 45, shake=0.2),
          cam(24, (4, 31, 0), (0, 10, -300), 60, shake=0.35), cam(30, (14, 12, -60), (0, 8, -80), 65, shake=0.6), cam(34, (8, 4, -100), (0, 2, -110), 70, shake=1.2),
          cam(38, (3, 1.7, -112), (0, 1.5, -130), 60, shake=0.3), cam(46, (0, 2.5, -105), (0, 6, -250), 50)],
  actors=[actor("heli", "helicopter", [key(0, (0, 30, 200), 0), key(24, (0, 30, 0), 0), key(31, (0, 15, -80), 0.2), key(34, (2, 1, -110), 0.6, ease="inQuad"), key(46, (2, 0.5, -112), 0.7)]),
          actor("halden_fire", "fire", [key(0, (120, 0, -600))], size=(60, 80, 60)), actor("halden_tower1", "tower", [key(0, (80, 0, -620))], size=(12, 70, 12)),
          actor("halden_tower2", "tower", [key(0, (150, 0, -640))], size=(10, 55, 10)), actor("ghost", "human", [key(37, (3, 0, -114), 3.1, "crouch"), key(42, (3, 0, -118), 3.1, "stand"), key(46, (3, 0, -122), 3.1, "run")], color="#3A3E36")],
  events=[ev(0, "fade", value=0, duration=3), S(3, "Radio", "...sector four is dark... repeat, sector four...", 3.5, True), S(8, "Pilot", "Varask Peninsula. Two minutes.", 3),
          S(12, "Pilot", "That glow on the horizon? That's Halden. Still burning after two years.", 4.5), S(18, "Ghostline", "I know what it is.", 2.5),
          S(22, "Pilot", "Directorate air defence is up. I'm going low.", 3), ev(27, "sound", text="alarm"), S(27, "Pilot", "Lock on! Hold on!", 2.5),
          ev(30, "flash", duration=0.4), ev(30, "explosion", pos=V(-10, 25, -60), duration=0.6), ev(31, "shake", value=1.0, duration=3),
          S(31, "Pilot", "We're hit! Going down!", 2.5), ev(34, "explosion", pos=V(2, 1, -110), duration=0.8), ev(34, "fade", value=1, duration=0.2),
          ev(35.5, "fade", value=0, duration=1.5), S(38, "Ghostline", "...Still breathing. Good.", 3), S(41, "Rook", "Whoa, you're alive! Okay. Head for the ferry. Mara's waiting.", 4, True),
          ev(43, "title", text="HOLLOW FRONT", duration=3)]))

CUTSCENES.append(dict(id="first_extract", title="First Extraction", duration=18, letterbox=True, environment="farm_dusk",
  camera=[cam(0, (6, 2, 10), (0, 1.5, -20), 60, shake=0.4), cam(5, (3, 1.6, -4), (0, 1.5, -30), 55, shake=0.5), cam(9, (-6, 3, -24), (0, 1, -30), 45),
          cam(13, (0, 6, -14), (0, 0, -30), 50), cam(18, (0, 8, -10), (0, 0, -30), 50)],
  actors=[actor("ghost", "human", [key(0, (0, 0, 6), 3.14, "run"), key(8, (0, 0, -28), 3.14, "run"), key(9, (0, 0, -30), 3.14, "crouch")], color="#3A3E36"),
          actor("flare", "flare", [key(0, (0, 0, -32))]), actor("raider1", "human", [key(0, (-25, 0, 12), 2.0, "aim"), key(10, (-14, 0, -6), 2.4, "run")], color="#5A5440")],
  events=[S(0.5, "Rook", "Flare's lit. Get in the zone and hold it!", 3, True), ev(2, "muzzle", target="raider1"), ev(4, "muzzle", target="raider1"),
          ev(9, "title", text="EXTRACTING  8", duration=1), ev(10, "title", text="EXTRACTING  6", duration=1), ev(11, "slowmo", value=0.4, duration=1.5),
          ev(12, "title", text="EXTRACTING  4", duration=1), ev(14, "title", text="EXTRACTING  2", duration=1), ev(15.5, "fade", value=1, duration=1),
          S(16, "Mara Vos", "Welcome back to the ferry, Ghostline. Try not to bleed on the deck.", 2.5)]))

CUTSCENES.append(dict(id="beacon", title="Rook's Beacon", duration=20, letterbox=True, environment="radio_room",
  camera=[cam(0, (0, 1.6, 3), (0, 1.2, 0), 50), cam(6, (1.2, 1.3, 1.2), (0, 1.1, 0), 35), cam(11, (0, 80, 60), (0, 0, -80), 55), cam(17, (60, 25, -120), (60, 0, -170), 40), cam(20, (60, 15, -140), (60, 0, -170), 30)],
  actors=[actor("rook", "human", [key(0, (0, 0, 0), 0, "radio")], color="#3B4F7A"), actor("ghost", "human", [key(0, (1.4, 0, 1.2), -0.8, "stand")], color="#3A3E36"),
          actor("signal", "flare", [key(0, (60, 0, -170))])],
  events=[ev(0, "static", value=0.6, duration=6), S(1, "Rook", "Listen. Under the static. That's a 4th Recon beacon pattern.", 4),
          S(5.5, "Brandt", "...Ghostline... if you hear this... the convoy... don't trust...", 4, True), ev(5.5, "static", value=0.9, duration=4),
          S(10, "Ghostline", "That's Brandt's voice.", 2.5), ev(11, "mapZoom", duration=6), S(12, "Rook", "Triangulating... the coast. Grey Harbor.", 4),
          S(17, "Rook", "Your sergeant left you a breadcrumb trail. Let's follow it.", 3)]))

CUTSCENES.append(dict(id="convoy", title="Convoy Ambush", duration=26, letterbox=True, environment="mountain_road",
  camera=[cam(0, (-40, 30, 40), (0, 0, 0), 50), cam(6, (-12, 4, 10), (0, 1, -20), 55), cam(11, (8, 2, -10), (0, 1.5, -30), 45, shake=0.2),
          cam(14, (6, 3, -20), (0, 2, -35), 60, shake=1.4), cam(19, (-10, 6, -30), (0, 1, -40), 50, shake=0.3), cam(26, (-30, 20, -10), (0, 0, -45), 55)],
  actors=[actor("truck1", "truck", [key(0, (0, 0, 60), 0), key(14, (0, 0, -36), 0), key(15, (2, 0, -40), 0.6, ease="outQuad"), key(26, (3, 0, -41), 0.7)], color="#2E302E"),
          actor("truck2", "truck", [key(0, (0, 0, 80), 0), key(14, (0, 0, -14), 0), key(16, (0, 0, -20), 0, ease="outQuad")], color="#2E302E"),
          actor("ghost", "human", [key(0, (14, 0, -30), 1.6, "crouch"), key(16, (12, 0, -32), 1.6, "aim")], color="#3A3E36"),
          actor("dir1", "human", [key(0, (0, 0, -20), 0, "stand"), key(17, (-3, 0, -22), -1.2, "aim"), key(20, (-3, 0, -22), -1.2, "dead")], color="#222226", armband=True),
          actor("dir2", "human", [key(0, (1, 0, -16), 0, "stand"), key(18, (-4, 0, -14), -1.4, "aim")], color="#222226", armband=True),
          actor("smoke", "smoke", [key(14, (2, 0, -40))])],
  events=[S(1, "Rook", "Convoy's on the pass. Three trucks. Brandt's beacon is in the lead one.", 4, True), S(6, "Ghostline", "Charge is set.", 2),
          ev(14, "explosion", pos=V(0, 1, -36), duration=0.8), ev(14, "slowmo", value=0.25, duration=3), ev(14, "shake", value=1.2, duration=2),
          S(16.5, "Directorate", "Contact! Contact east!", 2.5), ev(17.5, "muzzle", target="ghost"), ev(18, "muzzle", target="dir2"), ev(19, "muzzle", target="ghost"),
          S(21, "Ghostline", "Schedule's in the cab. Next stop... Station Nine.", 3.5), ev(24.5, "fade", value=1, duration=1.5)]))

CUTSCENES.append(dict(id="betrayal", title="Kreel's Betrayal", duration=30, letterbox=True, environment="ferry_night",
  camera=[cam(0, (0, 2.2, 6), (0, 1.5, 0), 45), cam(6, (1.4, 1.65, 1.5), (-0.5, 1.6, -0.8), 35), cam(12, (-1.4, 1.6, 0.5), (0.6, 1.6, -0.8), 35),
          cam(18, (0, 1.7, 2.6), (0, 1.5, -1), 40), cam(24, (2.2, 1.4, 0), (-0.6, 1.6, -0.8), 30), cam(30, (0, 2.5, 4), (0, 1.4, -1), 45)],
  actors=[actor("kreel", "human", [key(0, (-0.6, 0, -0.8), 0.3, "sit"), key(16, (-0.6, 0, -0.8), 0.3, "stand"), key(22, (-0.4, 0, -0.6), 0.5, "point")], color="#5A2F4A"),
          actor("ghost", "human", [key(0, (0.6, 0, 1.2), 3.6, "stand")], color="#3A3E36"), actor("lamp", "light", [key(0, (0, 2.4, -0.2))])],
  events=[S(1, "Bastian Kreel", "Ghostline. You look like someone who's been reading other people's mail.", 4),
          S(5.5, "Ghostline", "Halden Holdings. Every payment runs through you.", 3.5), S(9.5, "Bastian Kreel", "Of course it does. Somebody has to keep the lights on in hell.", 4),
          S(14, "Bastian Kreel", "Did you think the zone runs on charity? Your insurance? My money. Their money.", 4.5),
          S(19, "Ghostline", "They gassed this peninsula. Doc lost everyone.", 3.5), S(23, "Bastian Kreel", "And yet here we both are. So. Partners — or enemies?", 4),
          ev(27, "choice", text="What do you do with Kreel?")]))

CUTSCENES.append(dict(id="breach", title="Breaching Halden", duration=24, letterbox=True, environment="halden",
  camera=[cam(0, (-30, 25, 40), (0, 10, -20), 55), cam(6, (-4, 1.7, 8), (0, 1.5, -2), 50), cam(12, (2, 1.4, 3), (0, 1.5, -1), 40), cam(17, (0.5, 1.7, 4), (0, 1.5, -2), 55, shake=0.3), cam(24, (0, 1.7, 2), (0, 1.5, -6), 60)],
  actors=[actor("door", "box", [key(0, (0, 0, -1.2))], color="#4A4A48", size=(2, 3, 0.3))] +
         [actor(f"sq{i}", "human", [key(0, (-1.2 + 0.0, 0, 2 + i * 0.9), 3.14, "crouch")], color=["#3A3E36", "#8C5A2B", "#3C6E5A", "#3B4F7A"][i]) for i in range(4)],
  events=[S(1, "Rook", "Codes accepted. Outer gate is open. Halden's all yours.", 3.5, True), S(6, "Mara Vos", "Stack up. Charge on the door.", 3),
          S(10, "Doc Ilyin", "Whatever's down there... we end it.", 3), S(14, "Ghostline", "Three. Two. One.", 2.5),
          ev(17, "explosion", pos=V(0, 1.5, -1.2), duration=0.5), ev(17, "shake", value=1.5, duration=1), ev(17.2, "fade", value=1, duration=0.3)]))

CUTSCENES.append(dict(id="ending_broadcast", title="Ending: Signal Fire", duration=34, letterbox=True, environment="city_dawn",
  camera=[cam(0, (0, 3, 20), (0, 20, -40), 55), cam(8, (0, 60, 30), (0, 40, -40), 50), cam(16, (30, 30, 10), (0, 50, -40), 45), cam(26, (-80, 40, 120), (0, 30, -40), 55), cam(34, (-140, 70, 220), (0, 30, -40), 55)],
  actors=[actor("tower", "tower", [key(0, (0, 0, -40))], size=(8, 90, 8)), actor("ghost", "human", [key(0, (2, 0, 4), 3.14, "radio")], color="#3A3E36")],
  events=[S(1, "Rook", "Uplink's live. Every frequency, every channel, every country.", 4), S(6, "Ghostline", "This is Ghostline, 4th Recon Detachment.", 3.5),
          S(10, "Ghostline", "Two years ago, the Halden explosion was not an accident.", 4), S(15, "Doc Ilyin", "It's done. They can't bury it now.", 3.5),
          S(20, "Mara Vos", "Drinks on the ferry. You're paying.", 3), S(25, "Ghostline", "For Brandt. For all of them.", 3), ev(29, "fade", value=1, duration=3),
          ev(31, "title", text="THE TRUTH IS OUT", duration=3)]))

CUTSCENES.append(dict(id="ending_power", title="Ending: New Order", duration=32, letterbox=True, environment="ferry_night",
  camera=[cam(0, (0, 2.2, 6), (0, 1.5, 0), 45), cam(8, (1.5, 1.6, 1.5), (-0.6, 1.5, -0.8), 35), cam(16, (0, 3, 8), (0, 1.5, 0), 50), cam(24, (-6, 8, 18), (0, 1, 0), 55), cam(32, (-10, 14, 30), (0, 1, 0), 55)],
  actors=[actor("kreel", "human", [key(0, (-0.6, 0, -0.8), 0.3, "stand")], color="#5A2F4A"), actor("ghost", "human", [key(0, (0.6, 0, 1.2), 3.6, "sit")], color="#3A3E36"),
          actor("lamp", "light", [key(0, (0, 2.4, -0.2))])],
  events=[S(1, "Bastian Kreel", "Halden Holdings paid more than I ever imagined. Your cut, as promised.", 4.5),
          S(6.5, "Ghostline", "The Directorate answers to me now. So do you.", 3.5), S(11, "Bastian Kreel", "Of course. The zone needs a strong hand.", 3.5),
          S(16, "Rook", "...Ghostline? The uplink's still hot. Why aren't you sending?", 4, True), S(21, "Ghostline", "Shut it down, Rook.", 2.5),
          ev(26, "fade", value=1, duration=3), ev(28, "title", text="THE ZONE HAS A NEW MASTER", duration=3.5)]))
