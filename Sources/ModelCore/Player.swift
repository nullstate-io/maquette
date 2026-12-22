import Foundation
import simd

/// A clip as the list shows it: the file's animation joined with what the extras say about it.
public struct ClipEntry: Identifiable, Equatable {
    public var id: Int                         // index into asset.animations
    public var name: String, title: String, group: String
    public var loops: Bool, next: String?, prop: String?
    public var events: [ClipEvent]
    public var duration: Float
    public var injuredID: Int?                 // the injured version, when there is one
    public var isInjured: Bool { name.hasPrefix("injured_") }

    /// 1 while the clip's prop is in hand, 0 before `attach` and after `detach`, with a short fade that is over at a detach.
    public func presence(at t: Float) -> Float {
        guard prop != nil else { return 0 }
        let marks = events.filter { $0.name == "attach" || $0.name == "detach" }, fade: Float = 0.15
        guard let first = marks.first else { return 1 }
        var v: Float = first.name == "attach" && first.time > 0 ? 0 : 1
        for m in marks { if m.name == "attach" { if m.time > 0, t >= m.time { v = min(1, (t - m.time) / fade) } } else if t > m.time - fade { v = min(v, max(0, (m.time - t) / fade)) } }
        return v
    }

    public static func list(_ m: ModelAsset) -> [ClipEntry] {
        let byName = Dictionary(m.animations.enumerated().map { ($1.name, $0) }, uniquingKeysWith: { a, _ in a })
        return m.animations.enumerated().map { i, a in
            let x = m.setpiece?.clips[a.name]
            return ClipEntry(id: i, name: a.name, title: x?.title.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? Naming.pretty(a.name), group: x?.group.map(Naming.pretty) ?? "Clips",
                             loops: x?.loop ?? (x == nil), next: x?.next, prop: x?.prop, events: x?.events ?? [], duration: a.duration, injuredID: byName["injured_" + a.name])
        }
    }
}

/// Plays clips: loops, speed, crossfades, follow-on clips, random idling, and the injured set.
public final class Player {
    public struct Track { public var clip: Int, time: Float; var loops: Bool }
    public let asset: ModelAsset
    public let clips: [ClipEntry]
    public private(set) var current: Track?
    private var previous: Track?
    private var fade: Float = 1, fadeLength: Float = 0.25
    public var playing = false, speed: Float = 1
    public var loopOverride: Bool?
    public var crossfade: Float = 0.25
    public private(set) var injured = false
    public private(set) var idling = false
    private var idleWait: Float = 0, random = SeededRandom(7)
    /// Events passed since the last call to `takeEvents`.
    private var fired: [ClipEvent] = []

    public init(_ a: ModelAsset) { asset = a; clips = ClipEntry.list(a) }

    public var entry: ClipEntry? { current.map { clips[$0.clip] } }
    public var isLooping: Bool { loopOverride ?? entry?.loops ?? false }
    /// Rows to list: injured versions sit behind the switch, unless they have no healthy twin.
    public var listed: [ClipEntry] { let twins = Set(clips.compactMap(\.injuredID)); return clips.filter { !twins.contains($0.id) } }
    public var hasInjured: Bool { clips.contains { $0.injuredID != nil } }
    public var breathing: ClipEntry? { listed.first { $0.loops && $0.name.contains("breath") && !$0.name.contains("stress") } ?? listed.first { $0.loops && $0.name.contains("idle") } }
    public var idles: [ClipEntry] { let b = breathing?.id; return listed.filter { $0.id != b && ($0.name.contains("idle") || $0.group.lowercased().contains("idle")) && !$0.name.contains("stress") } }
    public var canIdle: Bool { breathing != nil && !idles.isEmpty }

    private func resolve(_ id: Int) -> Int { injured ? clips[id].injuredID ?? id : id }
    /// The healthy clip behind an injured one, so the list keeps its highlight.
    public var listedID: Int? { current.map { t in clips.first { $0.injuredID == t.clip }?.id ?? t.clip } }

    public func play(_ id: Int, fade f: Float? = nil) { idling = false; loopOverride = nil; start(id, fade: f) }

    private func start(_ id: Int, fade f: Float? = nil, at time: Float = 0) {
        let r = resolve(id); guard clips.indices.contains(r) else { return }
        fadeLength = max(0, f ?? crossfade)
        if let c = current, fadeLength > 0 { previous = c; fade = 0 } else { previous = nil; fade = 1 }
        current = Track(clip: r, time: time, loops: clips[r].loops); playing = true
        if time == 0 { fired += clips[r].events.filter { $0.time <= 0 } }
    }

    public func stop() { current = nil; previous = nil; playing = false; idling = false; fade = 1 }

    public func seek(_ t: Float) { guard let c = current else { return }; current!.time = clamp(t, 0, clips[c.clip].duration); previous = nil; fade = 1 }

    public func setInjured(_ on: Bool) {
        guard on != injured else { return }
        let base = listedID; injured = on
        guard let base, let c = current, resolve(base) != c.clip else { return }
        // same moment of the move, in the other version
        let k = clips[c.clip].duration > 0 ? c.time / clips[c.clip].duration : 0, was = playing
        start(base, fade: 0.35, at: k * clips[resolve(base)].duration); playing = was
    }

    public func setIdling(_ on: Bool) {
        guard on, let b = breathing else { idling = false; return }
        idling = true; loopOverride = nil; start(b.id); idleWait = Float.random(in: 1.5...4, using: &random)
    }

    public func takeEvents() -> [ClipEvent] { defer { fired = [] }; return fired }

    /// Moves time on. Returns true while something changes.
    @discardableResult public func advance(_ dt: Float) -> Bool {
        guard playing, let c = current else { return false }
        let e = clips[c.clip], step = dt * speed
        if previous != nil { fade += dt / max(fadeLength, 1e-3); if fade >= 1 { fade = 1; previous = nil } else { previous!.time = Self.wrap(previous!.time + step, clips[previous!.clip].duration, previous!.loops) } }
        var t = c.time + step
        fired += e.events.filter { $0.time > c.time && $0.time <= t }
        if e.duration <= 0 { return previous != nil }
        if t >= e.duration || t < 0 {
            if isLooping { let over = t; t = Self.wrap(t, e.duration, true); if over >= e.duration { fired += e.events.filter { $0.time <= t } } }
            else { t = clamp(t, 0, e.duration); current!.time = t; finish(e); return true }
        }
        current!.time = t
        if idling {
            idleWait -= dt
            if idleWait <= 0, clips[c.clip].loops, let pick = idles.randomElement(using: &random) { start(pick.id, fade: 0.45); idleWait = pick.loops ? Float.random(in: 3...6, using: &random) : .infinity }
            else if idleWait <= 0, let b = breathing { start(b.id, fade: 0.45) }
        }
        return true
    }

    private func finish(_ e: ClipEntry) {
        if idling, let b = breathing { start(b.id, fade: 0.45); idleWait = Float.random(in: 2.5...7, using: &random); return }
        if let n = e.next, let i = clips.firstIndex(where: { $0.name == n }) { loopOverride = nil; start(clips.first { $0.injuredID == i }?.id ?? i, fade: min(crossfade, 0.2)); return }
        playing = false
    }

    private static func wrap(_ t: Float, _ d: Float, _ loops: Bool) -> Float {
        guard d > 0 else { return 0 }
        if !loops { return clamp(t, 0, d) }
        let r = t.truncatingRemainder(dividingBy: d); return r < 0 ? r + d : r
    }

    /// How much of each prop is there now, 0...1. It follows the clip's `attach` and `detach` marks and the crossfade, so scrubbing shows the same as playing.
    public var props: [String: Float] {
        var o: [String: Float] = [:]; let k = previous == nil ? 1 : smoothstep(fade)
        if let c = current, let p = clips[c.clip].prop { o[p, default: 0] += clips[c.clip].presence(at: c.time) * k }
        if let c = previous, let p = clips[c.clip].prop { o[p, default: 0] += clips[c.clip].presence(at: c.time) * (1 - k) }
        return o
    }

    /// The pose now: local transforms per node and shape weights per mesh node.
    public func pose() -> (local: [TRS], weights: [Int: [Float]]) {
        var local = asset.nodes.map(\.rest), w: [Int: [Float]] = [:]
        guard let c = current else { return (local, w) }
        ClipSampler.apply(asset.animations[c.clip], at: c.time, to: &local, weights: &w)
        if let p = previous {
            var from = asset.nodes.map(\.rest), fw: [Int: [Float]] = [:]
            ClipSampler.apply(asset.animations[p.clip], at: p.time, to: &from, weights: &fw)
            let k = smoothstep(fade)
            for i in local.indices where local[i] != from[i] { local[i] = from[i].blended(to: local[i], k) }
            for n in Set(w.keys).union(fw.keys) {
                let len = max(w[n]?.count ?? 0, fw[n]?.count ?? 0), a = fw[n] ?? Array(repeating: 0, count: len), b = w[n] ?? Array(repeating: 0, count: len)
                w[n] = zip(a, b).map { $0 + ($1 - $0) * k }
            }
        }
        return (local, w)
    }
}

public enum ClipSampler {
    public static func apply(_ a: Animation, at t: Float, to local: inout [TRS], weights: inout [Int: [Float]]) {
        for c in a.channels {
            let (i, k, h) = locate(c.times, t)
            switch c.path {
            case .rotation:
                func q(_ n: Int, _ part: Int = 0) -> V4 { let o = c.interpolation == .cubic ? (n * 3 + part) * 4 : n * 4; return V4(c.values[o], c.values[o+1], c.values[o+2], c.values[o+3]) }
                switch c.interpolation {
                case .linear: local[c.node].r = Quat(vector: q(i)).safe.blended(to: Quat(vector: q(min(i + 1, c.times.count - 1))).safe, k)
                case .step: local[c.node].r = Quat(vector: q(i)).safe
                case .cubic: let j = min(i + 1, c.times.count - 1); local[c.node].r = Quat(vector: hermite(q(i, 1), q(i, 2) * h, q(j, 1), q(j, 0) * h, k)).safe
                }
            case .translation, .scale:
                func v(_ n: Int, _ part: Int = 0) -> V4 { let o = c.interpolation == .cubic ? (n * 3 + part) * 3 : n * 3; return V4(c.values[o], c.values[o+1], c.values[o+2], 0) }
                let j = min(i + 1, c.times.count - 1)
                let x: V4 = switch c.interpolation { case .linear: v(i) + (v(j) - v(i)) * k; case .step: v(i); case .cubic: hermite(v(i, 1), v(i, 2) * h, v(j, 1), v(j, 0) * h, k) }
                if c.path == .scale { local[c.node].s = x.xyz } else { local[c.node].t = x.xyz }
            case .weights:
                let n = c.width, j = min(i + 1, c.times.count - 1), cubic = c.interpolation == .cubic
                weights[c.node] = (0..<n).map { e in
                    let a = c.values[cubic ? (i * 3 + 1) * n + e : i * n + e], b = c.values[cubic ? (j * 3 + 1) * n + e : j * n + e]
                    if c.interpolation == .step { return a }
                    if cubic { return hermite(V4(a, 0, 0, 0), V4(c.values[(i * 3 + 2) * n + e] * h, 0, 0, 0), V4(b, 0, 0, 0), V4(c.values[j * 3 * n + e] * h, 0, 0, 0), k).x }
                    return a + (b - a) * k
                }
            }
        }
    }

    /// Key before `t`, position between it and the next, and the length of that span.
    static func locate(_ times: [Float], _ t: Float) -> (Int, Float, Float) {
        guard times.count > 1, t > times[0] else { return (0, 0, 0) }
        if t >= times[times.count - 1] { return (times.count - 1, 0, 0) }
        var lo = 0, hi = times.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if times[m] <= t { lo = m } else { hi = m } }
        let h = times[hi] - times[lo]
        return (lo, h > 0 ? (t - times[lo]) / h : 0, h)
    }

    private static func hermite(_ a: V4, _ ta: V4, _ b: V4, _ tb: V4, _ k: Float) -> V4 {
        let k2 = k * k, k3 = k2 * k
        return a * (2 * k3 - 3 * k2 + 1) + ta * (k3 - 2 * k2 + k) + b * (3 * k2 - 2 * k3) + tb * (k3 - k2)
    }
}
