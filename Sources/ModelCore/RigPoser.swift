import Foundation
import simd

/// Joint sliders and dragged handles, laid over whatever pose comes in (rest or a playing clip).
public final class RigPoser {
    public enum Handle: Hashable { case chain(Int), look, body }
    public let asset: ModelAsset, rig: Rig
    /// Slider angles per joint (degrees), added to the incoming pose.
    public private(set) var angles: [Int: [Float]] = [:]
    /// How far a handle was dragged from where the incoming pose puts it.
    public private(set) var offsets: [Handle: V3] = [:]
    /// Feet pinned to a place on the ground.
    public private(set) var locks: [Int: (position: V3, rotation: Quat)] = [:]
    public private(set) var positions: [Handle: V3] = [:]          // where each handle is now, in model space
    public private(set) var misses: [Int: Float] = [:]
    private let restQ: [simd_quatd], restP: [simd_quatd]
    private let bodyNode: Int?

    public init(_ a: ModelAsset, _ r: Rig) {
        asset = a; rig = r
        restQ = a.restWorld.map { simd_quatd($0.rotation) }
        restP = a.nodes.map { n in n.parent >= 0 ? simd_quatd(a.restWorld[n.parent].rotation) : simd_quatd(ix: 0, iy: 0, iz: 0, r: 1) }
        // the body handle moves the joint both legs hang from
        let legs = r.chains.filter(\.isLeg).map { a.nodes[$0.joints[0].node].parent }
        bodyNode = legs.first.flatMap { n in n >= 0 && legs.allSatisfy { $0 == n } ? n : nil }
    }

    public var handles: [Handle] { rig.chains.indices.map { .chain($0) } + (rig.look != nil ? [.look] : []) + (bodyNode != nil ? [.body] : []) }
    public func title(_ h: Handle) -> String { switch h { case .chain(let i): rig.chains[i].title; case .look: "Head"; case .body: "Body" } }
    public var isActive: Bool { !angles.isEmpty || !offsets.isEmpty || !locks.isEmpty }
    public var isPosed: Bool { !angles.isEmpty || !offsets.isEmpty }

    public func reset() { angles = [:]; offsets = [:]; locks = [:]; misses = [:] }
    public func setAngle(_ joint: Int, _ dof: Int, _ v: Float) {
        var a = angles[joint] ?? rig.joints[joint].dofs.map { _ in 0 }; a[dof] = v
        angles[joint] = a.allSatisfy { abs($0) < 0.01 } ? nil : a
    }
    public func angle(_ joint: Int, _ dof: Int) -> Float { angles[joint]?[dof] ?? 0 }

    /// Moves a handle to a point in model space. Dragging a locked foot moves its lock.
    public func drag(_ h: Handle, to p: V3) {
        if case .chain(let i) = h, let l = locks[i] { locks[i] = (p, l.rotation); return }
        guard let now = positions[h] else { return }
        offsets[h, default: V3()] += p - now
        positions[h] = p
    }
    public func release(_ h: Handle) { offsets[h] = nil }

    /// Locks a foot where it stands in `local`, or lets it go.
    public func setLock(_ chain: Int, _ on: Bool, world: [M4]) {
        guard on else { locks[chain] = nil; return }
        let n = rig.chains[chain].joints[2].node
        locks[chain] = (world[n].translation, Quat(rotation(n, world))); offsets[.chain(chain)] = nil
    }

    // MARK: applying

    private func rotation(_ n: Int, _ w: [M4]) -> simd_quatd { simd_quatd(w[n].rotation) * restQ[n].conjugate }
    private func parentRotation(_ n: Int, _ w: [M4]) -> simd_quatd { let p = asset.nodes[n].parent; return p >= 0 ? rotation(p, w) : simd_quatd(ix: 0, iy: 0, iz: 0, r: 1) }
    /// Local rotation in the file's axes for a rotation in model axes, and back.
    private func toFile(_ q: simd_quatd, _ n: Int) -> Quat { Quat((restP[n].conjugate * q * restQ[n]).normalized) }
    private func fromFile(_ q: Quat, _ n: Int) -> simd_quatd { restP[n] * simd_quatd(q) * restQ[n].conjugate }

    /// The joint's present angles in degrees, for reading out.
    public func present(_ joint: Int, _ local: [TRS]) -> [Double] { let j = rig.joints[joint]; return j.angles(fromFile(local[j.node].r, j.node)) }

    /// Changes `local` in place and returns the finished world matrices.
    public func apply(_ local: inout [TRS]) -> [M4] {
        for (j, a) in angles {
            let k = rig.joints[j], base = fromFile(local[k.node].r, k.node)
            let v = zip(k.angles(base), a).map { $0 + Double($1) }
            local[k.node].r = toFile(k.quaternion(k.clamped(v)), k.node)
        }
        var w = asset.worldMatrices(local)
        // hands and feet keep the turn the pose gave them while the body moves
        let wanted = rig.chains.map { rotation($0.joints[2].node, w) }, ends = rig.chains.map { w[$0.joints[2].node].translation }
        if let b = bodyNode {
            if let o = offsets[.body] {
                let p = asset.nodes[b].parent; let inv = p >= 0 ? w[p].inverse : .identity
                local[b].t += inv.direction(o); w = asset.worldMatrices(local)
            }
            positions[.body] = w[b].translation
        }
        misses = [:]
        for (i, c) in rig.chains.enumerated() {
            let id = Handle.chain(i), moved = offsets[.body] != nil && c.isLeg && locks[i] == nil && offsets[id] == nil
            guard locks[i] != nil || offsets[id] != nil else { positions[id] = moved ? w[c.joints[2].node].translation : ends[i]; continue }
            let target = locks[i]?.position ?? ends[i] + offsets[id]!
            let a = c.joints[0].node, origin = w[a].translation, elbow = w[c.joints[1].node].translation, end = w[c.joints[2].node].translation
            // keep the elbow on the side it is on; fall back to the usual side when the limb is straight
            let parent = parentRotation(a, w), axis = (end - origin).unit, out = (elbow - origin) - axis * simd_dot(elbow - origin, axis)
            let usual = V3(parent.act(SIMD3<Double>(c.pole))), k = smoothstep((out.length - 0.01) / 0.05)
            let pole = usual.unit * (1 - k) + out.unit * k
            let s = c.solve(parent: parent, origin: SIMD3<Double>(origin), target: SIMD3<Double>(target), pole: SIMD3<Double>(pole), end: locks[i].map { simd_quatd($0.rotation) } ?? wanted[i])
            local[a].r = toFile(s.q1, a); local[c.joints[1].node].r = toFile(s.q2, c.joints[1].node)
            if let q = s.q3 { local[c.joints[2].node].r = toFile(q, c.joints[2].node) }
            misses[i] = Float(s.miss); positions[id] = target
            w = asset.worldMatrices(local)
        }
        if let l = rig.look {
            let head = l.joints.last!, n = rig.joints[head].node, reach = max(0.25, asset.restBounds.size.y * 0.28)
            let front = V3(rotation(n, w).act(SIMD3(0, 0, 1))), at = w[n].translation + front * reach
            if let o = offsets[.look], let first = l.joints.first {
                let pn = rig.joints[first].node, pq = parentRotation(pn, w), d = pq.conjugate.act(SIMD3<Double>((at + o - w[n].translation).unit))
                let turn = atan2(d.x, d.z) * 180 / .pi, nod = -asin(min(1, max(-1, d.y))) * 180 / .pi
                let r = RigJoint.vector(RigJoint.rotation(SIMD3(0, turn, 0)) * RigJoint.rotation(SIMD3(nod, 0, 0)))
                for (j, share) in zip(l.joints, l.share) { let k = rig.joints[j]; local[k.node].r = toFile(k.clamped(RigJoint.rotation(r * Double(share))), k.node) }
                w = asset.worldMatrices(local); positions[.look] = at + o
            } else { positions[.look] = at }
        }
        if isActive, !rig.helpers.isEmpty { applyHelpers(&local); w = asset.worldMatrices(local) }
        return w
    }

    /// Plates that ride on a joint: tables of turn and slide against the driving angles.
    private func applyHelpers(_ local: inout [TRS]) {
        for h in rig.helpers {
            var at: [(Int, Float)] = []
            for (d, g) in zip(h.drivers, h.grid) {
                let x = Float(present(d.joint, local)[d.dof]); var i = 0
                while i < g.count - 2, x >= g[i + 1] { i += 1 }
                at.append((i, clamp((x - g[i]) / (g[i + 1] - g[i]))))
            }
            func row(_ i: Int, _ k: Int, _ c: Int) -> Float { h.table[i][k][c] }
            let (i, a) = at[0]
            let v = (0..<6).map { c -> Float in
                if at.count == 1 { return row(i, 0, c) * (1 - a) + row(i + 1, 0, c) * a }
                let (k, b) = at[1]
                return (row(i, k, c) * (1 - b) + row(i, k + 1, c) * b) * (1 - a) + (row(i + 1, k, c) * (1 - b) + row(i + 1, k + 1, c) * b) * a
            }
            let q = RigJoint.rotation(SIMD3<Double>(V3(v[0], v[1], v[2]).fromPythonAxes)), slide = V3(v[3], v[4], v[5]).fromPythonAxes / 100
            local[h.node].r = toFile(q, h.node)
            local[h.node].t = asset.nodes[h.node].rest.t + V3(restP[h.node].conjugate.act(SIMD3<Double>(slide)))
        }
    }
}
