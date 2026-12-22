import AppKit
import ModelCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor enum Panels {
    static var types: [UTType] { ModelLoader.extensions.compactMap { UTType(filenameExtension: $0) } }
    static func adding() -> NSOpenPanel {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.allowsMultipleSelection = true; p.allowedContentTypes = types + [.folder]; p.prompt = "Add"; p.message = "Files stay where they are. A folder is watched from now on."; return p
    }
    static func opening() -> NSOpenPanel { let p = NSOpenPanel(); p.allowedContentTypes = types; return p }
    static func add(_ l: LibraryModel) { let p = adding(); if p.runModal() == .OK { l.add(p.urls) } }
    static func open(_ done: (URL) -> Void) { let p = opening(); if p.runModal() == .OK, let u = p.url { done(u) } }
}

enum Drops {
    static func urls(_ p: [NSItemProvider], _ done: @escaping @MainActor ([URL]) -> Void) {
        let g = DispatchGroup(), lock = NSLock(); var out: [URL] = []
        for i in p { g.enter(); _ = i.loadObject(ofClass: URL.self) { u, _ in if let u { lock.withLock { out.append(u) } }; g.leave() } }
        g.notify(queue: .main) { MainActor.assumeIsolated { done(out) } }
    }
}
