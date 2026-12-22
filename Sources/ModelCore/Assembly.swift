import Foundation
import simd

/// Suit-up: the order parts arrive in and how each one moves. The motion matches the web viewer's.
public struct Assembly {
    public struct Step { public var title: String, area: String, parts: [Int], start: Float, duration: Float, direction: V3, distance: Float, split: Int?, spin: Float, center: V3, side: String; public var end: Float { start + duration } }
    public struct Arrival { public var offset = M4.identity, dissolve: Float = 0, open: Float = 0, splitAxis = 0, splitAt: Float = 0, splitWidth: Float = 0 }
    public private(set) var steps: [Step] = []
    public private(set) var duration: Float = 0
    private var stepOf: [Int: Int] = [:]

    public init?(_ m: ModelAsset, _ parts: [Part]) {
        guard let plan = m.setpiece?.assembly, !plan.isEmpty else { return nil }
        let rules = plan.map { ($0, Pattern($0.pattern)) }
        let shown = parts.filter { $0.wreckOf == nil && $0.prop == nil }
        var hit = [[Int]](repeating: [], count: rules.count), rest: [Int] = []
        for p in shown { if let r = rules.firstIndex(where: { $0.1.matches(p.base) }) { hit[r].append(p.id) } else { rest.append(p.id) } }
        // a removable head or anything else nobody planned for is there from the start
        guard hit.contains(where: { !$0.isEmpty }) else { return nil }
        var raw: [Step] = []
        for (i, r) in rules.enumerated() {
            for side in r.0.sided ? ["left", "right"] : [""] {
                let ids = hit[i].filter { !r.0.sided || parts[$0].side == side || (parts[$0].side.isEmpty && side == "left") }
                guard !ids.isEmpty else { continue }
                let c = ids.reduce(V3()) { $0 + parts[$1].center } / Float(ids.count)
                var d = r.0.direction; if side == "right" { d.x = -d.x }
                raw.append(Step(title: (r.0.title.isEmpty ? Naming.pretty(parts[ids[0]].base) : r.0.title) + (side.isEmpty ? "" : ", " + side), area: r.0.area ?? parts[ids[0]].group, parts: ids, start: 0,
                                duration: r.0.duration ?? 1.6, direction: d, distance: r.0.distance, split: r.0.split, spin: r.0.spin, center: c, side: side))
            }
        }
        var t: Float = 0
        for i in raw.indices {
            raw[i].start = t; for p in raw[i].parts { stepOf[p] = i }
            let pair = i + 1 < raw.count && raw[i].side == "left" && raw[i+1].side == "right"
            t += raw[i].area == "Exo-frame" ? 0.42 : pair ? 0.5 : 0.85
        }
        steps = raw; duration = (raw.map(\.end).max() ?? 0) + 0.4
    }

    public func step(at t: Float) -> Step? { t >= duration - 0.4 ? nil : steps.last { $0.start <= t } }
    public func arrived(at t: Float) -> Int { steps.reduce(0) { $0 + ($1.end <= t ? $1.parts.count : 0) } }

    /// nil: not there yet. Otherwise how the part is displaced at this moment.
    public func arrival(_ part: Part, at t: Float) -> Arrival? {
        guard t < duration - 0.39, let i = stepOf[part.id] else { return Arrival() }
        let s = steps[i], u = clamp((t - s.start) / s.duration)
        if u <= 0 { return nil }; if u >= 1 { return Arrival() }
        let D = s.distance, stand: Float = 0.028
        var off: Float, lift: Float = 0, turn: Float = 0, open: Float = 0
        if u < 0.66 { let k = 1 - smoother(u / 0.66); off = stand + (D - stand) * k; lift = sin(.pi * clamp(k * 0.9)) * D * 0.13; turn = k * 0.32; open = 1 }
        else if u < 0.76 { off = stand; open = 1 }
        else if u < 0.9 { let e = (u - 0.76) / 0.14; off = stand * (1 - e * e * e); open = 1 - e * e * (3 - 2 * e) }
        else { let e = (u - 0.9) / 0.1; off = -0.0022 * sin(.pi * e) * (1 - e * 0.4) }
        let spin = u < 0.76 ? s.spin : (1 - smoother((u - 0.76) / 0.2)) * s.spin
        var m = M4(translation: s.direction * off + V3(0, lift, 0) + s.center)
        if turn != 0 { let c = simd_cross(V3(0, 1, 0), s.direction); m *= M4(Quat(angle: turn * (s.side == "right" ? -1 : 1), axis: simd_length_squared(c) > 0.1 ? c.unit : V3(0, 1, 0))) }
        if spin != 0 { m *= M4(Quat(angle: spin, axis: s.direction)) }
        m *= M4(translation: -s.center)
        var a = Arrival(offset: m, dissolve: 1 - clamp(u / 0.2))
        if let ax = s.split, open > 0 { a.open = open; a.splitAxis = ax; a.splitAt = part.center[ax]; a.splitWidth = open * (part.bounds.size[ax] * 0.62 + 0.05) }
        return a
    }
}
