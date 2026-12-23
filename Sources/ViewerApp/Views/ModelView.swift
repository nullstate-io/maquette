import AppKit
import ModelCore
import ModelRender
import QuartzCore
import SwiftUI

/// The picture itself: a Metal layer that draws only while something changes, and the mouse and keys on it.
final class ModelNSView: NSView {
    let session: ViewerSession
    private let layerM = CAMetalLayer()
    private var link: CADisplayLink?, targets: Targets?, drawn: Targets?, last: CFTimeInterval = 0, owed: Float = 0
    private(set) var ease = Ease()
    private let log = ShownLog()
    var scale: CGFloat = 2                          // without a window
    /// Milliseconds the last frame spent on: moving the scene, waiting for a slot, waiting for a drawable, encoding.
    private(set) var spent = (step: 0.0, slot: 0.0, drawable: 0.0, encode: 0.0)
    static let average = 64, hold = 16              // still frames to average; how many before the picture swaps over

    init(_ s: ViewerSession) {
        session = s; super.init(frame: .zero)
        wantsLayer = true; layer = layerM; layerM.device = s.renderer?.device; layerM.pixelFormat = .bgra8Unorm; layerM.framebufferOnly = true; layerM.maximumDrawableCount = 3; layerM.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        s.wakeUp = { [weak self] in self?.link?.isPaused = false }
        setAccessibilityElement(true); setAccessibilityRole(.image); setAccessibilityLabel("Model")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow(); link?.invalidate(); link = nil
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(tick)); l.add(to: .main, forMode: .common); link = l; resize()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); resize() }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); resize() }
    private func resize() {
        let k = window?.backingScaleFactor ?? scale, w = Int(bounds.width * k), h = Int(bounds.height * k); guard w > 16, h > 16 else { return }
        layerM.contentsScale = k; layerM.drawableSize = CGSize(width: w, height: h); targets = nil; ease.targets = nil; session.aspect = Float(w) / Float(h); session.wake()
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = Float(min(0.1, max(1 / 240, l.timestamp - last))); last = l.timestamp
        guard session.phase == .ready else { l.isPaused = true; return }
        if !draw(dt) { l.isPaused = true }
    }

    /// One frame. False once the picture is finished and can rest.
    func draw(_ dt: Float) -> Bool {
        guard let s = session.scene, let m = session.model, let r = session.renderer, session.recording == nil else { return true }
        // the GPU is behind: skip this beat and make up the time on the next, so that the window never stands still waiting
        if r.waiting >= 2 { owed = min(0.1, owed + dt); return true }
        let t0 = CACurrentMediaTime(), moving = session.step(dt + owed); owed = 0; spent = ((CACurrentMediaTime() - t0) * 1000, 0, 0, 0)
        let W = Int(layerM.drawableSize.width), H = Int(layerM.drawableSize.height)
        if moving { ease.note(r.gpuTime) } else { ease.rest() }
        if targets == nil { targets = r.targets(W, H) }
        guard let T = moving && ease.size < 1 ? ease.targets(r, W, H) ?? targets : targets, let cb = r.queue.makeCommandBuffer() else { return true }
        drawn = T
        var f = session.frame; f.outline = true
        if moving { session.still = 0; f.sample = -1 } else { f.sample = session.still; session.still += 1 }
        let show = moving || session.still >= Self.hold
        guard show else { r.encode(cb, s, m, f, T, output: nil); cb.commit(); return true }
        let t1 = CACurrentMediaTime(); guard let d = layerM.nextDrawable() else { return true }
        let t2 = CACurrentMediaTime(); r.encode(cb, s, m, f, T, output: d.texture); log?.add(d, moving: moving, size: moving ? ease.size : 1); cb.present(d); cb.commit()
        spent.slot = r.slotWait * 1000; spent.drawable = (t2 - t1) * 1000; spent.encode = (CACurrentMediaTime() - t2) * 1000 - spent.slot
        return session.still < Self.average
    }

    // MARK: mouse

    private var tracking: NSTrackingArea?, downAt = NSPoint(), moved = false, lastHover: CFTimeInterval = 0
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self); addTrackingArea(t); tracking = t
    }
    private func at(_ e: NSEvent) -> NSPoint { convert(e.locationInWindow, from: nil) }
    func pick(_ p: NSPoint, _ done: @escaping (Int?) -> Void) { guard let T = drawn ?? targets, let r = session.renderer else { return done(nil) }; r.pick(T, x: Int(p.x / bounds.width * CGFloat(T.width)), y: Int(p.y / bounds.height * CGFloat(T.height)), done) }

    /// The rig handle under the pointer, when they are on show.
    private func handle(_ p: NSPoint) -> RigPoser.Handle? {
        guard session.tab == .rig, let s = session.scene, let poser = s.poser else { return nil }
        let near = poser.handles.compactMap { h -> (RigPoser.Handle, CGFloat)? in
            guard let w = poser.positions[h], let q = session.frame.camera.project(w, aspect: session.aspect, radius: s.homeBounds.radius) else { return nil }
            let d = hypot(CGFloat(q.x) * bounds.width - p.x, CGFloat(q.y) * bounds.height - p.y); return d < 16 ? (h, d) : nil }
        return near.min { $0.1 < $1.1 }?.0
    }

    override func mouseMoved(with e: NSEvent) {
        let t = CACurrentMediaTime(); guard t - lastHover > 0.05, session.scene?.player.playing != true else { return }; lastHover = t
        if handle(at(e)) != nil { NSCursor.openHand.set(); session.hover(nil); return }; NSCursor.arrow.set()
        pick(at(e)) { [weak self] in self?.session.hover($0) }
    }
    override func mouseExited(with e: NSEvent) { session.hover(nil) }
    override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self); downAt = at(e); moved = false; session.dragging = handle(downAt); if session.dragging != nil { NSCursor.closedHand.set() } }
    override func mouseDragged(with e: NSEvent) {
        if !moved, hypot(at(e).x - downAt.x, at(e).y - downAt.y) < 3 { return }; moved = true
        if let h = session.dragging, let p = session.scene?.poser, let w = p.positions[h] {
            p.drag(h, to: w + session.frame.camera.drag(V2(Float(e.deltaX), Float(e.deltaY)) / Float(bounds.height), at: w)); session.changed()
        } else if e.modifierFlags.contains(.shift) { session.pan(Float(e.deltaX), Float(e.deltaY), height: Float(bounds.height)) }
        else { session.turn(Float(e.deltaX), Float(e.deltaY)) }
    }
    override func mouseUp(with e: NSEvent) {
        defer { session.dragging = nil; NSCursor.arrow.set() }
        guard !moved, session.dragging == nil else { return }
        let add = e.modifierFlags.contains(.shift) || e.modifierFlags.contains(.command), twice = e.clickCount == 2
        pick(at(e)) { [weak self] id in guard let s = self?.session else { return }
            if twice { if let id { s.focus([s.scene?.parts[id].wreckOf ?? id]) } else { s.focus() }; return }
            if s.tab == .damage, let id, let scene = s.scene, scene.parts[scene.parts[id].wreckOf ?? id].takesDamage { s.hit(id) }
            s.select(id, adding: add)
        }
    }
    override func rightMouseDown(with e: NSEvent) { downAt = at(e); moved = false }
    override func rightMouseDragged(with e: NSEvent) { moved = true; session.pan(Float(e.deltaX), Float(e.deltaY), height: Float(bounds.height)) }
    override func rightMouseUp(with e: NSEvent) {
        guard !moved else { return }; let p = at(e)
        pick(p) { [weak self] id in guard let self, let id, let s = self.session.scene else { return }
            let o = s.parts[id].wreckOf ?? id; if !s.selected.contains(o) { self.session.select(o) }; self.menu(o).popUp(positioning: nil, at: p, in: self) }
    }
    override func otherMouseDragged(with e: NSEvent) { session.pan(Float(e.deltaX), Float(e.deltaY), height: Float(bounds.height)) }
    override func scrollWheel(with e: NSEvent) { session.zoom(exp(Float(-e.scrollingDeltaY) * (e.hasPreciseScrollingDeltas ? 0.004 : 0.06))) }
    override func magnify(with e: NSEvent) { session.zoom(1 / max(0.2, 1 + Float(e.magnification))) }

    private func menu(_ id: Int) -> NSMenu {
        let m = NSMenu(), s = session, ids = s.selected
        m.addItem(NSMenuItem.header(ids.count == 1 ? s.scene!.parts[id].title : "\(ids.count) parts"))
        m.add("Focus") { s.focus(ids) }; m.add("Isolate") { s.isolate(ids) }; m.add("Hide") { s.toggleHidden(ids) }; m.add("Show All") { s.showAll() }
        if s.scene!.parts[id].takesDamage { m.addItem(.separator()); for d in s.scene!.damage.states { m.add(d.title, on: s.scene!.damage[id] == d) { s.setDamage(Array(ids), d) } } }
        return m
    }

    override func keyDown(with e: NSEvent) {
        guard !e.modifierFlags.contains(.command), let k = e.charactersIgnoringModifiers?.lowercased() else { return super.keyDown(with: e) }
        switch (k, e.keyCode) {
        case (" ", _): session.togglePlay()
        case (_, 123): session.nudge(-1)
        case (_, 124): session.nudge(1)
        case (_, 53): session.scene?.isolated.isEmpty == false ? session.showAll() : session.select(nil)
        case ("f", _): session.focus(session.selected)
        case ("h", _): session.toggleHidden(session.selected)
        case ("i", _): if !session.selected.isEmpty { session.isolate(session.selected) }
        case ("a", _): session.showAll()
        case (let c, _) where Int(c).map { (1...Camera.views.count).contains($0) } == true: session.look(from: Camera.views[Int(c)! - 1])
        default: super.keyDown(with: e)
        }
    }
}

/// Keeps motion smooth when the GPU is slow or busy with other work: moving pictures are drawn smaller and stretched, a picture at rest never is.
/// A lightly loaded GPU slows its own clock until a frame nearly fills the beat, so a long frame alone proves little: the budget sits just under a 60 Hz beat,
/// and full size is tried again after a while, later each time it didn't hold.
struct Ease {
    static let sizes: [Double] = [1, 0.75, 0.55], budget = 0.015            // seconds of GPU time a moving frame may take
    private(set) var level = 0, load = 0.0
    private var beats = 0, patience = 90
    var targets: Targets?
    var size: Double { Self.sizes[level] }

    mutating func note(_ gpu: Double) {
        guard gpu > 0, gpu < 1 else { return }
        load = load == 0 ? gpu : load * 0.8 + gpu * 0.2; beats += 1
        guard beats > 12 else { return }                                    // let a change show before the next one
        if load > Self.budget, level < Self.sizes.count - 1 { if beats < 90 { patience = min(patience * 2, 1440) }; level += 1; load = 0; beats = 0; targets = nil }
        else if level > 0, beats > patience, load < Self.budget * 0.8 { level -= 1; load = 0; beats = 0; targets = nil }
        else if level == 0, beats > 600 { patience = 90 }
    }
    mutating func rest() { beats = 0 }
    mutating func targets(_ r: Renderer, _ w: Int, _ h: Int) -> Targets? { if targets == nil { targets = r.targets(Int(Double(w) * size), Int(Double(h) * size)) }; return targets }
}

/// VIEWER_SHOWN_LOG=file: when each picture really reached the display, one line each (seconds, moving, size). For timing the real window.
final class ShownLog: @unchecked Sendable {
    private let file: FileHandle
    init?() {
        guard let p = ProcessInfo.processInfo.environment["VIEWER_SHOWN_LOG"], FileManager.default.createFile(atPath: p, contents: nil), let f = FileHandle(forWritingAtPath: p) else { return nil }; file = f
    }
    func add(_ d: CAMetalDrawable, moving: Bool, size: Double) { d.addPresentedHandler { [file] d in try? file.write(contentsOf: Data("\(d.presentedTime) \(moving ? 1 : 0) \(size)\n".utf8)) } }
}

struct ModelView: NSViewRepresentable {
    let session: ViewerSession
    func makeNSView(context: Context) -> ModelNSView { ModelNSView(session) }
    func updateNSView(_ v: ModelNSView, context: Context) {}
}
