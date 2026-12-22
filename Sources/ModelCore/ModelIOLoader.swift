import Foundation
import ModelIO
import simd

/// OBJ, STL, PLY and USD files through Apple's ModelIO.
public enum ModelIOLoader {
    public static func load(_ url: URL) throws -> ModelAsset {
        guard FileManager.default.isReadableFile(atPath: url.path) else { throw LoadError.unreadable("it is missing or locked") }
        let ext = url.pathExtension.lowercased()
        try precheck(url, ext)
        let usd = ext.hasPrefix("usd"), d = MDLVertexDescriptor()
        d.attributes[0] = MDLVertexAttribute(name: MDLVertexAttributePosition, format: .float3, offset: 0, bufferIndex: 0)
        d.attributes[1] = MDLVertexAttribute(name: MDLVertexAttributeNormal, format: .float3, offset: 12, bufferIndex: 0)
        d.attributes[2] = MDLVertexAttribute(name: MDLVertexAttributeTextureCoordinate, format: .float2, offset: 24, bufferIndex: 0)
        d.attributes[3] = MDLVertexAttribute(name: MDLVertexAttributeColor, format: .float4, offset: 32, bufferIndex: 0)
        d.layouts[0] = MDLVertexBufferLayout(stride: 48)
        var err: NSError?
        let asset = MDLAsset(url: url, vertexDescriptor: usd ? nil : d, bufferAllocator: nil, preserveTopology: false, error: &err)
        if let err { throw LoadError.broken(err.localizedDescription) }
        if usd { asset.loadTextures() }
        let m = ModelAsset(); m.url = url; m.name = url.deletingPathExtension().lastPathComponent
        var c = Context(model: m, flat: ext == "stl")
        for i in 0..<asset.count { c.add(asset.object(at: i), parent: nil) }
        // USD files say which way is up; the plain formats don't, and the viewer has a switch for them
        if asset.upAxis.z > 0.5, usd {
            var top = Node(); top.name = "Upright"; top.rest.r = Quat(angle: -.pi / 2, axis: V3(1, 0, 0)); top.children = m.nodes.indices.filter { i in !m.nodes.contains { $0.children.contains(i) } }
            m.nodes.append(top)
        }
        // USD files also say how long a unit is; centimeters are common
        let unit = usd && asset.responds(to: NSSelectorFromString("metersPerUnit")) ? (asset.value(forKey: "metersPerUnit") as? NSNumber)?.floatValue ?? 1 : 1
        if unit.isFinite, unit > 1e-6, abs(unit - 1) > 1e-6 {
            var top = Node(); top.name = "Units"; top.rest.s = V3(repeating: unit); top.children = m.nodes.indices.filter { i in !m.nodes.contains { $0.children.contains(i) } }
            m.nodes.append(top)
        }
        if usd, asset.endTime > asset.startTime { m.notes.append("Animation in USD files is not played.") }
        try m.finish()
        guard m.triangleCount > 0 else { throw LoadError.empty }
        return m
    }

    /// ModelIO can accept nonsense without a word, or worse. Catch the plain cases first.
    private static func precheck(_ url: URL, _ ext: String) throws {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), !d.isEmpty else { throw LoadError.broken("it is empty") }
        switch ext {
        case "stl":
            let ascii = d.prefix(5) == Data("solid".utf8) && d.prefix(2048).range(of: Data("facet".utf8)) != nil
            if !ascii { guard d.count >= 84 else { throw LoadError.broken("it ends inside the header") }; guard d.count >= 84 + Int(d.u32(80)) * 50 else { throw LoadError.broken("it is cut short") } }
        case "ply": guard d.prefix(3) == Data("ply".utf8), d.prefix(65536).range(of: Data("end_header".utf8)) != nil else { throw LoadError.notThisFormat("PLY") }
        case "usdz": guard d.count > 4, d.u32(0) == 0x04034B50 else { throw LoadError.notThisFormat("USDZ") }
        case "obj": guard d.prefix(4096).allSatisfy({ $0 != 0 }) else { throw LoadError.notThisFormat("OBJ") }
        default: break
        }
    }

    private struct Context {
        let model: ModelAsset, flat: Bool
        var materials: [ObjectIdentifier: Int] = [:]
        var images: [String: Int] = [:]
        var described: Set<Int> = []               // materials whose surface the file really gives

        mutating func add(_ o: MDLObject, parent: Int?) {
            var n = Node(); n.name = o.name
            if let t = o.transform { n.rest = TRS(t.matrix) }
            if let mesh = o as? MDLMesh, let x = convert(mesh) { n.mesh = model.meshes.count; model.meshes.append(x) }
            let me = model.nodes.count
            model.nodes.append(n)
            if let parent { model.nodes[parent].children.append(me) }
            for c in o.children.objects { add(c, parent: me) }
        }

        mutating func convert(_ mesh: MDLMesh) -> Mesh? {
            guard mesh.vertexCount > 0 else { return nil }
            let hadNormals = mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeNormal, as: .float3) != nil
            guard let pos = mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3) else { return nil }
            let nor = hadNormals ? mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeNormal, as: .float3) : nil
            let uv = mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeTextureCoordinate, as: .float2)
            // only what the file has: asking ModelIO for the rest would make it up
            let hasColor = (mesh.vertexDescriptor.attributes as? [MDLVertexAttribute] ?? []).contains { $0.name == MDLVertexAttributeColor && $0.format != .invalid }
            let color = hasColor ? mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeColor, as: .float4) : nil
            var V = [Vertex](repeating: Vertex(), count: mesh.vertexCount), tint = [V4](repeating: V4(1, 1, 1, 1), count: color == nil ? 0 : mesh.vertexCount), zero = true, anyUV = false, anyColor = false
            func read3(_ d: MDLVertexAttributeData, _ i: Int) -> V3 { let p = (d.dataStart + i * d.stride).assumingMemoryBound(to: Float.self); return V3(p[0], p[1], p[2]) }
            for i in V.indices {
                let q = read3(pos, i); V[i].position = q.isFinite ? q : V3()
                if let nor { let x = read3(nor, i); V[i].normal = x; if x.length > 0.1 { zero = false } }
                if let uv { let p = (uv.dataStart + i * uv.stride).assumingMemoryBound(to: Float.self); V[i].u = p[0]; V[i].v = 1 - p[1]; if p[0] != 0 || p[1] != 0 { anyUV = true } }
                if let color { let p = (color.dataStart + i * color.stride).assumingMemoryBound(to: Float.self), c = V4(p[0], p[1], p[2], 1); tint[i] = c; if simd_length_squared(c.xyz) > 1e-8 { anyColor = true } }
            }
            var out = Mesh(); out.name = mesh.name
            for case let s as MDLSubmesh in mesh.submeshes ?? [] {
                guard s.geometryType == .triangles || s.geometryType == .triangleStrips else { continue }
                let b = s.indexBuffer(asIndexType: .uInt32), map = b.map()
                var idx = [UInt32](repeating: 0, count: min(s.indexCount, b.length / 4))
                idx.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(start: map.bytes, count: $0.count)) }
                if s.geometryType == .triangleStrips { idx = MeshTools.triangulate(idx, fan: false) }
                idx.removeLast(idx.count % 3)
                guard !idx.isEmpty, idx.allSatisfy({ $0 < V.count }) else { continue }
                let look = material(s.material); var p = Primitive()
                // colors on the points stand in for a surface the file doesn't describe, and are left alone when it does
                if anyColor, look < 0 || !described.contains(look) { for i in V.indices { V[i].color = MeshTools.packColor(tint[i]) }; if look >= 0 { model.materials[look].baseColor = V4(1, 1, 1, 1) } } else { for i in V.indices { V[i].color = 0xFFFF_FFFF } }
                p.vertices = V; p.indices = idx; p.hasUV = anyUV; p.material = look
                compact(&p)
                if zero { if flat { MeshTools.smoothNormals(&p) } else { MeshTools.smoothByPlace(&p) } }
                if anyUV { MeshTools.tangents(&p) }
                for v in p.vertices { p.bounds.add(v.position) }
                out.primitives.append(p)
            }
            return out.primitives.isEmpty ? nil : out
        }

        /// Keeps only the points a submesh uses.
        func compact(_ p: inout Primitive) {
            var map = [UInt32](repeating: .max, count: p.vertices.count), v: [Vertex] = []
            for i in p.indices.indices { let o = Int(p.indices[i]); if map[o] == .max { map[o] = UInt32(v.count); v.append(p.vertices[o]) }; p.indices[i] = map[o] }
            p.vertices = v
        }

        mutating func material(_ m: MDLMaterial?) -> Int {
            guard let m else { return -1 }
            if let i = materials[ObjectIdentifier(m)] { return i }
            var a = Material(); a.name = m.name
            // ModelIO lists its own default first and the file's value after it, under the same meaning
            func property(_ s: MDLMaterialSemantic) -> MDLMaterialProperty? { (0..<m.count).compactMap { m[$0] }.last { $0.semantic == s } }
            func number(_ s: MDLMaterialSemantic) -> Float? { property(s).flatMap { $0.type == .float ? $0.floatValue : nil } }
            func color(_ s: MDLMaterialSemantic) -> V3? {
                guard let p = property(s) else { return nil }
                switch p.type { case .float3: return p.float3Value; case .float4: return p.float4Value.xyz
                case .color: guard let c = p.color?.components, c.count >= 3 else { return nil }; return V3(Float(c[0]), Float(c[1]), Float(c[2])); default: return nil }
            }
            typealias Picture = (key: String, source: () -> ImageSource?, image: () -> CGImage?)
            func picture(_ s: MDLMaterialSemantic) -> Picture? {
                guard let p = property(s), p.type == .texture || p.type == .URL || p.type == .string else { return nil }
                if let u = p.urlValue, u.isFileURL, u.pathExtension.lowercased() != "usdz", FileManager.default.isReadableFile(atPath: u.path) { return (u.path, { ImageSource(name: u.lastPathComponent, content: .file(u)) }, { ImageTools.read(u) }) }
                guard let t = p.textureSamplerValue?.texture, t.dimensions.x > 0, t.dimensions.y > 0 else { return nil }
                let image = { t.imageFromTexture()?.takeUnretainedValue() }
                return (p.stringValue ?? t.name, { image().flatMap(ImageTools.png).map { ImageSource(name: t.name, content: .data($0)) } }, image)
            }
            func add(_ key: String, _ make: () -> ImageSource?) -> TextureRef? {
                if images[key] == nil { guard let s = make() else { return nil }; model.images.append(s); images[key] = model.images.count - 1 }
                return TextureRef(image: images[key]!)
            }
            func texture(_ s: MDLMaterialSemantic) -> TextureRef? { picture(s).flatMap { add($0.key, $0.source) } }
            a.baseTexture = texture(.baseColor); a.normalTexture = texture(.tangentSpaceNormal); a.emissiveTexture = texture(.emission); a.occlusionTexture = texture(.ambientOcclusion)
            a.baseColor = V4(a.baseTexture != nil ? V3(1, 1, 1) : color(.baseColor) ?? V3(0.72, 0.72, 0.70), 1)
            a.metallic = clamp(number(.metallic) ?? 0); a.roughness = clamp(number(.roughness) ?? 0.55)
            // a map with everything in it is used as it is; two maps are put into one
            let rough = picture(.roughness), metal = picture(.metallic)
            if rough != nil || metal != nil {
                a.mrTexture = rough != nil && rough?.key == metal?.key ? add(rough!.key, rough!.source)
                    : add("rough \(rough?.key ?? "-") metal \(metal?.key ?? "-")") { ImageTools.roughMetal(rough: rough?.image(), metal: metal?.image()).map { ImageSource(name: "roughness and metal", content: .data($0)) } }
                if a.mrTexture != nil { if rough != nil { a.roughness = 1 }; if metal != nil { a.metallic = 1 } }
            }
            a.emissive = a.emissiveTexture != nil ? V3(1, 1, 1) : color(.emission) ?? V3()
            if let o = number(.opacity), o < 0.999 { a.baseColor.w = o; a.alpha = .blend }
            if a.hasTextures || !m.properties(with: .metallic).isEmpty || (color(.baseColor).map { $0 != V3(1, 1, 1) } ?? false) { described.insert(model.materials.count) } else { a.baseColor = Material().baseColor }
            model.materials.append(a); materials[ObjectIdentifier(m)] = model.materials.count - 1
            return model.materials.count - 1
        }
    }
}
