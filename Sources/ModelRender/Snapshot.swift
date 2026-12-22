import CoreGraphics
import Foundation
import Metal
import ModelCore

/// Pictures without a window: thumbnails, screenshots, video frames, tests.
public extension Renderer {
    func output(_ w: Int, _ h: Int) -> MTLTexture? {
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); t.usage = [.renderTarget, .shaderRead]; t.storageMode = .shared; return device.makeTexture(descriptor: t)
    }

    /// Averages `samples` still frames (0: one live frame) and returns the picture. Safe to call off the main thread with a scene of its own.
    func image(_ scene: ModelScene, _ model: RenderModel, _ frame: Frame, width: Int, height: Int, samples: Int = 48) throws -> CGImage {
        guard let T = targets(width, height), let out = output(T.width, T.height) else { throw LoadError.unreadable("the picture is too big for the graphics memory") }
        var last: MTLCommandBuffer?
        for i in 0..<max(1, samples) { try autoreleasepool { var f = frame; f.sample = samples > 0 ? i : -1; guard let cb = queue.makeCommandBuffer() else { throw LoadError.unreadable("the graphics queue is full") }; encode(cb, scene, model, f, T, output: i >= samples - 1 ? out : nil); cb.commit(); last = cb } }
        last?.waitUntilCompleted()
        if let e = last?.error { throw e }
        return try Self.cgImage(out, alpha: frame.background == .clear)
    }

    static func cgImage(_ t: MTLTexture, alpha: Bool) throws -> CGImage {
        let w = t.width, h = t.height; var d = Data(count: w * h * 4)
        d.withUnsafeMutableBytes { p in
            t.getBytes(p.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            let b = p.bindMemory(to: UInt8.self)
            for i in stride(from: 0, to: b.count, by: 4) { let x = b[i]; b[i] = b[i + 2]; b[i + 2] = x
                if alpha { let a = Int(b[i + 3]); if a > 0 && a < 255 { for c in 0..<3 { b[i + c] = UInt8(min(255, (Int(b[i + c]) * 255 + a / 2) / a)) } } } }
        }
        guard let i = ImageTools.image(rgba: d, width: w, height: h, alpha: alpha) else { throw LoadError.unreadable("the picture couldn't be made") }
        return i
    }

    /// The part under a point of the last frame drawn into these targets. Answers on the main queue, so nothing waits for the GPU.
    func pick(_ T: Targets, x: Int, y: Int, _ done: @escaping (Int?) -> Void) {
        guard x >= 0, y >= 0, x < T.width, y < T.height, let b = device.makeBuffer(length: 256, options: .storageModeShared), let cb = queue.makeCommandBuffer(), let e = cb.makeBlitCommandEncoder() else { return done(nil) }
        e.copy(from: T.ids, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: x, y: y, z: 0), sourceSize: MTLSize(width: 1, height: 1, depth: 1), to: b, destinationOffset: 0, destinationBytesPerRow: 256, destinationBytesPerImage: 256)
        e.endEncoding(); cb.addCompletedHandler { _ in let id = Int(b.contents().load(as: UInt32.self) & 0x7FFF_FFFF); DispatchQueue.main.async { done(id > 0 ? id - 1 : nil) } }; cb.commit()
    }
}
