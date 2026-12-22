import ModelCore
import ModelRender
import SwiftUI

struct RootView: View {
    @Bindable var app: AppState
    var body: some View {
        VStack(spacing: 0) {
            Masthead(app: app)
            Group { if app.viewing { ViewerScreen(app: app, session: app.session) } else { LibraryView(library: app.library) { app.open($0) } } }.frame(maxWidth: .infinity, maxHeight: .infinity)
            StatusStrip(app: app)
        }
        .background(Color.braunTray).foregroundStyle(Color.braunInk).tint(Color.braunAccent)
        .ignoresSafeArea(.container, edges: .top).preferredColorScheme(app.theme.scheme)
    }
}

struct Masthead: View {
    @Bindable var app: AppState
    var body: some View {
        HStack(spacing: 12) {
            BraunWordmark(AppInfo.name, view: app.viewing ? app.session.title : "Library").lineLimit(1)
            if app.viewing { Button { app.showLibrary() } label: { HStack(spacing: 5) { BraunIcon(.chevronLeft, size: 12); Text("Library") } }.buttonStyle(BraunCapButtonStyle()) }
            Spacer(minLength: 0)
            if app.viewing, app.session.phase == .ready {
                let s = app.session; toggle("Parts", Binding(get: { s.showsParts }, set: { s.showsParts = $0 })); toggle("Controls", Binding(get: { s.showsInspector }, set: { s.showsInspector = $0 }))
            }
            Button { app.theme = app.theme.next } label: { HStack(spacing: 5) { BraunIcon(app.theme == .dark ? .moon : .sun, size: 14); Text(app.theme.title) }.font(.system(size: 12, weight: .medium)).foregroundStyle(Color.braunInk).frame(height: 28) }.buttonStyle(.plain).help("Light, dark, or as the system says").accessibilityLabel("Appearance: \(app.theme.title)")
        }
        .padding(.leading, BraunMetrics.macTrafficLightClearance).padding(.trailing, 14).frame(height: BraunMetrics.mastheadHeightMac)
        .background(WindowDrag()).background(Color.braunChrome).overlay(alignment: .bottom) { Rectangle().fill(Color.braunSeam).frame(height: 1) }
    }
    private func toggle(_ t: String, _ b: Binding<Bool>) -> some View { Chip(t, on: b.wrappedValue) { b.wrappedValue.toggle() } }
}

/// The empty masthead moves the window and zooms on a double click, as a title bar does.
struct WindowDrag: NSViewRepresentable {
    final class V: NSView { override func mouseDown(with e: NSEvent) { if e.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: e) } } }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
}

struct StatusStrip: View {
    @Bindable var app: AppState
    var body: some View {
        HStack(spacing: 14) { Text(left).lineLimit(1).truncationMode(.middle); Spacer(); Text(right).lineLimit(1) }
            .font(BraunFont.mono(size: 12)).monospacedDigit().foregroundStyle(Color.braunMuted).padding(.horizontal, 14).frame(height: BraunMetrics.statusBarHeight)
            .background(Color.braunChrome).overlay(alignment: .top) { Rectangle().fill(Color.braunSeam).frame(height: 1) }
    }
    private var left: String {
        if !app.viewing { let l = app.library, n = l.data.entries.count; return l.busy && n == 0 ? "Looking through your folders" : "\(n) model\(n == 1 ? "" : "s"), \(Say.bytes(l.data.entries.reduce(0) { $0 + ($1.missing ? 0 : $1.bytes) }))" }
        let s = app.session, _ = s.revision; if let r = s.recording { return "Recording \(Int(r * 100))%" }
        guard let m = s.scene else { return "" }
        let sel = m.selected.sorted(); if sel.count == 1 { let p = m.parts[sel[0]], d = m.damage[p.id]; return ([p.title, "\(p.triangles.formatted()) triangles"] + (p.takesDamage ? [d.title] : [])).joined(separator: " · ") }
        if sel.count > 1 { return "\(sel.count) parts · \(sel.reduce(0) { $0 + m.parts[$1].triangles }.formatted()) triangles" }
        if let h = m.hovered { return m.parts[h].title }
        return (s.url?.path as NSString?)?.abbreviatingWithTildeInPath ?? ""
    }
    private var right: String {
        guard app.viewing, let m = app.session.scene else { return app.viewing ? "" : app.library.missing > 0 ? "\(app.library.missing) missing" : "" }
        let _ = app.session.revision, off = m.hidden.count, n = m.ownParts.count; return "\(n) part\(n == 1 ? "" : "s")\(off > 0 ? ", \(off) hidden" : "") · \(Say.triangles(m.ownParts.reduce(0) { $0 + $1.triangles }))"
    }
}

struct ViewerScreen: View {
    @Bindable var app: AppState
    @Bindable var session: ViewerSession
    var body: some View {
        switch session.phase {
        case .empty: Color.braunTray
        case .loading(let n): VStack(spacing: 10) { ProgressView().controlSize(.small); Text("Opening \(n)").font(BraunFont.ui) }.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let why): VStack(spacing: 10) { BraunIcon(.alert, size: 24); Text("\(session.title) didn't open").font(BraunFont.h1); Text(why).font(BraunFont.ui).foregroundStyle(Color.braunMuted).multilineTextAlignment(.center); Button("Back to the library") { app.showLibrary() }.buttonStyle(BraunCapButtonStyle(isPrimary: true)) }.padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready: ready
        }
    }
    private var ready: some View {
        HStack(spacing: 0) {
            let _ = session.revision
            if session.showsParts, (session.scene?.visibleParts.count ?? 0) > 1 { PartListView(session: session).frame(width: 240); Rectangle().fill(Color.braunSeam).frame(width: 1) }
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    if let still = app.capture { Image(decorative: still, scale: 2).resizable() } else { ModelView(session: session) }
                    if session.scene?.poser != nil, session.showsSkeleton || session.tab == .rig { RigOverlay(session: session) }
                    if let t = session.toast { Text(t).font(BraunFont.ui).foregroundStyle(Color.braunInk).padding(.horizontal, 12).frame(height: 32).background(RoundedRectangle(cornerRadius: 8).fill(Color.braunCard)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.braunSeam)).padding(14) }
                    if let r = session.recording { VStack(spacing: 6) { Text("Making the video").font(BraunFont.ui); ProgressView(value: r).frame(width: 220) }.padding(14).background(RoundedRectangle(cornerRadius: 8).fill(Color.braunCard)).padding(14) }
                }
                if let s = session.scene, Transport.shows(s) { Transport(session: session) }
            }
            if session.showsInspector { Rectangle().fill(Color.braunSeam).frame(width: 1); InspectorView(session: session).frame(width: 300) }
        }
    }
}
