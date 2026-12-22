import Foundation

public enum ModelLoader {
    public static let extensions: Set<String> = ["glb", "gltf", "obj", "stl", "ply", "usdz", "usd", "usdc", "usda"]
    public static func canLoad(_ u: URL) -> Bool { extensions.contains(u.pathExtension.lowercased()) }

    public static func load(_ url: URL) throws -> ModelAsset {
        guard FileManager.default.fileExists(atPath: url.path) else { throw LoadError.unreadable("it is missing") }
        switch url.pathExtension.lowercased() {
        case "glb", "gltf": let m = try GLTFLoader.load(url); try PropFiles.attach(to: m, beside: url); return m
        case let e where extensions.contains(e): return try ModelIOLoader.load(url)
        default: throw LoadError.needs("the .\(url.pathExtension) format")
        }
    }
}

/// The facts a library card shows. Read from the header alone for glTF, so indexing a folder of big files stays quick.
public struct ModelFacts: Codable, Equatable, Sendable {
    public var triangles = 0, parts = 0, clips = 0, materials = 0, textures = 0
    public var title: String?
    public var isSetpiece = false
    public init() {}

    public static func read(_ url: URL) throws -> ModelFacts {
        var o = ModelFacts()
        guard ["glb", "gltf"].contains(url.pathExtension.lowercased()) else {
            let m = try ModelLoader.load(url)
            o.triangles = m.triangleCount; o.parts = m.nodes.filter { $0.mesh >= 0 }.count; o.materials = m.materials.count; o.textures = m.images.count
            return o
        }
        let h: FileHandle
        do { h = try FileHandle(forReadingFrom: url) } catch { throw LoadError.unreadable("it is missing or locked") }
        defer { try? h.close() }
        let j: JSON
        let head = (try? h.read(upToCount: 20)) ?? Data()
        if head.count == 20, head.u32(0) == 0x46546C67 {
            let n = Int(head.u32(12))
            guard n < 512 << 20, head.u32(16) == 0x4E4F534A, let d = try h.read(upToCount: n), d.count == n, let x = try? JSON(data: d) else { throw LoadError.broken("its description can't be read") }
            j = x
        } else { guard let d = try? Data(contentsOf: url), let x = try? JSON(data: d) else { throw LoadError.notThisFormat("glTF") }; j = x }
        let acc = j["accessors"], tri = j["meshes"].list.map { m in m["primitives"].list.reduce(0) { s, p in
            let n = acc[p["indices"].int ?? p["attributes"]["POSITION"].int ?? -1]["count"].int ?? 0
            return s + ((p["mode"].int ?? 4) == 4 ? n / 3 : max(0, n - 2)) } }
        // Counted as in the viewer: no wrecked twins, no props, unless props are all there is.
        var held = (parts: 0, triangles: 0)
        for n in j["nodes"].list { if let m = n["mesh"].int, tri.indices.contains(m), case let name = n["name"].string ?? "", !name.contains("__wrecked") {
                if name.hasPrefix("prop_") { held.parts += 1; held.triangles += tri[m] } else { o.parts += 1; o.triangles += tri[m] } }
            if n["extras"]["setpiece"].exists { o.isSetpiece = true; o.title = n["extras"]["setpiece"]["title"].string } }
        if o.parts == 0 { (o.parts, o.triangles) = held }
        o.clips = j["animations"].list.count; o.materials = j["materials"].list.count; o.textures = j["images"].list.count
        return o
    }
}
