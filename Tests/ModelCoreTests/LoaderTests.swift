import ImageIO
import Fixtures
import ModelCore
import XCTest
import simd

final class LoaderTests: XCTestCase {
    func testFigureLoadsWhole() {
        let m = Sample.figure
        XCTAssertEqual(m.skins.count, 1); XCTAssertEqual(m.animations.count, 18); XCTAssertEqual(m.materials.count, 8)
        XCTAssertTrue(m.materials.contains { $0.emissive.x > 10 }, "emissive strength")
        XCTAssertEqual(m.setpiece?.helmet, "helmet"); XCTAssertEqual(m.setpiece?.assembly.count, 12)
        XCTAssertGreaterThan(m.triangleCount, 5000); XCTAssertEqual(m.restBounds.size.y, 1.98, accuracy: 0.05)
        XCTAssertTrue(m.meshes.contains { $0.morphNames == ["dented"] && $0.primitives[0].morphs.count == 1 })
    }

    /// Cut the file at many lengths and flip bytes all over it: every outcome must be a model or a readable error.
    func testDamagedFilesNeverCrash() throws {
        let good = try TestFigure.data(detail: 3, textureSize: 8)
        for n in stride(from: 0, to: good.count, by: max(1, good.count / 150)) {
            do { _ = try GLTFLoader.load(good.prefix(n)); XCTFail("accepted \(n) of \(good.count) bytes") } catch { XCTAssertFalse(error.localizedDescription.contains("LoadError"), error.localizedDescription) }
        }
        var r = SeededRandom(11), loaded = 0
        for _ in 0..<400 {
            var d = good; let json = Int.random(in: 0..<2, using: &r) == 0
            for _ in 0..<Int.random(in: 1...6, using: &r) { d[json ? Int.random(in: 0..<60000, using: &r) : Int.random(in: 0..<d.count, using: &r)] = UInt8.random(in: 0...255, using: &r) }
            if let m = try? GLTFLoader.load(d) { loaded += 1; let s = ModelScene(m); if !s.player.clips.isEmpty { s.player.play(0); s.player.advance(0.3) }; s.damage.setAll(0.7); s.assemblyTime = 2; s.update() }
        }
        XCTAssertGreaterThan(loaded, 20)
    }

    /// Wrong numbers in the description, one at a time.
    func testBadReferences() throws {
        let good = try TestFigure.data(detail: 3, textureSize: 8), n = Int(good.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 12, as: UInt32.self) })
        let text = String(decoding: good[20..<(20 + n)], as: UTF8.self), bin = good[(20 + n)...]
        for (k, v) in [("\"mesh\":3", "\"mesh\":9999"), ("\"POSITION\":1", "\"POSITION\":-1"), ("\"count\":", "\"count\":99999"), ("\"byteOffset\":0", "\"byteOffset\":-8"), ("\"bufferView\":2", "\"bufferView\":1e300"), ("\"skin\":0", "\"skin\":7"), ("\"children\":[", "\"children\":[0,"), ("\"componentType\":5126", "\"componentType\":1")] {
            guard let at = text.range(of: k) else { XCTFail(k); continue }
            var t = Data(text.replacingCharacters(in: at, with: v).utf8); while t.count % 4 != 0 { t.append(0x20) }
            var d = Data(good.prefix(12)); var len = UInt32(t.count); d.append(Data(bytes: &len, count: 4)); d.append(good[16..<20]); d.append(t); d.append(bin)
            var total = UInt32(d.count); d.replaceSubrange(8..<12, with: Data(bytes: &total, count: 4))
            XCTAssertThrowsError(try GLTFLoader.load(d), v) { XCTAssertTrue($0 is LoadError, "\($0)") }
        }
        XCTAssertThrowsError(try GLTFLoader.load(Data("hello".utf8))) { XCTAssertEqual($0.localizedDescription, "This doesn't look like a glTF file.") }
        XCTAssertThrowsError(try GLTFLoader.load(Data(#"{"asset":{"version":"2.0"},"extensionsRequired":["KHR_draco_mesh_compression"]}"#.utf8))) { XCTAssertTrue($0.localizedDescription.contains("Draco")) }
        XCTAssertThrowsError(try GLTFLoader.load(Data(#"{"asset":{"version":"2.0"},"buffers":[{"byteLength":4,"uri":"../../../etc/hosts"}]}"#.utf8), folder: URL(fileURLWithPath: "/tmp/x"))) { XCTAssertTrue($0.localizedDescription.contains("outside")) }
    }

    func testPlainFormats() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let v = [V3(0, 0, 0), V3(1, 0, 0), V3(0, 1, 0), V3(0, 0, 1)], f = [[0, 2, 1], [0, 1, 3], [0, 3, 2], [1, 2, 3]]
        try ("o tetra\n" + v.map { "v \($0.x) \($0.y) \($0.z)\n" }.joined() + f.map { "f " + $0.map { "\($0 + 1)" }.joined(separator: " ") + "\n" }.joined()).write(to: dir.appendingPathComponent("t.obj"), atomically: true, encoding: .utf8)
        try ("ply\nformat ascii 1.0\nelement vertex 4\nproperty float x\nproperty float y\nproperty float z\nelement face 4\nproperty list uchar int vertex_indices\nend_header\n" + v.map { "\($0.x) \($0.y) \($0.z)\n" }.joined() + f.map { "3 " + $0.map(String.init).joined(separator: " ") + "\n" }.joined()).write(to: dir.appendingPathComponent("t.ply"), atomically: true, encoding: .utf8)
        try ("solid t\n" + f.map { t in "facet normal 0 0 0\nouter loop\n" + t.map { "vertex \(v[$0].x) \(v[$0].y) \(v[$0].z)\n" }.joined() + "endloop\nendfacet\n" }.joined() + "endsolid t\n").write(to: dir.appendingPathComponent("t.stl"), atomically: true, encoding: .utf8)
        for e in ["obj", "ply", "stl"] {
            let m = try ModelLoader.load(dir.appendingPathComponent("t." + e))
            XCTAssertEqual(m.triangleCount, 4, e); XCTAssertEqual(m.restBounds.size.x, 1, accuracy: 1e-4, e)
            XCTAssertTrue(m.meshes.allSatisfy { $0.primitives.allSatisfy { $0.vertices.allSatisfy { abs($0.normal.length - 1) < 0.01 } } }, "normals " + e)
            try Data([0, 1, 2, 3, 0, 9]).write(to: dir.appendingPathComponent("bad." + e)); XCTAssertThrowsError(try ModelLoader.load(dir.appendingPathComponent("bad." + e)), e)
        }
        try Data("PK not a zip".utf8).write(to: dir.appendingPathComponent("bad.usdz")); XCTAssertThrowsError(try ModelLoader.load(dir.appendingPathComponent("bad.usdz")))
        XCTAssertThrowsError(try ModelLoader.load(dir.appendingPathComponent("gone.glb"))) { XCTAssertTrue($0.localizedDescription.contains("missing")) }
    }

    /// Five balls that say the same thing in the ways USD files do (Data/spheres.py): round normals, constants, separate maps, one packed map.
    func testUSDZSurfaces() throws {
        let d = try XCTUnwrap(Sample.data("spheres.usdz")), u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".usdz"); try d.write(to: u); defer { try? FileManager.default.removeItem(at: u) }
        let m = try ModelLoader.load(u); XCTAssertEqual(m.meshes.count, 5); XCTAssertEqual(m.restBounds.size.x, 4.8, accuracy: 0.05)
        for x in m.meshes { let p = x.primitives[0]; XCTAssertTrue(p.hasUV)
            // on a ball the normal is the way out from the middle; where the texture's edge runs, both sides still agree
            for v in p.vertices { XCTAssertGreaterThan(simd_dot(v.normal, v.position.unit), 0.985, x.name) }
            if x.name != "Authored" { XCTAssertLessThan(p.vertices.count, 400, "points are joined again: " + x.name) } }
        func look(_ n: String) throws -> Material { try XCTUnwrap(m.materials.first { $0.name == n }) }
        func pixel(_ t: TextureRef?, _ x: Int, _ y: Int) throws -> [UInt8] { let i = try XCTUnwrap(t).image, c = try XCTUnwrap(m.images[i].data.flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }), n = try XCTUnwrap(ImageTools.numbers(c, c.width, c.height)); return Array(n[(y * c.width + x) * 4..<(y * c.width + x) * 4 + 3]) }
        let c = try look("Chrome"); XCTAssertEqual(c.metallic, 1); XCTAssertEqual(c.roughness, 0.2, accuracy: 1e-3); XCTAssertClose(c.baseColor.xyz, V3(0.9, 0.6, 0.2), 1e-3); XCTAssertFalse(c.hasTextures)
        let s = try look("Maps"); XCTAssertEqual(s.metallic, 1); XCTAssertEqual(s.roughness, 1); XCTAssertEqual(try pixel(s.mrTexture, 2, 2), [255, 60, 255]); XCTAssertEqual(try pixel(s.mrTexture, 12, 2), [255, 60, 0])
        XCTAssertEqual(try pixel(s.baseTexture, 0, 0), [230, 220, 200]); XCTAssertEqual(try pixel(s.normalTexture, 5, 5), [128, 128, 255]); XCTAssertEqual(try pixel(s.emissiveTexture, 1, 1), [0, 30, 90])
        let o = try look("Packed"); XCTAssertEqual(try pixel(o.mrTexture, 3, 3), [255, 90, 200]); XCTAssertEqual(o.mrTexture?.image, o.occlusionTexture?.image)
        let g = try look("Glass"); XCTAssertEqual(g.baseColor.w, 0.4, accuracy: 1e-3); XCTAssertEqual(g.alpha, .blend)
    }

    func testFactsMatchTheModel() throws {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".glb"); try TestFigure.write(to: u, detail: 4, textureSize: 8); defer { try? FileManager.default.removeItem(at: u) }
        let f = try ModelFacts.read(u), m = try ModelLoader.load(u)
        let own = ModelScene(m).ownParts; XCTAssertEqual(f.triangles, own.reduce(0) { $0 + $1.triangles }, "wrecked twins are not counted"); XCTAssertEqual(f.parts, own.count); XCTAssertEqual(f.clips, 18); XCTAssertEqual(f.title, "Test figure"); XCTAssertTrue(f.isSetpiece)
    }

    func testSparseStripsAndInterleaving() throws {
        // 4 points, interleaved with 4 bytes of padding, drawn as a strip, one point patched by a sparse table
        var b = Data(); func put<T>(_ x: T) { withUnsafeBytes(of: x) { b.append(contentsOf: $0) } }
        for p in [V3(0, 0, 0), V3(1, 0, 0), V3(0, 1, 0), V3(1, 1, 0)] { put(p.x); put(p.y); put(p.z); put(UInt32(0)) }
        put(UInt16(3)); put(UInt16(0)); put(Float(5)); put(Float(5)); put(Float(0))
        let j = """
        {"asset":{"version":"2.0"},"buffers":[{"byteLength":\(b.count),"uri":"data:application/octet-stream;base64,\(b.base64EncodedString())"}],
        "bufferViews":[{"buffer":0,"byteLength":64,"byteStride":16},{"buffer":0,"byteOffset":64,"byteLength":4},{"buffer":0,"byteOffset":68,"byteLength":12}],
        "accessors":[{"bufferView":0,"componentType":5126,"count":4,"type":"VEC3","sparse":{"count":1,"indices":{"bufferView":1,"componentType":5123},"values":{"bufferView":2}}}],
        "meshes":[{"primitives":[{"attributes":{"POSITION":0},"mode":5}]}],"nodes":[{"mesh":0}]}
        """
        let m = try GLTFLoader.load(Data(j.utf8)); XCTAssertEqual(m.triangleCount, 2); XCTAssertEqual(m.restBounds.hi.x, 5)
    }

    /// A rifle that ships beside the suit ends up in its hand, where props.<name>.in_socket says.
    func testPropBesideTheFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: dir) }
        func triangle(_ w: GLBWriter) { w.meshes = [["primitives": [["attributes": ["POSITION": w.vectors([V3(), V3(1, 0, 0), V3(0, 1, 0)])]]]]] }
        let suit = GLBWriter(); triangle(suit); let h = 0.7071068
        let root = suit.node("suit", ["extras": ["setpiece": ["version": 2, "props": ["rifle": ["hand": "right", "in_socket": ["pos": [0.1, -0.2, 0.3], "quat": [h, 0, 0, h]]]]]]])
        _ = suit.node("body", parent: root, ["mesh": 0]); _ = suit.node("socket_grip_right", parent: root, at: V3(1, 2, 3))
        let gun = GLBWriter(); triangle(gun); _ = gun.node("prop_rifle_barrel", ["mesh": 0])
        let u = dir.appendingPathComponent("suit.glb"); try suit.data().write(to: u); XCTAssertEqual(ModelScene(try ModelLoader.load(u)).props, [])
        try gun.data().write(to: dir.appendingPathComponent("rifle.glb"))
        let s = ModelScene(try ModelLoader.load(u)); XCTAssertEqual(s.props, ["rifle"]); XCTAssertEqual(s.items.count, 1); s.showProp = "rifle"; s.update(); XCTAssertEqual(s.items.count, 2)
        let w = s.world[try XCTUnwrap(s.asset.nodeByName["prop_rifle_barrel"])]
        XCTAssertClose(w.translation, V3(1.1, 2.3, 3.2), 1e-5); XCTAssertClose(w.direction(V3(0, 0, 1)), V3(0, -1, 0), 1e-5)
        let alone = ModelScene(try ModelLoader.load(dir.appendingPathComponent("rifle.glb"))); XCTAssertEqual(alone.props, []); XCTAssertEqual(alone.items.count, 1)
        try Data([1, 2, 3]).write(to: dir.appendingPathComponent("rifle.glb")); XCTAssertEqual(try ModelLoader.load(u).notes.count, 1)
    }
}
