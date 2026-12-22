import Foundation
import simd

/// A suit can name things to hold (rifle, sledge) that ship as files of their own beside it: rifle.glb next to suit.glb.
/// They are hung from the socket the suit names, so the viewer treats them as if they had been inside all along.
enum PropFiles {
    static func attach(to m: ModelAsset, beside url: URL) throws {
        guard let names = m.setpiece?.props.object?.keys.sorted(), !names.isEmpty else { return }
        var added = false
        for n in names where !m.nodes.contains(where: { $0.name.hasPrefix("prop_\(n)") }) {
            let x = m.setpiece!.props[n], hand = x["hand"].string ?? "right", file = url.deletingLastPathComponent().appendingPathComponent(n + ".glb")
            guard file.standardizedFileURL != url.standardizedFileURL, let socket = m.nodeByName["socket_grip_\(hand)"], FileManager.default.fileExists(atPath: file.path) else { continue }
            do { join(try GLTFLoader.load(file), to: m, under: socket, at: place(x["in_socket"]), name: n); added = true }
            catch { m.notes.append("\(n).glb beside this file can't be used. \(error.localizedDescription)") }
        }
        if added { try m.finish() }
    }

    /// Where the prop sits in the hand, from the suit's own axes (z up) to glTF's.
    private static func place(_ j: JSON) -> TRS {
        var t = TRS(); t.t = (j["pos"].v3 ?? V3()).fromPythonAxes
        if let q = j["quat"].floats, q.count == 4 { t.r = Quat(ix: q[0], iy: q[2], iz: -q[1], r: q[3]).normalized }
        return t
    }

    private static func join(_ p: ModelAsset, to m: ModelAsset, under socket: Int, at place: TRS, name: String) {
        let n0 = m.nodes.count + 1, mesh0 = m.meshes.count, mat0 = m.materials.count, img0 = m.images.count
        var holder = Node(); holder.name = "held_\(name)"; holder.rest = place; holder.children = p.nodes.indices.filter { p.nodes[$0].parent < 0 }.map { $0 + n0 }
        m.nodes.append(holder); m.nodes[socket].children.append(n0 - 1)
        for var n in p.nodes {
            n.children = n.children.map { $0 + n0 }; if n.mesh >= 0 { n.mesh += mesh0 }; n.skin = -1
            if n.mesh >= 0, !n.name.hasPrefix("prop_\(name)") { n.name = "prop_\(name)_\(n.name)" }
            m.nodes.append(n)
        }
        for var x in p.meshes { for i in x.primitives.indices where x.primitives[i].material >= 0 { x.primitives[i].material += mat0 }; m.meshes.append(x) }
        for var x in p.materials {
            for k in [\Material.baseTexture, \.mrTexture, \.normalTexture, \.occlusionTexture, \.emissiveTexture] { x[keyPath: k]?.image += img0 }
            m.materials.append(x)
        }
        m.images += p.images
    }
}
