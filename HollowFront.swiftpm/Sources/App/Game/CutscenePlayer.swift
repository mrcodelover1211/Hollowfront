import SwiftUI
import RealityKit
import HollowCore

enum CutscenePitch {
    static func of(_ speaker: String) -> Double {
        ["Pilot": 0.85, "Rook": 1.35, "Mara Vos": 1.05, "Doc Ilyin": 0.8, "Bastian Kreel": 0.95, "Sela Ward": 1.15, "Ghostline": 0.9,
         "Brandt": 0.75, "Directorate": 0.7, "Ostrova": 0.9, "Halvorsen": 0.7, "Radio": 1.0][speaker] ?? 1.0
    }
}

/// Observable playback clock shared between the RealityKit scene and the SwiftUI overlay.
@MainActor
@Observable
final class CutsceneClock {
    var t: Double = 0
    var finished = false
    var choiceShown = false
    @ObservationIgnored var lastT: Double = 0
}

struct CutscenePlayerView: View {
    let def: CutsceneDefinition
    @Environment(AppModel.self) private var app
    @State private var clock = CutsceneClock()
    @State private var sub: EventSubscription?
    @State private var skipProgress: Double = 0
    @State private var skipping = false

    var body: some View {
        let ev = CutsceneEvaluator(def)
        ZStack {
            RealityView { content in
                content.camera = .virtual
                let stage = CutsceneStage(def: def, library: MeshLibrary())
                content.add(stage.root)
                let clock = clock
                sub = content.subscribe(to: SceneEvents.Update.self) { e in
                    let dt = e.deltaTime
                    MainActor.assumeIsolated {
                        guard !clock.finished, !clock.choiceShown else { return }
                        clock.lastT = clock.t
                        clock.t += dt * ev.timeScale(at: clock.t)
                        stage.update(t: clock.t, evaluator: ev)
                        for event in ev.events(from: clock.lastT, to: clock.t) { stage.trigger(event) }
                    }
                }
            }
            .ignoresSafeArea()

            CutsceneOverlay(def: def, clock: clock, evaluator: ev)
            // Hold anywhere to skip.
            Color.clear.contentShape(Rectangle())
                .gesture(LongPressGesture(minimumDuration: 1.2).onEnded { _ in finish() })
                .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in skipping = true }.onEnded { _ in skipping = false; skipProgress = 0 })
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    if skipping {
                        ProgressView(value: skipProgress).frame(width: 120).tint(Theme.accent)
                    }
                    Text("HOLD TO SKIP").font(Theme.mono(11, .bold)).foregroundStyle(.white.opacity(0.6))
                }
                .padding(28)
            }
            if clock.choiceShown, let choice = ev.choice(at: clock.t) {
                VStack(spacing: 14) {
                    Text(choice.text ?? "Choose").font(Theme.mono(18, .bold))
                    Text("Your choice is made when you complete the quest with this trader.").font(Theme.mono(12)).foregroundStyle(Theme.dim)
                    ActionButton(title: "CONTINUE", icon: "arrow.right") { finish() }
                }
                .padding(24).background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .task { while !Task.isCancelled && !clock.finished {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if skipping { skipProgress = min(1, skipProgress + 0.05 / 1.2) }
            if clock.t >= def.duration { finish() }
            if ev.choice(at: clock.t) != nil && !clock.choiceShown { clock.choiceShown = true }
        } }
        .onChange(of: ev.subtitle(at: clock.t)?.text) { _, text in
            guard let text, let s = ev.subtitle(at: clock.t), app.settings.voices else { return }
            app.speech.say(text, pitch: s.voice ?? CutscenePitch.of(s.speaker ?? ""), rate: 0.48, radio: s.type == "radio")
        }
        .onDisappear { sub?.cancel(); sub = nil; app.speech.stop() }
    }

    func finish() {
        guard !clock.finished else { return }
        clock.finished = true
        app.cutsceneFinished()
    }
}

struct CutsceneOverlay: View {
    let def: CutsceneDefinition
    let clock: CutsceneClock
    let evaluator: CutsceneEvaluator
    @Environment(AppModel.self) private var app
    var body: some View {
        let t = clock.t
        ZStack {
            if evaluator.staticNoise(at: t) > 0 {
                Canvas { ctx, size in
                    var rng = SeededRNG(seed: UInt64(t * 30))
                    for _ in 0..<500 {
                        let r = CGRect(x: rng.unit() * size.width, y: rng.unit() * size.height, width: 3, height: 2)
                        ctx.fill(Path(r), with: .color(.white.opacity(rng.unit() * evaluator.staticNoise(at: t))))
                    }
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            Color.white.opacity(evaluator.flash(at: t)).ignoresSafeArea()
            Color.black.opacity(evaluator.fade(at: t)).ignoresSafeArea()
            if def.letterbox != false {
                VStack { Color.black.frame(height: 70); Spacer(); Color.black.frame(height: 70) }.ignoresSafeArea()
            }
            if let title = evaluator.title(at: t) {
                Text(title.text ?? "").font(.system(size: 64, weight: .black, design: .monospaced)).foregroundStyle(.white).shadow(radius: 8)
                    .opacity(min(1, (t - title.t) / 0.8))
            }
            if app.settings.subtitles, let s = evaluator.subtitle(at: t) {
                VStack {
                    Spacer()
                    (Text((s.speaker ?? "") + (s.type == "radio" ? " [radio]" : "") + ": ").foregroundColor(Theme.accent).bold() + Text(s.text ?? "").foregroundColor(.white))
                        .font(Theme.mono(17)).multilineTextAlignment(.center)
                        .padding(10).background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.bottom, 90).padding(.horizontal, 80)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Builds the procedural set for a cutscene and animates actors / camera.
@MainActor
final class CutsceneStage {
    let root = Entity()
    let camera = PerspectiveCamera()
    private var actors: [String: (def: CutsceneActor, entity: Entity)] = [:]
    private var rotors: [Entity] = []
    private var fires: [PointLight] = []
    private var fireBase: [ObjectIdentifier: Float] = [:]
    private let explosionLight = PointLight()
    private var explosionTime = -10.0
    private var muzzleLights: [String: (PointLight, Double)] = [:]
    private var shakeBoost = 0.0
    private var shakeUntil = -1.0
    private var now = 0.0
    let library: MeshLibrary

    init(def: CutsceneDefinition, library: MeshLibrary) {
        self.library = library
        camera.camera.near = 0.05; camera.camera.far = 3000
        root.addChild(camera)
        buildEnvironment(def.environment)
        for a in def.actors ?? [] { let e = makeActor(a); root.addChild(e); actors[a.id] = (a, e) }
        explosionLight.light.color = UIColor(red: 1, green: 0.6, blue: 0.3, alpha: 1); explosionLight.light.attenuationRadius = 80; explosionLight.light.intensity = 0
        root.addChild(explosionLight)
    }

    private func mat(_ hex: String) -> any RealityKit.Material { library.material(texture: nil, color: hex, tileScale: 1) }
    private func box(_ w: Double, _ h: Double, _ d: Double, _ hex: String, at p: SIMD3<Float>, tex: String? = nil) {
        let m = ModelEntity(mesh: library.mesh(.box(w: w, h: h, d: d)), materials: [tex == nil ? mat(hex) : library.material(texture: tex, color: hex, tileScale: Float(max(1, max(w, d) / 3)))])
        m.position = p + [0, Float(h / 2), 0]; root.addChild(m)
    }
    private func light(_ dir: SIMD3<Float>, _ i: Float, _ c: UIColor) {
        let l = DirectionalLight(); l.light.intensity = i; l.light.color = c; l.look(at: .zero, from: dir, relativeTo: nil); root.addChild(l)
    }
    private func sky(_ c: UIColor) {
        let s = ModelEntity(mesh: .generateSphere(radius: 2500), materials: [UnlitMaterial(color: c)]); s.scale = [-1, 1, 1]; root.addChild(s)
    }

    private func buildEnvironment(_ env: String) {
        switch env {
        case "night_sea":
            sky(UIColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1))
            box(4000, 0.1, 4000, "#0B1620", at: [0, -0.1, 0])
            box(3000, 30, 400, "#151A14", at: [0, 0, -700])          // coast
            for i in 0..<12 { box(60, Double(20 + i * 3 % 40), 60, "#10140F", at: [Float(-600 + i * 110), 0, -620]) }
            box(200, 0.2, 200, "#2A2C24", at: [0, 0, -110])           // landing field
            light([20, 40, 30], 120, UIColor(red: 0.5, green: 0.6, blue: 1, alpha: 1))
        case "farm_dusk":
            sky(UIColor(red: 0.55, green: 0.4, blue: 0.38, alpha: 1))
            box(800, 0.1, 800, "#4A4A32", at: [0, -0.1, 0])
            box(8, 12, 8, "#8A8A82", at: [-30, 0, -50], tex: "rusty_metal_diff_1k")
            box(18, 6, 26, "#6A3020", at: [20, 0, -60])
            for i in 0..<30 { let m = ModelEntity(mesh: library.mesh(.cylinder(radius: 0.3, height: 9)), materials: [mat("#4A3A2A")]); m.position = [Float(-80 + i * 6), 4.5, -90 + Float(i % 3) * 4]; root.addChild(m) }
            light([60, 15, 20], 1300, UIColor(red: 1, green: 0.6, blue: 0.45, alpha: 1))
            light([-30, 30, -40], 300, UIColor(red: 0.7, green: 0.75, blue: 0.9, alpha: 1))
        case "radio_room", "hideout", "ferry_night":
            sky(.black)
            box(8, 0.1, 8, "#3A2E26", at: [0, -0.1, 0], tex: env == "ferry_night" ? nil : "concrete_floor_diff_1k")
            box(8, 3, 0.2, "#4A4A44", at: [0, 0, -3]); box(0.2, 3, 8, "#45453F", at: [-3.5, 0, 0]); box(0.2, 3, 8, "#45453F", at: [3.5, 0, 0])
            box(8, 0.2, 8, "#2A2A28", at: [0, 3, 0])
            box(1.6, 0.8, 0.9, "#5A4030", at: [0, 0, -0.8])             // table / desk
            if env == "radio_room" {
                box(1.2, 0.5, 0.4, "#2A2E2A", at: [0, 0.8, -1.0])
                for i in 0..<3 { let s = ModelEntity(mesh: .generateBox(width: 0.5, height: 0.35, depth: 0.05), materials: [UnlitMaterial(color: UIColor(red: 0.2, green: 0.8, blue: 0.4, alpha: 1))]); s.position = [Float(i) * 0.6 - 0.6, 1.6, -2.85]; root.addChild(s) }
            }
            if env == "ferry_night" { for i in 0..<2 { let w = ModelEntity(mesh: .generateBox(width: 0.6, height: 0.4, depth: 0.05), materials: [UnlitMaterial(color: UIColor(red: 0.05, green: 0.08, blue: 0.15, alpha: 1))]); w.position = [Float(i) * 2 - 1, 1.8, -2.88]; root.addChild(w) } }
            let lamp = PointLight(); lamp.light.intensity = 9000; lamp.light.color = UIColor(red: 1, green: 0.8, blue: 0.55, alpha: 1); lamp.light.attenuationRadius = 9; lamp.position = [0, 2.4, -0.3]; root.addChild(lamp)
        case "mountain_road":
            sky(UIColor(red: 0.6, green: 0.65, blue: 0.72, alpha: 1))
            box(1200, 0.1, 1200, "#3E4A32", at: [0, -0.1, 0])
            box(9, 0.05, 300, "#3A3A38", at: [0, 0, 0])
            box(60, 80, 400, "#5A5E52", at: [-45, 0, 0]); box(40, 30, 400, "#4E5A3A", at: [40, 0, 0])
            for i in 0..<40 { let m = ModelEntity(mesh: library.mesh(.cylinder(radius: 0.3, height: 11)), materials: [mat("#3A2E22")]); m.position = [Float(18 + (i % 4) * 5), 5.5, Float(-150 + i * 8)]; root.addChild(m) }
            light([40, 60, 20], 2200, .white); light([-30, 20, -40], 500, UIColor(red: 0.7, green: 0.78, blue: 0.9, alpha: 1))
        case "halden":
            sky(UIColor(red: 0.2, green: 0.14, blue: 0.1, alpha: 1))
            box(800, 0.1, 800, "#3E3A34", at: [0, -0.1, 0], tex: "concrete_floor_diff_1k")
            for i in 0..<8 { let m = ModelEntity(mesh: library.mesh(.cylinder(radius: 5, height: Double(30 + i * 5))), materials: [library.material(texture: "rusty_metal_diff_1k", color: "#7A7468", tileScale: 4)]); m.position = [Float(-60 + i * 18), Float(15 + i * 5 / 2), -60]; root.addChild(m) }
            box(12, 4, 0.5, "#4A4A48", at: [0, 0, -1.6])
            light([30, 40, 30], 700, UIColor(red: 1, green: 0.7, blue: 0.5, alpha: 1))
            let f = PointLight(); f.light.intensity = 30000; f.light.color = .orange; f.light.attenuationRadius = 200; f.position = [40, 20, -80]; root.addChild(f); fires.append(f)
        case "city_dawn":
            sky(UIColor(red: 0.75, green: 0.62, blue: 0.55, alpha: 1))
            box(1200, 0.1, 1200, "#4A4A48", at: [0, -0.1, 0])
            for i in 0..<20 { box(14, Double(10 + (i * 7) % 30), 14, "#5A5E64", at: [Float(-150 + (i % 5) * 50), 0, Float(-160 + (i / 5) * 60)]) }
            light([60, 12, 20], 1600, UIColor(red: 1, green: 0.75, blue: 0.55, alpha: 1)); light([-30, 30, -40], 400, UIColor(red: 0.7, green: 0.78, blue: 0.9, alpha: 1))
        default:
            sky(UIColor(white: 0.2, alpha: 1)); box(400, 0.1, 400, "#444444", at: [0, -0.1, 0]); light([20, 40, 20], 1500, .white)
        }
    }

    private func makeActor(_ a: CutsceneActor) -> Entity {
        let e = Entity()
        let size = a.size.map { SIMD3<Double>($0.x, $0.y, $0.z) } ?? SIMD3<Double>(1, 1, 1)
        switch a.kind {
        case "human":
            return HumanFigure.make(color: UIColor(hex: a.color) ?? .darkGray, armored: true, armband: a.armband ?? false, helmet: true, library: library)
        case "helicopter":
            let body = ModelEntity(mesh: .generateBox(width: 2.6, height: 2.2, depth: 7, cornerRadius: 0.8), materials: [mat("#2C302A")]); body.position.y = 1.1; e.addChild(body)
            let tail = ModelEntity(mesh: .generateBox(width: 0.5, height: 0.6, depth: 6)), tm = mat("#2C302A"); tail.model?.materials = [tm]; tail.position = [0, 1.6, 6]; e.addChild(tail)
            let rotor = Entity(); rotor.position = [0, 2.5, 0]
            for i in 0..<4 { let b = ModelEntity(mesh: .generateBox(width: 0.3, height: 0.05, depth: 6), materials: [mat("#111111")]); b.position.z = 3; let arm = Entity(); arm.orientation = simd_quatf(angle: Float(i) * .pi / 2, axis: [0, 1, 0]); arm.addChild(b); rotor.addChild(arm) }
            e.addChild(rotor); rotors.append(rotor)
            let nav = PointLight(); nav.light.color = .red; nav.light.intensity = 3000; nav.light.attenuationRadius = 10; nav.position = [0, 0.2, -3.5]; e.addChild(nav)
        case "truck", "car":
            let long = a.kind == "truck" ? 7.0 : 4.4
            let body = ModelEntity(mesh: .generateBox(width: 2.3, height: a.kind == "truck" ? 2.6 : 1.4, depth: Float(long), cornerRadius: 0.1), materials: [mat(a.color ?? "#3A3A3A")])
            body.position.y = a.kind == "truck" ? 1.7 : 1.0; e.addChild(body)
            for (x, z) in [(-1.1, -long / 3), (1.1, -long / 3), (-1.1, long / 3), (1.1, long / 3)] {
                let w = ModelEntity(mesh: .generateCylinder(height: 0.35, radius: 0.5), materials: [mat("#111111")])
                w.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]); w.position = [Float(x), 0.5, Float(z)]; e.addChild(w)
            }
            let head = PointLight(); head.light.intensity = 4000; head.light.attenuationRadius = 25; head.position = [0, 1.2, -Float(long) / 2 - 0.2]; e.addChild(head)
        case "fire":
            for i in 0..<6 {
                let m = ModelEntity(mesh: .generateSphere(radius: Float(size.x) * 0.25), materials: [UnlitMaterial(color: UIColor(red: 1, green: 0.4 + CGFloat(i) * 0.05, blue: 0.1, alpha: 1))])
                m.position = [Float(i % 3) * Float(size.x) * 0.2, Float(size.y) * 0.15 * Float(i), 0]; e.addChild(m)
            }
            let l = PointLight(); l.light.color = .orange; l.light.intensity = 600_000; l.light.attenuationRadius = 900; l.position.y = Float(size.y) * 0.5; e.addChild(l); fires.append(l)
        case "flare":
            let l = PointLight(); l.light.color = .red; l.light.intensity = 40_000; l.light.attenuationRadius = 30; l.position.y = 0.5; e.addChild(l); fires.append(l)
            var smoke = UnlitMaterial(color: UIColor(red: 1, green: 0.3, blue: 0.25, alpha: 1)); smoke.blending = .transparent(opacity: .init(floatLiteral: 0.3))
            let col = ModelEntity(mesh: .generateCylinder(height: 12, radius: 0.6), materials: [smoke]); col.position.y = 6; e.addChild(col)
        case "tower":
            let m = ModelEntity(mesh: library.mesh(.cylinder(radius: size.x / 2, height: size.y)), materials: [library.material(texture: "rusty_metal_diff_1k", color: "#6A665E", tileScale: 4)])
            m.position.y = Float(size.y / 2); e.addChild(m)
            let l = PointLight(); l.light.color = .red; l.light.intensity = 20_000; l.light.attenuationRadius = 60; l.position.y = Float(size.y); e.addChild(l)
        case "light":
            let l = PointLight(); l.light.intensity = 8000; l.light.color = UIColor(red: 1, green: 0.85, blue: 0.6, alpha: 1); l.light.attenuationRadius = 8; e.addChild(l)
        case "smoke":
            var smoke = UnlitMaterial(color: UIColor(white: 0.25, alpha: 1)); smoke.blending = .transparent(opacity: .init(floatLiteral: 0.6))
            for i in 0..<5 { let m = ModelEntity(mesh: .generateSphere(radius: 2 + Float(i) * 0.6), materials: [smoke]); m.position = [Float(i) * 0.8, 1.5 + Float(i) * 1.8, 0]; e.addChild(m) }
        default:
            let m = ModelEntity(mesh: library.mesh(.box(w: size.x, h: size.y, d: size.z)), materials: [mat(a.color ?? "#555555")]); m.position.y = Float(size.y / 2); e.addChild(m)
        }
        return e
    }

    func update(t: Double, evaluator ev: CutsceneEvaluator) {
        now = t
        let cam = ev.camera(at: t)
        var shake = cam.shake + (t < shakeUntil ? shakeBoost : 0)
        shake = min(2, shake)
        let jitter = SIMD3<Float>(Float(sin(t * 23) + sin(t * 37)), Float(cos(t * 29) + sin(t * 17)), 0) * Float(shake) * 0.05
        camera.position = cam.pos.simd + jitter
        camera.look(at: cam.lookAt.simd + jitter * 0.5, from: camera.position, relativeTo: nil)
        camera.camera.fieldOfViewInDegrees = Float(cam.fov)
        for (_, a) in actors {
            let s = ev.actor(a.def, at: t)
            a.entity.position = s.pos.simd
            a.entity.orientation = simd_quatf(angle: Float(s.yaw), axis: [0, 1, 0])
            if a.def.kind == "human" { HumanFigure.pose(a.entity, s.pose, t: t) }
        }
        for r in rotors { r.orientation = simd_quatf(angle: Float(t * 25), axis: [0, 1, 0]) }
        for (i, f) in fires.enumerated() {
            let base = fireBase[ObjectIdentifier(f)] ?? { fireBase[ObjectIdentifier(f)] = f.light.intensity; return f.light.intensity }()
            f.light.intensity = base * Float(0.8 + 0.2 * abs(sin(t * 13 + Double(i))) + 0.1 * sin(t * 31))
        }
        let age = t - explosionTime
        explosionLight.light.intensity = age < 0.6 ? Float(3_000_000 * (1 - age / 0.6)) : 0
        for (id, (l, born)) in muzzleLights { l.light.intensity = t - born < 0.06 ? 40_000 : 0; if t - born > 1 { muzzleLights[id] = nil } }
    }

    func trigger(_ e: CutsceneEvent) {
        switch e.type {
        case "explosion":
            explosionTime = now
            if let p = e.pos { explosionLight.position = p.simd }
        case "shake":
            shakeBoost = e.value ?? 1; shakeUntil = now + (e.duration ?? 1)
        case "muzzle":
            guard let id = e.target, let a = actors[id] else { return }
            let l = muzzleLights[id]?.0 ?? { let l = PointLight(); l.light.color = UIColor(red: 1, green: 0.75, blue: 0.4, alpha: 1); l.light.attenuationRadius = 10; a.entity.addChild(l); l.position = [0.3, 1.3, -0.8]; return l }()
            muzzleLights[id] = (l, now)
        default: break
        }
    }
}
