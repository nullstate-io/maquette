import ModelCore
import ModelRender
import SwiftUI

/// Skeleton lines and the rig's handles, drawn over the picture.
struct RigOverlay: View {
    let session: ViewerSession
    var body: some View {
        let _ = session.revision, _ = session.clock
        // read here, not inside the drawing: SwiftUI only draws again when what the closure holds has changed
        let world = session.scene?.world ?? [], cam = session.frame.camera, spots = session.scene?.poser?.positions ?? [:], held0 = session.dragging
        Canvas { g, size in
            guard let s = session.scene, let p = s.poser, world.count == s.asset.nodes.count else { return }
            let R = s.homeBounds.radius, a = Float(size.width / max(size.height, 1))
            func at(_ w: V3) -> CGPoint? { cam.project(w, aspect: a, radius: R).map { CGPoint(x: CGFloat($0.x) * size.width, y: CGFloat($0.y) * size.height) } }
            if session.showsSkeleton {
                let nodes = Set(p.rig.joints.map(\.node))
                for j in p.rig.joints where !["helper", "socket", "attach"].contains(j.kind) {
                    guard let e = at(world[j.node].translation) else { continue }
                    var up = s.asset.nodes[j.node].parent; while up >= 0, !nodes.contains(up) { up = s.asset.nodes[up].parent }
                    if up >= 0, let b = at(world[up].translation) { var l = Path(); l.move(to: b); l.addLine(to: e); g.stroke(l, with: .color(.black.opacity(0.55)), lineWidth: 3.5); g.stroke(l, with: .color(.white.opacity(0.9)), lineWidth: 1.5) }
                    let d = CGRect(x: e.x - 2.5, y: e.y - 2.5, width: 5, height: 5); g.fill(Path(ellipseIn: d.insetBy(dx: -1, dy: -1)), with: .color(.black.opacity(0.6))); g.fill(Path(ellipseIn: d), with: .color(.white))
                }
            }
            if session.tab == .rig { for h in p.handles {
                guard let w = spots[h], let c = at(w) else { continue }
                let held = held0 == h, locked: Bool = { if case .chain(let i) = h { return p.locks[i] != nil }; return false }(), r: CGFloat = held ? 11 : 9, box = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                g.stroke(Path(ellipseIn: box), with: .color(.black.opacity(0.6)), lineWidth: 5); g.stroke(Path(ellipseIn: box), with: .color(.braunAccent), lineWidth: 2.5)
                if locked { g.fill(Path(CGRect(x: c.x - 3.5, y: c.y - 3.5, width: 7, height: 7)), with: .color(.braunAccent)) }
            } }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
