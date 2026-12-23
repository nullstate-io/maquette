import Foundation
import simd

/// `extras.maquette`: what a model can say about itself beyond plain glTF (docs/MODEL-DATA.md). `extras.setpiece`, the key the first models used, is read too. Every field is optional; a missing one hides its control.
public struct ModelExtras {
    static let keys = ["maquette", "setpiece"]
    /// The block inside a node's, scene's or file's `extras`, under either name; nothing when there is none.
    static func block(_ extras: JSON) -> JSON { keys.lazy.map { extras[$0] }.first { $0.exists } ?? JSON(nil) }

    public struct ClipInfo {
        public var title: String?, group: String?, loop: Bool?, next: String?, prop: String?
        public var events: [ClipEvent] = []
    }
    public struct Step {
        public var title = "", pattern = "", area: String?
        public var sided = false, direction = V3(0, 1, 0), distance: Float = 0.5   // glTF axes, meters
        public var duration: Float?, split: Int?, spin: Float = 0                  // split: 0 along x, 2 along z (glTF axes)
    }
    public struct DamagePart { public var morph: String?, morphIndex: Int?, wrecked: String?, hasWorn = true }
    /// One row of `states`: what a damage state does to a part.
    public struct StateLook: Equatable {
        public var material: String, dent: Float, wrecked: Bool      // ending of the material's twin, weight of the dents, show the wrecked twin
        /// For files that don't say.
        public static let usual: [DamageState: StateLook] = [.worn: .init(material: "_worn", dent: 0, wrecked: false), .dented: .init(material: "_damaged", dent: 1, wrecked: false), .wrecked: .init(material: "_damaged", dent: 1, wrecked: true)]
    }
    public enum Explode { case parts([String: V3]), rules([(pattern: String, offset: V3)]) }

    public var version = 0
    public var title: String?
    public var rig = JSON(nil)
    public var props = JSON(nil)               // grips and muzzle of each thing in hand
    public var zones: [String: [String]] = [:]
    public var damage: [String: DamagePart] = [:]
    public var states: [DamageState: StateLook] = [:]
    public var assembly: [Step] = []
    public var explode: Explode?
    public var helmet: String?
    public var clips: [String: ClipInfo] = [:]
    public var areas: [String: String] = [:]

    public init(_ j: JSON) {
        version = j["version"].int ?? 0
        title = j["title"].string
        rig = j["rig"]
        props = j["props"].object != nil ? j["props"] : rig["props"]
        zones = (j["zones"].object ?? [:]).mapValues(\.strings).filter { !$0.value.isEmpty }
        for (k, d) in j["damage"].object ?? [:] {
            damage[k] = DamagePart(morph: d["morph"].string, morphIndex: d["morph"].int ?? (d["morph"].bool == true ? 0 : nil), wrecked: d["wrecked"].string)
        }
        for r in j["states"].list { if let d = r["state"].int.flatMap(DamageState.init), d != .gone { states[d] = StateLook(material: r["material"].string ?? "", dent: r["dent"].float ?? 0, wrecked: r["wrecked"].bool ?? false) } }
        assembly = (j["assembly"].array ?? j["assembly"]["steps"].list).compactMap(Self.step)
        if let o = j["explode"].object { let v = o.compactMapValues(\.v3).mapValues(\.fromPythonAxes); if !v.isEmpty { explode = .parts(v) } }
        else {
            let r = j["explode"].list.compactMap { e -> (pattern: String, offset: V3)? in
                guard let p = e[0].string, let d = e[2].v3, let k = e[3].float else { return nil }
                return (p, d.length > 1e-6 ? d.unit.fromPythonAxes * k * 0.01 : V3())
            }
            if !r.isEmpty { explode = .rules(r) }
        }
        helmet = j["helmet"].string
        areas = (j["areas"].object ?? [:]).compactMapValues(\.string)
        for (k, c) in j["clips"].object ?? [:] {
            let ev = c["events"].array ?? c["events"].string.flatMap { try? JSON(data: Data($0.utf8)) }?.list ?? []
            clips[k] = ClipInfo(title: c["title"].string, group: c["group"].string, loop: c["loop"].bool, next: c["next"].string.flatMap { $0.isEmpty ? nil : $0 },
                                prop: c["prop"].string.flatMap { $0.isEmpty ? nil : $0 },
                                events: ev.compactMap { e in e["e"].string.flatMap { n in (e["f"].float).map { ClipEvent(time: $0 / 30, name: n) } } }.sorted { $0.time < $1.time })
        }
    }

    /// One row of the viewer's rig.json: lengths in centimeters, Python axes.
    private static func step(_ s: JSON) -> Step? {
        guard let m = s["m"].string else { return nil }
        var o = Step(); o.title = s["t"].string ?? ""; o.pattern = m; o.area = s["area"].string
        o.sided = (s["side"].int ?? 0) != 0
        o.direction = (s["d"].v3 ?? V3(0, 0, 1)).unit.fromPythonAxes
        o.distance = (s["dist"].float ?? 50) * 0.01
        o.duration = s["dur"].float; o.spin = (s["spin"].float ?? 0) * .pi / 180
        o.split = switch s["split"].string { case "x": 0; case "y": 2; default: nil }
        return o
    }
}

public struct ClipEvent: Equatable {
    public var time: Float, name: String
    public init(time: Float, name: String) { self.time = time; self.name = name }
    public var label: String { switch name { case "fire": "Fire"; case "impact": "Impact"; case "footstep": "Footstep"; case "land": "Land"; default: name.prefix(1).uppercased() + name.dropFirst().replacingOccurrences(of: "_", with: " ") } }
}
