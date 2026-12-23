import Foundation
import simd

/// glTF 2.0 (.glb and .gltf) into a ModelAsset.
public enum GLTFLoader {
    public static func load(_ url: URL) throws -> ModelAsset {
        let data: Data
        do { data = try Data(contentsOf: url, options: .mappedIfSafe) } catch { throw LoadError.unreadable((error as NSError).code == NSFileReadNoSuchFileError ? "it is missing" : error.localizedDescription) }
        let m = try load(data, folder: url.deletingLastPathComponent())
        m.url = url
        m.name = url.deletingPathExtension().lastPathComponent
        return m
    }

    public static func load(_ data: Data, folder: URL? = nil) throws -> ModelAsset {
        let f = try GLTFFile(data: data, folder: folder), m = ModelAsset()
        try images(f, m); try materials(f, m)
        try meshes(f, m)
        try nodes(f, m); try skins(f, m)
        try m.finish()
        try GLTFAnimations.read(f, m)
        guard m.nodes.contains(where: { $0.mesh >= 0 }), m.triangleCount > 0 else { throw LoadError.empty }
        m.extras = extras(f, m)
        return m
    }

    /// Extras may sit on the scene's root node, the scene, the asset or the file itself.
    private static func extras(_ f: GLTFFile, _ m: ModelAsset) -> ModelExtras? {
        var places = m.order.map { ModelExtras.block(f.json["nodes"][$0]["extras"]) }
        places += f.json["scenes"].list.map { ModelExtras.block($0["extras"]) } + [ModelExtras.block(f.json["extras"]), ModelExtras.block(f.json["asset"]["extras"])]
        for p in places {
            if p.object != nil { return ModelExtras(p) }
            if let s = p.string, let j = try? JSON(data: Data(s.utf8)), j.object != nil { return ModelExtras(j) }
        }
        return nil
    }

    // MARK: pictures and materials

    private static func images(_ f: GLTFFile, _ m: ModelAsset) throws {
        for (i, im) in f.json["images"].list.enumerated() {
            let name = im["name"].string ?? "image \(i)"
            if let v = im["bufferView"].int { m.images.append(ImageSource(name: name, content: .data(try f.view(v).data))) }
            else if let u = im["uri"].string {
                if u.hasPrefix("data:") { m.images.append(ImageSource(name: name, content: .data(try f.resolve(u)))) }
                else { let u = try f.fileURL(u); if !FileManager.default.fileExists(atPath: u.path) { m.notes.append("Texture \(u.lastPathComponent) is missing.") }; m.images.append(ImageSource(name: name, content: .file(u))) }
            } else { throw LoadError.broken("picture \(i) has no data") }
        }
    }

    private static func texture(_ j: JSON, _ f: GLTFFile, _ m: ModelAsset) -> TextureRef? {
        guard let t = j["index"].int else { return nil }
        let tex = f.json["textures"][t]
        guard let s = tex["extensions"]["EXT_texture_webp"]["source"].int ?? tex["source"].int, m.images.indices.contains(s) else { return nil }
        var r = TextureRef(image: s)
        r.uvSet = j["texCoord"].int ?? 0
        let x = j["extensions"]["KHR_texture_transform"]
        if x.exists {
            if let o = x["offset"].floats, o.count == 2 { r.offset = V2(o[0], o[1]) }
            if let s = x["scale"].floats, s.count == 2 { r.scale = V2(s[0], s[1]) }
            r.rotation = x["rotation"].float ?? 0
            r.uvSet = x["texCoord"].int ?? r.uvSet
        }
        return r
    }

    private static func materials(_ f: GLTFFile, _ m: ModelAsset) throws {
        for (i, j) in f.json["materials"].list.enumerated() {
            var a = Material(); let p = j["pbrMetallicRoughness"]
            a.name = j["name"].string ?? "Material \(i + 1)"
            a.baseColor = p["baseColorFactor"].v4 ?? V4(1, 1, 1, 1)
            a.metallic = clamp(p["metallicFactor"].float ?? 1); a.roughness = clamp(p["roughnessFactor"].float ?? 1)
            a.baseTexture = texture(p["baseColorTexture"], f, m); a.mrTexture = texture(p["metallicRoughnessTexture"], f, m)
            a.normalTexture = texture(j["normalTexture"], f, m); a.normalScale = j["normalTexture"]["scale"].float ?? 1
            a.occlusionTexture = texture(j["occlusionTexture"], f, m); a.occlusionStrength = j["occlusionTexture"]["strength"].float ?? 1
            a.emissiveTexture = texture(j["emissiveTexture"], f, m)
            a.emissive = (j["emissiveFactor"].v3 ?? V3()) * (j["extensions"]["KHR_materials_emissive_strength"]["emissiveStrength"].float ?? 1)
            a.alpha = switch j["alphaMode"].string { case "MASK": .mask; case "BLEND": .blend; default: .opaque }
            a.cutoff = j["alphaCutoff"].float ?? 0.5; a.doubleSided = j["doubleSided"].bool ?? false
            a.unlit = j["extensions"]["KHR_materials_unlit"].exists
            m.materials.append(a)
        }
    }

    // MARK: meshes

    private static func meshes(_ f: GLTFFile, _ m: ModelAsset) throws {
        let list = f.json["meshes"].list
        var out = [Result<(Mesh, [String]), Error>?](repeating: nil, count: list.count)
        out.withUnsafeMutableBufferPointer { o in
            nonisolated(unsafe) let o = o
            DispatchQueue.concurrentPerform(iterations: list.count) { i in o[i] = Result { try mesh(list[i], i, f, m.materials.count) } }
        }
        var notes = Set<String>()
        for r in out { let (a, n) = try r!.get(); m.meshes.append(a); notes.formUnion(n) }
        m.notes += notes.sorted()
    }

    private static func mesh(_ j: JSON, _ index: Int, _ f: GLTFFile, _ materialCount: Int) throws -> (Mesh, [String]) {
        var out = Mesh(), notes: [String] = []
        out.name = j["name"].string ?? "Mesh \(index + 1)"
        out.morphNames = j["extras"]["targetNames"].strings; out.morphWeights = j["weights"].floats ?? []
        for p in j["primitives"].list {
            if p["extensions"]["KHR_draco_mesh_compression"].exists, !p["attributes"]["POSITION"].exists { throw LoadError.needs("Draco compression") }
            let mode = p["mode"].int ?? 4
            guard [4, 5, 6].contains(mode) else { notes.append("Points and lines were skipped."); continue }
            let prim = try primitive(p, mode, out.name, f, materialCount)
            if prim.triangleCount > 0 { out.primitives.append(prim) }
        }
        let k = out.primitives.map(\.morphs.count).max() ?? 0
        while out.morphNames.count < k { out.morphNames.append("Shape \(out.morphNames.count + 1)") }
        while out.morphWeights.count < k { out.morphWeights.append(0) }
        return (out, notes)
    }

    private static func primitive(_ p: JSON, _ mode: Int, _ name: String, _ f: GLTFFile, _ materialCount: Int) throws -> Primitive {
        var out = Primitive(); let at = p["attributes"]
        guard let pi = at["POSITION"].int else { throw LoadError.broken("mesh \(name) has no points") }
        let pos = try f.floats(pi, width: 3), n = pos.count / 3
        func attribute(_ k: String, _ w: Int?) throws -> [Float]? {
            guard let i = at[k].int else { return nil }
            let a = try f.floats(i, width: w)
            guard try f.describe(i).count == n else { throw LoadError.broken("mesh \(name) has mismatched \(k.lowercased()) data") }
            return a
        }
        let nor = try attribute("NORMAL", 3), tan = try attribute("TANGENT", 4), uv = try attribute("TEXCOORD_0", 2), uv1 = try attribute("TEXCOORD_1", 2), col = try attribute("COLOR_0", nil)
        let cw = col.map { $0.count / max(n, 1) } ?? 0
        var V = [Vertex](repeating: Vertex(), count: n)
        for i in 0..<n {
            let q = V3(pos[i*3], pos[i*3+1], pos[i*3+2])
            guard q.isFinite else { throw LoadError.broken("mesh \(name) has points that aren't numbers") }
            V[i].position = q; out.bounds.add(q)
            if let nor { V[i].normal = V3(nor[i*3], nor[i*3+1], nor[i*3+2]) }
            if let tan { V[i].tangent = V4(tan[i*4], tan[i*4+1], tan[i*4+2], tan[i*4+3]) }
            if let uv { V[i].u = uv[i*2]; V[i].v = uv[i*2+1] }
            if let uv1 { V[i].u1 = uv1[i*2]; V[i].v1 = uv1[i*2+1] }
            if let col, cw >= 3 { V[i].color = MeshTools.packColor(V4(col[i*cw], col[i*cw+1], col[i*cw+2], cw > 3 ? col[i*cw+3] : 1)) }
        }
        var idx: [UInt32]
        if let ii = p["indices"].int { idx = try f.integers(ii).values } else { idx = (0..<UInt32(n)).map { $0 } }
        guard idx.allSatisfy({ $0 < n }) else { throw LoadError.broken("mesh \(name) uses a point that doesn't exist") }
        if mode != 4 { idx = MeshTools.triangulate(idx, fan: mode == 6) }
        idx.removeLast(idx.count % 3)
        out.vertices = V; out.indices = idx; out.hasUV = uv != nil
        if let mi = p["material"].int { guard mi >= 0, mi < materialCount else { throw LoadError.broken("mesh \(name) uses a material that doesn't exist") }; out.material = mi }
        if let ji = at["JOINTS_0"].int, let w = try attribute("WEIGHTS_0", 4) {
            let (j, jw) = try f.integers(ji)
            guard jw == 4, j.count == n * 4 else { throw LoadError.broken("mesh \(name) has mismatched joint data") }
            out.skin = (0..<n).map { i in
                var s = SkinVertex(), k = V4(w[i*4], w[i*4+1], w[i*4+2], w[i*4+3]); let sum = k.x + k.y + k.z + k.w
                k = sum > 1e-6 ? k / sum : V4(1, 0, 0, 0)
                s.joints = SIMD4(UInt16(truncatingIfNeeded: j[i*4]), UInt16(truncatingIfNeeded: j[i*4+1]), UInt16(truncatingIfNeeded: j[i*4+2]), UInt16(truncatingIfNeeded: j[i*4+3])); s.weights = k
                return s
            }
        }
        for t in p["targets"].list {
            var g = MorphTarget()
            if let i = t["POSITION"].int { g.positions = try vectors(f.floats(i, width: 3), n, name) }
            if let i = t["NORMAL"].int { g.normals = try vectors(f.floats(i, width: 3), n, name) }
            out.morphs.append(g)
        }
        if nor == nil { MeshTools.smoothNormals(&out) }
        if tan == nil, uv != nil { MeshTools.tangents(&out) }
        return out
    }

    private static func vectors(_ a: [Float], _ n: Int, _ name: String) throws -> [V3] {
        guard a.count == n * 3 else { throw LoadError.broken("mesh \(name) has a mismatched shape") }
        return (0..<n).map { V3(a[$0*3], a[$0*3+1], a[$0*3+2]) }
    }

    // MARK: nodes and skins

    private static func nodes(_ f: GLTFFile, _ m: ModelAsset) throws {
        let list = f.json["nodes"].list
        for (i, j) in list.enumerated() {
            var n = Node(); n.name = j["name"].string ?? ""; n.hidden = j["extensions"]["KHR_node_visibility"]["visible"].bool == false || j["extras"]["hidden"].bool == true
            if let a = j["matrix"].floats, a.count == 16 { n.rest = TRS(M4(V4(a[0], a[1], a[2], a[3]), V4(a[4], a[5], a[6], a[7]), V4(a[8], a[9], a[10], a[11]), V4(a[12], a[13], a[14], a[15]))) }
            else { n.rest = TRS(t: j["translation"].v3 ?? V3(), r: j["rotation"].v4.map { Quat(vector: $0).safe } ?? .identity, s: j["scale"].v3 ?? V3(1, 1, 1)) }
            for c in j["children"].list { guard let c = c.int, list.indices.contains(c) else { throw LoadError.broken("node \(i) has a child that doesn't exist") }; n.children.append(c) }
            if let k = j["mesh"].int { guard m.meshes.indices.contains(k) else { throw LoadError.broken("node \(i) uses a mesh that doesn't exist") }; n.mesh = k; if n.name.isEmpty { n.name = m.meshes[k].name } }
            n.weights = j["weights"].floats ?? []
            m.nodes.append(n)
        }
        let scene = f.json["scenes"][f.json["scene"].int ?? 0]["nodes"].list.compactMap(\.int).filter { m.nodes.indices.contains($0) }
        // nodes outside the shown scene stay in the tree (joints may live there) but draw nothing
        if !scene.isEmpty {
            var seen = Set<Int>(), stack = scene
            while let n = stack.popLast() { if seen.insert(n).inserted { stack.append(contentsOf: m.nodes[n].children) } }
            for i in m.nodes.indices where !seen.contains(i) { m.nodes[i].mesh = -1 }
        }
        m.roots = scene
    }

    private static func skins(_ f: GLTFFile, _ m: ModelAsset) throws {
        for (i, j) in f.json["skins"].list.enumerated() {
            var s = Skin()
            for k in j["joints"].list { guard let k = k.int, m.nodes.indices.contains(k) else { throw LoadError.broken("skin \(i) uses a joint that doesn't exist") }; s.joints.append(k) }
            guard !s.joints.isEmpty else { throw LoadError.broken("skin \(i) has no joints") }
            if let b = j["inverseBindMatrices"].int {
                let a = try f.floats(b, width: 16)
                guard a.count >= s.joints.count * 16 else { throw LoadError.broken("skin \(i) is missing joint data") }
                s.inverseBind = s.joints.indices.map { k in let o = k * 16; return M4(V4(a[o], a[o+1], a[o+2], a[o+3]), V4(a[o+4], a[o+5], a[o+6], a[o+7]), V4(a[o+8], a[o+9], a[o+10], a[o+11]), V4(a[o+12], a[o+13], a[o+14], a[o+15])) }
            } else { s.inverseBind = s.joints.map { _ in .identity } }
            m.skins.append(s)
        }
        for (i, j) in f.json["nodes"].list.enumerated() where m.nodes[i].mesh >= 0 {
            guard let s = j["skin"].int else { continue }
            guard m.skins.indices.contains(s) else { throw LoadError.broken("node \(i) uses a skin that doesn't exist") }
            for p in m.meshes[m.nodes[i].mesh].primitives { for v in p.skin where v.joints.max() >= m.skins[s].joints.count { throw LoadError.broken("mesh \(m.meshes[m.nodes[i].mesh].name) follows a joint that doesn't exist") } }
            m.nodes[i].skin = s
        }
    }
}
