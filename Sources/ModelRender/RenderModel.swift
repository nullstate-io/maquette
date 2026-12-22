import CoreGraphics
import Foundation
import ImageIO
import Metal
import MetalKit
import ModelCore
import simd

/// A model on the GPU: one vertex buffer and one index buffer for everything, materials, textures, and the inputs for skin and shapes.
public final class RenderModel {
    struct Chunk { var vertexStart: Int, vertexCount: Int, indexStart: Int, indexCount: Int, material: Int, skinStart: Int, morphStart: Int, morphCount: Int, bounds: Bounds }
    struct Look { var flags: UInt32, textures: [MTLTexture?], doubleSided: Bool, blend: Bool, lamp: Bool }
    let vertices: MTLBuffer, indices: MTLBuffer, materials: MTLBuffer
    let skin: MTLBuffer?, morphs: MTLBuffer?
    let chunks: [[Chunk]]                      // per mesh
    let looks: [Look]                          // per material; the last one is for parts without any
    public let textureBytes: Int
    public private(set) var notes: [String] = []
    public let lampParts: [Int]
    public let hasBareMaterials: Bool
    let asset: ModelAsset
    var spare: [MTLBuffer] = []                // posed vertices, reused between frames

    init(_ scene: ModelScene, device: MTLDevice, queue: MTLCommandQueue, maxTexture: Int = 4096) throws {
        let a = scene.asset; asset = a
        var nv = 0, ni = 0, ns = 0, nm = 0, table: [[Chunk]] = []
        for m in a.meshes { table.append(m.primitives.map { p in
            let c = Chunk(vertexStart: nv, vertexCount: p.vertices.count, indexStart: ni, indexCount: p.indices.count, material: p.material >= 0 ? p.material : a.materials.count, skinStart: p.skin.isEmpty ? -1 : ns, morphStart: nm, morphCount: p.morphs.count, bounds: p.bounds)
            nv += p.vertices.count; ni += p.indices.count; ns += p.skin.count; nm += p.morphs.count * p.vertices.count; return c }) }
        chunks = table
        func buffer(_ n: Int, _ label: String) throws -> MTLBuffer { guard let b = device.makeBuffer(length: max(n, 64), options: .storageModeShared) else { throw LoadError.unreadable("it needs more graphics memory than is free") }; b.label = label; return b }
        let vertices = try buffer(nv * 64, "vertices"), indices = try buffer(ni * 4, "indices"), skin = ns > 0 ? try buffer(ns * 32, "skin") : nil, morphs = nm > 0 ? try buffer(nm * 24, "shapes") : nil
        self.vertices = vertices; self.indices = indices; self.skin = skin; self.morphs = morphs
        for (m, cs) in zip(a.meshes, table) { for (p, c) in zip(m.primitives, cs) {
            p.vertices.withUnsafeBytes { (vertices.contents() + c.vertexStart * 64).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            p.indices.withUnsafeBytes { (indices.contents() + c.indexStart * 4).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            if let skin, !p.skin.isEmpty { p.skin.withUnsafeBytes { (skin.contents() + c.skinStart * 32).copyMemory(from: $0.baseAddress!, byteCount: $0.count) } }
            if let morphs { let o = (morphs.contents() + c.morphStart * 24).assumingMemoryBound(to: Float.self), n = p.vertices.count
                for (k, t) in p.morphs.enumerated() { for i in 0..<n { let q = o + (k * n + i) * 6, d = t.positions.isEmpty ? V3() : t.positions[i], e = t.normals.isEmpty ? V3() : t.normals[i]; q[0] = d.x; q[1] = d.y; q[2] = d.z; q[3] = e.x; q[4] = e.y; q[5] = e.z } } }
        } }

        // textures: decoded side by side, each once per color space
        struct Key: Hashable { var image: Int, srgb: Bool }
        let refs = a.materials.flatMap { m in [(m.baseTexture, true), (m.mrTexture, false), (m.normalTexture, false), (m.occlusionTexture, false), (m.emissiveTexture, true)].compactMap { t, s in t.map { Key(image: $0.image, srgb: s) } } }
        let keys = Array(Set(refs)); var made = [MTLTexture?](repeating: nil, count: keys.count); let lock = NSLock()
        made.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out; let gate = DispatchSemaphore(value: 6)
            DispatchQueue.concurrentPerform(iterations: keys.count) { i in gate.wait(); defer { gate.signal() }; autoreleasepool { let t = Self.texture(a.images[keys[i].image], srgb: keys[i].srgb, device, queue, maxTexture); lock.withLock { out[i] = t } } }
        }
        let find = Dictionary(uniqueKeysWithValues: zip(keys, made))
        notes = keys.enumerated().filter { made[$0.offset] == nil }.map { "Texture \(a.images[$0.element.image].name) can't be read." }
        textureBytes = made.reduce(0) { $0 + ($1?.allocatedSize ?? 0) }

        // a lamp is a glowing material called so, or the glowing material of a part called so
        let onLamps = Set(scene.parts.filter { $0.name.lowercased().hasSuffix("lamp") }.flatMap { table[$0.mesh].map(\.material) })
        let list = a.materials + [Material()]; var out: [Look] = []
        let materials = try buffer(list.count * Self.stride, "materials"); self.materials = materials
        for (i, m) in list.enumerated() {
            var u = MaterialU(), f: UInt32 = 0, sets: UInt32 = 0, tex: [MTLTexture?] = []
            let lamp = m.emissive.max() > 0 && (m.name.lowercased().contains("lamp") || m.name.lowercased().contains("light") || onLamps.contains(i))
            u.base = m.baseColor; u.emissive = V4(m.emissive, lamp ? 1 : 0); u.surface = V4(m.metallic, m.roughness, m.normalScale, m.occlusionStrength); u.alpha.x = m.cutoff
            for (k, (r, srgb)) in [(m.baseTexture, true), (m.mrTexture, false), (m.normalTexture, false), (m.occlusionTexture, false), (m.emissiveTexture, true)].enumerated() {
                let t = r.flatMap { find[Key(image: $0.image, srgb: srgb)] ?? nil }; tex.append(t)
                guard let r, t != nil else { continue }
                f |= 1 << UInt32(k); if r.uvSet == 1 { sets |= 1 << UInt32(k) }
                let c = cos(r.rotation), s = sin(r.rotation)
                setTuple(&u.uv, k * 2, V4(c * r.scale.x, s * r.scale.y, r.offset.x, 0)); setTuple(&u.uv, k * 2 + 1, V4(-s * r.scale.x, c * r.scale.y, r.offset.y, 0))
            }
            if m.unlit { f |= 32 }; if m.alpha == .mask { f |= 64 }
            u.flags = SIMD4(f, sets, 0, 0)
            (materials.contents() + i * Self.stride).storeBytes(of: u, as: MaterialU.self)
            out.append(Look(flags: f, textures: tex, doubleSided: m.doubleSided || i == list.count - 1, blend: m.alpha == .blend, lamp: lamp))
        }
        looks = out
        lampParts = scene.parts.filter { p in p.wreckOf == nil && table[p.mesh].contains { out[$0.material].lamp } && (!onLamps.contains(table[p.mesh][0].material) || p.name.lowercased().hasSuffix("lamp")) }.map(\.id)
        hasBareMaterials = zip(a.materials, out).contains { $1.flags & 7 == 0 && !$0.unlit }
    }
    static let stride = 256

    private static func texture(_ s: ImageSource, srgb: Bool, _ device: MTLDevice, _ queue: MTLCommandQueue, _ limit: Int) -> MTLTexture? {
        guard let d = s.data, let src = CGImageSourceCreateWithData(d as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil), cg.width > 0, cg.height > 0 else { return nil }
        let k = min(1, Double(limit) / Double(max(cg.width, cg.height))), w = max(1, Int(Double(cg.width) * k)), h = max(1, Int(Double(cg.height) * k))
        // numbers must come through untouched: draw in the picture's own color space, whatever it claims to be
        let space = cg.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let staging = device.makeBuffer(length: w * h * 4, options: .storageModeShared) else { return nil }
        let hasAlpha = ![.none, .noneSkipLast, .noneSkipFirst].contains(cg.alphaInfo)
        guard let ctx = CGContext(data: staging.contents(), width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: (hasAlpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue) else { return nil }
        ctx.setBlendMode(.copy); ctx.interpolationQuality = k < 1 ? .high : .none; ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = staging.contents().assumingMemoryBound(to: UInt8.self)
        if hasAlpha { for i in 0..<(w * h) { let q = p + i * 4, a = Int(q[3]); if a > 0 && a < 255 { for c in 0..<3 { q[c] = UInt8(min(255, (Int(q[c]) * 255 + a / 2) / a)) } } } }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: srgb ? .rgba8Unorm_srgb : .rgba8Unorm, width: w, height: h, mipmapped: true); t.usage = .shaderRead; t.storageMode = .private
        guard let tex = device.makeTexture(descriptor: t), let cb = queue.makeCommandBuffer(), let b = cb.makeBlitCommandEncoder() else { return nil }
        b.copy(from: staging, sourceOffset: 0, sourceBytesPerRow: w * 4, sourceBytesPerImage: w * h * 4, sourceSize: MTLSize(width: w, height: h, depth: 1), to: tex, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
        if tex.mipmapLevelCount > 1 { b.generateMipmaps(for: tex) }
        b.optimizeContentsForGPUAccess(texture: tex); b.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        return tex
    }
}
