import CoreGraphics
import Foundation
import ModelCore
import simd

struct Shape {
    var p: [V3] = [], n: [V3] = [], uv: [Float] = [], i: [UInt32] = []

    /// Rounded box made of a subdivided cube pushed toward a superellipsoid: smooth, closed and UV mapped.
    static func block(_ size: V3, at c: V3 = V3(), round: Float = 0.35, steps k: Int = 14) -> Shape {
        var s = Shape(); let h = size / 2
        for f in 0..<6 {
            let ax = f / 2, sg: Float = f % 2 == 0 ? 1 : -1, base = UInt32(s.p.count)
            for a in 0...k { for b in 0...k {
                let u = Float(a) / Float(k) * 2 - 1, v = Float(b) / Float(k) * 2 - 1
                var q = V3(); q[ax] = sg; q[(ax + 1) % 3] = u * sg; q[(ax + 2) % 3] = v
                let inner = simd_clamp(q, V3(repeating: -(1 - round)), V3(repeating: 1 - round)), d = (q - inner).unit
                s.p.append(c + (inner + d * round) * h); s.n.append((d / h).unit); s.uv += [(u + 1) / 2, (v + 1) / 2]
            } }
            let w = UInt32(k + 1)
            for a in 0..<UInt32(k) { for b in 0..<UInt32(k) { let o = base + a * w + b; s.i += [o, o + w, o + w + 1, o, o + w + 1, o + 1] } }
        }
        return s
    }

    static func tube(from a: V3, to b: V3, radius r: Float, bulge: Float = 0.12, rings: Int = 24, sides: Int = 28) -> Shape {
        var s = Shape(); let d = (b - a).unit, x = d.anyPerpendicular, y = simd_cross(d, x)
        for i in 0...rings { for j in 0...sides {
            let t = Float(i) / Float(rings), g = Float(j) / Float(sides) * 2 * .pi, o = x * cos(g) + y * sin(g), k = r * (1 + bulge * sin(t * .pi * 6) * 0.35)
            s.p.append(a + (b - a) * t + o * k); s.n.append(o); s.uv += [Float(j) / Float(sides), t]
        } }
        let w = UInt32(sides + 1)
        for i in 0..<UInt32(rings) { for j in 0..<UInt32(sides) { let o = i * w + j; s.i += [o, o + 1, o + w + 1, o, o + w + 1, o + w] } }
        return s
    }
}

enum Paint {
    /// Small tileable maps drawn in code: panels with chipped edges, matching normals, and occlusion/roughness/metal.
    static func set(_ n: Int, base: V3, metal: Float, damaged: Bool, seed: UInt64) -> (color: Data, normal: Data, orm: Data) {
        var rng = SeededRandom(seed); let g = 16, grid = (0..<(g * g)).map { _ in Float.random(in: 0...1, using: &rng) }
        func noise(_ x: Float, _ y: Float) -> Float { let X = Int(x), Y = Int(y), a = smoothstep(x - Float(X)), b = smoothstep(y - Float(Y)); func at(_ i: Int, _ j: Int) -> Float { grid[(i % g) + (j % g) * g] }
            return (at(X, Y) * (1 - a) + at(X+1, Y) * a) * (1 - b) + (at(X, Y+1) * (1 - a) + at(X+1, Y+1) * a) * b }
        let holes = (0..<7).map { _ in V3(Float.random(in: 0.1...0.9, using: &rng), Float.random(in: 0.1...0.9, using: &rng), Float.random(in: 0.02...0.05, using: &rng)) }
        var H = [Float](repeating: 0, count: n * n), C = [UInt8](repeating: 255, count: n * n * 4), N = C, O = C
        for y in 0..<n { for x in 0..<n {
            let u = Float(x) / Float(n), v = Float(y) / Float(n), e = min(min(u, 1 - u), min(v, 1 - v))
            var h = smoothstep((e - 0.06) / 0.02) * 0.6; let f = noise(u * 16, v * 16) * 0.6 + noise(u * 48, v * 48) * 0.4
            var c = base * (0.86 + 0.28 * f), r: Float = 0.42 + 0.25 * f, m = metal
            let chip = smoothstep((f - (damaged ? 0.42 : 0.70) - e * (damaged ? 0.5 : 1.8)) / 0.06)
            c = c * (1 - chip) + V3(0.42, 0.40, 0.38) * chip; r = r * (1 - chip) + 0.35 * chip; m = m * (1 - chip) + chip; h -= chip * 0.12
            if damaged { for q in holes { let d = hypot(u - q.x, v - q.y) / q.z; let k = smoothstep(1.6 - d); h -= k * 0.7; let s = smoothstep((3.4 - d) / 2.4); c *= 1 - 0.75 * s; r += 0.3 * s } }
            H[y*n+x] = h; let i = (y * n + x) * 4
            func srgb(_ x: Float) -> UInt8 { let l = clamp(x); return UInt8((l < 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055) * 255) }
            C[i] = srgb(c.x); C[i+1] = srgb(c.y); C[i+2] = srgb(c.z)
            O[i] = UInt8(clamp(0.55 + h * 0.75) * 255); O[i+1] = UInt8(clamp(r) * 255); O[i+2] = UInt8(clamp(m) * 255)
        } }
        for y in 0..<n { for x in 0..<n {
            let k = Float(n) / 128, dx = (H[y*n+(x+1)%n] - H[y*n+(x+n-1)%n]) * k * 2, dy = (H[((y+1)%n)*n+x] - H[((y+n-1)%n)*n+x]) * k * 2
            let q = V3(-dx, dy, 1).unit, i = (y * n + x) * 4      // green points up the picture
            N[i] = UInt8((q.x * 0.5 + 0.5) * 255); N[i+1] = UInt8((q.y * 0.5 + 0.5) * 255); N[i+2] = UInt8((q.z * 0.5 + 0.5) * 255)
        } }
        func png(_ a: [UInt8]) -> Data { ImageTools.png(ImageTools.image(rgba: Data(a), width: n, height: n, alpha: false)!)! }
        return (png(C), png(N), png(O))
    }
}
