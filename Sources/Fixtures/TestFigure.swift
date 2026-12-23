import Foundation
import ModelCore
import simd

/// A small armored figure that uses everything the suit files use: rigid plates on joints, a skinned undersuit, a helmet over a dummy head,
/// dent shapes, wrecked twins, damaged materials, textures, props in sockets, clips with events, and `extras.maquette` in version 2.
public enum TestFigure {
    /// Joint pivots in glTF axes (y up, front +z, the wearer's left is +x).
    static let pivots: [(String, String?, V3)] = {
        var o: [(String, String?, V3)] = [("root", nil, V3()), ("pelvis", "root", V3(0, 1.08, 0)), ("spine_mid", "pelvis", V3(0, 1.18, 0)), ("chest", "spine_mid", V3(0, 1.28, 0)), ("neck", "chest", V3(0, 1.62, 0)), ("head", "neck", V3(0, 1.69, 0)), ("helmet", "head", V3(0, 1.69, 0))]
        for (s, x) in [("left", Float(1)), ("right", -1)] {
            o += [("upperarm_" + s, "chest", V3(0.27 * x, 1.54, 0)), ("forearm_" + s, "upperarm_" + s, V3(0.36 * x, 1.26, 0.0)), ("hand_" + s, "forearm_" + s, V3(0.42 * x, 1.02, 0.08)), ("socket_grip_" + s, "hand_" + s, V3(0.43 * x, 0.92, 0.10)),
                  ("thigh_" + s, "pelvis", V3(0.14 * x, 1.06, 0)), ("shin_" + s, "thigh_" + s, V3(0.18 * x, 0.62, 0.02)), ("foot_" + s, "shin_" + s, V3(0.21 * x, 0.14, -0.02))]
        }
        return o
    }()

    public static func write(to url: URL, detail: Int = 14, textureSize: Int = 256) throws { try data(detail: detail, textureSize: textureSize).write(to: url, options: .atomic) }

    public static func data(detail k: Int = 14, textureSize: Int = 256, extras: Bool = true) throws -> Data {
        let w = GLBWriter(); var at: [String: Int] = [:], pos: [String: V3] = [:]
        for (n, p, q) in pivots { at[n] = w.node(n, parent: p.map { at[$0]! }, at: q - (p.map { pos[$0]! } ?? V3())); pos[n] = q }

        // materials: each with its damaged twin
        var mat: [String: Int] = [:]
        for (n, c, m) in [("plate", V3(0.16, 0.20, 0.10), Float(0.1)), ("steel", V3(0.34, 0.33, 0.32), 1), ("soft", V3(0.10, 0.075, 0.055), 0)] { for d in [false, true] {
            let t = Paint.set(textureSize, base: c, metal: m, damaged: d, seed: UInt64(n.count + (d ? 9 : 0))), name = n + (d ? "_damaged" : "")
            let orm = w.texture(t.orm); mat[name] = w.materials.count
            w.materials.append(["name": name, "doubleSided": n == "soft" || d, "pbrMetallicRoughness": ["baseColorTexture": ["index": w.texture(t.color)], "metallicRoughnessTexture": ["index": orm]], "normalTexture": ["index": w.texture(t.normal)], "occlusionTexture": ["index": orm]])
        } }
        mat["lamp"] = w.materials.count; w.materials.append(["name": "lamp_glow", "pbrMetallicRoughness": ["baseColorFactor": [1.0, 0.8, 0.4, 1.0], "metallicFactor": 0.0], "emissiveFactor": [1.0, 0.62, 0.2], "extensions": ["KHR_materials_emissive_strength": ["emissiveStrength": 14.0]]])
        mat["dummy"] = w.materials.count; w.materials.append(["name": "dummy", "pbrMetallicRoughness": ["baseColorFactor": [0.83, 0.60, 0.05, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.5]])
        w.json["extensionsUsed"] = ["KHR_materials_emissive_strength"]

        var zones: [String: [String]] = [:], damage: [String: Any] = [:]
        @discardableResult func plate(_ name: String, _ joint: String, _ s: Shape, _ m: String, zone: String? = nil) -> Int {
            let o = pos[joint]!, p = s.p.map { $0 - o }
            var prim: [String: Any] = ["attributes": ["POSITION": w.vectors(p), "NORMAL": w.vectors(s.n), "TEXCOORD_0": w.floats(s.uv, "VEC2")], "indices": w.indices(s.i), "material": mat[m]!]
            var mesh: [String: Any] = ["name": name]
            if let zone {
                // dent: a few pits pushed in along the normal
                var r = SeededRandom(UInt64(name.unicodeScalars.reduce(0) { $0 + Int($1.value) })); let pits = (0..<4).map { _ in p.randomElement(using: &r)! }, size = p.reduce(into: Bounds()) { $0.add($1) }.radius
                let d = zip(p, s.n).map { q, n in -n * pits.reduce(Float(0)) { a, c in max(a, smoothstep(1 - (q - c).length / (size * 0.45))) } * size * 0.16 }
                prim["targets"] = [["POSITION": w.vectors(d)]]; mesh["extras"] = ["targetNames": ["dented"]]; mesh["weights"] = [0.0]
                zones[zone, default: []].append(name); damage[name] = ["morph": "dented", "wrecked": name + "__wrecked"]
                // wreck: drop the triangles near two of the pits
                let keep = stride(from: 0, to: s.i.count, by: 3).filter { t in let c = (p[Int(s.i[t])] + p[Int(s.i[t+1])] + p[Int(s.i[t+2])]) / 3; return !pits.prefix(2).contains { (c - $0).length < size * 0.42 + 0.05 * size * sin(c.x * 90) * cos(c.y * 70) } }.flatMap { Array(s.i[$0..<$0+3]) }
                w.meshes.append(["name": name + "__wrecked", "primitives": [["attributes": ["POSITION": w.vectors(zip(p, d).map { $0 + $1 * 0.7 }), "NORMAL": w.vectors(s.n), "TEXCOORD_0": w.floats(s.uv, "VEC2")], "indices": w.indices(keep), "material": mat[m + "_damaged"] ?? mat[m]!]]])
                _ = w.node(name + "__wrecked", parent: at[joint]!, ["mesh": w.meshes.count - 1])
            }
            mesh["primitives"] = [prim]; w.meshes.append(mesh)
            return w.node(name, parent: at[joint]!, ["mesh": w.meshes.count - 1])
        }
        plate("dummy_head", "head", .block(V3(0.17, 0.24, 0.20), at: V3(0, 1.80, 0.01), round: 0.8, steps: k), "dummy")
        plate("helmet_shell", "helmet", .block(V3(0.27, 0.33, 0.31), at: V3(0, 1.82, 0.0), round: 0.6, steps: k), "steel", zone: "helmet")
        plate("helmet_visor", "helmet", .block(V3(0.20, 0.06, 0.04), at: V3(0, 1.84, 0.15), round: 0.4, steps: k), "plate", zone: "helmet")
        plate("helmet_lamp", "helmet", .block(V3(0.05, 0.05, 0.04), at: V3(0.07, 1.95, 0.135), round: 0.9, steps: 8), "lamp")
        plate("torso_chest_plate", "chest", .block(V3(0.44, 0.34, 0.16), at: V3(0, 1.45, 0.10), round: 0.45, steps: k), "plate", zone: "chest")
        plate("torso_back_plate", "chest", .block(V3(0.44, 0.38, 0.12), at: V3(0, 1.44, -0.12), round: 0.45, steps: k), "steel", zone: "back")
        plate("backpack_body", "chest", .block(V3(0.32, 0.36, 0.14), at: V3(0, 1.44, -0.26), round: 0.3, steps: k), "steel", zone: "backpack")
        plate("belt_plate", "pelvis", .block(V3(0.40, 0.14, 0.28), at: V3(0, 1.09, 0), round: 0.4, steps: k), "plate", zone: "pelvis")
        for (s, x) in [("left", Float(1)), ("right", -1)] { let z = String(s.prefix(1))
            plate("shoulder_shell_" + s, "upperarm_" + s, .block(V3(0.22, 0.20, 0.26), at: V3(0.33 * x, 1.56, 0), round: 0.7, steps: k), "plate", zone: "shoulder_" + z)
            plate("arm_forearm_plate_" + s, "forearm_" + s, .block(V3(0.15, 0.24, 0.16), at: V3(0.395 * x, 1.14, 0.04), round: 0.5, steps: k), "steel", zone: "forearm_" + z)
            plate("hand_glove_" + s, "hand_" + s, .block(V3(0.09, 0.14, 0.11), at: V3(0.43 * x, 0.94, 0.09), round: 0.6, steps: k), "soft")
            plate("thigh_plate_" + s, "thigh_" + s, .block(V3(0.21, 0.34, 0.24), at: V3(0.17 * x, 0.86, 0.02), round: 0.5, steps: k), "steel", zone: "thigh_" + z)
            plate("shin_plate_" + s, "shin_" + s, .block(V3(0.19, 0.38, 0.21), at: V3(0.20 * x, 0.38, 0.02), round: 0.45, steps: k), "plate", zone: "shin_" + z)
            plate("boot_shell_" + s, "foot_" + s, .block(V3(0.18, 0.14, 0.34), at: V3(0.21 * x, 0.07, 0.05), round: 0.5, steps: k), "steel", zone: "boot_" + z)
        }
        for (n, s) in [("prop_rifle_body", Shape.block(V3(0.06, 0.10, 0.62), at: V3(-0.43, 0.95, 0.24), round: 0.3, steps: 8)), ("prop_rifle_barrel", .block(V3(0.03, 0.03, 0.34), at: V3(-0.43, 0.97, 0.70), round: 0.9, steps: 8)),
                       ("prop_sledge_shaft", .block(V3(0.04, 0.95, 0.04), at: V3(-0.43, 1.20, 0.10), round: 0.9, steps: 8)), ("prop_sledge_head", .block(V3(0.11, 0.12, 0.26), at: V3(-0.43, 1.66, 0.10), round: 0.3, steps: 8))] { plate(n, "socket_grip_right", s, "steel") }

        // the undersuit: one skinned mesh along the limbs and body
        let joints = pivots.map(\.0).filter { !$0.hasPrefix("socket") && $0 != "helmet" }, J = Dictionary(uniqueKeysWithValues: joints.enumerated().map { ($1, UInt16($0)) })
        w.skins = [["joints": joints.map { at[$0]! }, "inverseBindMatrices": w.floats(joints.flatMap { j -> [Float] in let p = pos[j]!; return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -p.x, -p.y, -p.z, 1] }, "MAT4"), "skeleton": at["pelvis"]!]]
        var P: [V3] = [], N: [V3] = [], U: [Float] = [], I: [UInt32] = [], JJ: [SIMD4<UInt16>] = [], W: [Float] = []
        func limb(_ a: V3, _ b: V3, _ r: Float, _ from: String, _ to: String, _ atY: Float) {
            let s = Shape.tube(from: a, to: b, radius: r, rings: k * 2, sides: k * 2), o = UInt32(P.count)
            for q in s.p { let t = smoothstep((atY - q.y) / 0.10 + 0.5); JJ.append(SIMD4(J[from]!, J[to]!, 0, 0)); W += [1 - t, t, 0, 0] }
            P += s.p; N += s.n; U += s.uv; I += s.i.map { $0 + o }
        }
        limb(V3(0, 1.62, 0), V3(0, 1.00, 0), 0.165, "chest", "pelvis", 1.22); limb(V3(0, 1.74, 0), V3(0, 1.56, 0), 0.065, "head", "chest", 1.64)
        for (s, x) in [("left", Float(1)), ("right", -1)] {
            limb(V3(0.27 * x, 1.56, 0), V3(0.36 * x, 1.26, 0), 0.062, "upperarm_" + s, "forearm_" + s, 1.26); limb(V3(0.36 * x, 1.28, 0), V3(0.42 * x, 1.00, 0.08), 0.052, "forearm_" + s, "hand_" + s, 1.02)
            limb(V3(0.14 * x, 1.06, 0), V3(0.18 * x, 0.60, 0.02), 0.085, "thigh_" + s, "shin_" + s, 0.62); limb(V3(0.18 * x, 0.64, 0.02), V3(0.21 * x, 0.12, -0.02), 0.066, "shin_" + s, "foot_" + s, 0.14)
        }
        w.meshes.append(["name": "undersuit", "primitives": [["attributes": ["POSITION": w.vectors(P), "NORMAL": w.vectors(N), "TEXCOORD_0": w.floats(U, "VEC2"), "JOINTS_0": w.joints(JJ), "WEIGHTS_0": w.floats(W, "VEC4")], "indices": w.indices(I), "material": mat["soft"]!]]])
        _ = w.node("undersuit_body", ["mesh": w.meshes.count - 1, "skin": 0])

        let clips = TestClips.add(to: w, at, pos)
        if extras { w.nodes[at["root"]!]["extras"] = ["maquette": TestExtras.make(pos, zones, damage, clips)] }
        return try w.data()
    }
}
