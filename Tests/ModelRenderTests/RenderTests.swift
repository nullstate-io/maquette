import Fixtures
import ModelCore
import ModelRender
import XCTest
import simd

/// Where test pictures go, for looking at: set VIEWER_SHOTS to a folder.
func save(_ i: CGImage, _ n: String) { if let d = ProcessInfo.processInfo.environment["VIEWER_SHOTS"] { try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true); try? ImageTools.write(i, to: URL(fileURLWithPath: d + "/" + n + ".png")) } }

final class RenderTests: XCTestCase {
    static let renderer = try! Renderer()
    static let scene = ModelScene(try! GLTFLoader.load(TestFigure.data(detail: 14, textureSize: 256)))
    static let model = try! renderer.load(scene)

    func testFigurePictures() throws {
        let (r, s, m) = (Self.renderer, Self.scene, Self.model); XCTAssertEqual(m.notes, []); var f = Frame(); f.camera.fit(s.homeBounds, aspect: 1.4)
        save(try r.image(s, m, f, width: 1400, height: 1000, samples: 0), "figure-live"); save(try r.image(s, m, f, width: 1400, height: 1000, samples: 64), "figure-still")
    }

    /// GPU time of live frames at 4K. The budget for 60 fps is 16.7 ms.
    func time(_ s: ModelScene, _ m: RenderModel, _ name: String, animate: Bool) throws {
        let r = Self.renderer; var f = Frame(); f.camera.fit(s.homeBounds, aspect: 16 / 9); f.camera.distance *= 0.75
        guard let T = r.targets(3840, 2160), let out = r.output(3840, 2160) else { return XCTFail("no targets") }
        var gpu: [Double] = [], cpu: [Double] = []
        for i in 0..<90 { try autoreleasepool {
            f.camera.azimuth += 1; let t = CFAbsoluteTimeGetCurrent(); if animate { s.player.advance(1 / 60); s.update() }; let cb = try XCTUnwrap(r.queue.makeCommandBuffer()); r.encode(cb, s, m, f, T, output: out); cb.commit(); let done = CFAbsoluteTimeGetCurrent(); cb.waitUntilCompleted()
            XCTAssertNil(cb.error); if i > 20 { gpu.append((cb.gpuEndTime - cb.gpuStartTime) * 1000); cpu.append((done - t) * 1000) } } }
        gpu.sort(); cpu.sort(); print("\(name): gpu \(String(format: "%.1f ms median, %.1f ms worst; cpu %.1f ms ", gpu[gpu.count / 2], gpu.last!, cpu[cpu.count / 2])), \(s.asset.triangleCount) triangles")
        XCTAssertLessThan(gpu[gpu.count / 2], 16.7)
    }

    func testTimeOfTheHeavySuit() throws {
        let u = URL(fileURLWithPath: NSHomeDirectory() + "/work/scratch/setpiece-powerarmor/out/power-armor-high.glb"); try XCTSkipUnless(FileManager.default.fileExists(atPath: u.path))
        let s = ModelScene(try GLTFLoader.load(u)), m = try Self.renderer.load(s); s.update(); var f = Frame(); f.camera.fit(s.homeBounds, aspect: 1.4)
        save(try Self.renderer.image(s, m, f, width: 1400, height: 1000, samples: 0), "suit-live"); save(try Self.renderer.image(s, m, f, width: 1400, height: 1000, samples: 64), "suit-still")
        try time(s, m, "suit 4K", animate: false)
    }

    func testTimeOfAMovingFigure() throws {
        let s = ModelScene(try GLTFLoader.load(TestFigure.data(detail: 90, textureSize: 2048))), m = try Self.renderer.load(s); if let c = s.player.listed.first(where: { $0.loops }) { s.player.play(c.id) }
        try time(s, m, "figure 4K", animate: true)
    }

    /// Shadows kept from the frame before must be the same as fresh ones, and go when something moves.
    func testKeptShadowsAreRight() throws {
        let (r, s, m) = (Self.renderer, Self.scene, Self.model); var f = Frame(); f.camera.fit(s.homeBounds, aspect: 1.5); s.update()
        func shot() throws -> Data { try XCTUnwrap(ImageTools.png(r.image(s, m, f, width: 600, height: 400, samples: 0))) }
        let a = try shot(), kept = try shot(); XCTAssertEqual(a, kept)
        s.explode = 1; s.setExplodeOffsets(s.makeExplodeOffsets()); s.update(); XCTAssertNotEqual(try shot(), a); s.explode = 0; s.update(); XCTAssertEqual(try shot(), a)
    }
}
