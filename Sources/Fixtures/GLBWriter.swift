import Foundation
import ModelCore
import simd

/// Just enough glTF writing to make test models.
public final class GLBWriter {
    public var json: [String: Any] = ["asset": ["version": "2.0", "generator": "Viewer test models"]]
    private var bin = Data(), views: [[String: Any]] = [], accessors: [[String: Any]] = []
    public var nodes: [[String: Any]] = [], meshes: [[String: Any]] = [], materials: [[String: Any]] = [], animations: [[String: Any]] = [], skins: [[String: Any]] = []
    private var images: [[String: Any]] = [], textures: [[String: Any]] = []
    public init() {}

    private func view(_ d: Data) -> Int { while bin.count % 4 != 0 { bin.append(0) }; views.append(["buffer": 0, "byteOffset": bin.count, "byteLength": d.count]); bin.append(d); return views.count - 1 }
    private func add(_ d: Data, _ n: Int, _ type: String, _ comp: Int, _ extra: [String: Any] = [:]) -> Int {
        accessors.append(["bufferView": view(d), "componentType": comp, "count": n, "type": type].merging(extra) { $1 }); return accessors.count - 1
    }
    static func bytes<T>(_ a: [T]) -> Data { a.withUnsafeBytes { Data($0) } }

    public func floats(_ a: [Float], _ type: String = "SCALAR") -> Int {
        let w = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16][type]!; let n = a.count / w
        var x: [String: Any] = [:]
        if w <= 4, n > 0 { x["min"] = (0..<w).map { c in Double(stride(from: c, to: a.count, by: w).map { a[$0] }.min()!) }; x["max"] = (0..<w).map { c in Double(stride(from: c, to: a.count, by: w).map { a[$0] }.max()!) } }
        return add(Self.bytes(a), n, type, 5126, x)
    }
    public func vectors(_ a: [V3]) -> Int { floats(a.flatMap { [$0.x, $0.y, $0.z] }, "VEC3") }
    public func indices(_ a: [UInt32]) -> Int { add(Self.bytes(a), a.count, "SCALAR", 5125) }
    public func joints(_ a: [SIMD4<UInt16>]) -> Int { add(Self.bytes(a.flatMap { [$0.x, $0.y, $0.z, $0.w] }), a.count, "VEC4", 5123) }
    public func texture(_ png: Data) -> Int { images.append(["bufferView": view(png), "mimeType": "image/png"]); textures.append(["source": images.count - 1]); return textures.count - 1 }

    public func node(_ n: String, parent: Int? = nil, at t: V3 = V3(), _ more: [String: Any] = [:]) -> Int {
        nodes.append(["name": n, "translation": [t.x, t.y, t.z].map(Double.init)].merging(more) { $1 }); let i = nodes.count - 1
        if let p = parent { nodes[p]["children"] = (nodes[p]["children"] as? [Int] ?? []) + [i] }
        return i
    }

    public func data() throws -> Data {
        var j = json; let roots = Set(nodes.indices).subtracting(nodes.flatMap { $0["children"] as? [Int] ?? [] })
        j["scenes"] = [["nodes": roots.sorted()]]; j["scene"] = 0; j["nodes"] = nodes; j["meshes"] = meshes; j["buffers"] = [["byteLength": bin.count]]; j["bufferViews"] = views; j["accessors"] = accessors
        for (k, v) in [("materials", materials), ("animations", animations), ("skins", skins), ("images", images), ("textures", textures)] where !v.isEmpty { j[k] = v }
        var t = try JSONSerialization.data(withJSONObject: j); while t.count % 4 != 0 { t.append(0x20) }
        var b = bin; while b.count % 4 != 0 { b.append(0) }
        func u(_ x: Int) -> Data { Self.bytes([UInt32(x)]) }
        return u(0x46546C67) + u(2) + u(28 + t.count + b.count) + u(t.count) + u(0x4E4F534A) + t + u(b.count) + u(0x004E4942) + b
    }
}
