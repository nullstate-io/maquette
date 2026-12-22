import Foundation
import simd

/// A joint you can turn. Rotations are measured in model axes from the rest pose, so rest is always "no rotation", whatever the file's own joint axes are.
public struct RigJoint: Identifiable {
    public enum Limit { case ball, hinge, free, fixed }
    public struct DOF { public var name: String, axis: V3, min: Float, max: Float }
    public var id: Int                         // place in rig.joints
    public var node: Int, name: String, label: String, kind: String
    public var pivot: V3, limit: Limit, dofs: [DOF]
    public var isAdjustable: Bool { !dofs.isEmpty }
}

public struct Rig {
    public struct Helper { var node: Int, drivers: [(joint: Int, dof: Int)], grid: [[Float]], table: [[[Float]]] }
    public var joints: [RigJoint] = []
    public var helpers: [Helper] = []
    public var chains: [IKChain] = []
    public var look: (joints: [Int], share: [Float])?
    public var jointOfNode: [Int: Int] = [:]
    public var fromExtras = false
    /// How far a handle may sit from the reached point before it reads as out of reach.
    public static let reachTolerance: Float = 0.002

    public subscript(_ name: String) -> RigJoint? { joints.first { $0.name == name } }

    public static func build(_ m: ModelAsset) -> Rig? {
        if let j = m.setpiece?.rig, j["joints"].list.count > 0, let r = fromExtras(j, m) { return r }
        return generic(m)
    }

    /// The suit's own rig: named degrees of freedom with limits, helper plates and IK settings (Python axes, meters, degrees).
    public static func fromExtras(_ x: JSON, _ m: ModelAsset) -> Rig? {
        var r = Rig(); r.fromExtras = true
        for j in x["joints"].list {
            guard let name = j["name"].string, let node = m.nodeByName[name] ?? m.nodeByName["joint_" + name] else { continue }
            let dofs = j["dofs"].list.compactMap { d -> RigJoint.DOF? in d["axis"].v3.map { RigJoint.DOF(name: d["name"].string ?? "turn", axis: $0.unit.fromPythonAxes, min: d["min"].float ?? -180, max: d["max"].float ?? 180) } }
            let kind = j["kind"].string ?? "main"
            let lim: RigJoint.Limit = switch j["limit"].string { case "ball" where dofs.count == 3: .ball; case "hinge" where !dofs.isEmpty: .hinge; default: dofs.isEmpty ? .fixed : .hinge }
            let c = RigJoint(id: r.joints.count, node: node, name: name, label: label(j["label"].string ?? name), kind: kind, pivot: m.restWorld[node].translation, limit: lim, dofs: kind == "helper" || kind == "socket" ? [] : dofs)
            r.jointOfNode[node] = c.id; r.joints.append(c)
        }
        guard !r.joints.isEmpty else { return nil }
        let index = Dictionary(r.joints.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        for h in x["helpers"].list {
            guard let j = index[h["joint"].string ?? ""] else { continue }
            let dr = h["drivers"].strings.compactMap { s -> (joint: Int, dof: Int)? in
                let p = s.split(separator: ".").map(String.init); guard p.count == 2, let k = index[p[0]], let d = k.dofs.firstIndex(where: { $0.name == p[1] }) else { return nil }; return (k.id, d) }
            let grid = h["grid"].list.compactMap(\.floats)
            // one driver: table[i][6]; two: table[i][k][6]
            let table: [[[Float]]] = dr.count == 1 ? h["table"].list.map { [$0.floats ?? []] } : h["table"].list.map { $0.list.map { $0.floats ?? [] } }
            guard (1...2).contains(dr.count), grid.count == dr.count, grid.allSatisfy({ $0.count > 1 }), table.count == grid[0].count,
                  table.allSatisfy({ $0.count == (dr.count == 1 ? 1 : grid[1].count) && $0.allSatisfy { $0.count == 6 } }) else { continue }
            r.helpers.append(Helper(node: j.node, drivers: dr, grid: grid, table: table))
        }
        for kind in ["arm", "leg"] { for side in ["left", "right"] {
            let c = x["ik"][kind], n = c["chain"].strings.compactMap { index["\($0)_\(side)"]?.id }
            guard n.count == 3 else { continue }
            var pole = c["pole_default"].v3 ?? (kind == "arm" ? V3(0.45, 0.55, -0.7) : V3(0.12, -1, 0)); if side == "right" { pole.x = -pole.x }
            if let k = IKChain(name: "\(kind)_\(side)", joints: n, rig: r, pole: pole.fromPythonAxes, reach: c["reach"].float ?? 0.999, twistShare: c["twist_share"].float ?? 0) { r.chains.append(k) }
        } }
        let l = x["ik"]["look"], lj = l["chain"].strings.compactMap { index[$0]?.id }
        if lj.count >= 1 { r.look = (lj, l["share"].floats.flatMap { $0.count == lj.count ? $0 : nil } ?? lj.map { _ in 1 / Float(lj.count) }) }
        return r
    }

    private static func label(_ s: String) -> String {
        let t = s.lowercased().replacingOccurrences(of: " ", with: "_"), names = ["thumb": "Thumb", "finger1": "Index finger", "finger2": "Middle finger", "finger3": "Ring finger", "finger4": "Little finger"], bones = ["base": "root", "prox": "base", "mid": "middle", "tip": "tip"]
        let w = t.split(separator: "_").map(String.init); if w.count == 3, let f = names[w[0]], let b = bones[w[1]] { return "\(f) \(b), \(w[2])" }
        for side in [" left", " right"] where s.hasSuffix(side) { return Naming.pretty(String(s.dropLast(side.count))) + "," + side }
        return Naming.pretty(s)
    }

    /// Any skinned model, or one whose moving parts hang from joint_* nodes: every joint turns freely, limbs are found by their usual names.
    private static func generic(_ m: ModelAsset) -> Rig? {
        var nodes = Set(m.skins.flatMap(\.joints))
        if nodes.isEmpty { nodes = Set(m.nodes.indices.filter { m.nodes[$0].name.hasPrefix("joint_") && m.nodes[$0].mesh < 0 }) }
        guard !nodes.isEmpty else { return nil }
        var r = Rig()
        for n in m.order where nodes.contains(n) {
            let ax = [("Bend", V3(1, 0, 0)), ("Turn", V3(0, 1, 0)), ("Lean", V3(0, 0, 1))]
            let raw = m.nodes[n].name.replacingOccurrences(of: "mixamorig:", with: "").replacingOccurrences(of: "joint_", with: "")
            let (b, s) = Naming.split(raw.isEmpty ? "joint \(n)" : raw)
            r.jointOfNode[n] = r.joints.count
            r.joints.append(RigJoint(id: r.joints.count, node: n, name: m.nodes[n].name, label: Naming.pretty(b) + (s.isEmpty ? "" : ", " + s), kind: "main", pivot: m.restWorld[n].translation, limit: .free, dofs: ax.map { .init(name: $0.0, axis: $0.1, min: -180, max: 180) }))
        }
        func key(_ s: String) -> String { s.lowercased().filter(\.isLetter).replacingOccurrences(of: "mixamorig", with: "").replacingOccurrences(of: "joint", with: "") }
        func find(_ side: String, _ words: [String]) -> Int? {
            let L = String(side.prefix(1))
            for w in words { for j in r.joints { let k = key(j.name); if k == side + w || k == w + side || (j.name.lowercased().hasSuffix("_" + L) || j.name.lowercased().hasSuffix("." + L)) && k == w + L { return j.id } } }
            return nil
        }
        for side in ["left", "right"] {
            for (kind, a, b, c) in [("arm", ["upperarm", "arm"], ["forearm", "lowerarm"], ["hand"]), ("leg", ["thigh", "upleg", "upperleg"], ["shin", "leg", "lowerleg", "calf"], ["foot"])] {
                guard let i = find(side, a), let j = find(side, b), let k = find(side, c), i != j else { continue }
                let pole = kind == "arm" ? V3(side == "left" ? 0.45 : -0.45, -0.7, -0.55) : V3(0, 0, 1)
                if let ch = IKChain(name: "\(kind)_\(side)", joints: [i, j, k], rig: r, pole: pole, reach: 0.999, twistShare: 0) { r.chains.append(ch) }
            }
        }
        if let h = r.joints.first(where: { key($0.name) == "head" }) { r.look = r.joints.first { key($0.name) == "neck" }.map { ([$0.id, h.id], [0.45, 0.55]) } ?? ([h.id], [1]) }
        return r
    }
}

/// Joint angles in degrees and back, with limits. Same math as rig/rig.py.
public extension RigJoint {
    static func rotation(_ v: SIMD3<Double>) -> simd_quatd { let a = simd_length(v); return a < 1e-12 ? simd_quatd(ix: 0, iy: 0, iz: 0, r: 1) : simd_quatd(angle: a * .pi / 180, axis: v / a) }
    static func vector(_ q: simd_quatd) -> SIMD3<Double> {
        let q = q.real < 0 ? -q : q, s = simd_length(q.imag); return s > 1e-9 ? q.imag * (2 * atan2(s, q.real) / s) * 180 / .pi : q.imag * 2 * 180 / .pi
    }
    static func swingTwist(_ q: simd_quatd, _ a: SIMD3<Double>) -> (swing: simd_quatd, twist: simd_quatd) {
        let v = a * simd_dot(q.imag, a), n = (simd_length_squared(v) + q.real * q.real).squareRoot()
        var t = n < 1e-9 ? simd_quatd(ix: 0, iy: 0, iz: 0, r: 1) : simd_quatd(real: q.real / n, imag: v / n)
        if t.real < 0 { t = -t }
        return (q * t.conjugate, t)
    }
    private func axis(_ i: Int) -> SIMD3<Double> { SIMD3<Double>(dofs[i].axis) }

    func quaternion(_ v: [Double]) -> simd_quatd {
        switch limit {
        case .fixed: return simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
        case .free: return Self.rotation(SIMD3(v[0], v[1], v[2]))
        case .ball: return Self.rotation(axis(0) * v[0] + axis(1) * v[1]) * Self.rotation(axis(2) * v[2])
        case .hinge: let q = Self.rotation(axis(0) * v[0]); return dofs.count > 1 ? q * Self.rotation(axis(1) * v[1]) : q
        }
    }

    func angles(_ q: simd_quatd) -> [Double] {
        switch limit {
        case .fixed: return []
        case .free: let r = Self.vector(q); return [r.x, r.y, r.z]
        case .ball:
            let (s, t) = Self.swingTwist(q, axis(2)), r = Self.vector(s)
            return [simd_dot(r, axis(0)), simd_dot(r, axis(1)), simd_dot(Self.vector(t), axis(2))]
        case .hinge:
            if dofs.count == 1 { return [simd_dot(Self.vector(q), axis(0))] }
            let a0 = axis(0), a1 = axis(1), w = q.act(a1), p = simd_normalize(a1 - a0 * simd_dot(a1, a0)), s = simd_cross(a0, p)
            let x = atan2(simd_dot(w, s), simd_dot(w, p)) * 180 / .pi
            return [x, simd_dot(Self.vector(Self.rotation(-a0 * x) * q), a1)]
        }
    }

    func clamped(_ v: [Double]) -> [Double] {
        var v = v
        switch limit {
        case .fixed, .free: return v
        case .ball:
            let r = (0..<2).reduce(0.0) { s, i in let h = v[i] >= 0 ? Double(dofs[i].max) : -Double(dofs[i].min); return s + (h > 1e-9 ? pow(v[i] / h, 2) : v[i] == 0 ? 0 : 1e12) }.squareRoot()
            if r > 1 { v[0] /= r; v[1] /= r }
            v[2] = min(Double(dofs[2].max), max(Double(dofs[2].min), v[2]))
        case .hinge: for i in dofs.indices { v[i] = min(Double(dofs[i].max), max(Double(dofs[i].min), v[i])) }
        }
        return v
    }
    func clamped(_ q: simd_quatd) -> simd_quatd { limit == .fixed || limit == .free ? q : quaternion(clamped(angles(q))) }
}

public extension simd_quatf { init(_ q: simd_quatd) { self.init(vector: V4(SIMD4<Float>(q.vector))) } }
public extension simd_quatd { init(_ q: Quat) { self.init(vector: SIMD4<Double>(q.vector)) } }
