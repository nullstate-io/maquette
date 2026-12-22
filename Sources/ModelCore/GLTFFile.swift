import Foundation

/// The container: splits a .glb into JSON and binary, or resolves the buffers of a .gltf. Bounds are checked everywhere.
struct GLTFFile {
    let json: JSON
    let folder: URL?
    private(set) var buffers: [Data] = []

    init(data: Data, folder: URL?) throws {
        self.folder = folder
        var bin: Data?
        if data.count >= 4, data.u32(0) == 0x46546C67 {
            guard data.count >= 20 else { throw LoadError.broken("it ends inside the header") }
            guard data.u32(4) == 2 else { throw LoadError.needs("glTF version \(data.u32(4))") }
            let total = Int(data.u32(8))
            guard total <= data.count else { throw LoadError.broken("it is cut short: \(data.count) of \(total) bytes") }
            var at = 12, text: Data?
            while at + 8 <= total {
                let n = Int(data.u32(at)), type = data.u32(at + 4)
                guard at + 8 + n <= total else { throw LoadError.broken("a block runs past the end") }
                let chunk = data.slice(at + 8, n)
                if type == 0x4E4F534A, text == nil { text = chunk } else if type == 0x004E4942, bin == nil { bin = chunk }
                at += 8 + (n + 3) / 4 * 4
            }
            guard let text else { throw LoadError.broken("the description block is missing") }
            json = try Self.parse(text)
        } else {
            guard data.prefix(64).contains(UInt8(ascii: "{")) else { throw LoadError.notThisFormat("glTF") }
            json = try Self.parse(data)
        }
        if let v = json["asset"]["version"].string, !v.hasPrefix("2") { throw LoadError.needs("glTF version \(v)") }
        let supported: Set = ["KHR_materials_emissive_strength", "KHR_texture_transform", "KHR_mesh_quantization", "KHR_materials_unlit", "EXT_texture_webp",
                              "KHR_materials_ior", "KHR_materials_specular", "KHR_materials_clearcoat", "KHR_materials_sheen", "KHR_materials_transmission", "KHR_lights_punctual"]
        for e in json["extensionsRequired"].strings where !supported.contains(e) { throw LoadError.needs(Self.plain(e)) }
        for (i, b) in json["buffers"].list.enumerated() {
            guard let n = b["byteLength"].int, n >= 0 else { throw LoadError.broken("buffer \(i) has no size") }
            let d: Data
            if let uri = b["uri"].string { d = try resolve(uri) } else if i == 0, let bin { d = bin } else { throw LoadError.broken("buffer \(i) has no data") }
            guard d.count >= n else { throw LoadError.broken("buffer \(i) is cut short") }
            buffers.append(d)
        }
    }

    private static func parse(_ d: Data) throws -> JSON {
        guard let j = try? JSON(data: d), j.object != nil else { throw LoadError.broken("its description can't be read") }
        return j
    }

    static func plain(_ e: String) -> String {
        switch e {
        case "KHR_draco_mesh_compression": "Draco compression"
        case "EXT_meshopt_compression", "KHR_meshopt_compression": "meshopt compression"
        case "KHR_texture_basisu": "Basis textures"
        default: e
        }
    }

    func resolve(_ uri: String) throws -> Data {
        if uri.hasPrefix("data:") {
            guard let c = uri.firstIndex(of: ","), let d = Data(base64Encoded: String(uri[uri.index(after: c)...]), options: .ignoreUnknownCharacters) else { throw LoadError.broken("embedded data can't be read") }
            return d
        }
        let u = try fileURL(uri)
        guard let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { throw LoadError.unreadable("\(u.lastPathComponent) is missing next to it") }
        return d
    }

    /// Side files must sit in or below the model's own folder.
    func fileURL(_ uri: String) throws -> URL {
        guard let folder, !uri.contains("://") else { throw LoadError.broken("it points to a file elsewhere") }
        let u = folder.appendingPathComponent(uri.removingPercentEncoding ?? uri).standardizedFileURL
        guard u.path.hasPrefix(folder.standardizedFileURL.path) else { throw LoadError.broken("it points outside its folder") }
        return u
    }

    func view(_ i: Int) throws -> (data: Data, stride: Int) {
        let v = json["bufferViews"][i]
        guard let b = v["buffer"].int, buffers.indices.contains(b), let n = v["byteLength"].int, n >= 0 else { throw LoadError.broken("data block \(i) is missing") }
        let o = v["byteOffset"].int ?? 0
        guard o >= 0, o <= buffers[b].count, n <= buffers[b].count - o else { throw LoadError.broken("data block \(i) runs past the end") }
        return (buffers[b].slice(o, n), v["byteStride"].int ?? 0)
    }
}

extension Data {
    func u32(_ at: Int) -> UInt32 { withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) } }
    /// Zero-based slice without copying the bytes.
    func slice(_ at: Int, _ n: Int) -> Data { let s = startIndex + at; return self[s..<(s + n)] }
}
