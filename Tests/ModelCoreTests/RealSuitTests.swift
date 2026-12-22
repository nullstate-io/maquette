import ModelCore
import XCTest

/// Runs against a real Setpiece file when VIEWER_SUIT names one; skipped otherwise.
final class RealSuitTests: XCTestCase {
    /// The file's own table of damage states decides what the control offers and what each state does.
    func testStatesTable() throws {
        guard let f = ProcessInfo.processInfo.environment["VIEWER_SUIT"] else { throw XCTSkip("VIEWER_SUIT names no file") }
        let s = ModelScene(try ModelLoader.load(URL(fileURLWithPath: f))), table = s.asset.setpiece!.states, merged = s.parts.contains { $0.name == "armor_torso" }; let names = s.asset.materials.map(\.name)
        XCTAssertEqual(s.looks, table); XCTAssertEqual(s.damage.states, merged ? [.intact, .worn, .dented] : DamageState.allCases); XCTAssertTrue(s.damage.available)
        for n in ["helmet", "torso", "backpack", "arm", "arm_right", "leg", "leg_right"] { let i = names.firstIndex(of: n)!; XCTAssertEqual(names[s.material(i, .worn)], n + "_worn"); XCTAssertEqual(names[s.material(i, .dented)], n + "_damaged") }
        for n in ["frame", "soft", "head"] { let i = names.firstIndex(of: n)!; XCTAssertEqual(s.material(i, .worn), i); XCTAssertEqual(s.material(i, .dented), i) }
        func sum() -> Float { s.update(); return s.items.filter { i in s.damage.parts.contains(i.part) }.reduce(0) { $0 + $1.weights.reduce(0, +) } }
        s.damage.set(s.damage.parts, .worn); XCTAssertEqual(sum(), 0); s.damage.set(s.damage.parts, .dented); XCTAssertGreaterThan(sum(), 5); print("suit: \(s.damage.parts.count) parts take damage, dents \(sum())")
        s.damage.set(s.damage.parts, .gone); XCTAssertEqual(s.damage[s.damage.parts[0]], merged ? .dented : .gone); XCTAssertEqual(s.damage.amount, 1, accuracy: 1e-5)
        if !merged {
            func lamps() -> Int { s.update(); return s.items.filter { s.parts[$0.part].name.contains("lamp") }.count }
            XCTAssertEqual(s.carriers.count, 2); XCTAssertEqual(lamps(), 0, "the lamp goes with its plate"); s.damage.reset(); XCTAssertEqual(lamps(), 2)
        }
    }
    func testClipsChainAndIdle() throws {
        guard let f = ProcessInfo.processInfo.environment["VIEWER_SUIT"] else { throw XCTSkip("VIEWER_SUIT names no file") }
        let s = ModelScene(try ModelLoader.load(URL(fileURLWithPath: f))), p = s.player; print("suit: \(p.clips.count) clips, \(s.parts.count) parts")
        XCTAssertTrue(p.hasInjured); XCTAssertTrue(p.canIdle)
        for c in p.clips {
            p.play(c.id, fade: 0); p.playing = true
            for t in [0, c.duration / 2, c.duration] { p.seek(t); s.update(); XCTAssertTrue(s.world.allSatisfy { $0.columns.3.x.isFinite && $0.columns.0.x.isFinite && abs($0.columns.3.y) < 20 }, c.name) }
        }
        XCTAssertTrue(p.clips.filter { !$0.isInjured }.allSatisfy { $0.injuredID != nil }, "every clip has an injured twin")
        for injured in [false, true] {
            p.setInjured(injured); var followed = 0
            for c in p.listed where !c.loops && c.next != nil {      // as the app does it: the switch picks the twin
                p.play(c.id, fade: 0); p.playing = true; let first = p.entry!; var left = Int((first.duration + 1) * 60)
                while p.entry?.id == first.id, left > 0 { p.advance(1 / 60); left -= 1 }
                XCTAssertEqual(first.isInjured, injured); XCTAssertEqual(p.entry?.name, first.next, "after \(first.name)"); followed += 1
            }
            print("suit: \(followed) clips lead on, injured \(injured)"); p.setIdling(true); p.playing = true; var seen: [String] = []
            for _ in 0..<(60 * 600) { p.advance(1 / 60); if let n = p.entry?.name, seen.last != n { seen.append(n) } }
            print("idles in ten minutes: \(seen.count) changes, \(Set(seen).sorted())"); XCTAssertGreaterThan(Set(seen).count, 5); XCTAssertTrue(seen.dropFirst().allSatisfy { $0.hasPrefix("injured_") == injured })
        }
    }
}
