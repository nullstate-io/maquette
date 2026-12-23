import AppKit
import CoreText
import ModelCore
import ModelRender
import SwiftUI

@MainActor class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var state: AppState!, window: NSWindow!
    private var waiting: [URL] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        Self.registerFont(); state = AppState(); NSApp.appearance = state.theme.appearance
        if Capture.isOn { Capture.run(state); return }
        NSApp.mainMenu = MainMenu.make(state); makeWindow(); state.library.start()
        show()
        waiting.forEach(open); waiting = []
        if let t = ProcessInfo.processInfo.environment["VIEWER_TOUR"] { Tour.run(state, window, t) }
    }
    private func makeWindow() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        w.title = AppInfo.name; w.minSize = NSSize(width: 980, height: 620); w.isReleasedWhenClosed = false; w.delegate = self
        let h = NSHostingView(rootView: RootView(app: state)); w.contentView = h; BraunWindowChrome.configure(w, hostingView: h)
        w.center(); w.setFrameAutosaveName("main"); window = w
    }
    /// The one place that puts the window on the screen. Tests replace it.
    func show() { window.makeKeyAndOrderFront(nil); NSApp.activate() }
    /// Finder's "Open With" and files dropped on the icon.
    func application(_ a: NSApplication, open urls: [URL]) { if window == nil { waiting += urls } else { urls.forEach(open); show() } }
    private func open(_ u: URL) { if u.hasDirectoryPath { state.library.add([u]) } else { state.open(u) } }
    func applicationDidBecomeActive(_ n: Notification) { state?.library.refresh() }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ a: NSApplication) -> Bool { true }

    static func registerFont() {
        var u = Bundle.main.url(forResource: "Nullstate80Mono", withExtension: "ttf", subdirectory: "Fonts")
        #if DEBUG      // `swift run` has no app bundle. Left out of releases: it would put the build folder's path in the app.
        u = u ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Resources/Fonts/Nullstate80Mono.ttf").standardized
        #endif
        guard let u else { return }
        CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
    }
}
