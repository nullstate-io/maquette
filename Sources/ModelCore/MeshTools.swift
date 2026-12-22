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

    /// Normals for points that were never joined up: triangles that meet at a place share a normal there, unless the edge between them is sharper than `crease` degrees.
    /// Points that end up the same are joined afterwards.
    static func smoothByPlace(_ p: inout Primitive, crease: Float = 50) {
        let size = p.vertices.reduce(into: Bounds()) { $0.add($1.position) }, cell = max(size.radius * 2e-6, 1e-9), n = p.indices.count / 3
        func key(_ q: V3) -> SIMD3<Int32> { let k = (q - size.lo) / cell; return SIMD3(Int32(k.x.rounded()), Int32(k.y.rounded()), Int32(k.z.rounded())) }
        var at: [SIMD3<Int32>: Int32] = [:], place = [Int32](repeating: 0, count: p.vertices.count)
        for i in p.vertices.indices { let k = key(p.vertices[i].position); if let e = at[k] { place[i] = e } else { place[i] = Int32(at.count); at[k] = place[i] } }
        // triangles round each place, one after another in one list
        var start = [Int](repeating: 0, count: at.count + 1), face = [V3](repeating: V3(), count: n)
        for t in 0..<n {
            let a = p.vertices[Int(p.indices[t*3])].position, b = p.vertices[Int(p.indices[t*3+1])].position, c = p.vertices[Int(p.indices[t*3+2])].position
            face[t] = simd_cross(b - a, c - a); for k in 0..<3 { start[Int(place[Int(p.indices[t*3+k])]) + 1] += 1 }
        }
        for i in 1..<start.count { start[i] += start[i-1] }
        var next = start, list = [Int32](repeating: 0, count: n * 3); for t in 0..<n { for k in 0..<3 { let q = Int(place[Int(p.indices[t*3+k])]); list[next[q]] = Int32(t); next[q] += 1 } }
        let limit = cos(crease * .pi / 180), unit = face.map(\.unit)
        var out: [Vertex] = [], idx: [UInt32] = [], known: [Corner: UInt32] = [:]; out.reserveCapacity(p.vertices.count); idx.reserveCapacity(n * 3)
        for t in 0..<n { for k in 0..<3 {
            let i = Int(p.indices[t*3+k]), q = Int(place[i]); var sum = V3()
            for e in start[q]..<start[q+1] { let f = Int(list[e]); if f == t || simd_dot(unit[f], unit[t]) > limit { sum += face[f] } }
            var v = p.vertices[i]; v.normal = sum.unit
            let c = Corner(place: place[i], n: SIMD3<Int16>(Int16(v.nx * 8000), Int16(v.ny * 8000), Int16(v.nz * 8000)), u: v.u, v: v.v, color: v.color)
            if let e = known[c] { idx.append(e) } else { known[c] = UInt32(out.count); idx.append(UInt32(out.count)); out.append(v) }
        } }
        p.vertices = out; p.indices = idx
    }
    private struct Corner: Hashable { var place: Int32, n: SIMD3<Int16>, u: Float, v: Float, color: UInt32 }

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
