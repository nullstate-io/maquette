import AppKit
import Fixtures
import ModelCore
import ModelRender
import UniformTypeIdentifiers
import XCTest
@testable import ViewerApp

/// The whole window with the whole app in it, never ordered onto the screen.
@MainActor final class Stage {
    final class Delegate: AppDelegate { var shows = 0; override func show() { shows += 1 } }
    let root: URL, models: URL, figure: URL, delegate = Delegate()
    var state: AppState { delegate.state }
    private var took: NSView?
    var window: NSWindow { delegate.window }

    init(launch: Bool = true) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("stage-" + UUID().uuidString).resolvingSymlinksInPath(); models = root.appendingPathComponent("models"); figure = models.appendingPathComponent("figure.glb")
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true); try TestFigure.write(to: figure, detail: 5, textureSize: 16)
        setenv("VIEWER_SUPPORT_DIR", root.appendingPathComponent("support").path, 1); NSApplication.shared.setActivationPolicy(.prohibited)
        var l = LibraryData(); l.folders = [models.path]; try LibraryStore().save(l)
        if launch { start() }
    }
    func start() { delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification)) }
    func end() { XCTAssertFalse(window.isVisible, "nothing may appear on the screen"); state.showLibrary(); try? FileManager.default.removeItem(at: root) }

    func until(_ what: String, _ seconds: Double = 20, _ done: () -> Bool) async throws { let end = Date().addingTimeInterval(seconds); while !done() { if Date() > end { XCTFail("took too long: " + what); throw TooLong() }; try await Task.sleep(for: .milliseconds(20)) } }
    func view() async throws -> ModelNSView {
        try await until("opening") { self.state.session.phase == .ready }
        func find(_ v: NSView) -> ModelNSView? { v as? ModelNSView ?? v.subviews.lazy.compactMap(find).first }
        var hit: ModelNSView?; try await until("the picture") { self.window.contentView!.layoutSubtreeIfNeeded(); hit = find(self.window.contentView!); return hit != nil && hit!.bounds.width > 100 }
        rest(hit!); return hit!
    }
    func rest(_ v: ModelNSView) { var n = 0; while v.draw(1 / 60), n < 900 { n += 1; if n % 8 == 0 { RunLoop.main.run(until: Date().addingTimeInterval(0.002)) } } }

    /// A window that is not on the screen drops mouse events, so this does the window's part: find the view under the pointer and hand it over.
    func mouse(_ t: NSEvent.EventType, _ v: NSView, _ p: NSPoint, by d: NSPoint = .zero, clicks: Int = 1, _ mods: NSEvent.ModifierFlags = []) {
        let e = NSEvent.mouseEvent(with: t, location: v.convert(p, to: nil), modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
        if t == .leftMouseDown { let f = window.contentView!.superview!; took = f.hitTest(f.convert(e.locationInWindow, from: nil)); XCTAssertTrue(took === v, "the picture gets the mouse") }
        switch t {
        case .leftMouseDown: took?.mouseDown(with: e)
        case .leftMouseDragged: took?.mouseDragged(with: Drag(e, d)) // only the window server fills in the distance
        case .leftMouseUp: took?.mouseUp(with: e)
        default: v.mouseMoved(with: e)
        }
    }
    func drag(_ v: NSView, from a: NSPoint, by d: NSPoint, _ mods: NSEvent.ModifierFlags = []) { mouse(.leftMouseDown, v, a, mods); for i in 1...5 { mouse(.leftMouseDragged, v, NSPoint(x: a.x + d.x * CGFloat(i) / 5, y: a.y + d.y * CGFloat(i) / 5), by: NSPoint(x: d.x / 5, y: d.y / 5), mods) }; mouse(.leftMouseUp, v, NSPoint(x: a.x + d.x, y: a.y + d.y), mods) }
    private func mouse(_ t: NSEvent.EventType, _ v: NSView, _ p: NSPoint, _ m: NSEvent.ModifierFlags) { mouse(t, v, p, by: .zero, clicks: 1, m) }
    private func mouse(_ t: NSEvent.EventType, _ v: NSView, _ p: NSPoint, by d: NSPoint, _ m: NSEvent.ModifierFlags) { mouse(t, v, p, by: d, clicks: 1, m) }
    func key(_ s: String, _ code: UInt16 = 0, _ mods: NSEvent.ModifierFlags = []) -> NSEvent { NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)! }
}

@MainActor final class InputTests: XCTestCase {
    func testMouseAndTrackpad() async throws {
        let g = try Stage(); g.state.open(g.figure); let v = try await g.view(), s = g.state.session, mid = NSPoint(x: v.bounds.midX, y: v.bounds.midY); defer { g.end() }
        let a = s.goal.azimuth; g.drag(v, from: mid, by: NSPoint(x: 100, y: 0)); XCTAssertEqual(s.goal.azimuth, a - 35, accuracy: 1, "drag turns"); XCTAssertTrue(s.selected.isEmpty, "a drag is not a click")
        let t = s.goal.target; g.drag(v, from: mid, by: NSPoint(x: 60, y: 0), .shift); XCTAssertGreaterThan((s.goal.target - t).length, 0.01, "Shift-drag moves"); XCTAssertEqual(s.goal.azimuth, a - 35, accuracy: 1)
        let d = s.goal.distance, c = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 50, wheel2: 0, wheel3: 0)!; v.scrollWheel(with: NSEvent(cgEvent: c)!); XCTAssertLessThan(s.goal.distance, d, "scroll comes closer")
        let e = s.goal.distance; v.magnify(with: Pinch(0.5)); XCTAssertEqual(s.goal.distance, e / 1.5, accuracy: e * 0.01, "pinch")
        s.focus(); g.rest(v)
        g.mouse(.leftMouseDown, v, mid); g.mouse(.leftMouseUp, v, mid); try await g.until("click picks a part") { !s.selected.isEmpty }
        let corner = NSPoint(x: 5, y: 5); g.mouse(.leftMouseDown, v, corner); g.mouse(.leftMouseUp, v, corner); try await g.until("click beside it lets go") { s.selected.isEmpty }
        g.mouse(.mouseMoved, v, mid); try await g.until("hover names a part") { s.scene?.hovered != nil }
    }

    /// A drag or a change of look on a resting picture must be drawn on the very next frame, not once the hand stops.
    func testDragShowsAtOnce() async throws {
        let g = try Stage(); g.state.open(g.figure); let v = try await g.view(), s = g.state.session, mid = NSPoint(x: v.bounds.midX, y: v.bounds.midY); defer { g.end() }
        g.rest(v); XCTAssertFalse(s.step(1 / 60), "at rest")
        for _ in 0..<5 { g.drag(v, from: mid, by: NSPoint(x: 20, y: 0)); XCTAssertTrue(s.step(1 / 60), "drag") }
        g.drag(v, from: mid, by: NSPoint(x: 20, y: 0), .shift); XCTAssertTrue(s.step(1 / 60), "Shift-drag")
        s.frame.look = Look.named("night"); XCTAssertTrue(s.step(1 / 60), "look")
        XCTAssertFalse(s.step(1 / 60), "and rests again")
    }

    func testDamageClickAndRigHandle() async throws {
        let g = try Stage(); g.state.open(g.figure); let v = try await g.view(), s = g.state.session, scene = s.scene!; defer { g.end() }
        s.tab = .rig; g.rest(v); let i = scene.poser!.rig.chains.firstIndex { $0.name == "arm_left" }!, h = RigPoser.Handle.chain(i), w = scene.poser!.positions[h]!
        let q = s.frame.camera.project(w, aspect: s.aspect, radius: scene.homeBounds.radius)!, at = NSPoint(x: CGFloat(q.x) * v.bounds.width, y: CGFloat(q.y) * v.bounds.height), a = s.goal.azimuth
        g.drag(v, from: at, by: NSPoint(x: 40, y: -40)); XCTAssertEqual(s.goal.azimuth, a, "the handle moves, not the camera"); XCTAssertGreaterThan((scene.poser!.positions[h]! - w).length, 0.02); XCTAssertTrue(scene.poser!.isPosed); XCTAssertNil(s.dragging)
        s.resetPose(); s.tab = .damage; g.rest(v); let chest = scene.parts.first { $0.name == "torso_chest_plate" }!, c = s.frame.camera.project(chest.center, aspect: s.aspect, radius: scene.homeBounds.radius)!, p = NSPoint(x: CGFloat(c.x) * v.bounds.width, y: CGFloat(c.y) * v.bounds.height)
        g.mouse(.leftMouseDown, v, p); g.mouse(.leftMouseUp, v, p); try await g.until("click damages") { !scene.damage.isClean }
    }

    func testKeysAndMenu() async throws {
        let g = try Stage(); g.state.open(g.figure); let v = try await g.view(), s = g.state.session; defer { g.end() }
        XCTAssertTrue(g.window.makeFirstResponder(v)); func press(_ k: String, _ code: UInt16 = 0) { g.window.sendEvent(g.key(k, code)) }
        press(" "); XCTAssertEqual(s.scene?.player.playing, true); press(" "); XCTAssertEqual(s.scene?.player.playing, false)
        let t = s.scene!.player.current!.time; press("\u{F703}", 124); XCTAssertEqual(s.scene!.player.current!.time, t + 1 / 30, accuracy: 1e-3)
        press("1"); XCTAssertEqual(s.goal.azimuth.truncatingRemainder(dividingBy: 360), 0, accuracy: 0.01)
        s.select(s.scene!.parts.first { $0.name == "torso_chest_plate" }!.id); press("i"); XCTAssertEqual(s.scene?.isolated.count, 1); press("a"); XCTAssertEqual(s.scene?.isolated.count, 0)
        let c = s.scene!.parts.first { $0.name == "torso_chest_plate" }!.id; s.select(c); press("h"); XCTAssertEqual(s.scene?.hidden, [c]); press("a"); s.select(c); press("\u{1b}", 53); XCTAssertTrue(s.selected.isEmpty)
        XCTAssertTrue(NSApp.mainMenu!.performKeyEquivalent(with: g.key("4", 21, .command))); XCTAssertEqual(s.tab, .rig)
        XCTAssertTrue(NSApp.mainMenu!.performKeyEquivalent(with: g.key("l", 37, .command))); XCTAssertFalse(g.state.viewing)
    }

    /// Finder's route: files that arrive before the window is there, files after, and a folder.
    func testOpenWith() async throws {
        let g = try Stage(launch: false); g.delegate.application(NSApp, open: [g.figure]); XCTAssertNil(g.delegate.window); g.start(); defer { g.end() }
        XCTAssertTrue(g.state.viewing); try await g.until("cold start") { g.state.session.phase == .ready }; let n = g.delegate.shows
        let b = g.root.appendingPathComponent("other.glb"); try FileManager.default.copyItem(at: g.figure, to: b); g.delegate.application(NSApp, open: [b]); XCTAssertEqual(g.state.session.url?.lastPathComponent, "other.glb"); XCTAssertEqual(g.delegate.shows, n + 1)
        let f = g.root.appendingPathComponent("more"); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); g.delegate.application(NSApp, open: [f]); XCTAssertTrue(g.state.library.data.folders.contains(f.path))
        try await g.until("listed") { g.state.library.data.entries.contains { $0.path == b.path && $0.opened != nil } }
    }

    func testFolderWatching() async throws {
        let g = try Stage(), l = g.state.library; defer { g.end() }; try await g.until("first look") { l.data.entries.count == 1 && !l.busy }
        try await Task.sleep(for: .seconds(1)); let b = g.models.appendingPathComponent("sub/late.glb"); try FileManager.default.createDirectory(at: b.deletingLastPathComponent(), withIntermediateDirectories: true); try FileManager.default.copyItem(at: g.figure, to: b)
        try await g.until("a new file shows up by itself") { l.data.entries.contains { $0.name == "late" && $0.facts != nil } }
        try FileManager.default.removeItem(at: b); try await g.until("and leaves when deleted unseen") { !l.data.entries.contains { $0.name == "late" } }
    }

    func testDrop() async throws {
        let g = try Stage(), l = g.state.library; defer { g.end() }; try await g.until("first look") { !l.busy }
        let u = g.root.appendingPathComponent("dropped.glb"); try FileManager.default.copyItem(at: g.figure, to: u); g.window.contentView!.layoutSubtreeIfNeeded()
        // the drag as AppKit delivers it, to the view that signed up for files
        let board = NSPasteboard(name: .init("maquette-test-" + UUID().uuidString)); board.clearContents(); board.writeObjects([u as NSURL]); defer { board.releaseGlobally() }
        func find(_ v: NSView) -> NSView? { !v.registeredDraggedTypes.isEmpty ? v : v.subviews.lazy.compactMap(find).first }
        let target = try XCTUnwrap(find(g.window.contentView!.superview!), "a view takes files"), d = Drop(board, g.window, NSPoint(x: 700, y: 400))
        XCTAssertNotEqual(target.draggingEntered(d), []); XCTAssertNotEqual(target.draggingUpdated(d), []); XCTAssertTrue(target.prepareForDragOperation(d)); XCTAssertTrue(target.performDragOperation(d)); target.concludeDragOperation(d)
        try await g.until("the dropped file is listed") { l.data.entries.contains { $0.path == u.path } }
    }

    func testOpenPanels() {
        let p = Panels.adding(), o = Panels.opening(); XCTAssertTrue(p.canChooseDirectories && p.allowsMultipleSelection); XCTAssertFalse(o.canChooseDirectories)
        for e in ["glb", "gltf", "obj", "stl", "ply", "usdz"] { let t = UTType(filenameExtension: e)!; XCTAssertTrue(o.allowedContentTypes.contains { t.conforms(to: $0) }, e) }
    }
}

struct TooLong: Error {}

/// A drag with its distance, y down as AppKit has it.
private final class Drag: NSEvent {
    private let at: NSPoint, d: NSPoint, mods: NSEvent.ModifierFlags
    init(_ e: NSEvent, _ d: NSPoint) { at = e.locationInWindow; self.d = d; mods = e.modifierFlags; super.init() }
    required init?(coder: NSCoder) { fatalError() }
    override var locationInWindow: NSPoint { at }
    override var modifierFlags: NSEvent.ModifierFlags { mods }
    override var deltaX: CGFloat { d.x }
    override var deltaY: CGFloat { d.y }
}
/// AppKit has no way to make a pinch.
private final class Pinch: NSEvent { private let k: CGFloat; init(_ k: CGFloat) { self.k = k; super.init() }; required init?(coder: NSCoder) { fatalError() }; override var magnification: CGFloat { k } }

@MainActor private final class Drop: NSObject, NSDraggingInfo {
    let draggingPasteboard: NSPasteboard, draggingDestinationWindow: NSWindow?, draggingLocation: NSPoint
    init(_ b: NSPasteboard, _ w: NSWindow, _ p: NSPoint) { draggingPasteboard = b; draggingDestinationWindow = w; draggingLocation = p }
    var draggingSourceOperationMask: NSDragOperation { [.copy, .generic, .link] }
    var draggedImageLocation: NSPoint { draggingLocation }
    nonisolated var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 7 }
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to p: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
