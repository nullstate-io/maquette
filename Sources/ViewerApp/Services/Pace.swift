import AppKit
import ModelCore
import ModelRender

/// Frame pacing at a steady 60 or 120 a second, without a window (a display's own clock doesn't tick without one). VIEWER_RATE=60 VIEWER_SHOW=pace VIEWER_SIZE=3840x2160
/// Prints where the time of each frame goes, and the worst frames one by one.
@MainActor final class Pace {
    private struct Row { var due, start, end: Double, step, slot, drawable, encode: Double, gpu = 0.0, done = 0.0 }
    private var rows: [Row] = [], view: ModelNSView!, timer: DispatchSourceTimer?, first = 0.0, rate = 60.0, finished: (() -> Void)?, wanted = 0, skipped = 0
    private nonisolated(unsafe) var gpu: [(Double, Double)] = []
    private let lock = NSLock()

    static func run(_ a: AppState, _ open: () async throws -> Void) async throws {
        try await open(); let s = a.session, scene = s.scene!, p = Pace(), v = ModelNSView(s)
        let size = (ProcessInfo.processInfo.environment["VIEWER_SIZE"] ?? "3840x2160").split(separator: "x").compactMap { Double($0) }
        v.scale = 1; v.setFrameSize(NSSize(width: size[0], height: size[1])); p.view = v
        if scene.player.current != nil { scene.player.playing = true; scene.player.loopOverride = true }
        s.goal.fit(scene.homeBounds, aspect: s.aspect); s.turntable = true
        s.renderer!.onFinish = { a, b in p.lock.withLock { p.gpu.append((a, b)) } }
        await withCheckedContinuation { k in p.finished = { k.resume() }; p.wanted = Int(ProcessInfo.processInfo.environment["VIEWER_FRAMES"] ?? "") ?? 600
            p.rate = Double(ProcessInfo.processInfo.environment["VIEWER_RATE"] ?? "") ?? 60; p.first = CACurrentMediaTime()
            let t = DispatchSource.makeTimerSource(flags: .strict, queue: .main); t.schedule(deadline: .now(), repeating: 1 / p.rate, leeway: .nanoseconds(0)); t.setEventHandler { MainActor.assumeIsolated { p.tick() } }; t.resume(); p.timer = t }
        try await Task.sleep(for: .milliseconds(200)); s.renderer!.onFinish = nil; p.report()
    }

    private func tick() {
        let before = view.session.renderer!.waiting, t = CACurrentMediaTime(), due = first + ((t - first) * rate).rounded(.down) / rate; _ = view.draw(Float(1 / rate))
        if before >= 2 { skipped += 1; return }; let x = view.spent
        rows.append(Row(due: due, start: t, end: CACurrentMediaTime(), step: x.step, slot: x.slot, drawable: x.drawable, encode: x.encode))
        if rows.count >= wanted { timer?.cancel(); timer = nil; finished?() }
    }

    private func report() {
        let g = lock.withLock { gpu }; for i in rows.indices where i < g.count { rows[i].gpu = (g[i].1 - g[i].0) * 1000; rows[i].done = (g[i].1 - rows[i].start) * 1000 }
        let r = Array(rows.dropFirst(30)); guard r.count > 10 else { return }
        func line(_ n: String, _ v: [Double]) { let q = v.sorted(); print(String(format: "BENCH %@ median %.2f  95th %.2f  99th %.2f  worst %.2f ms", n.padding(toLength: 10, withPad: " ", startingAt: 0), q[q.count / 2], q[q.count * 95 / 100], q[q.count * 99 / 100], q.last!)) }
        line("rhythm", zip(r, r.dropFirst()).map { ($1.start - $0.start) * 1000 }); line("late", r.map { ($0.start - $0.due) * 1000 }); line("main", r.map { ($0.end - $0.start) * 1000 })
        line("step", r.map(\.step)); line("slot", r.map(\.slot)); line("drawable", r.map(\.drawable)); line("encode", r.map(\.encode)); line("gpu", r.map(\.gpu)); line("to done", r.map(\.done))
        print("BENCH \(rows.count) frames drawn, \(skipped) beats skipped, moving pictures at \(Int(view.ease.size * 100))% size")
        for (i, x) in r.enumerated().sorted(by: { $0.element.done > $1.element.done }).prefix(5) { print(String(format: "BENCH worst frame %d: step %.1f slot %.1f drawable %.1f encode %.1f gpu %.1f done after %.1f", i, x.step, x.slot, x.drawable, x.encode, x.gpu, x.done)) }
    }
}
