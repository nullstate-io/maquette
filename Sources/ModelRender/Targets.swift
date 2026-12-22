import Metal

/// The pictures a frame passes through, for one output size.
public final class Targets {
    public let width, height: Int
    let color, colorMS, depthMS, depth, normal, ids, aoA, aoB, sum: MTLTexture
    let down, up: [MTLTexture]

    init?(_ d: MTLDevice, width w: Int, height h: Int) {
        width = max(w, 16); height = max(h, 16)
        func make(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ use: MTLTextureUsage, samples: Int = 1, memoryless: Bool = false) -> MTLTexture? {
            let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(w, 1), height: max(h, 1), mipmapped: false); t.usage = use; t.storageMode = memoryless ? .memoryless : .private
            if samples > 1 { t.textureType = .type2DMultisample; t.sampleCount = samples }
            return d.makeTexture(descriptor: t)
        }
        let W = width, H = height, n = Pipelines.samples
        guard let c = make(Pipelines.hdr, W, H, [.renderTarget, .shaderRead]), let cm = make(Pipelines.hdr, W, H, .renderTarget, samples: n, memoryless: true), let dm = make(.depth32Float, W, H, .renderTarget, samples: n, memoryless: true),
              let z = make(.depth32Float, W, H, [.renderTarget, .shaderRead]), let no = make(.rgba8Snorm, W, H, [.renderTarget, .shaderRead]), let id = make(.r32Uint, W, H, [.renderTarget, .shaderRead]),
              let a = make(.r16Float, W / 2, H / 2, [.shaderRead, .shaderWrite]), let b = make(.r16Float, W / 2, H / 2, [.shaderRead, .shaderWrite]), let s = make(.rgba32Float, W, H, [.shaderRead, .shaderWrite]) else { return nil }
        color = c; colorMS = cm; depthMS = dm; depth = z; normal = no; ids = id; aoA = a; aoB = b; sum = s
        var D: [MTLTexture] = [], U: [MTLTexture] = [], k = 2
        while D.count < 7, min(W, H) / k >= 8 { guard let x = make(Pipelines.hdr, W / k, H / k, [.shaderRead, .shaderWrite]), let y = make(Pipelines.hdr, W / k, H / k, [.shaderRead, .shaderWrite]) else { return nil }; D.append(x); U.append(y); k *= 2 }
        down = D; up = U
    }
}
