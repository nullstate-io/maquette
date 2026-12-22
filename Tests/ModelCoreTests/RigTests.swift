import Fixtures
import ModelCore
import XCTest
import simd

final class RigTests: XCTestCase {
    private func quat(_ j: JSON) -> simd_quatd? { j.list.count == 4 ? { let v = j.list.map { $0.double! }; return simd_quatd(ix: v[0], iy: v[2], iz: -v[1], r: v[3]) }() : nil }
    private func point(_ j: JSON) -> SIMD3<Double>? { j.list.count == 3 ? { let v = j.list.map { $0.double! }; return SIMD3(v[0], v[2], -v[1]) }() : nil }

    /// 240 random solves from the suit's own rig.py: same joint rotations, end point within 0.1 mm.
    func testSolverMatchesThePythonRig() throws {
        let rig = try JSON(data: XCTUnwrap(Sample.data("rig.json"))), asset = try Sample.skeleton(rig), r = try XCTUnwrap(Rig.build(asset))
        XCTAssertEqual(r.joints.count, rig["joints"].list.count); XCTAssertEqual(r.chains.count, 4); XCTAssertNotNil(r.look); XCTAssertEqual(r.helpers.count, rig["helpers"].list.count)
        let cases = try JSON(data: XCTUnwrap(Sample.data("solver_vectors.json"))).list; XCTAssertEqual(cases.count, 240)
        var worst = 0.0
        for (i, c) in cases.enumerated() {
            let ch = try XCTUnwrap(r.chains.first { $0.name == c["chain"].string }), pq = quat(c["parent_q"])!, o = point(c["origin"])!
            let s = ch.solve(parent: pq, origin: o, target: point(c["target"])!, pole: point(c["pole"]), end: quat(c["end_q"]))
            let u = SIMD3<Double>(ch.joints[1].pivot - ch.joints[0].pivot), f = SIMD3<Double>(ch.joints[2].pivot - ch.joints[1].pivot), hand = SIMD3(0.1, 0.1, 0.1)
            func end(_ a: simd_quatd, _ b: simd_quatd, _ d: simd_quatd?) -> [SIMD3<Double>] { let e = o + (pq * a).act(u), w = e + (pq * a * b).act(f); return [e, w, w + (pq * a * b * (d ?? simd_quatd(ix: 0, iy: 0, iz: 0, r: 1))).act(hand)] }
            for (x, y) in zip(end(s.q1, s.q2, s.q3), end(quat(c["q1"])!, quat(c["q2"])!, quat(c["q3"]))) { let e = simd_length(x - y); worst = max(worst, e); XCTAssertLessThan(e, 1e-4, "case \(i) \(ch.name)") }
            XCTAssertEqual(s.miss, c["miss"].double!, accuracy: 1e-4)
        }
        print("IK against rig.py: worst \(worst * 1000) mm")
    }

    func testAnglesRoundTripAndLimits() throws {
        let r = try XCTUnwrap(Sample.scene().poser?.rig); var g = SeededRandom(5)
        for j in r.joints where j.isAdjustable { for _ in 0..<20 {
            let v = j.dofs.map { Double(Float.random(in: $0.min...$0.max, using: &g)) }, c = j.clamped(v)
            for (a, b) in zip(j.angles(j.quaternion(c)), c) { XCTAssertEqual(a, b, accuracy: 0.6, j.name) }
            for (a, b) in zip(j.clamped(c), c) { XCTAssertEqual(a, b, accuracy: 1e-6) }
        } }
        let knee = r["shin_left"]!; XCTAssertEqual(knee.clamped([-30]), [0]); XCTAssertEqual(knee.clamped([200]), [130])
    }

    func testDraggedHandReachesAndLockedFootStays() throws {
        let s = Sample.scene(), p = try XCTUnwrap(s.poser), hand = try XCTUnwrap(p.rig.chains.firstIndex { $0.name == "arm_left" }), foot = try XCTUnwrap(p.rig.chains.firstIndex { $0.name == "leg_left" })
        s.update(); let at = p.positions[.chain(hand)]!, goal = at + V3(0.05, 0.25, 0.25)
        p.drag(.chain(hand), to: goal); s.update()
        XCTAssertClose(s.world[p.rig.chains[hand].joints[2].node].translation, goal, 1e-4)
        let f = p.rig.chains[foot].joints[2].node, stood = s.world[f].translation
        p.setLock(foot, true, world: s.world); p.drag(.body, to: p.positions[.body]! + V3(0.03, -0.12, 0)); s.update()
        XCTAssertClose(s.world[f].translation, stood, 1e-4, "foot slipped"); XCTAssertTrue(p.isPosed)
        // over a playing clip, too
        s.player.play(s.player.clips.first { $0.name == "breathing_stressed" }!.id); for _ in 0..<40 { s.player.advance(1 / 30); s.update(); XCTAssertClose(s.world[f].translation, stood, 1e-3) }
        p.reset(); s.player.stop(); s.update(); XCTAssertClose(s.world[f].translation, stood, 1e-5)
    }

    /// Joint axes of a file can point anywhere; the solver works from rest, so a rotated armature must behave the same.
    func testRigWithTurnedJointAxes() throws {
        let w = GLBWriter(); let q = Quat(angle: 1.1, axis: V3(1, 2, 3).unit); func r(_ q: Quat) -> [Double] { [q.imag.x, q.imag.y, q.imag.z, q.real].map(Double.init) }
        let P = [V3(0, 1, 0), V3(0.05, 0.6, 0.02), V3(0.05, 0.2, 0)]; let a = w.node("LeftUpLeg", at: P[0], ["rotation": r(q)])
        let b = w.node("LeftLeg", parent: a, at: q.inverse.act(P[1] - P[0]), ["rotation": r(q)]); let c = w.node("LeftFoot", parent: b, at: (q * q).inverse.act(P[2] - P[1]))
        w.skins = [["joints": [a, b, c]]]; w.meshes = [["primitives": [["attributes": ["POSITION": w.vectors([V3(), V3(1, 0, 0), V3(0, 1, 0)]), "JOINTS_0": w.joints(Array(repeating: .zero, count: 3)), "WEIGHTS_0": w.floats([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4")]]]]]; _ = w.node("m", ["mesh": 0, "skin": 0])
        let s = ModelScene(try GLTFLoader.load(w.data())), p = try XCTUnwrap(s.poser); XCTAssertEqual(p.rig.chains.count, 1)
        p.drag(.chain(0), to: V3(0.1, 0.35, 0.2)); s.update(); XCTAssertClose(s.world[c].translation, V3(0.1, 0.35, 0.2), 1e-4); XCTAssertGreaterThan(s.world[b].translation.z, 0.1, "knee goes forward")
    }

    /// The suit's published vectors (rig/ik_vectors.json with the rig.json of the same day): elbow and wrist where they should be to 0.1 mm, and the same joint turns.
    func testPublishedVectors() throws {
        let rig = try JSON(data: XCTUnwrap(Sample.data("rig.json"))), r = try XCTUnwrap(Rig.build(Sample.skeleton(rig)))
        let cases = try JSON(data: XCTUnwrap(Sample.data("ik_vectors.json")))["cases"].list; XCTAssertEqual(cases.count, 80)
        var worst = 0.0, turn = 0.0
        for (i, c) in cases.enumerated() {
            let ch = try XCTUnwrap(r.chains.first { $0.name == c["chain"].string }), pq = quat(c["parent_quat"])!, o = point(c["origin"])!, out = c["out"]
            let s = ch.solve(parent: pq, origin: o, target: point(c["target"])!, pole: point(c["pole"]), end: quat(c["end_quat"]))
            let u = SIMD3<Double>(ch.joints[1].pivot - ch.joints[0].pivot), f = SIMD3<Double>(ch.joints[2].pivot - ch.joints[1].pivot)
            let mid = o + (pq * s.q1).act(u), end = mid + (pq * s.q1 * s.q2).act(f)
            for (x, y) in [(mid, point(out["mid"])!), (end, point(out["end"])!)] { let e = simd_length(x - y); worst = max(worst, e); XCTAssertLessThan(e, 1e-4, "case \(i) \(ch.name)") }
            XCTAssertEqual(s.miss, out["miss"].double!, accuracy: 1e-4)
            for (x, y) in [(Optional(s.q1), quat(out["q1"])), (Optional(s.q2), quat(out["q2"])), (s.q3, quat(out["q3"]))] { XCTAssertEqual(x == nil, y == nil, "case \(i)"); if let x, let y { let d = 2 * acos(min(1, abs(simd_dot(x.vector, y.vector)))) * 180 / .pi; turn = max(turn, d); XCTAssertLessThan(d, 0.02, "case \(i) \(ch.name)") } }
        }
        print("IK against rig.py's published vectors: worst \(worst * 1000) mm, \(turn) degrees")
    }

    /// Second hand on the prop: prop place and grip against rig.py's prop_frame and lock_hand, then the lock itself in a posed skeleton.
    func testSecondHandLock() throws {
        let a = try Sample.skeleton(JSON(data: XCTUnwrap(Sample.data("rig.json")))), poser = RigPoser(a, try XCTUnwrap(Rig.build(a))); XCTAssertEqual(poser.props.map(\.name), ["rifle", "sledge"])
        let cases = try JSON(data: XCTUnwrap(Sample.data("lock_vectors.json"))).list; XCTAssertEqual(cases.count, 40)
        var frame = 0.0, hand = 0.0, solved = 0
        for (i, c) in cases.enumerated() {
            let p = poser.props.first { $0.name == c["prop"].string }!, f = p.frame(main: (quat(c["main_q"])!, point(c["main_p"])!))
            frame = max(frame, simd_length(f.at - point(c["prop_p"])!), simd_length(f.turn.act(SIMD3(1, 1, 1)) - quat(c["prop_q"])!.act(SIMD3(1, 1, 1))))
            guard c["slide"].double == 0 else { continue }
            var l = a.nodes.map(\.rest); for (n, q) in c["main"].object! { l[a.nodeByName[n]!].r = Quat(quat(q)!) }
            poser.prop = p; poser.secondHand = .on; let w = poser.apply(&l), at = SIMD3<Double>(w[a.nodeByName["hand_left"]!].translation)
            XCTAssertTrue(poser.holdsWithBoth)
            let e = simd_length(at - point(c["hand_p"])!), turn = simd_quatd(w[a.nodeByName["hand_left"]!].rotation); solved += 1; hand = max(hand, e)
            XCTAssertLessThan(e, 2e-4, "case \(i)"); XCTAssertGreaterThan(abs(simd_dot(turn.vector, quat(c["hand_q"])!.vector)), 0.99999, "case \(i)")
            // hold on, then move the holding hand: the other follows, turn for turn
            poser.secondHand = .auto; let right = poser.rig.chains.firstIndex { $0.name == "arm_right" }!, held = l; _ = poser.apply(&l)
            guard c["over"].double! < 0.01, c["miss"].double! < 1e-5 else { poser.reset(); continue }
            poser.drag(.chain(right), to: poser.positions[.chain(right)]! + V3(0.02, 0.03, -0.02)); var m = held; let w2 = poser.apply(&m); XCTAssertTrue(poser.holdsWithBoth, "case \(i)")
            func seen(_ w: [M4]) -> V3 { let r = a.nodeByName["hand_right"]!, h = a.nodeByName["hand_left"]!; return w[r].inverse.point(w[h].translation) }
            if poser.misses.values.allSatisfy({ $0 < 1e-4 }) { XCTAssertClose(seen(w), seen(w2), 5e-4, "case \(i)") }
            poser.reset()
        }
        XCTAssertLessThan(frame, 1e-5); XCTAssertGreaterThan(solved, 30)
        print("second hand against rig.py: prop \(frame * 1000) mm, hand \(hand * 1000) mm in \(solved) poses")
    }
}
