import Foundation
import ModelCore
import ModelRender

/// What happens between two frames.
extension ViewerSession {
    /// Moves everything on by `dt`. Returns true when the picture changes, false when it can rest.
    func step(_ dt: Float) -> Bool {
        guard let s = scene else { return false }
        var moving = poseChanged, ticked = false
        if s.player.advance(dt) { moving = true; ticked = true; react(s.player.takeEvents()) } else { _ = s.player.takeEvents() }
        if assemblyPlaying, let a = s.assembly {
            var t = min(s.assemblyTime, a.duration) + dt * assemblySpeed * (assemblyBackward ? -1 : 1)
            if t >= a.duration { t = .infinity; assemblyPlaying = false } else if t <= 0 { t = 0; assemblyPlaying = false }
            s.assemblyTime = t; moving = true; ticked = true
        }
        let off: Float = helmetIsOff ? 1 : 0
        if s.helmetOff != off { s.helmetOff = off > s.helmetOff ? min(off, s.helmetOff + dt / 1.1) : max(off, s.helmetOff - dt / 1.1); moving = true }
        if s.explode != explodeGoal { let d = explodeGoal - s.explode; s.explode = abs(d) < 0.002 ? explodeGoal : s.explode + d * min(1, dt * 9); moving = true }
        if moving { s.update(); poseChanged = false }
        if ticked || moving { tick() }

        if stirred { moving = true }
        defer { stirred = false }                                // what this step sets itself is already counted
        var c = frame.camera
        if turntable { goal.azimuth += dt * 24; c.azimuth += dt * 24; moving = true }
        if c.approach(goal, 1 - exp(-dt * 11)) { moving = true }
        if c != frame.camera { frame.camera = c; tick() }
        if flashLeft > 0 { flashLeft -= dt; frame.flash = max(0, flashLeft / Self.flashTime); moving = true }
        if noteLeft > 0 { noteLeft -= dt; if noteLeft <= 0 { eventNote = nil } }
        return moving
    }
    static let flashTime: Float = 0.09

    private func react(_ events: [ClipEvent]) {
        for e in events { if e.name == "fire" { flashLeft = Self.flashTime; frame.flash = 1 }; eventNote = e.label; noteLeft = 0.7 }
    }

    // MARK: camera

    func turn(_ dx: Float, _ dy: Float) { goal.azimuth -= dx * 0.35; goal.elevation = min(89.9, max(-89.9, goal.elevation + dy * 0.3)); frame.camera.azimuth = goal.azimuth; frame.camera.elevation = goal.elevation }
    func pan(_ dx: Float, _ dy: Float, height: Float) { goal.pan(V2(dx, dy) / max(height, 1)); frame.camera.target = goal.target }
    func zoom(_ k: Float) { guard let r = scene?.homeBounds.radius else { return }; goal.distance = min(r * 40, max(r * 0.03, goal.distance * k)); wake() }
    func look(from v: (title: String, azimuth: Float, elevation: Float)) {
        var a = v.azimuth; while a - goal.azimuth > 180 { a -= 360 }; while a - goal.azimuth < -180 { a += 360 }
        goal.azimuth = a; goal.elevation = v.elevation; turntable = false; revision += 1; wake()
    }
    var isLookingFrom: String? { _ = revision; _ = clock; return Camera.views.first { abs(($0.azimuth - goal.azimuth).truncatingRemainder(dividingBy: 360)) < 0.5 && abs($0.elevation - goal.elevation) < 0.5 }?.title }
    /// Frames the picked parts, or everything on show.
    func focus(_ ids: Set<Int> = []) { guard let s = scene else { return }; let b = ids.isEmpty ? (s.isolated.isEmpty && s.explode == 0 ? s.homeBounds : s.bounds) : s.bounds(of: ids); goal.fit(b, aspect: aspect, margin: ids.isEmpty ? 1.03 : 1.5); wake() }
}
