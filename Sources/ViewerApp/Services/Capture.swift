import AppKit
import Fixtures
import ModelCore
import ModelRender
import SwiftUI

/// Draws a screen into a file with no window on screen and no focus taken.
/// CAPTURE_OFFSCREEN=1 CAPTURE_RENDER=out.png VIEWER_SHOW=library|view|apart|animate|rig|damage VIEWER_FILE=model.glb VIEWER_SIZE=1440x900 VIEWER_APPEARANCE=light|dark VIEWER_DO="clip=walk t=0.4 injured helmet battle explode=1 select=name skeleton look=night from=Rear"
@MainActor enum Capture {
    static let env = ProcessInfo.processInfo.environment
    nonisolated static var isOn: Bool { ProcessInfo.processInfo.environment["CAPTURE_OFFSCREEN"] == "1" }

    static func run(_ a: AppState) { Task { @MainActor in
        do { try await shoot(a); exit(0) } catch { print("CAPTURE-FAILED \(error.localizedDescription)"); exit(1) }
    } }

    private static func shoot(_ a: AppState) async throws {
        if env["VIEWER_SHOW"] == "pace" { return try await Pace.run(a) { try await open(a); try await act(a.session) } }
        if env["VIEWER_SHOW"] == "bench" { return try await bench(a) }
        guard let out = env["CAPTURE_RENDER"] else { throw LoadError.unreadable("CAPTURE_RENDER names no file") }
        let size = (env["VIEWER_SIZE"] ?? "1440x900").split(separator: "x").compactMap { Double($0) }, dark = env["VIEWER_APPEARANCE"] == "dark"
        a.theme = dark ? .dark : .light
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: size[0], height: size[1]), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); let h = NSHostingView(rootView: RootView(app: a)); w.contentView = h; BraunWindowChrome.configure(w, hostingView: h)
        w.setContentSize(NSSize(width: size[0], height: size[1]))
        if env["VIEWER_SHOW"] ?? "library" == "library" {
            a.library.start(); try await wait(90) { !a.library.busy && a.library.data.entries.allSatisfy { a.library.thumbs[$0.id] != nil || a.library.undrawable.contains($0.id) || $0.missing || $0.problem != nil } }; if let p = env["VIEWER_DO"] { a.library.search = p }
        } else {
            guard let f = env["VIEWER_FILE"] else { throw LoadError.unreadable("VIEWER_FILE names no model") }
            a.viewing = true; let s = a.session; s.open(URL(fileURLWithPath: f)); try await wait(120) { if case .loading = s.phase { return false }; return true }
            if s.phase == .ready { try await act(s); let v = h.frame.size; let W = v.width - (s.showsParts && s.scene!.visibleParts.count > 1 ? 241 : 0) - 301, H = v.height - 67 - (Transport.shows(s.scene!) ? 62 : 0)
                s.aspect = Float(W / H); s.goal.fit(s.goalBounds, aspect: s.aspect, margin: s.goalBounds == s.scene!.homeBounds ? 1.03 : 1.2); s.goal.distance /= env["VIEWER_ZOOM"].flatMap(Float.init) ?? 1; s.frame.camera = s.goal; _ = s.step(0); s.scene!.update()
                var fr = s.frame; fr.outline = true; a.capture = try s.renderer!.image(s.scene!, s.model!, fr, width: Int(W * 2), height: Int(H * 2), samples: fr.flash > 0 ? 0 : 64); s.changed() }
        }
        try await Task.sleep(for: .milliseconds(Int(env["VIEWER_SETTLE"] ?? "") ?? 600))
        guard let top = h.superview, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(top.bounds.width * 2), pixelsHigh: Int(top.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw LoadError.unreadable("no picture to draw into") }
        rep.size = top.bounds.size; top.layoutSubtreeIfNeeded(); top.cacheDisplay(in: top.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw LoadError.unreadable("the picture couldn't be made") }
        try png.write(to: URL(fileURLWithPath: out)); print("CAPTURE-READY {\"window\": \(w.windowNumber), \"rendered\": true}")
    }

    /// Without a window: opening time, memory, picking, exports. Frame times are Pace's. VIEWER_SHOW=bench
    private static func bench(_ a: AppState) async throws {
        guard let f = env["VIEWER_FILE"] else { throw LoadError.unreadable("VIEWER_FILE names no model") }
        let s = a.session, start = Date(); s.open(URL(fileURLWithPath: f)); try await wait(120) { if case .loading = s.phase { return false }; return true }
        guard let scene = s.scene else { throw LoadError.empty }; print(String(format: "BENCH opened in %.2f s", Date().timeIntervalSince(start)))
        try await Task.sleep(for: .seconds(1)); print("BENCH memory \(memory()), of it GPU \(s.renderer!.device.currentAllocatedSize / 1_000_000) MB")
        try await act(s); if env["VIEWER_DO"]?.contains("clip") == true { scene.player.playing = true; scene.player.loopOverride = true }
        let v = ModelNSView(s); v.scale = 1; v.setFrameSize(NSSize(width: 3840, height: 2160)); s.goal.fit(scene.homeBounds, aspect: s.aspect)
        s.turntable = false; scene.player.playing = false; s.poseChanged = false; s.goal = s.frame.camera; var n = 0; while v.draw(1 / 60), n < 5000 { n += 1; try await Task.sleep(for: .milliseconds(8)) }; print("BENCH rests after \(n) beats")
        let id: Int? = await withCheckedContinuation { k in v.pick(NSPoint(x: 1920, y: 1000)) { k.resume(returning: $0) } }; print("BENCH middle of the picture: \(id.map { scene.parts[$0].title } ?? "nothing")")
        for clear in [false, true] { print("BENCH saved \(s.screenshot(clear: clear)?.path ?? "nothing")") }
        print("BENCH saved \(await s.film(.turntable, seconds: 2)?.path ?? "nothing")"); if scene.assembly != nil { print("BENCH saved \(await s.film(.assembly, seconds: 2)?.path ?? "nothing")") }
    }

    /// What Activity Monitor calls Memory, now and at its highest.
    private static func memory() -> String {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return r == KERN_SUCCESS ? "\(i.phys_footprint / 1_000_000) MB, highest \(i.ledger_phys_footprint_peak / 1_000_000) MB" : "unknown"
    }

    private static func open(_ a: AppState) async throws {
        guard let f = env["VIEWER_FILE"] else { throw LoadError.unreadable("VIEWER_FILE names no model") }
        a.session.open(URL(fileURLWithPath: f)); try await wait(120) { if case .loading = a.session.phase { return false }; return true }
        if case .failed(let why) = a.session.phase { throw LoadError.unreadable(why) }
    }

    private static func wait(_ seconds: Double, _ done: () -> Bool) async throws { let end = Date().addingTimeInterval(seconds); while !done() { if Date() > end { throw LoadError.unreadable("it took too long") }; try await Task.sleep(for: .milliseconds(50)) } }

    private static func act(_ s: ViewerSession) async throws {
        let scene = s.scene!; s.tab = InspectorTab.allCases.first { "\($0)" == env["VIEWER_SHOW"] } ?? .view
        if scene.canExplode { try await wait(60) { scene.explodeOffsets != nil } }
        for w in (env["VIEWER_DO"] ?? "").split(separator: " ") {
            let k = w.split(separator: "=", maxSplits: 1).map(String.init), v = k.count > 1 ? k[1] : ""
            switch k[0] {
            case "clip": if let c = scene.player.clips.first(where: { $0.name == v }) { scene.player.crossfade = 0; s.play(c.id) } else { throw LoadError.unreadable("no clip \(v)") }
            case "t": s.seek(Float(v) ?? 0)
            case "injured": s.setInjured(true)
            case "helmet": s.helmetIsOff = true; scene.helmetOff = Float(v) ?? 1
            case "battle": s.damageSeed = UInt64(v) ?? 3; scene.damage.randomize(s.damageSeed); s.damageAmount = scene.damage.amount
            case "damage": s.damageAll(Float(v) ?? 0.5)
            case "state": if let n = Int(v), let d = DamageState(rawValue: n) { s.setDamage(scene.damage.parts, d) }
            case "explode": s.explodeGoal = Float(v) ?? 1; scene.explode = s.explodeGoal
            case "suit": s.setAssembly(Float(v) ?? 0)
            case "select": if let p = scene.parts.first(where: { $0.name == v }) { s.select(p.id) }
            case "isolate": s.isolate(Set(scene.visibleParts.filter { $0.group == v }.map(\.id)))
            case "ghost": s.setGhost(true)
            case "skeleton": s.showsSkeleton = true
            case "look": s.frame.look = Look.named(v)
            case "from": if let c = Camera.views.first(where: { $0.title.replacingOccurrences(of: " ", with: "-") == v }) { s.look(from: c) }
            case "az": s.goal.azimuth = Float(v) ?? 0
            case "fire": s.frame.flash = 1
            case "prop": s.setProp(v)
            case "drag": scene.update(); if let p = scene.poser, let h = v.isEmpty ? p.handles.first : p.rig.chains.firstIndex(where: { $0.name == v }).map({ .chain($0) }), let q = p.positions[h] { p.drag(h, to: q + (v == "arm_right" ? V3(0.12, 0.12, 0.05) : V3(0.15, 0.35, 0.3)) * (scene.homeBounds.size.y / 2)) }
            default: throw LoadError.unreadable("don't know how to \(k[0])")
            }
        }
        scene.update()
    }
}
extension ViewerSession { var goalBounds: Bounds { guard let s = scene else { return Bounds() }; return s.isolated.isEmpty && s.explode == 0 && s.helmetOff == 0 && s.player.current == nil ? s.homeBounds : s.bounds } }
