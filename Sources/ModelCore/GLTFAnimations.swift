import Foundation

enum GLTFAnimations {
    static func read(_ f: GLTFFile, _ m: ModelAsset) throws {
        for (i, j) in f.json["animations"].list.enumerated() {
            var a = Animation(); a.name = j["name"].string ?? "Clip \(i + 1)"
            var times: [Int: [Float]] = [:]
            for c in j["channels"].list {
                guard let n = c["target"]["node"].int else { continue }
                guard m.nodes.indices.contains(n) else { throw LoadError.broken("clip \(a.name) moves a part that doesn't exist") }
                let s = j["samplers"][c["sampler"].int ?? -1]
                guard let ti = s["input"].int, let vi = s["output"].int else { throw LoadError.broken("clip \(a.name) has no keys") }
                let path: Channel.Path, width: Int
                switch c["target"]["path"].string {
                case "translation": path = .translation; width = 3
                case "rotation": path = .rotation; width = 4
                case "scale": path = .scale; width = 3
                case "weights":
                    path = .weights
                    guard m.nodes[n].mesh >= 0 else { continue }
                    width = m.meshes[m.nodes[n].mesh].morphNames.count
                    if width == 0 { continue }
                default: continue
                }
                let t = try times[ti] ?? f.floats(ti, width: 1); times[ti] = t
                let v = try f.floats(vi)
                let mode: Channel.Interpolation = switch s["interpolation"].string { case "STEP": .step; case "CUBICSPLINE": .cubic; default: .linear }
                guard !t.isEmpty, v.count >= t.count * width * (mode == .cubic ? 3 : 1) else { throw LoadError.broken("clip \(a.name) has fewer values than keys") }
                guard zip(t, t.dropFirst()).allSatisfy({ $0 <= $1 }), t.allSatisfy(\.isFinite) else { throw LoadError.broken("clip \(a.name) has keys out of order") }
                a.channels.append(Channel(node: n, path: path, interpolation: mode, times: t, values: v, width: width))
                a.duration = max(a.duration, t.last ?? 0)
            }
            if !a.channels.isEmpty { m.animations.append(a) }
        }
    }
}
