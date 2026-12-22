import Foundation
import simd

/// Where each part goes when the model is taken apart.
public enum Explode {
    public static func offsets(_ m: ModelAsset, _ parts: [Part]) -> [V3] {
        var out = [V3](repeating: V3(), count: parts.count)
        let live = parts.filter { $0.wreckOf == nil && $0.prop == nil }
        guard live.count > 1 else { return out }
        if case .parts(let t) = m.setpiece?.explode {
            for p in parts { if let v = t[p.name] { out[p.id] = v } else if var v = t[p.base] { if p.side == "right" { v.x = -v.x }; out[p.id] = v } }
        } else {
            var home = [V3](repeating: V3(), count: parts.count)
            let all = live.reduce(into: Bounds()) { $0.add($1.bounds) }, C = all.center
            var rules: [(Pattern, V3)] = []
            if case .rules(let r) = m.setpiece?.explode { rules = r.map { (Pattern($0.pattern), $0.offset) } }
            for p in live {
                var o = rules.first { $0.0.matches(p.base) }?.1 ?? V3()
                if p.side == "right" { o.x = -o.x }
                home[p.id] = o + (p.center - C) * V3(0.75, 0.7, 0.75)
            }
            spread(live, home, all, &out)
        }
        for p in parts { if let o = p.wreckOf, o >= 0 { out[p.id] = out[o] } }
        return out
    }

    /// Pushes parts apart until their outlines stop overlapping in both three-quarter views.
    private static func spread(_ live: [Part], _ home: [V3], _ all: Bounds, _ out: inout [V3]) {
        let n = live.count, gap = all.radius * 0.012, scale = all.radius
        var pos = live.map { $0.center + home[$0.id] }, half = live.map { $0.bounds.size / 2 * 0.8 }
        let goal = pos
        for i in 0..<n { half[i] += V3(repeating: gap / 2) }
        // coincident parts need a nudge to know which way to go
        for i in 0..<n { let a = Float(i) * 2.399963; pos[i] += V3(cos(a), sin(a * 1.7) * 0.6, sin(a)) * scale * 0.004 }
        let views = [Float(-34), 34].map { V2(cos($0 * .pi / 180), sin($0 * .pi / 180)) }
        let rounds = n > 900 ? 60 : n > 300 ? 180 : 320
        for it in 0..<rounds {
            var move = [V3](repeating: V3(), count: n), hits = [Float](repeating: 0, count: n)
            for v in views {
                let u = pos.map { $0.x * v.x - $0.z * v.y }, hu = half.map { $0.x * abs(v.x) + $0.z * abs(v.y) }
                for i in 0..<n { for j in (i + 1)..<max(n, i + 1) {
                    let oy = half[i].y + half[j].y - abs(pos[i].y - pos[j].y); if oy <= 0 { continue }
                    let ou = hu[i] + hu[j] - abs(u[i] - u[j]); if ou <= 0 { continue }
                    let wi = half[j].length / (half[i].length + half[j].length)
                    var d: V3
                    if ou * 0.9 < oy { d = V3(v.x, 0, -v.y) * (u[i] >= u[j] ? ou : -ou) } else { d = V3(0, pos[i].y >= pos[j].y ? oy : -oy, 0) }
                    d *= 0.5
                    move[i] += d * wi; move[j] -= d * (1 - wi); hits[i] += 1; hits[j] += 1
                } }
            }
            let hold = 0.014 * (1 - Float(it) / Float(rounds))
            for i in 0..<n { if hits[i] > 0 { pos[i] += move[i] / hits[i] * (hits[i] > 2 ? 1.4 : 1) }; pos[i] += (goal[i] - pos[i]) * hold }
        }
        // keep the lowest part on the floor side of where it started
        let low = (0..<n).map { pos[$0].y - live[$0].bounds.size.y / 2 }.min() ?? 0, up = max(0, all.lo.y + 0.02 * scale - low)
        for i in 0..<n { out[live[i].id] = pos[i] - live[i].center + V3(0, up, 0) }
    }
}
