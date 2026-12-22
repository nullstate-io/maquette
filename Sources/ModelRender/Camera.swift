import Foundation
import ModelCore
import simd

public struct Camera: Equatable {
    public var target = V3(), azimuth: Float = -34, elevation: Float = 8, distance: Float = 5, parallel = false
    public static let fov: Float = 26 * .pi / 180
    public init() {}

    public static let views: [(title: String, azimuth: Float, elevation: Float)] = [
        ("Front", 0, 0), ("Left side", 90, 0), ("Rear", 180, 0), ("Right side", -90, 0), ("Three-quarter", -34, 8), ("Rear three-quarter", 146, 10), ("Top", 0, 89.9),
    ]

    public var direction: V3 { Look.direction(azimuth, elevation) }
    public var position: V3 { target + direction * distance }
    var right: V3 { let a = azimuth * .pi / 180; return V3(cos(a), 0, -sin(a)) }
    var up: V3 { simd_cross(direction, right) }

    public var view: M4 {
        let r = right, u = up, d = direction, p = position
        return M4(V4(r.x, u.x, d.x, 0), V4(r.y, u.y, d.y, 0), V4(r.z, u.z, d.z, 0), V4(-simd_dot(r, p), -simd_dot(u, p), -simd_dot(d, p), 1))
    }

    /// Reversed depth (1 near, 0 far) with an endless far plane, so close detail never flickers.
    func projection(aspect: Float, radius: Float, jitter: V2 = V2()) -> (matrix: M4, params: V4) {
        let near = max(distance * 0.004, radius * 0.003), t = tan(Self.fov / 2)
        if parallel {
            let h = t * distance, w = h * aspect, n = -radius * 12, f = distance + radius * 12, s = 1 / (f - n)
            // view z = -distance is the target; depth 1 at n, 0 at f
            return (M4(V4(1 / w, 0, 0, 0), V4(0, 1 / h, 0, 0), V4(0, 0, s, 0), V4(jitter.x, jitter.y, f * s, 1)), V4(w, h, n, f))
        }
        return (M4(V4(1 / (t * aspect), 0, 0, 0), V4(0, 1 / t, 0, 0), V4(-jitter.x, -jitter.y, 0, -1), V4(0, 0, near, 0)), V4(t * aspect, t, near, 0))
    }

    /// Point on screen (0...1, y down) of a point in the world; nil behind the camera.
    public func project(_ p: V3, aspect: Float, radius: Float) -> V2? {
        let c = projection(aspect: aspect, radius: radius).matrix * view * V4(p, 1)
        guard c.w > 1e-6 else { return nil }
        return V2(c.x / c.w * 0.5 + 0.5, 0.5 - c.y / c.w * 0.5)
    }

    /// World movement for a drag of `d` (fraction of the picture's height, y down) at the depth of `p`.
    public func drag(_ d: V2, at p: V3) -> V3 {
        let depth = parallel ? distance : max(0.01, simd_dot(position - p, direction)), h = 2 * tan(Self.fov / 2) * depth
        return right * d.x * h - up * d.y * h
    }

    public mutating func pan(_ d: V2) { target -= drag(d, at: target) }

    /// Distance and target that show a box whole from the present direction.
    public mutating func fit(_ b: Bounds, aspect: Float, margin: Float = 1.03) {
        guard !b.isEmpty else { return }
        target = b.center; let r = right, u = up, d = direction, t = tan(Self.fov / 2); var need: Float = 0.01
        for i in 0..<8 { let q = V3(i & 1 == 0 ? b.lo.x : b.hi.x, i & 2 == 0 ? b.lo.y : b.hi.y, i & 4 == 0 ? b.lo.z : b.hi.z) - target
            let z = parallel ? 0 : simd_dot(q, d); need = max(need, abs(simd_dot(q, r)) / (t * aspect) + z, abs(simd_dot(q, u)) / t + z) }
        distance = need * margin
    }

    /// Smooth approach to another camera; false once it has arrived.
    public mutating func approach(_ g: Camera, _ k: Float) -> Bool {
        parallel = g.parallel
        let gap = abs(g.azimuth - azimuth) + abs(g.elevation - elevation) + (g.target - target).length / max(g.distance, 1e-5) * 60 + abs(g.distance / distance - 1) * 60
        if gap < 0.02 { let moved = self != g; self = g; return moved }
        azimuth += (g.azimuth - azimuth) * k; elevation += (g.elevation - elevation) * k; target += (g.target - target) * k; distance *= pow(g.distance / distance, k); return true
    }
}
