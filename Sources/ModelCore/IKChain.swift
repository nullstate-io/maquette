import Foundation
import simd

/// Two-bone solve with a pole direction, then joint limits. The steps are those of rig/README.md and rig/rig.py `solve_ik`, in double precision.
public struct IKChain {
    public let name: String
    public let joints: [RigJoint]              // shoulder, elbow, hand
    let u, f, h: SIMD3<Double>                 // upper bone, lower bone, hinge axis, all at rest in model axes
    let k0, r, ph, lo, hi, dmin, dmax: Double
    let sgn: Double, twistShare: Double
    public let pole: V3
    public var isLeg: Bool { name.hasPrefix("leg") }
    public var title: String { let s = Naming.split(name).side; return (isLeg ? "Foot" : "Hand") + (s.isEmpty ? "" : ", " + s) }

    public init?(name: String, joints ids: [Int], rig: Rig, pole: V3, reach: Float, twistShare: Float) {
        self.name = name; self.pole = pole; self.twistShare = Double(twistShare)
        joints = ids.map { rig.joints[$0] }
        let p = joints.map { SIMD3<Double>($0.pivot) }
        u = p[1] - p[0]; f = p[2] - p[1]
        guard simd_length(u) > 1e-6, simd_length(f) > 1e-6 else { return nil }
        var limits = (0.0, 150.0)
        if joints[1].limit == .hinge { h = SIMD3<Double>(joints[1].dofs[0].axis); limits = (Double(joints[1].dofs[0].min), Double(joints[1].dofs[0].max)) }
        else {
            let c = simd_cross(u, f), bent = simd_length(c) / (simd_length(u) * simd_length(f))
            h = bent > 0.02 ? simd_normalize(c) : simd_normalize(simd_cross(u, SIMD3(0.0001, 0.0002, name.hasPrefix("leg") ? -1 : 1)))
            limits.0 = -180
        }
        let A = simd_dot(u, h) * simd_dot(f, h), B = simd_dot(u, f) - A, C = simd_dot(u, simd_cross(h, f))
        k0 = (simd_dot(u, u) + simd_dot(f, f)) / 2 + A; ph = atan2(C, B); r = hypot(B, C)
        lo = max(limits.0 * .pi / 180, ph); hi = limits.1 * .pi / 180         // the branch past full stretch: distance falls as the hinge bends
        let (K, R, P) = (k0, r, ph); func dist(_ x: Double) -> Double { max(0, 2 * (K + R * cos(x - P))).squareRoot() }
        dmin = dist(hi); dmax = dist(lo) * Double(reach)
        guard dmin < dmax else { return nil }
        let mid = RigJoint.rotation(h * ((lo + hi) / 2 * 180 / .pi)), chord = u + mid.act(f)
        sgn = simd_dot(simd_cross(h, chord), u) < 0 ? -1 : 1
    }

    public struct Solution { public var q1, q2: simd_quatd, q3: simd_quatd?, miss: Double }

    /// parent: world rotation above the chain; origin: where the chain starts; target: where its end should be;
    /// pole: world direction the elbow or knee points to; end: world rotation wanted for the hand or foot.
    public func solve(parent: simd_quatd, origin: SIMD3<Double>, target: SIMD3<Double>, pole: SIMD3<Double>? = nil, end: simd_quatd? = nil, limits: Bool = true) -> Solution {
        let v = target - origin, d = simd_length(v), D = min(dmax, max(dmin, d)), dir = d > 1e-9 ? v / d : SIMD3(0, -1, 0)
        let th = min(hi, max(lo, ph + acos(min(1, max(-1, (D * D / 2 - k0) / r)))))
        var q2 = RigJoint.rotation(h * (th * 180 / .pi))
        let chord = u + q2.act(f), side = simd_cross(h, chord) * sgn
        let world = Self.basis(dir, pole ?? SIMD3<Double>(self.pole)) * Self.basis(chord, side).transpose
        var q1 = parent.conjugate * simd_quatd(world)
        if limits { q1 = joints[0].clamped(q1) }
        let w1 = parent * q1
        var q3: simd_quatd?
        if let end {
            var rel = (w1 * q2).conjugate * end
            if twistShare > 0, joints[1].dofs.count > 1, joints[1].limit == .hinge {
                let a = SIMD3<Double>(joints[1].dofs[1].axis), tw = simd_dot(RigJoint.vector(RigJoint.swingTwist(rel, a).twist), a)
                var tau = tw * twistShare; if limits { tau = min(Double(joints[1].dofs[1].max), max(Double(joints[1].dofs[1].min), tau)) }
                q2 = q2 * RigJoint.rotation(a * tau); rel = RigJoint.rotation(-a * tau) * rel
            }
            q3 = limits ? joints[2].clamped(rel) : rel
        }
        let reached = origin + w1.act(u + q2.act(f))
        return Solution(q1: q1.normalized, q2: q2.normalized, q3: q3?.normalized, miss: simd_length(reached - target))
    }

    /// Columns: d, p made perpendicular to d, d x p.
    static func basis(_ d: SIMD3<Double>, _ p: SIMD3<Double>) -> simd_double3x3 {
        let d = simd_normalize(d); var e = p - d * simd_dot(p, d)
        if simd_length(e) < 1e-6 { let alt = abs(d.x) < 0.9 ? SIMD3<Double>(1, 0, 0) : SIMD3(0, 0, -1); e = alt - d * simd_dot(alt, d) }
        e = simd_normalize(e); return simd_double3x3(d, e, simd_cross(d, e))
    }
}
