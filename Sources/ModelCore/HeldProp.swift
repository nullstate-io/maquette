import Foundation
import simd

/// A thing held in both hands: where it sits in the main hand, and where the other hand belongs on it.
/// Same steps as `prop_frame` and `lock_hand` in the suit's rig/rig.py. Prop space is the model's own axes.
public struct HeldProp {
    public struct Grip { let side: String, pos, thumb, palm, inHand: SIMD3<Double>, fingers: [(joint: Int, turn: simd_quatd)] }
    public typealias Place = (turn: simd_quatd, at: SIMD3<Double>)
    public let name: String, main: String, second: String
    let grips: [String: Grip]
    /// Both hands on one straight round handle: the hand may turn about it, so the best turn is looked for.
    let isRound: Bool

    init?(name: String, _ j: JSON, _ rig: Rig) {
        self.name = name; main = j["hand"].string ?? "right"; second = main == "right" ? "left" : "right"
        var g: [String: Grip] = [:]
        for (k, x) in j["grips"].object ?? [:] {
            guard let p = x["pos"].v3, let t = x["thumb"].v3, let m = x["palm"].v3, t.length > 1e-4, m.length > 1e-4 else { continue }
            let side = k.hasPrefix("left") ? "left" : "right"
            let inHand = x["in_hand"].v3?.fromPythonAxes ?? { if let s = rig["socket_grip_\(side)"], let h = rig["hand_\(side)"] { return s.pivot - h.pivot }; return V3() }()
            let f = (x["fingers"].object ?? [:]).compactMap { n, q -> (joint: Int, turn: simd_quatd)? in
                guard let j = rig[n], let q = q.floats, q.count == 4 else { return nil }
                return (j.id, simd_quatd(ix: Double(q[0]), iy: Double(q[2]), iz: -Double(q[1]), r: Double(q[3])).normalized) }
            g[k] = Grip(side: side, pos: SIMD3(p.fromPythonAxes), thumb: simd_normalize(SIMD3(t.fromPythonAxes)), palm: simd_normalize(SIMD3(m.fromPythonAxes)), inHand: SIMD3(inHand), fingers: f)
        }
        guard let a = g[main], let b = g[second] else { return nil }
        grips = g
        let d = b.pos - a.pos; isRound = simd_dot(a.thumb, b.thumb) > 0.999 && simd_length(d - a.thumb * simd_dot(d, a.thumb)) < 0.002
    }

    /// The turn of a hand from the way the thumb end of the handle points and the way the palm faces.
    static func handTurn(_ side: String, thumb: SIMD3<Double>, palm: SIMD3<Double>) -> simd_quatd {
        let s: Double = side == "left" ? 1 : -1
        return simd_quatd(IKChain.basis(thumb, palm) * IKChain.basis(SIMD3(0, 0, 1), SIMD3(-s, 0, 0)).transpose)
    }

    /// Where the prop is when the main hand is there.
    public func frame(main hand: Place) -> Place {
        let g = grips[main]!, q = hand.turn * Self.handTurn(main, thumb: g.thumb, palm: g.palm).conjugate
        return (q, hand.at + hand.turn.act(g.inHand) - q.act(g.pos))
    }

    /// Where a hand has to be to hold the grip: `slide` meters along the handle, turned `roll` degrees about it.
    public func hand(on prop: Place, grip: String, slide: Double = 0, roll: Double = 0) -> Place? {
        guard let g = grips[grip] else { return nil }
        let q = prop.turn * RigJoint.rotation(g.thumb * roll) * Self.handTurn(g.side, thumb: g.thumb, palm: g.palm)
        return (q, prop.at + prop.turn.act(g.pos + g.thumb * slide) - q.act(g.inHand))
    }

    /// How far a hand is from the nearest of its grips on the prop.
    func distance(_ hand: Place, from prop: Place) -> Double {
        grips.values.filter { $0.side == second }.map { g in
            let v = prop.turn.conjugate.act(hand.at + hand.turn.act(g.inHand) - prop.at) - g.pos, along = min(0.25, max(-0.25, simd_dot(v, g.thumb)))
            return simd_length(v - g.thumb * along)
        }.min() ?? .infinity
    }
}
