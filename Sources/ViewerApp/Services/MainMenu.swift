import AppKit
import ModelCore
import ModelRender

@MainActor enum MainMenu {
    static func make(_ a: AppState) -> NSMenu {
        let bar = NSMenu(), s = a.session, open = { a.viewing && s.phase == .ready }
        func sub(_ t: String, _ items: [NSMenuItem]) -> NSMenu { let i = NSMenuItem(), m = NSMenu(title: t); items.forEach(m.addItem); i.submenu = m; bar.addItem(i); return m }
        func std(_ t: String, _ sel: Selector, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem { let i = NSMenuItem(title: t, action: sel, keyEquivalent: k); i.keyEquivalentModifierMask = mods; return i }
        let line = { NSMenuItem.separator() }

        _ = sub(AppInfo.name, [std("About \(AppInfo.name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), line(), std("Hide \(AppInfo.name)", #selector(NSApplication.hide(_:)), "h"), std("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), std("Show All", #selector(NSApplication.unhideAllApplications(_:))), line(), std("Quit \(AppInfo.name)", #selector(NSApplication.terminate(_:)), "q")])
        _ = sub("File", [ActionItem("Open…", "o") { Panels.open { a.open($0) } }, ActionItem("Add to Library…", "o", [.command, .shift]) { a.viewing ? a.showLibrary() : (); Panels.add(a.library) },
            ActionItem("Show in Finder", "r", [.command, .shift], enabled: { s.url != nil }) { if let u = s.url { NSWorkspace.shared.activateFileViewerSelecting([u]) } }, line(),
            ActionItem("Save Screenshot", "s", enabled: open) { s.screenshot(clear: false) }, ActionItem("Save Screenshot without Background", "s", [.command, .shift], enabled: open) { s.screenshot(clear: true) },
            ActionItem("Record Turntable", enabled: open) { Task { await s.film(.turntable) } }, ActionItem("Record Suit-up", enabled: { open() && s.scene?.assembly != nil }) { Task { await s.film(.assembly) } }, line(),
            std("Close", #selector(NSWindow.performClose(_:)), "w")])
        _ = sub("Edit", [std("Undo", Selector(("undo:")), "z"), std("Redo", Selector(("redo:")), "z", [.command, .shift]), line(), std("Cut", #selector(NSText.cut(_:)), "x"), std("Copy", #selector(NSText.copy(_:)), "c"), std("Paste", #selector(NSText.paste(_:)), "v"), std("Select All", #selector(NSText.selectAll(_:)), "a")])
        _ = sub("View", [ActionItem("Library", "l", enabled: { a.viewing }) { a.showLibrary() }, line()]
            + InspectorTab.allCases.enumerated().map { i, t in ActionItem(t.rawValue, "\(i + 1)", enabled: { open() && s.tabs.contains(t) }) { s.showsInspector = true; s.tab = t } }
            + [line(), ActionItem("Show or Hide Parts", "p", [.command, .option], enabled: open) { s.showsParts.toggle() }, ActionItem("Show or Hide Controls", "i", [.command, .option], enabled: open) { s.showsInspector.toggle() }, ActionItem("Show Everything", "0", enabled: open) { s.showAll() }, line(),
               ActionItem("Light") { a.theme = .light }, ActionItem("Dark") { a.theme = .dark }, ActionItem("Match System") { a.theme = .system }, line(), std("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])])
        _ = sub("Look From", Camera.views.map { v in ActionItem(v.title, enabled: open) { s.look(from: v) } })
        _ = sub("Playback", [ActionItem("Play or Pause", enabled: { open() && s.scene.map(Transport.shows) == true }) { s.togglePlay() }, ActionItem("Stop", ".", enabled: { open() && s.scene?.player.current != nil }) { s.stopClip() }, line(), ActionItem("Idle at Random", enabled: { open() && s.scene?.player.canIdle == true }) { s.setIdling(s.scene?.player.idling != true) }, ActionItem("Injured", enabled: { open() && s.scene?.player.hasInjured == true }) { s.setInjured(s.scene?.player.injured != true) }, line(), ActionItem("Helmet On or Off", "h", [.command, .shift], enabled: { open() && s.scene?.helmetNode != nil }) { s.helmetIsOff.toggle() }, ActionItem("Random Battle Damage", "b", enabled: { open() && s.scene?.damage.available == true }) { s.battleDamage() }, ActionItem("Repair", "b", [.command, .shift], enabled: { open() && s.scene?.damage.isClean == false }) { s.repair() }])
        NSApp.windowsMenu = sub("Window", [std("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), std("Zoom", #selector(NSWindow.performZoom(_:)))])
        return bar
    }
}
