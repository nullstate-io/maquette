import AppKit
import AVFoundation
import ModelCore
import ModelRender

/// Pictures and videos. They go to Pictures or Movies, in a folder named after the app.
extension ViewerSession {
    enum Film: String { case turntable = "Turntable", assembly = "Suit-up" }

    private static func folder(_ d: FileManager.SearchPathDirectory) throws -> URL {
        if let p = ProcessInfo.processInfo.environment["VIEWER_EXPORT_DIR"] { let u = URL(fileURLWithPath: p); try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
        let u = FileManager.default.urls(for: d, in: .userDomainMask)[0].appendingPathComponent(AppInfo.name); try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }
    private func fresh(_ dir: URL, _ name: String, _ ext: String) -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-"); var u = dir.appendingPathComponent("\(safe).\(ext)"), n = 2
        while FileManager.default.fileExists(atPath: u.path) { u = dir.appendingPathComponent("\(safe) \(n).\(ext)"); n += 1 }
        return u
    }

    /// The present view, averaged, 3840 pixels on its long side.
    func picture(clear: Bool, long: Int = 3840, samples: Int = 64) throws -> CGImage {
        guard let s = scene, let m = model, let r = renderer else { throw LoadError.empty }
        var f = frame; f.outline = false; f.flash = 0; if clear { f.background = .clear; f.floor = false }
        let keep = s.hovered; s.hovered = nil; let picked = s.selected; s.selected = []; s.update(); defer { s.hovered = keep; s.selected = picked; changed() }
        let w = aspect >= 1 ? long : Int(Float(long) * aspect), h = aspect >= 1 ? Int(Float(long) / aspect) : long
        return try r.image(s, m, f, width: w & ~1, height: h & ~1, samples: samples)
    }

    @discardableResult func screenshot(clear: Bool) -> URL? {
        do { let i = try picture(clear: clear), u = fresh(try Self.folder(.picturesDirectory), title, "png"); try ImageTools.write(i, to: u); say("Saved \(u.lastPathComponent) in \(u.deletingLastPathComponent().lastPathComponent)"); return u }
        catch { say(error.localizedDescription); return nil }
    }

    /// Films frame by frame on a scene of its own state, so a slow frame never shows in the video.
    @discardableResult func film(_ kind: Film, width: Int = 1920, height: Int = 1080, samples: Int = 4, seconds limit: Double? = nil) async -> URL? {
        guard recording == nil, let s = scene, let m = model, let r = renderer else { return nil }
        let fps = 30, seconds = min(limit ?? .infinity, kind == .turntable ? 12 : Double(s.assembly?.duration ?? 0) + 2), count = Int(seconds * Double(fps)); guard count > 0 else { return nil }
        recording = 0; let was = (s.assemblyTime, s.explode); defer { recording = nil; s.assemblyTime = was.0; s.explode = was.1; changed() }
        do {
            let u = fresh(try Self.folder(.moviesDirectory), "\(title) \(kind.rawValue.lowercased())", "mp4"), w = try AVAssetWriter(outputURL: u, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 24_000_000]])
            let pool = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
            w.add(input); guard w.startWriting() else { throw w.error ?? LoadError.unreadable("the video can't be written") }; w.startSession(atSourceTime: .zero)
            guard let T = r.targets(width, height), let out = r.output(width, height) else { throw LoadError.unreadable("not enough graphics memory") }
            var f = frame; f.outline = false; f.flash = 0; let start = frame.camera.azimuth; f.camera.fit(s.homeBounds, aspect: Float(width) / Float(height), margin: 1.12)
            for i in 0..<count {
                while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(4)) }
                guard self.scene === s, w.status == .writing else { w.cancelWriting(); return nil }
                if kind == .turntable { f.camera.azimuth = start + 360 * Float(i) / Float(count); if s.player.playing { s.player.advance(1 / Float(fps)); _ = s.player.takeEvents() } }
                else { s.assemblyTime = Float(i) / Float(fps); f.camera.azimuth = start + 40 * Float(i) / Float(count) }
                s.update()
                await withCheckedContinuation { (k: CheckedContinuation<Void, Never>) in
                    for q in 0..<samples { var g = f; g.sample = q; guard let cb = r.queue.makeCommandBuffer() else { continue }; r.encode(cb, s, m, g, T, output: q == samples - 1 ? out : nil)
                        if q == samples - 1 { cb.addCompletedHandler { _ in k.resume() } }; cb.commit() } }
                guard let p = pool.pixelBufferPool else { throw LoadError.unreadable("the video can't be written") }
                var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, p, &b); guard let b else { continue }
                CVPixelBufferLockBaseAddress(b, []); out.getBytes(CVPixelBufferGetBaseAddress(b)!, bytesPerRow: CVPixelBufferGetBytesPerRow(b), from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0); CVPixelBufferUnlockBaseAddress(b, [])
                pool.append(b, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))); recording = Double(i + 1) / Double(count)
            }
            input.markAsFinished(); await w.finishWriting(); if let e = w.error { throw e }
            say("Saved \(u.lastPathComponent) in \(u.deletingLastPathComponent().lastPathComponent)"); return u
        } catch { say(error.localizedDescription); return nil }
    }
}
