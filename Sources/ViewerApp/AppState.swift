import AppKit
import ModelCore
import ModelRender
import SwiftUI

enum Theme: String { case light, dark, system
    var title: String { switch self { case .light: "Light"; case .dark: "Dark"; case .system: "System" } }
    var scheme: ColorScheme? { switch self { case .light: .light; case .dark: .dark; case .system: nil } }
    var next: Theme { switch self { case .light: .dark; case .dark: .system; case .system: .light } }
    var appearance: NSAppearance? { switch self { case .light: NSAppearance(named: .aqua); case .dark: NSAppearance(named: .darkAqua); case .system: nil } }
}

@MainActor @Observable final class AppState {
    let library = LibraryModel()
    let session: ViewerSession
    var viewing = false
    var capture: CGImage?
    var theme = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .system { didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme"); NSApp.appearance = theme.appearance } }
    init() { let r = try? Renderer(); session = ViewerSession(renderer: r) }

    func open(_ u: URL) { library.add([u]); library.wasOpened(u); viewing = true; session.open(u); NSDocumentController.shared.noteNewRecentDocumentURL(u) }
    func showLibrary() { viewing = false; session.close() }
}
