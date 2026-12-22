import Foundation
import simd

public typealias V2 = SIMD2<Float>
public typealias V3 = SIMD3<Float>
public typealias V4 = SIMD4<Float>
public typealias Quat = simd_quatf
public typealias M4 = simd_float4x4

public extension simd_quatf {
    static let identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    /// Rotation that takes direction `a` to direction `b`, also when they are opposite.
    static func between(_ a: V3, _ b: V3) -> Quat {
        let a = a.unit, b = b.unit, d = simd_dot(a, b)
        if d < -0.999999 { return Quat(angle: .pi, axis: a.anyPerpendicular) }
        let c = simd_cross(a, b)
        return simd_normalize(Quat(ix: c.x, iy: c.y, iz: c.z, r: 1 + d))
    }
    /// Shortest-path blend that never returns NaN.
    func blended(to q: Quat, _ t: Float) -> Quat { t <= 0 ? self : t >= 1 ? q : simd_slerp(self, q, t) }
    var safe: Quat { let l = length; return l.isFinite && l > 1e-6 ? simd_normalize(self) : .identity }
}

public extension SIMD3 where Scalar == Float {
    var unit: V3 { let l = simd_length(self); return l > 1e-12 ? self / l : V3(0, 1, 0) }
    var length: Float { simd_length(self) }
    var anyPerpendicular: V3 { simd_cross(self, abs(x) < 0.8 ? V3(1, 0, 0) : V3(0, 1, 0)).unit }
    /// Setpiece's Python axes (z up, front -y) to glTF axes (y up, front +z).
    var fromPythonAxes: V3 { V3(x, z, -y) }
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
}

public extension simd_float4x4 {
    static let identity = matrix_identity_float4x4
    init(translation t: V3) { self = matrix_identity_float4x4; columns.3 = V4(t, 1) }
    init(scale s: V3) { self.init(diagonal: V4(s, 1)) }
    var translation: V3 { columns.3.xyz }
    func point(_ p: V3) -> V3 { (self * V4(p, 1)).xyz }
    func direction(_ d: V3) -> V3 { (self * V4(d, 0)).xyz }
    /// Rotation with any scale removed.
    var rotation: Quat {
        var c0 = columns.0.xyz, c1 = columns.1.xyz, c2 = columns.2.xyz
        let l0 = c0.length, l1 = c1.length, l2 = c2.length
        guard l0 > 1e-9, l1 > 1e-9, l2 > 1e-9 else { return .identity }
        c0 /= l0; c1 /= l1; c2 /= l2
        if simd_dot(simd_cross(c0, c1), c2) < 0 { c0 = -c0 }
        return Quat(simd_float3x3(c0, c1, c2)).safe
    }
    var normalMatrix: M4 {
        let m = simd_float3x3(columns.0.xyz, columns.1.xyz, columns.2.xyz)
        let d = m.determinant
        let n = abs(d) > 1e-20 ? m.inverse.transpose : m
        return M4(V4(n.columns.0, 0), V4(n.columns.1, 0), V4(n.columns.2, 0), V4(0, 0, 0, 1))
    }
    var isMirrored: Bool { simd_float3x3(columns.0.xyz, columns.1.xyz, columns.2.xyz).determinant < 0 }
}

public extension SIMD4 where Scalar == Float { var xyz: V3 { V3(x, y, z) } }

public struct TRS: Equatable {
    public var t = V3(), r = Quat.identity, s = V3(1, 1, 1)
    public init(t: V3 = V3(), r: Quat = .identity, s: V3 = V3(1, 1, 1)) { self.t = t; self.r = r; self.s = s }
    public init(_ m: M4) {
        t = m.translation; r = m.rotation
        s = V3(m.columns.0.xyz.length, m.columns.1.xyz.length, m.columns.2.xyz.length)
        if m.isMirrored { s.x = -s.x }
    }
    public var matrix: M4 {
        let m = simd_float3x3(r)
        return M4(V4(m.columns.0 * s.x, 0), V4(m.columns.1 * s.y, 0), V4(m.columns.2 * s.z, 0), V4(t, 1))
    }
    public func blended(to o: TRS, _ k: Float) -> TRS { TRS(t: t + (o.t - t) * k, r: r.blended(to: o.r, k), s: s + (o.s - s) * k) }
}

public struct Bounds: Equatable {
    public var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
    public init() {}
    public init(lo: V3, hi: V3) { self.lo = lo; self.hi = hi }
    public var isEmpty: Bool { !(lo.x <= hi.x) }
    public var center: V3 { isEmpty ? V3() : (lo + hi) / 2 }
    public var size: V3 { isEmpty ? V3() : hi - lo }
    public var radius: Float { size.length / 2 }
    public mutating func add(_ p: V3) { lo = simd_min(lo, p); hi = simd_max(hi, p) }
    public mutating func add(_ b: Bounds) { if !b.isEmpty { add(b.lo); add(b.hi) } }
    public func transformed(_ m: M4) -> Bounds {
        guard !isEmpty else { return self }
        let c = m.point(center), h = size / 2
        let e = simd_abs(m.columns.0.xyz) * h.x + simd_abs(m.columns.1.xyz) * h.y + simd_abs(m.columns.2.xyz) * h.z
        return Bounds(lo: c - e, hi: c + e)
    }
}

@inlinable public func clamp(_ x: Float, _ a: Float = 0, _ b: Float = 1) -> Float { min(b, max(a, x)) }
@inlinable public func smoother(_ x: Float) -> Float { let t = clamp(x); return t * t * t * (t * (t * 6 - 15) + 10) }
@inlinable public func smoothstep(_ x: Float) -> Float { let t = clamp(x); return t * t * (3 - 2 * t) }

/// Small repeatable random source: the same seed always gives the same damage and the same idle order.
public struct SeededRandom: RandomNumberGenerator {
    var s: UInt64
    public init(_ seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }
    public mutating func next() -> UInt64 {
        s = s &+ 0x9E3779B97F4A7C15
        var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
