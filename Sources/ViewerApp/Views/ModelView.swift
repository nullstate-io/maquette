import AppKit
import ModelCore
import ModelRender
import QuartzCore
import SwiftUI

/// The picture itself: a Metal layer that draws only while something changes, and the mouse and keys on it.
final class ModelNSView: NSView {
    let session: ViewerSession
    private let layerM = CAMetalLayer()
    private var link: CADisplayLink?, targets: Targets?, last: CFTimeInterval = 0
    var scale: CGFloat = 2                          // without a window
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
        layerM.contentsScale = k; layerM.drawableSize = CGSize(width: w, height: h); targets = nil; session.aspect = Float(w) / Float(h); session.wake()
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = Float(min(0.1, max(1 / 240, l.timestamp - last))); last = l.timestamp
        guard session.phase == .ready else { l.isPaused = true; return }
        if !draw(dt) { l.isPaused = true }
    }

    /// One frame. False once the picture is finished and can rest.
    func draw(_ dt: Float) -> Bool {
        guard let s = session.scene, let m = session.model, let r = session.renderer, session.recording == nil else { return true }
        let moving = session.step(dt)
        if targets == nil { targets = r.targets(Int(layerM.drawableSize.width), Int(layerM.drawableSize.height)) }
        guard let T = targets, let cb = r.queue.makeCommandBuffer() else { return true }
        var f = session.frame; f.outline = true
        if moving { session.still = 0; f.sample = -1 } else { f.sample = session.still; session.still += 1 }
        let show = moving || session.still >= Self.hold
        guard show else { r.encode(cb, s, m, f, T, output: nil); cb.commit(); return true }
        guard let d = layerM.nextDrawable() else { return true }
        r.encode(cb, s, m, f, T, output: d.texture); cb.present(d); cb.commit()
        return session.still < Self.average
    }

    // MARK: mouse

    private var tracking: NSTrackingArea?, downAt = NSPoint(), moved = false, lastHover: CFTimeInterval = 0
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self); addTrackingArea(t); tracking = t
    }
    private func at(_ e: NSEvent) -> NSPoint { convert(e.locationInWindow, from: nil) }
    func pick(_ p: NSPoint, _ done: @escaping (Int?) -> Void) { let k = layerM.contentsScale; guard let T = targets, let r = session.renderer else { return done(nil) }; r.pick(T, x: Int(p.x * k), y: Int(p.y * k), done) }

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
        if s.scene!.parts[id].takesDamage { m.addItem(.separator()); for d in DamageState.allCases { m.add(d.title, on: s.scene!.damage[id] == d) { s.setDamage(Array(ids), d) } } }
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

struct ModelView: NSViewRepresentable {
    let session: ViewerSession
    func makeNSView(context: Context) -> ModelNSView { ModelNSView(session) }
    func updateNSView(_ v: ModelNSView, context: Context) {}
}
