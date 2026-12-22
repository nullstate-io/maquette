import Foundation
import Metal
import ModelCore
import simd

public final class Renderer {
    public let device: MTLDevice, queue: MTLCommandQueue
    let pipes: Pipelines
    private var environments: [String: (specular: MTLTexture, diffuse: MTLTexture)] = [:]
    private let table: MTLTexture, shadow: MTLTexture, sampler: MTLSamplerState
    private let depthWrite, depthRead, depthShadow: MTLDepthStencilState
    static let shadowSize = 2560
    static let inFlight = 3
    private struct Slot { var draws: MTLBuffer?, joints: MTLBuffer? }
    private var slots = [Slot](repeating: Slot(), count: inFlight), turn = 0
    private let gate = DispatchSemaphore(value: inFlight)
    public private(set) var gpuTime: Double = 0
    /// Frames handed to the GPU and not finished yet. The live view skips a beat rather than wait when there are two.
    public var waiting: Int { lock.withLock { pending } }
    private var pending = 0
    /// Seconds the last frame waited for the GPU to give a slot back.
    public private(set) var slotWait: Double = 0
    /// Called with every finished command buffer's GPU start and end, on a Metal thread. For measuring.
    public var onFinish: ((Double, Double) -> Void)?
    private let lock = NSLock()
    private struct ShadowKey: Equatable { var scene: ObjectIdentifier, model: ObjectIdentifier, update: Int, look: String }
    private var shadowKey: ShadowKey?           // what the shadow maps show: turning the camera alone keeps them

    public init(device d: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let d, let q = d.makeCommandQueue() else { throw LoadError.unreadable("this Mac has no Metal graphics") }
        device = d; queue = q; pipes = try Pipelines(d)
        func depth(_ c: MTLCompareFunction, _ w: Bool) -> MTLDepthStencilState { let s = MTLDepthStencilDescriptor(); s.depthCompareFunction = c; s.isDepthWriteEnabled = w; return d.makeDepthStencilState(descriptor: s)! }
        depthWrite = depth(.greaterEqual, true); depthRead = depth(.greaterEqual, false); depthShadow = depth(.lessEqual, true)
        let s = MTLSamplerDescriptor(); s.minFilter = .linear; s.magFilter = .linear; s.mipFilter = .linear; s.maxAnisotropy = 8; s.sAddressMode = .repeat; s.tAddressMode = .repeat; sampler = d.makeSamplerState(descriptor: s)!
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg16Float, width: 128, height: 128, mipmapped: false); t.usage = [.shaderRead, .shaderWrite]; t.storageMode = .private; table = d.makeTexture(descriptor: t)!
        let m = MTLTextureDescriptor(); m.textureType = .type2DArray; m.pixelFormat = .depth32Float; m.width = Self.shadowSize; m.height = Self.shadowSize; m.arrayLength = 4; m.usage = [.renderTarget, .shaderRead]; m.storageMode = .private; shadow = d.makeTexture(descriptor: m)!
        let cb = q.makeCommandBuffer()!, e = cb.makeComputeCommandEncoder()!; e.setComputePipelineState(pipes.table); e.setTexture(table, index: 0); Self.dispatch(e, table); e.endEncoding(); cb.commit()
    }

    public func load(_ s: ModelScene) throws -> RenderModel { try RenderModel(s, device: device, queue: queue) }
    public func targets(_ w: Int, _ h: Int) -> Targets? { Targets(device, width: w, height: h) }

    static func dispatch(_ e: MTLComputeCommandEncoder, _ t: MTLTexture) {
        e.dispatchThreads(MTLSize(width: t.width, height: t.height, depth: t.textureType == .typeCube ? 6 : 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
    }

    private func environment(_ l: Look) -> (specular: MTLTexture, diffuse: MTLTexture) {
        if let e = environments[l.id] { return e }
        func cube(_ n: Int, _ mips: Bool) -> MTLTexture { let t = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat: .rgba16Float, size: n, mipmapped: mips); t.usage = [.shaderRead, .shaderWrite, .pixelFormatView]; t.storageMode = .private; return device.makeTexture(descriptor: t)! }
        let raw = cube(256, true), out = cube(256, true), diff = cube(32, false), cb = queue.makeCommandBuffer()!
        var e = cb.makeComputeCommandEncoder()!, u = l.environment
        e.setComputePipelineState(pipes.envBase); e.setTexture(raw, index: 0); e.setBytes(&u, length: MemoryLayout<EnvU>.stride, index: 0); Self.dispatch(e, raw); e.endEncoding()
        let b = cb.makeBlitCommandEncoder()!; b.generateMipmaps(for: raw); b.endEncoding()
        e = cb.makeComputeCommandEncoder()!; e.setComputePipelineState(pipes.envFilter); e.setTexture(raw, index: 0)
        for m in 0..<8 { let v = out.makeTextureView(pixelFormat: .rgba16Float, textureType: .typeCube, levels: m..<(m + 1), slices: 0..<6)!; var p = V4(Float(m) / 7, 256, 0, 0); e.setTexture(v, index: 1); e.setBytes(&p, length: 16, index: 0); Self.dispatch(e, v) }
        e.setComputePipelineState(pipes.envDiffuse); e.setTexture(diff, index: 1); Self.dispatch(e, diff); e.endEncoding(); cb.commit()
        environments[l.id] = (out, diff); return (out, diff)
    }

    // MARK: one frame

    private struct Draw { var index: Int, chunk: RenderModel.Chunk, vertexBuffer: MTLBuffer, vertexOffset: Int, material: Int, mirrored: Bool, cut: Bool, blend: Bool, double: Bool, depth: Float, item: Int }

    /// Draws the scene as it was last updated into `output` (bgra8Unorm; nil only adds a sample to the average). Call `scene.update()` first when anything moved.
    public func encode(_ cb: MTLCommandBuffer, _ scene: ModelScene, _ model: RenderModel, _ f: Frame, _ T: Targets, output: MTLTexture?) {
        let t0 = CFAbsoluteTimeGetCurrent(); gate.wait(); slotWait = CFAbsoluteTimeGetCurrent() - t0; lock.withLock { pending += 1 }
        let env = environment(f.look); turn = (turn + 1) % Self.inFlight; let me = turn
        cb.addCompletedHandler { [gate, weak self] b in if let self { self.lock.withLock { self.gpuTime = b.gpuEndTime - b.gpuStartTime; self.pending -= 1 }; self.onFinish?(b.gpuStartTime, b.gpuEndTime) }; gate.signal() }
        var u = uniforms(scene, model, f, T)
        let draws = prepare(cb, scene, model, f, me, u); guard let D = slots[me].draws else { return }
        let opaque = draws.filter { !$0.blend }, blended = draws.filter(\.blend).sorted { $0.depth > $1.depth }

        // shadows: three lights, and while averaging a fourth that samples the sky
        let key = f.sample >= 0 ? nil : ShadowKey(scene: ObjectIdentifier(scene), model: ObjectIdentifier(model), update: scene.updates, look: f.look.id), fresh = key != nil && key == shadowKey
        shadowKey = key
        for l in 0..<(fresh ? 0 : f.sample >= 0 ? 4 : 3) {
            let p = MTLRenderPassDescriptor(); p.depthAttachment.texture = shadow; p.depthAttachment.slice = l; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 1; p.depthAttachment.storeAction = .store
            let e = cb.makeRenderCommandEncoder(descriptor: p)!; e.label = "shadow \(l)"; e.setDepthStencilState(depthShadow); e.setDepthBias(1, slopeScale: 1.6, clamp: 0.01); e.setCullMode(.none)
            var vp = withUnsafeBytes(of: &u.lightVP) { $0.bindMemory(to: M4.self)[l] }; e.setVertexBytes(&vp, length: 64, index: 2)
            draw(e, opaque.filter { scene.items[$0.item].ghost < 1 }, model, D, &u, solid: pipes.shadowSolid, cut: pipes.shadowCut, textures: .baseOnly); e.endEncoding()
        }
        // depth, normals and part numbers
        let p = MTLRenderPassDescriptor(); p.depthAttachment.texture = T.depth; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 0; p.depthAttachment.storeAction = .store
        for (i, t) in [T.normal, T.ids].enumerated() { p.colorAttachments[i].texture = t; p.colorAttachments[i].loadAction = .clear; p.colorAttachments[i].storeAction = .store; p.colorAttachments[i].clearColor = MTLClearColor() }
        var e = cb.makeRenderCommandEncoder(descriptor: p)!; e.label = "depth"; e.setDepthStencilState(depthWrite); e.setVertexBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2)
        draw(e, draws.filter { scene.items[$0.item].ghost < 1 }, model, D, &u, solid: pipes.prepassSolid, cut: pipes.prepassCut, textures: .baseOnly)
        if u.floorPlane.w > 0 { e.setCullMode(.none); e.setRenderPipelineState(pipes.prepassFloor); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        e.endEncoding()
        // occlusion
        var c = cb.makeComputeCommandEncoder()!; c.label = "occlusion"; c.setBytes(&u, length: MemoryLayout<FrameU>.stride, index: 0); c.setComputePipelineState(pipes.occlusion); c.setTextures([T.depth, T.normal, T.aoA], range: 0..<3); Self.dispatch(c, T.aoA)
        c.setComputePipelineState(pipes.blur); for (a, b, d) in [(T.aoA, T.aoB, SIMD4<Int32>(1, 0, 0, 0)), (T.aoB, T.aoA, SIMD4<Int32>(0, 1, 0, 0))] { var d = d; c.setBytes(&d, length: 16, index: 1); c.setTextures([a, T.depth, b], range: 0..<3); Self.dispatch(c, b) }
        c.endEncoding()
        // the picture
        let m = MTLRenderPassDescriptor(); m.colorAttachments[0].texture = T.colorMS; m.colorAttachments[0].resolveTexture = T.color; m.colorAttachments[0].loadAction = .clear; m.colorAttachments[0].storeAction = .multisampleResolve; m.colorAttachments[0].clearColor = MTLClearColor()
        m.depthAttachment.texture = T.depthMS; m.depthAttachment.loadAction = .clear; m.depthAttachment.clearDepth = 0; m.depthAttachment.storeAction = .dontCare
        e = cb.makeRenderCommandEncoder(descriptor: m)!; e.label = "picture"; e.setDepthStencilState(depthWrite); e.setVertexBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2); e.setFragmentSamplerState(sampler, index: 0)
        e.setFragmentTextures([env.specular, env.diffuse, table, T.aoA, shadow], range: 5..<10)
        draw(e, opaque, model, D, &u, solid: pipes.mesh, cut: pipes.mesh, textures: .all)
        e.setDepthStencilState(depthRead); e.setCullMode(.none)
        if u.floorPlane.w > 0 { e.setRenderPipelineState(pipes.floor); e.setFragmentBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        draw(e, blended, model, D, &u, solid: pipes.meshBlend, cut: pipes.meshBlend, textures: .all)
        e.setCullMode(.none); e.setFragmentBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2)
        if u.lampPos.w > 0, !f.camera.parallel, f.background == .look { e.setRenderPipelineState(pipes.beam); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 48 * 6) }
        if u.flashPos.w > 0 { e.setRenderPipelineState(pipes.flash); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        e.endEncoding()

        // averaging and bloom
        c = cb.makeComputeCommandEncoder()!; c.label = "bloom"; var picture = T.color
        if f.sample >= 0 { var q = V4(Float(f.sample), 0, 0, 0); c.setComputePipelineState(pipes.accumulate); c.setTextures([T.color, T.sum], range: 0..<2); c.setBytes(&q, length: 16, index: 0); Self.dispatch(c, T.sum); picture = T.sum }
        if !T.down.isEmpty, output != nil {
            c.setComputePipelineState(pipes.bloomDown); var src = picture
            for (i, t) in T.down.enumerated() { var q = V4(i == 0 ? 1.6 : 0, u.light.x, 0, 0); c.setTextures([src, t], range: 0..<2); c.setBytes(&q, length: 16, index: 0); Self.dispatch(c, t); src = t }
            c.setComputePipelineState(pipes.bloomUp); for i in stride(from: T.down.count - 2, through: 0, by: -1) { c.setTextures([i == T.down.count - 2 ? T.down[i + 1] : T.up[i + 1], T.down[i], T.up[i]], range: 0..<3); Self.dispatch(c, T.up[i]) }
        }
        c.endEncoding(); guard let output else { return }
        let o = MTLRenderPassDescriptor(); o.colorAttachments[0].texture = output; o.colorAttachments[0].loadAction = .dontCare; o.colorAttachments[0].storeAction = .store
        e = cb.makeRenderCommandEncoder(descriptor: o)!; e.label = "final"; e.setRenderPipelineState(pipes.final); e.setFragmentBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2); e.setFragmentTextures([picture, T.up.first ?? picture, T.ids], range: 0..<3)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }

    private enum TextureUse { case baseOnly, all }
    private func draw(_ e: MTLRenderCommandEncoder, _ list: [Draw], _ m: RenderModel, _ D: MTLBuffer, _ u: inout FrameU, solid: MTLRenderPipelineState, cut: MTLRenderPipelineState, textures: TextureUse) {
        var material = -1, pipe: ObjectIdentifier?, winding = -1, cull = -1, vbuf: ObjectIdentifier?
        e.setFragmentBytes(&u, length: MemoryLayout<FrameU>.stride, index: 2); e.setFragmentSamplerState(sampler, index: 0)
        e.setVertexBuffer(m.vertices, offset: 0, index: 1); e.setVertexBuffer(D, offset: 0, index: 3); e.setFragmentBuffer(D, offset: 0, index: 3); e.setFragmentBuffer(m.materials, offset: 0, index: 4)
        let shadowPass = solid === pipes.shadowSolid
        for d in list {
            let s = d.cut ? cut : solid; if pipe != ObjectIdentifier(s) { e.setRenderPipelineState(s); pipe = ObjectIdentifier(s) }
            if material != d.material { material = d.material; e.setFragmentBufferOffset(d.material * RenderModel.stride, index: 4); let t = m.looks[d.material].textures; if textures == .all { e.setFragmentTextures(t, range: 0..<5) } else if d.cut { e.setFragmentTexture(t[0], index: 0) } }
            if winding != (d.mirrored ? 1 : 0) { winding = d.mirrored ? 1 : 0; e.setFrontFacing(d.mirrored ? .clockwise : .counterClockwise) }
            if !shadowPass, cull != (d.double ? 1 : 0) { cull = d.double ? 1 : 0; e.setCullMode(d.double ? .none : .back) }
            if vbuf != ObjectIdentifier(d.vertexBuffer) { vbuf = ObjectIdentifier(d.vertexBuffer); e.setVertexBuffer(d.vertexBuffer, offset: 0, index: 0) }
            e.setVertexBufferOffset(d.vertexOffset * 64, index: 0); e.setVertexBufferOffset(d.chunk.vertexStart * 64, index: 1)
            e.setVertexBufferOffset(d.index * 256, index: 3); e.setFragmentBufferOffset(d.index * 256, index: 3)
            e.drawIndexedPrimitives(type: .triangle, indexCount: d.chunk.indexCount, indexType: .uint32, indexBuffer: m.indices, indexBufferOffset: d.chunk.indexStart * 4)
        }
    }

    private func reuse(_ b: inout MTLBuffer?, _ n: Int, _ mode: MTLResourceOptions = .storageModeShared) -> MTLBuffer? { if b == nil || b!.length < n { b = device.makeBuffer(length: max(n * 5 / 4, 4096), options: mode) }; return b }

    /// Fills this frame's draw list and runs skin and shapes for the parts that need it.
    private func prepare(_ cb: MTLCommandBuffer, _ scene: ModelScene, _ m: RenderModel, _ f: Frame, _ slot: Int, _ u: FrameU) -> [Draw] {
        let count = scene.items.reduce(0) { $0 + m.chunks[scene.parts[$1.part].mesh].count }
        guard let D = reuse(&slots[slot].draws, max(1, count) * 256), let J = reuse(&slots[slot].joints, max(1, scene.jointMatrices.count) * 64) else { return [] }
        scene.jointMatrices.withUnsafeBytes { if let b = $0.baseAddress { J.contents().copyMemory(from: b, byteCount: $0.count) } }
        var out: [Draw] = [], posed: [(RenderModel.Chunk, DeformU, Int, Int)] = [], at = 0; out.reserveCapacity(count)
        for (n, it) in scene.items.enumerated() {
            let part = scene.parts[it.part], node = scene.asset.nodes[part.node], normal = it.model.normalMatrix, mirrored = it.model.isMirrored, clipped = it.clip != V4(0, 0, 0, 1) || it.dissolve > 0
            let depth = simd_dot(f.camera.position - it.bounds.center, f.camera.direction)
            for c in m.chunks[part.mesh] {
                let mat = scene.material(c.material, it.damage), look = m.looks[mat]
                var dc = DeformU(); dc.counts.x = UInt32(c.vertexCount)
                if c.skinStart >= 0, node.skin >= 0 { dc.counts.z = 1 }
                var k: UInt32 = 0
                for (t, w) in it.weights.enumerated().filter({ abs($0.element) > 1e-4 && $0.offset < c.morphCount }).sorted(by: { abs($0.element) > abs($1.element) }).prefix(8) {
                    if k < 4 { dc.w0[Int(k)] = w; dc.t0[Int(k)] = UInt32(t) } else { dc.w1[Int(k) - 4] = w; dc.t1[Int(k) - 4] = UInt32(t) }; k += 1 }
                dc.counts.y = k
                var vb = m.vertices, vo = c.vertexStart
                if dc.counts.z == 1 || k > 0 { posed.append((c, dc, dc.counts.z == 1 ? scene.skinOffsets[node.skin] : 0, at)); vo = at; at += c.vertexCount; vb = J }   // J stands in until the buffer below is known
                let du = DrawU(model: it.model, normal: normal, clip: it.clip, fx: V4(it.dissolve, it.ghost, max(it.highlight * 0.35, it.selected ? 0.22 : 0), Float(it.part % 97) * 0.37), ids: SIMD4(UInt32(it.part + 1), UInt32(mat), it.selected ? 1 : 0, 0))
                (D.contents() + out.count * 256).storeBytes(of: du, as: DrawU.self)
                out.append(Draw(index: out.count, chunk: c, vertexBuffer: vb, vertexOffset: vo, material: mat, mirrored: mirrored, cut: clipped || look.flags & 64 != 0, blend: look.blend || it.ghost > 0, double: look.doubleSided || clipped || it.ghost > 0, depth: depth, item: n))
            }
        }
        if at > 0 {
            var b = m.spare.first; let P = reuse(&b, at * 64, .storageModePrivate)!; m.spare = [P]
            let e = cb.makeComputeCommandEncoder()!; e.label = "pose"; e.setComputePipelineState(pipes.deform); e.setBuffer(m.vertices, offset: 0, index: 0); e.setBuffer(P, offset: 0, index: 1); e.setBuffer(m.skin ?? J, offset: 0, index: 2); e.setBuffer(m.morphs ?? J, offset: 0, index: 3); e.setBuffer(J, offset: 0, index: 4)
            for (c, d, j, o) in posed {
                var d = d; e.setBufferOffset(c.vertexStart * 64, index: 0); e.setBufferOffset(o * 64, index: 1); if m.skin != nil { e.setBufferOffset(max(0, c.skinStart) * 32, index: 2) }; if m.morphs != nil { e.setBufferOffset(c.morphStart * 24, index: 3) }
                e.setBufferOffset(j * 64, index: 4); e.setBytes(&d, length: MemoryLayout<DeformU>.stride, index: 5); e.dispatchThreads(MTLSize(width: c.vertexCount, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
            }
            e.endEncoding()
            for i in out.indices where out[i].vertexBuffer === J { out[i].vertexBuffer = P }
        }
        return out.sorted { ($0.material, $0.index) < ($1.material, $1.index) }
    }

    // MARK: uniforms

    private static func halton(_ i: Int, _ b: Int) -> Float { var f: Float = 1, r: Float = 0, k = i + 1; while k > 0 { f /= Float(b); r += f * Float(k % b); k /= b }; return r }

    private func uniforms(_ s: ModelScene, _ m: RenderModel, _ f: Frame, _ T: Targets) -> FrameU {
        var u = FrameU(); let W = Float(T.width), H = Float(T.height), i = f.sample, R = max(s.homeBounds.radius, 1e-5), jitter = i >= 0 ? V2((Self.halton(i, 2) - 0.5) / W, (Self.halton(i, 3) - 0.5) / H) * 2 : V2()
        let P = f.camera.projection(aspect: W / H, radius: R, jitter: jitter); u.view = f.camera.view; u.viewProj = P.matrix * u.view; u.invView = u.view.inverse
        u.camera = V4(f.camera.position, f.camera.parallel ? 1 : 0); u.viewport = V4(W, H, 1 / W, 1 / H); u.proj = P.params; u.light = V4(f.look.exposure * pow(2, f.exposure), 1, i >= 0 ? 1 : 0, Float(max(i, 0)))
        let now = s.bounds, all = now.isEmpty ? s.homeBounds : now, low = s.homeBounds.lo.y, floorR = max(R, V2(max(abs(all.lo.x - s.homeBounds.center.x), abs(all.hi.x - s.homeBounds.center.x)), max(abs(all.lo.z - s.homeBounds.center.z), abs(all.hi.z - s.homeBounds.center.z))).max() * 1.15)
        u.center = V4(s.homeBounds.center, R); u.floorPlane = V4(low, f.look.floor, floorR * 2.1, f.floor && f.camera.elevation > -2 ? 1 : 0)
        // shadows cover what is on show; the size moves in steps so edges don't crawl while a model moves
        let need = max(all.radius, R * 0.2) * 1.02, r = R * pow(1.12, ceil(log(need / R) / log(1.12))), mid = all.center
        for l in 0..<4 {
            var d: V3, color = V3(), soft: Float = 0
            if l < 3 {
                let L = f.look.lights[l]; d = Look.direction(L.az, L.el); soft = L.soft; color = Look.linear(L.color) * L.k
                if i >= 0 { let a = 2 * .pi * (Self.halton(i, 2) + Float(l) * 0.31).truncatingRemainder(dividingBy: 1), q = Self.halton(i, 3).squareRoot() * L.soft, x = simd_cross(V3(0, 1, 0), d).unit, y = simd_cross(d, x); d = (d + x * cos(a) * q + y * sin(a) * q).unit }
            } else { let y = 1 - 2 * Self.halton(max(i, 0), 2), a = 2 * .pi * Self.halton(max(i, 0), 3), q = max(0, 1 - y * y).squareRoot(); d = V3(q * cos(a), y, q * sin(a)) }
            let x = simd_cross(abs(d.y) > 0.99 ? V3(1, 0, 0) : V3(0, 1, 0), d).unit, y = simd_cross(d, x), k = 1 / r, z = 1 / (6 * r)
            let vp = M4(V4(x.x * k, y.x * k, -d.x * z, 0), V4(x.y * k, y.y * k, -d.y * z, 0), V4(x.z * k, y.z * k, -d.z * z, 0), V4(-simd_dot(x, mid) * k, -simd_dot(y, mid) * k, simd_dot(d, mid) * z + 0.5, 1))
            setTuple(&u.lightVP, l, vp); setTuple(&u.lightDir, l, V4(d, soft)); setTuple(&u.lightColor, l, V4(color, 0))
        }
        // the lamp sits where its lens is now and shines the way the head faces
        if f.lamp, let lens = m.lampParts.compactMap({ id in s.items.first { $0.part == id } }).first, lens.dissolve < 0.5, lens.ghost < 1 {
            let p = s.parts[lens.part], rest = s.asset.restWorld[p.node], turn = lens.model * rest.inverse, d = turn.direction(V3(0, -0.10, 1)).unit
            u.lampPos = V4(turn.point(p.bounds.center + V3(0, 0, p.bounds.size.z * 0.55)), 1); u.lampDir = V4(d, R * 1.05); u.lampColor = V4(Look.linear(0xffd08a) * 2.2 / max(0.6, u.light.x), 1)
        }
        if f.flash > 0, let g = s.muzzle { u.flashPos = V4(g.position, f.flash); u.flashDir = V4(g.direction, R * 0.13) }
        u.accent = V4(0.910, 0.486, 0.110, f.outline && !s.selected.isEmpty ? max(1.5, H / 720) : 0)
        u.bg0 = V4(Look.display(f.look.bg.0), f.background == .clear ? 1 : 0); u.bg1 = V4(Look.display(f.look.bg.1), f.look.contrast)
        u.look = V4(f.detail, f.background == .look ? 0.16 : 0, 1 / Float(Self.shadowSize), W / H)
        return u
    }
}
