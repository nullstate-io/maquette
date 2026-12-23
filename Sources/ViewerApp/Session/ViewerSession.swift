import AppKit
import ModelCore
import ModelRender
import Observation
import simd

enum InspectorTab: String, CaseIterable { case view = "View", apart = "Take apart", animate = "Animate", rig = "Rig", damage = "Damage" }

/// One open model and everything the viewer is doing with it.
/// The scene itself is a plain class; `revision` tells SwiftUI that something in it changed, `clock` moves with playback.
@MainActor @Observable final class ViewerSession {
    enum Phase: Equatable { case empty, loading(String), ready, failed(String) }
    private(set) var phase = Phase.empty
    private(set) var url: URL?
    var title = ""
    var revision = 0
    private(set) var clock = 0
    var tab = InspectorTab.view { didSet { if tab != oldValue { poseChanged = true; wake() } } }
    var partSearch = ""
    var showsParts = true
    var showsInspector = true
    var toast: String?
    var eventNote: String?

    @ObservationIgnored var scene: ModelScene?
    @ObservationIgnored var model: RenderModel?
    @ObservationIgnored let renderer: Renderer?
    @ObservationIgnored var frame = Frame() { didSet { stirred = true; wake() } }
    @ObservationIgnored var stirred = false                 // the camera or the look was set by hand: show the next frame at once, don't wait for it to settle
    @ObservationIgnored var goal = Camera()
    @ObservationIgnored var wakeUp: () -> Void = {}         // set by the view that draws
    @ObservationIgnored var poseChanged = true               // the scene needs an update before the next frame
    @ObservationIgnored var still = 0                        // frames averaged since the last change
    @ObservationIgnored var flashLeft: Float = 0
    @ObservationIgnored var noteLeft: Float = 0
    @ObservationIgnored private var loadNumber = 0
    @ObservationIgnored var aspect: Float = 1.5

    // things that move on their own
    var turntable = false { didSet { wake() } }
    var assemblyPlaying = false { didSet { wake() } }
    var assemblySpeed: Float = 1
    var assemblyBackward = false
    var helmetIsOff = false { didSet { if helmetIsOff != oldValue { wake() } } }
    var explodeGoal: Float = 0 { didSet { wake() } }
    var showsSkeleton = false
    var damageAmount: Float = 0
    var damageSeed: UInt64 = 1
    var recording: Double?                                   // progress while a video is being made
    var standsUp = false
    var dragging: RigPoser.Handle?

    init(renderer: Renderer?) { self.renderer = renderer }

    /// Says that something in the scene changed: redraw, and let the panels read it again.
    func changed(pose: Bool = true) { if pose { poseChanged = true }; revision += 1; wake() }
    func tick() { clock &+= 1 }
    func wake() { still = 0; wakeUp() }

    // MARK: opening

    func open(_ u: URL) {
        loadNumber += 1; let me = loadNumber
        close(); url = u; title = u.deletingPathExtension().lastPathComponent; phase = .loading(title); standsUp = Self.standing.contains(u.path)
        guard let renderer else { phase = .failed("This Mac's graphics can't run the viewer."); return }
        let up = standsUp
        Task.detached(priority: .userInitiated) {
            let r = Result { () -> Loaded in
                let a = try ModelLoader.load(u); if up { try a.standUp() }
                let s = ModelScene(a); return Loaded(scene: s, model: try renderer.load(s))
            }
            await MainActor.run {
                guard me == self.loadNumber else { return }
                switch r { case .success(let l): self.show(l); case .failure(let e): self.phase = .failed(e.localizedDescription) }
            }
        }
    }
    struct Loaded: @unchecked Sendable { let scene: ModelScene, model: RenderModel }

    func show(_ l: Loaded) {
        scene = l.scene; model = l.model; title = l.scene.asset.setpiece?.title ?? title
        frame = Frame(); if let id = UserDefaults.standard.string(forKey: "look") { frame.look = Look.named(id) }
        goal = Camera(); goal.fit(l.scene.homeBounds, aspect: aspect); frame.camera = goal; phase = .ready
        if !tabs.contains(tab) { tab = .view }
        changed()
        let s = l
        if l.scene.canExplode { Task.detached(priority: .utility) { let o = s.scene.makeExplodeOffsets(); await MainActor.run { if self.scene === s.scene { s.scene.setExplodeOffsets(o); self.changed() } } } }
    }

    func close() {
        loadNumber += phase == .empty ? 0 : 1
        scene = nil; model = nil; url = nil; phase = .empty; partSearch = ""; turntable = false; assemblyPlaying = false; helmetIsOff = false; explodeGoal = 0; showsSkeleton = false
        damageAmount = 0; dragging = nil; flashLeft = 0; eventNote = nil; toast = nil; revision += 1
    }

    /// Files whose height runs along z, remembered between launches.
    private static var standing: Set<String> { get { Set(UserDefaults.standard.stringArray(forKey: "standsUp") ?? []) } set { UserDefaults.standard.set(newValue.sorted(), forKey: "standsUp") } }
    func setStandsUp(_ on: Bool) { guard let u = url else { return }; if on { Self.standing.insert(u.path) } else { Self.standing.remove(u.path) }; open(u) }

    // MARK: what this model can do

    var tabs: [InspectorTab] {
        _ = revision; guard let s = scene else { return [.view] }
        return InspectorTab.allCases.filter { t in switch t {
            case .view: true
            case .apart: s.canExplode || s.assembly != nil || s.helmetNode != nil
            case .animate: !s.player.clips.isEmpty || !s.props.isEmpty
            case .rig: s.poser != nil
            case .damage: s.damage.available } }
    }

    func say(_ t: String) { toast = t; DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if self.toast == t { self.toast = nil } } }
}
