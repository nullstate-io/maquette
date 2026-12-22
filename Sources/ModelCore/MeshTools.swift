import Foundation
import simd

enum MeshTools {
    static func packColor(_ c: V4) -> UInt32 {
        let k = simd_clamp(c, V4(repeating: 0), V4(repeating: 1)) * 255 + 0.5
        guard k.x.isFinite, k.y.isFinite, k.z.isFinite, k.w.isFinite else { return 0xFFFF_FFFF }
        return UInt32(k.x) | UInt32(k.y) << 8 | UInt32(k.z) << 16 | UInt32(k.w) << 24
    }

    static func triangulate(_ i: [UInt32], fan: Bool) -> [UInt32] {
        guard i.count >= 3 else { return [] }
        var o: [UInt32] = []; o.reserveCapacity((i.count - 2) * 3)
        for k in 2..<i.count { fan ? o.append(contentsOf: [i[0], i[k-1], i[k]]) : o.append(contentsOf: k % 2 == 0 ? [i[k-2], i[k-1], i[k]] : [i[k-1], i[k-2], i[k]]) }
        return o
    }

    /// Area-weighted normals from the triangles.
    static func smoothNormals(_ p: inout Primitive) {
        var n = [V3](repeating: V3(), count: p.vertices.count)
        for t in stride(from: 0, to: p.indices.count - 2, by: 3) {
            let a = Int(p.indices[t]), b = Int(p.indices[t+1]), c = Int(p.indices[t+2]), o = p.vertices[a].position
            let f = simd_cross(p.vertices[b].position - o, p.vertices[c].position - o)
            n[a] += f; n[b] += f; n[c] += f
        }
        for i in n.indices { p.vertices[i].normal = n[i].unit }
    }

    /// Tangents by the usual per-triangle UV gradient, accumulated per vertex.
    static func tangents(_ p: inout Primitive) {
        var T = [V3](repeating: V3(), count: p.vertices.count), B = T
        for t in stride(from: 0, to: p.indices.count - 2, by: 3) {
            let i = [Int(p.indices[t]), Int(p.indices[t+1]), Int(p.indices[t+2])], a = p.vertices[i[0]], b = p.vertices[i[1]], c = p.vertices[i[2]]
            let e1 = b.position - a.position, e2 = c.position - a.position
            let x1 = b.u - a.u, y1 = b.v - a.v, x2 = c.u - a.u, y2 = c.v - a.v, d = x1 * y2 - x2 * y1
            guard abs(d) > 1e-14 else { continue }
            let s = d > 0 ? Float(1) : -1                          // keep the area weight, drop the scale
            let tt = (e1 * y2 - e2 * y1) * s, bb = (e2 * x1 - e1 * x2) * s
            for k in i { T[k] += tt; B[k] += bb }
        }
        for i in T.indices {
            let n = p.vertices[i].normal, t = T[i] - n * simd_dot(n, T[i])
            // glTF's V runs down the picture, so the green channel's direction is minus the V gradient
            p.vertices[i].tangent = t.length > 1e-12 ? V4(t.unit, simd_dot(simd_cross(n, t), B[i]) < 0 ? 1 : -1) : V4(n.anyPerpendicular, 1)
        }
    }

    /// Gives every triangle its own corners: the flat look an STL expects when it carries no usable normals.
    static func faceted(_ p: Primitive) -> Primitive {
        var o = p; o.vertices = p.indices.map { p.vertices[Int($0)] }; o.indices = (0..<UInt32(p.indices.count)).map { $0 }
        smoothNormals(&o); return o
    }
}
