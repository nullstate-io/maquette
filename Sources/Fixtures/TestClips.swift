import Foundation
import ModelCore
import simd

/// Clips keyed from short descriptions: joint, axis, and an angle over time.
enum TestClips {
    typealias Curve = (Float) -> Float
    static func add(to w: GLBWriter, _ at: [String: Int], _ pos: [String: V3]) -> [String: Any] {
        var info: [String: Any] = [:]
        let X = V3(1, 0, 0), Y = V3(0, 1, 0), Z = V3(0, 0, 1), tau = 2 * Float.pi
        func clip(_ name: String, _ title: String, _ group: String, _ sec: Float, loop: Bool, next: String = "", prop: String = "", events: [(Int, String)] = [], sink: Curve? = nil, _ rows: [(String, V3, Curve)]) {
            for hurt in [false, true] {
                let n = Int(sec * 30), T = (0...n).map { Float($0) / 30 }, times = w.floats(T); var ch: [[String: Any]] = [], sa: [[String: Any]] = []
                func track(_ node: Int, _ path: String, _ out: Int) { ch.append(["sampler": sa.count, "target": ["node": node, "path": path]]); sa.append(["input": times, "output": out]) }
                var all = Dictionary(grouping: rows) { $0.0 }.mapValues { r in T.map { t in r.reduce(Quat.identity) { $0 * Quat(angle: $1.2(t / sec) * .pi / 180, axis: $1.1) } } }
                if hurt { for (j, q) in [("chest", Quat(angle: 0.30, axis: X)), ("head", Quat(angle: 0.24, axis: X)), ("thigh_right", Quat(angle: 0.12, axis: Z)), ("upperarm_left", Quat(angle: -0.35, axis: X))] { all[j] = (all[j] ?? T.map { _ in .identity }).map { $0 * q } } }
                for (j, q) in all.sorted(by: { $0.key < $1.key }) { track(at[j]!, "rotation", w.floats(q.flatMap { [$0.imag.x, $0.imag.y, $0.imag.z, $0.real] }, "VEC4")) }
                let p = pos["pelvis"]!; track(at["pelvis"]!, "translation", w.vectors(T.map { p + V3(0, (sink?($0 / sec) ?? 0) - (hurt ? 0.02 : 0), 0) }))
                w.animations.append(["name": (hurt ? "injured_" : "") + name, "channels": ch, "samplers": sa])
                info[(hurt ? "injured_" : "") + name] = ["title": title + (hurt ? ", injured" : ""), "group": group, "loop": loop, "next": next.isEmpty ? "" : (hurt ? "injured_" : "") + next, "prop": prop, "events": events.map { ["f": $0.0, "e": $0.1] as [String: Any] }] as [String: Any]
            }
        }
        let s: (Float, Float) -> Curve = { amp, k in { t in amp * sin(tau * k * t) } }, c: (Float) -> Curve = { v in { _ in v } }
        let bump: (Float, Float, Float, Float) -> Curve = { a, on, off, v in { t in v * smoothstep((t - a) / on) * (1 - smoothstep((t - off) / (1 - off))) } }
        clip("breathing", "Breathing", "Idle", 4, loop: true, sink: { 0.006 * sin(tau * $0) }, [("chest", X, s(2.2, 1)), ("upperarm_left", Z, s(1.6, 1)), ("upperarm_right", Z, s(-1.6, 1)), ("head", X, s(-1.4, 1))])
        clip("breathing_stressed", "Breathing, stressed", "Idle", 2, loop: true, sink: { 0.012 * sin(tau * $0) - 0.02 }, [("chest", X, { 9 + 4 * sin(tau * $0) }), ("head", X, c(6)), ("upperarm_left", Z, s(4, 1)), ("upperarm_right", Z, s(-4, 1))])
        clip("idle_look", "Look around", "Idle", 4, loop: false, next: "breathing", [("head", Y, s(34, 1)), ("chest", Y, s(9, 1))])
        clip("idle_shift", "Shift weight", "Idle", 3, loop: false, next: "breathing", [("pelvis", Z, bump(0.05, 0.3, 0.6, 3)), ("chest", Z, bump(0.05, 0.3, 0.6, -5)), ("forearm_right", X, bump(0.1, 0.3, 0.6, -40))])
        clip("aim_rifle", "Aim", "Gun", 2, loop: true, prop: "rifle", [("upperarm_right", X, { -52 + 0.6 * sin(tau * $0) }), ("forearm_right", X, c(-34)), ("upperarm_left", X, c(-50)), ("upperarm_left", Y, c(-28)), ("forearm_left", X, c(-46)), ("head", X, c(5))])
        clip("fire_rifle", "Fire", "Gun", 0.8, loop: false, next: "aim_rifle", prop: "rifle", events: [(6, "fire")], [("upperarm_right", X, { -52 - 9 * exp(-pow(($0 - 0.32) * 9, 2)) }), ("forearm_right", X, c(-34)), ("upperarm_left", X, c(-50)), ("upperarm_left", Y, c(-28)), ("forearm_left", X, c(-46)), ("chest", X, { -6 * exp(-pow(($0 - 0.36) * 7, 2)) })])
        clip("punch_a", "Punch, one", "Punches", 1, loop: false, next: "breathing", events: [(13, "impact")], [("upperarm_right", X, bump(0.15, 0.25, 0.55, -82)), ("forearm_right", X, bump(0, 0.15, 0.3, -70)), ("chest", Y, bump(0.1, 0.3, 0.55, 22))])
        clip("sledge_a", "Swing, one", "Sledgehammer", 1.6, loop: false, next: "breathing", prop: "sledge", events: [(26, "impact")], [("upperarm_right", X, { t in -150 * smoothstep(t / 0.4) * (1 - smoothstep((t - 0.42) / 0.14)) - 30 * smoothstep((t - 0.42) / 0.14) * (1 - smoothstep((t - 0.7) / 0.3)) }), ("chest", X, bump(0.42, 0.14, 0.7, 20))])
        clip("kneel", "Kneel", "Kneeling", 2, loop: true, sink: { _ in -0.38 }, [("thigh_left", X, c(-82)), ("shin_left", X, c(86)), ("thigh_right", X, c(4)), ("shin_right", X, c(88)), ("chest", X, s(2, 1))])
        return info
    }
}

enum TestExtras {
    static func make(_ pos: [String: V3], _ zones: [String: [String]], _ damage: [String: Any], _ clips: [String: Any]) -> [String: Any] {
        func py(_ v: V3) -> [Double] { [Double(v.x), Double(-v.z), Double(v.y)] }
        func dof(_ n: String, _ a: V3, _ lo: Int, _ hi: Int) -> [String: Any] { ["name": n, "axis": py(a.unit), "min": lo, "max": hi] }
        let X = V3(1, 0, 0), Y = V3(0, 1, 0), Z = V3(0, 0, 1)
        let joints: [[String: Any]] = TestFigure.pivots.map { n, p, q in
            var j: [String: Any] = ["name": n, "parent": p as Any, "pivot": py(q), "label": n.replacingOccurrences(of: "_", with: " "), "kind": n.hasPrefix("socket") ? "socket" : "main", "limit": "none", "dofs": [Any]()]
            let side: Float = n.hasSuffix("right") ? -1 : 1
            if ["spine_mid", "chest"].contains(n) { j["limit"] = "ball"; j["dofs"] = [dof("bend", X, -12, 20), dof("lean", -Z, -9, 9), dof("turn", Y, -20, 20)] }
            if ["neck", "head"].contains(n) { j["limit"] = "ball"; j["dofs"] = [dof("bend", X, -14, 14), dof("lean", -Z, -9, 9), dof("turn", Y, -38, 38)] }
            if n.hasPrefix("upperarm") { j["limit"] = "ball"; j["dofs"] = [dof("forward", -X, -50, 150), dof("side", Z * side, -35, 115), dof("twist", -Y, -90, 90)] }
            if n.hasPrefix("forearm") { j["limit"] = "hinge"; j["dofs"] = [dof("bend", -X, -5, 130), dof("twist", V3(0.06 * side, -0.24, 0.08), -60, 60)] }
            if n.hasPrefix("hand") { j["limit"] = "ball"; j["dofs"] = [dof("bend", Z * side, -60, 70), dof("side", X, -35, 35), dof("twist", -Y, -60, 60)] }
            if n.hasPrefix("thigh") { j["limit"] = "ball"; j["dofs"] = [dof("forward", -X, -35, 118), dof("side", Z * side, -25, 50), dof("twist", -Y, -45, 45)] }
            if n.hasPrefix("shin") { j["limit"] = "hinge"; j["dofs"] = [dof("bend", X, 0, 130)] }
            if n.hasPrefix("foot") { j["limit"] = "ball"; j["dofs"] = [dof("toe_up", -X, -45, 38), dof("roll", Z, -18, 18), dof("twist", -Y, -20, 20)] }
            return j
        }
        func step(_ t: String, _ m: String, _ d: [Double], _ dist: Int, _ area: String, side: Bool = false, split: String? = nil) -> [String: Any] {
            var s: [String: Any] = ["t": t, "m": m, "d": d, "dist": dist, "area": area]; if side { s["side"] = 1 }; if let split { s["split"] = split }; return s
        }
        return ["version": 2, "title": "Test figure", "helmet": "helmet", "zones": zones, "damage": damage, "clips": clips,
                "rig": ["joints": joints, "helpers": [Any](), "ik": ["arm": ["chain": ["upperarm", "forearm", "hand"], "pole_default": [0.45, 0.55, -0.7], "reach": 0.999, "twist_share": 0.5], "leg": ["chain": ["thigh", "shin", "foot"], "pole_default": [0.12, -1, 0], "reach": 0.9995], "look": ["chain": ["neck", "head"], "share": [0.45, 0.55]]]] as [String: Any],
                "assembly": [step("Undersuit", "^undersuit_", [0, -1, 0], 55, "Undersuit"), step("Boot", "^boot_", [0, -1, 0.2], 50, "Boots", side: true), step("Shin", "^shin_", [1, -0.4, 0], 45, "Legs", side: true, split: "y"), step("Thigh", "^thigh_", [1, 0, 0], 45, "Legs", side: true, split: "y"),
                             step("Belt", "^belt_", [0, -1, 0], 50, "Torso", split: "y"), step("Back plate", "^torso_back", [0, 1, 0], 55, "Torso"), step("Chest plate", "^torso_chest", [0, -1, 0], 55, "Torso"), step("Glove", "^hand_", [0, 0, -1], 40, "Arms", side: true), step("Forearm", "^arm_", [1, 0, 0], 40, "Arms", side: true, split: "x"),
                             step("Shoulder", "^shoulder_", [1, 0, 0.6], 50, "Shoulders", side: true), step("Backpack", "^backpack_", [0, 1, 0.1], 70, "Backpack"), step("Helmet", "^helmet_", [0, 0, 1], 60, "Helmet")],
                "areas": ["helmet": "Helmet", "torso": "Torso", "backpack": "Backpack", "shoulder": "Shoulders", "arm": "Arms", "hand": "Hands", "belt": "Torso", "thigh": "Legs", "shin": "Legs", "boot": "Boots", "undersuit": "Undersuit", "dummy": "Helmet"]]
    }
}
