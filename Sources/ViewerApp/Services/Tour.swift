import AppKit
import ModelCore

/// VIEWER_TOUR=file, together with VIEWER_SHOWN_LOG: plays the hardest scenes in the real window, notes when each began and ended, and quits. About 45 seconds.
/// Unlike everything in Capture this is seen on the screen: run it only when whoever is at the Mac expects it.
@MainActor enum Tour {
    static func run(_ a: AppState, _ w: NSWindow, _ out: String) { Task { @MainActor in
        var lines: [String] = []; func say(_ s: String) { lines.append(s); try? (lines.joined(separator: "\n") + "\n").write(toFile: out, atomically: true, encoding: .utf8) }
        let s = a.session, end = Date().addingTimeInterval(60)
        while s.phase != .ready || find(w.contentView!) == nil { if Date() > end { say("failed: no model"); exit(1) }; try? await Task.sleep(for: .milliseconds(100)) }
        guard let v = find(w.contentView!), let scene = s.scene else { exit(1) }
        say("screen \(w.screen?.maximumFramesPerSecond ?? 0) Hz, picture \(Int(v.bounds.width * w.backingScaleFactor))x\(Int(v.bounds.height * w.backingScaleFactor))")
        try? await Task.sleep(for: .seconds(2))
        @MainActor func clip(_ n: String) { if let c = scene.player.clips.first(where: { $0.name == n }) { s.play(c.id); scene.player.playing = true; scene.player.loopOverride = true } }
        @MainActor func part(_ n: String, _ seconds: Double, _ start: @MainActor () -> Void) async {
            start(); s.wake(); try? await Task.sleep(for: .milliseconds(700)); let t = CACurrentMediaTime()
            try? await Task.sleep(for: .seconds(seconds)); say("\(n)|\(t)|\(CACurrentMediaTime())|\(w.occlusionState.contains(.visible) ? 1 : 0)")
        }
        let before = s.goal.azimuth
        let hand = Task { @MainActor in                                       // a hand on the mouse: 125 moves a second through the window's own event path
            mouse(.leftMouseDown, w, v, 0); while !Task.isCancelled { mouse(.leftMouseDragged, w, v, 3); try? await Task.sleep(for: .milliseconds(8)) }; mouse(.leftMouseUp, w, v, 0)
        }
        await part("mouse orbit", 5) {}; hand.cancel(); say("turned \(Int(abs(s.goal.azimuth - before))) degrees")
        s.turntable = true
        await part("punch", 5) { clip("punch_1") }
        await part("rifle fire", 5) { clip("fire_auto") }
        await part("get up", 5) { clip("getup_back") }
        await part("battle damage", 5) { scene.damage.randomize(3); clip("injured_idle_1") }
        await part("exploded", 5) { s.explodeGoal = 1 }
        await part("suit-up", 5) { s.explodeGoal = 0; s.setAssembly(0); s.assemblyPlaying = true }
        say("end"); exit(0)
    } }
    private static func find(_ v: NSView) -> ModelNSView? { v as? ModelNSView ?? v.subviews.lazy.compactMap(find).first }
    private static func mouse(_ t: NSEvent.EventType, _ w: NSWindow, _ v: NSView, _ dx: Int64) {
        let p = v.convert(NSPoint(x: v.bounds.midX + (t == .leftMouseDown ? 0 : 40), y: v.bounds.midY), to: nil)
        guard let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1), let c = e.cgEvent else { return }
        c.setIntegerValueField(.mouseEventDeltaX, value: dx); if let e = NSEvent(cgEvent: c) { t == .leftMouseDown ? v.mouseDown(with: e) : t == .leftMouseUp ? v.mouseUp(with: e) : v.mouseDragged(with: e) }
    }
}
