import Fixtures
import ModelCore
import XCTest
import simd

final class SceneTests: XCTestCase {
    func testPartsGroupsAndZones() {
        let s = Sample.scene(); XCTAssertEqual(s.parts.first { $0.name == "thigh_plate_left" }?.title, "Thigh plate, left"); XCTAssertEqual(s.parts.first { $0.name == "thigh_plate_left" }?.zone, "thigh_l")
        XCTAssertEqual(s.damage.zones.count, 15); XCTAssertEqual(s.damage.zones.first?.name, "helmet"); XCTAssertEqual(s.props, ["rifle", "sledge"])
        XCTAssertTrue(s.items.allSatisfy { s.parts[$0.part].prop == nil && s.parts[$0.part].wreckOf == nil }); XCTAssertNotNil(s.helmetNode)
        XCTAssertEqual(s.damagedMaterials[.dented]?.count, 3); XCTAssertEqual(s.damagedMaterials[.worn], s.damagedMaterials[.dented], "no worn materials in this file")
    }

    func testDamageStates() {
        let s = Sample.scene(), p = s.parts.first { $0.name == "torso_chest_plate" }!
        func item(_ id: Int) -> DrawItem? { s.update(); return s.items.first { $0.part == id } }
        s.damage.set([p.id], .worn); XCTAssertEqual(item(p.id)?.damage, .worn); XCTAssertEqual(item(p.id)?.weights, [0])
        s.damage.set([p.id], .dented); XCTAssertEqual(item(p.id)?.weights, [1])
        s.damage.set([p.id], .wrecked); XCTAssertNil(item(p.id)); XCTAssertNotNil(item(p.wreck!))
        s.damage.set([p.id], .gone); XCTAssertNil(item(p.id)); XCTAssertNil(item(p.wreck!))
        s.damage.reset(); XCTAssertNotNil(item(p.id)); XCTAssertTrue(s.damage.isClean)
        s.damage.randomize(4); let a = s.damage.state; s.damage.randomize(4); XCTAssertEqual(a, s.damage.state); XCTAssertFalse(a.isEmpty)
        s.damage.setAll(1); XCTAssertTrue(s.damage.parts.allSatisfy { s.damage[$0] == .gone }); XCTAssertEqual(s.damage.amount, 1, accuracy: 1e-5); s.damage.setAll(0); XCTAssertTrue(s.damage.isClean); XCTAssertEqual(s.damage.amount, 0)
    }

    /// One-piece skinned file: worn and damaged materials by name, a node switched off, and a helmet of two meshes that hang beside the skeleton.
    func testEngineFileAndWornMaterials() throws {
        let w = GLBWriter(), root = w.node("suit", ["extras": ["setpiece": ["version": 2, "helmet": "helmet"]]]), head = w.node("head", parent: root, at: V3(0, 1, 0)), helm = w.node("helmet", parent: head)
        w.skins = [["joints": [head, helm]]]; w.materials = ["torso", "torso_worn", "torso_damaged", "leg", "leg_damaged"].map { ["name": $0] }
        func mesh(_ j: UInt16, _ mat: Int) -> Int { w.meshes.append(["primitives": [["material": mat, "attributes": ["POSITION": w.vectors([V3(), V3(1, 0, 0), V3(0, 1, 0)]), "JOINTS_0": w.joints(Array(repeating: SIMD4(j, 0, 0, 0), count: 3)), "WEIGHTS_0": w.floats([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4")]]]]); return w.meshes.count - 1 }
        for (n, j, k) in [("armor_helmet", UInt16(1), 0), ("armor_helmet_soft", 0, 3), ("armor_top", 1, 0), ("dummy_head", 0, 3)] { _ = w.node(n, parent: root, ["mesh": mesh(j, k), "skin": 0]) }
        _ = w.node("spare", parent: root, ["mesh": mesh(0, 0), "extras": ["hidden": true]])
        let s = ModelScene(try GLTFLoader.load(w.data())); XCTAssertEqual(s.parts.filter(\.inHelmet).map(\.name).sorted(), ["armor_helmet", "armor_helmet_soft", "armor_top"]); XCTAssertNotNil(s.helmetNode)
        XCTAssertEqual(s.items.count, 4, "the switched-off node stays off")
        XCTAssertEqual([DamageState.intact, .worn, .dented].map { s.material(0, $0) }, [0, 1, 2]); XCTAssertEqual([DamageState.intact, .worn, .dented].map { s.material(3, $0) }, [3, 4, 4])
    }

    func testAssemblyEndsExactlyAssembled() throws {
        let s = Sample.scene(), rest = s.items.map(\.model), a = try XCTUnwrap(s.assembly)
        XCTAssertEqual(a.steps.count, 18); XCTAssertEqual(a.steps[1].title, "Boot, left")
        s.assemblyTime = 0; s.update(); XCTAssertLessThan(s.items.count, 4, "only the unplanned dummy head stands there")
        s.assemblyTime = a.duration / 2; s.update(); let mid = s.items.count; XCTAssertGreaterThan(mid, 5); XCTAssertGreaterThan(a.arrived(at: a.duration / 2), 0)
        s.assemblyTime = a.duration; s.update(); XCTAssertEqual(s.items.map(\.model), rest); XCTAssertEqual(a.arrived(at: a.duration), s.items.count - 1)
        // halves meet: at the end of the closing move both sit on the seam
        let shin = a.steps.first { $0.split != nil }!; s.assemblyTime = shin.start + shin.duration * 0.5; s.update(); XCTAssertEqual(s.items.filter { $0.part == shin.parts[0] }.count, 2)
    }

    func testExplodeSeparatesAndReturns() {
        let s = Sample.scene(), rest = s.items.map(\.model); s.setExplodeOffsets(s.makeExplodeOffsets()); s.explode = 1; s.update()
        let c = s.items.map { $0.bounds }, hits = c.indices.reduce(0) { n, i in n + c.indices.filter { j in j > i && (c[i].center - c[j].center).length < 0.05 }.count }; XCTAssertEqual(hits, 0)
        let l = s.explodeOffsets![s.parts.first { $0.name == "boot_shell_left" }!.id], r = s.explodeOffsets![s.parts.first { $0.name == "boot_shell_right" }!.id]; XCTAssertGreaterThan(l.x, 0); XCTAssertLessThan(r.x, 0)
        s.explode = 0; s.update(); XCTAssertEqual(s.items.map(\.model), rest)
    }

    func testHelmetLeavesAsOne() {
        let s = Sample.scene(), ids = s.parts.filter { $0.inHelmet && $0.wreckOf == nil }.map(\.id); XCTAssertEqual(ids.count, 3)
        let before = ids.map { i in s.items.first { $0.part == i }!.bounds.center }
        for k in [Float(0.2), 0.5, 1] {
            s.helmetOff = k; s.update(); let now = ids.map { i in s.items.first { $0.part == i }!.bounds.center }
            XCTAssertEqual((now[0] - now[1]).length, (before[0] - before[1]).length, accuracy: 0.02)
        }
        let b = ids.reduce(into: Bounds()) { b, i in b.add(s.items.first { $0.part == i }!.bounds) }; XCTAssertEqual(b.lo.y, 0, accuracy: 0.03, "it stands on the floor"); XCTAssertGreaterThan(b.lo.x, 0.4)
    }
}

final class PlayerTests: XCTestCase {
    private func player() -> Player { Player(Sample.figure) }
    private func id(_ p: Player, _ n: String) -> Int { p.clips.first { $0.name == n }!.id }

    func testPropsComeAndGo() {
        var e = player().clips.first { $0.name == "fire_rifle" }!; e.events = []; XCTAssertEqual(e.presence(at: 0), 1)
        e.events = [ClipEvent(time: 0, name: "attach")]; XCTAssertEqual(e.presence(at: 0), 1)
        e.events = [ClipEvent(time: 1, name: "attach"), ClipEvent(time: 2, name: "detach")]
        for (t, v) in [(Float(0.9), Float(0)), (1.075, 0.5), (1.5, 1), (1.925, 0.5), (2, 0), (2.5, 0)] { XCTAssertEqual(e.presence(at: t), v, accuracy: 0.01, "\(t)") }
        // from bare hands into a clip with the rifle: it fades in with the pose
        let s = Sample.scene(), p = s.player; func rifle() -> Float { s.update(); return 1 - (s.items.first { s.parts[$0.part].prop == "rifle" }?.dissolve ?? 1) }
        p.crossfade = 0.2; p.play(id(p, "breathing")); XCTAssertEqual(rifle(), 0); p.play(id(p, "fire_rifle")); p.advance(0.1); XCTAssertEqual(rifle(), 0.5, accuracy: 0.05)
        p.advance(0.15); XCTAssertEqual(rifle(), 1); p.play(id(p, "breathing")); p.advance(0.1); XCTAssertEqual(rifle(), 0.5, accuracy: 0.05); p.advance(0.15); XCTAssertEqual(rifle(), 0)
    }
    func testLoopEventsAndNext() {
        let p = player(); p.crossfade = 0.2; p.play(id(p, "fire_rifle")); XCTAssertEqual(p.entry?.prop, "rifle")
        var fired: [String] = []; for _ in 0..<40 { p.advance(1 / 30); fired += p.takeEvents().map(\.name) }
        XCTAssertEqual(fired, ["fire"]); XCTAssertEqual(p.entry?.name, "aim_rifle", "chains on"); XCTAssertTrue(p.playing)
        for _ in 0..<200 { p.advance(1 / 30) }; XCTAssertEqual(p.entry?.name, "aim_rifle"); XCTAssertLessThan(p.current!.time, 2)
    }

    func testCrossfadeIsSmoothAndLoopCloses() {
        let p = player(), b = id(p, "breathing"), n = Sample.figure.nodeByName["chest"]!
        p.play(b, fade: 0); let a = p.pose().local[n].r; p.seek(3.99999); XCTAssertLessThan((p.pose().local[n].r.vector - a.vector).length(), 1e-3)
        p.seek(1); p.playing = true; p.crossfade = 0.3; p.play(id(p, "sledge_a")); var last = p.pose().local, jump: Float = 0
        for _ in 0..<20 { p.advance(1 / 60); let q = p.pose().local; jump = max(jump, zip(q, last).map { (2 * ($0.r * $1.r.inverse).imag).length }.max()!); last = q }
        XCTAssertLessThan(jump, 0.4)
    }

    func testInjuredSwitchAndIdle() {
        let p = player(); XCTAssertEqual(p.listed.count, 9); XCTAssertTrue(p.hasInjured && p.canIdle); p.play(id(p, "kneel")); p.advance(1)
        p.setInjured(true); XCTAssertEqual(p.entry?.name, "injured_kneel"); XCTAssertEqual(p.current!.time, 1, accuracy: 0.01); XCTAssertEqual(p.listedID, id(p, "kneel"))
        p.setIdling(true); var seen = Set<String>(); for _ in 0..<3600 { p.advance(1 / 30); seen.insert(p.entry!.name) }
        XCTAssertEqual(seen, ["injured_breathing", "injured_idle_look", "injured_idle_shift"]); XCTAssertTrue(p.idling)
        p.setInjured(false); XCTAssertFalse(p.entry!.isInjured)
    }
}
private extension SIMD4 where Scalar == Float { func length() -> Float { simd_length(self) } }

final class LibraryTests: XCTestCase {
    func testIndexFollowsTheDiskAndLeavesFilesAlone() throws {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString), models = root.appendingPathComponent("models"), store = LibraryStore(folder: root.appendingPathComponent("support")); defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: models.appendingPathComponent("sub"), withIntermediateDirectories: true)
        let a = models.appendingPathComponent("a.glb"), b = models.appendingPathComponent("sub/broken.glb"); try TestFigure.write(to: a, detail: 3, textureSize: 8); try Data("junk".utf8).write(to: b); try Data().write(to: models.appendingPathComponent("notes.txt"))
        let before = try Data(contentsOf: a); var l = LibraryData(); l.folders = [models.path]; l = LibraryStore.refresh(l)
        XCTAssertEqual(l.entries.count, 2); XCTAssertEqual(l.entries[0].facts?.clips, 18); XCTAssertNotNil(l.entries[1].problem)
        l.entries[0].tags = ["armor"]; try store.save(l); XCTAssertEqual(store.load()?.entries[0].tags, ["armor"])
        l.entries[1].opened = Date(); try fm.removeItem(at: b); l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.map(\.missing), [false, true]); XCTAssertEqual(try Data(contentsOf: a), before)
        l.removed.insert(l.entries.removeFirst().path); l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.count, 1, "taken out stays out")
        try Data("{".utf8).write(to: store.folder.appendingPathComponent("library.json")); XCTAssertNil(store.load()); XCTAssertTrue(try fm.contentsOfDirectory(atPath: store.folder.path).contains { $0.contains("unreadable") })
    }

    func testScratchStaysOutAndUnseenFilesLeave() throws {
        for (p, v) in ["/w/suit.glb": false, "/w/dshot_ab12/m.glb": true, "/w/shoot_p72pk2ym/m.glb": true, "/w/tmp/a.glb": true, "/w/tmp-1/suit.glb": true, "/w/sub/temperature.glb": false, "/w/m.glb": false, "/w/out/suit/rifle.glb": false, "/w/.cache/a.glb": true, "/w/shots/hero.glb": false, "/w/tmp_suit.glb": true, "/w/template/chair.glb": false] { XCTAssertEqual(LibraryStore.isScratch(p, below: "/w"), v, p) }
        XCTAssertFalse(LibraryStore.isScratch("/x/scratch/out/suit.glb", below: "/x/scratch/out"), "only names below the watched folder count")
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString), d = root.appendingPathComponent("models"); defer { try? fm.removeItem(at: root) }
        for p in ["suit.glb", "seen.glb", "kept.glb", "dshot_1/m.glb"] { let u = d.appendingPathComponent(p); try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try TestFigure.write(to: u, detail: 3, textureSize: 8) }
        var l = LibraryData(); l.folders = [d.path]; l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.map(\.name).sorted(), ["kept", "seen", "suit"])
        l.showsScratch = true; l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.count, 4); l.showsScratch = false; l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.count, 3)
        l.entries[l.entries.firstIndex { $0.name == "seen" }!].opened = Date(); l.entries[l.entries.firstIndex { $0.name == "kept" }!].tags = ["x"]
        for p in ["suit.glb", "seen.glb", "kept.glb"] { try fm.removeItem(at: d.appendingPathComponent(p)) }
        l = LibraryStore.refresh(l); XCTAssertEqual(l.entries.map(\.name).sorted(), ["kept", "seen"], "never opened, not missed"); XCTAssertTrue(l.entries.allSatisfy(\.missing))
        // an unplugged drive takes the whole folder with it: nothing is forgotten
        var x = LibraryEntry(path: "/Volumes/gone/a.glb", folder: "/Volumes/gone"); x.bytes = 1; l.entries = [x]; l.folders = ["/Volumes/gone"]; XCTAssertEqual(LibraryStore.refresh(l).entries.count, 1)
    }

    func testSameNamesAreToldApart() {
        func e(_ p: String) -> LibraryEntry { LibraryEntry(path: p, folder: nil) }
        let a = [e("/m/out/suit/rifle.glb"), e("/m/old/suit/rifle.glb"), e("/m/x/rifle.glb"), e("/m/chair.glb"), e("/m/s/a.glb"), e("/m/s/a.usdz")], p = LibraryStore.places(a)
        XCTAssertEqual(a.map { p[$0.id] }, ["out/suit", "old/suit", "x", nil, "a.glb", "a.usdz"])
    }

    func testFilterAndSort() {
        func e(_ n: String, _ t: Int, _ tags: [String] = []) -> LibraryEntry { var x = LibraryEntry(path: "/m/\(n).glb", folder: "/m"); x.facts = ModelFacts(); x.facts!.triangles = t; x.tags = tags; return x }
        let all = [e("Suit high", 9, ["armor"]), e("Suit light", 2, ["armor"]), e("chair", 5)]
        XCTAssertEqual(LibraryStore.filter(all, search: "suit li", tag: nil, folder: nil, sort: .name, ascending: true).map(\.name), ["Suit light"])
        XCTAssertEqual(LibraryStore.filter(all, search: "", tag: "armor", folder: nil, sort: .triangles, ascending: false).map(\.name), ["Suit high", "Suit light"])
        XCTAssertEqual(LibraryStore.filter(all, search: "glb", tag: nil, folder: "/m", sort: .name, ascending: true).map(\.name), ["chair", "Suit high", "Suit light"])
    }
}
