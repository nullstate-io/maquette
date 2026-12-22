import AppKit
import CoreServices
import ModelCore
import ModelRender
import Observation

/// The library as the window shows it: the index, what is picked, and the pictures.
@MainActor @Observable final class LibraryModel {
    enum Place: Hashable { case all, missing, folder(String), tag(String) }
    private(set) var data = LibraryData() { didSet { places = LibraryStore.places(data.entries) } }
    /// Where a model is, for the ones that share a name.
    private(set) var places: [UUID: String] = [:]
    private(set) var busy = false
    private(set) var thumbs: [UUID: NSImage] = [:]
    private(set) var offers: [String] = []
    var place = Place.all
    var search = ""
    var sort = LibrarySort.name { didSet { UserDefaults.standard.set(sort.rawValue, forKey: "sort") } }
    var ascending = true { didSet { UserDefaults.standard.set(ascending, forKey: "ascending") } }
    var picked: UUID?
    @ObservationIgnored private let store = LibraryStore()
    @ObservationIgnored private nonisolated(unsafe) var stream: FSEventStreamRef?
    @ObservationIgnored private var edits = 0
    private(set) var undrawable: Set<UUID> = []           // tried and failed: the card says so instead of waiting
    @ObservationIgnored private var again = false
    @ObservationIgnored private var drawing = false
    static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Models").path

    func start() {
        if let s = UserDefaults.standard.string(forKey: "sort").flatMap(LibrarySort.init) { sort = s; ascending = UserDefaults.standard.object(forKey: "ascending") as? Bool ?? true }
        if let d = store.load() { data = d } else { data.folders = [Self.home] }
        watch(); refresh()
        Task.detached(priority: .utility) { let o = LibraryStore.setpieceFolders(); await MainActor.run { self.offers = o } }
    }

    // MARK: what to show

    var shown: [LibraryEntry] {
        var tag: String?, folder: String?; if case .tag(let t) = place { tag = t }; if case .folder(let f) = place { folder = f }
        let l = LibraryStore.filter(data.entries, search: search, tag: tag, folder: folder, sort: sort, ascending: ascending)
        return place == .missing ? l.filter(\.missing) : l
    }
    var tags: [String] { Array(Set(data.entries.flatMap(\.tags))).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    var missing: Int { data.entries.filter(\.missing).count }
    var openOffers: [String] { offers.filter { !data.folders.contains($0) && !data.dismissed.contains($0) } }
    func count(_ p: Place) -> Int { switch p { case .all: data.entries.count; case .missing: missing; case .folder(let f): data.entries.filter { $0.path.hasPrefix(f + "/") }.count; case .tag(let t): data.entries.filter { $0.tags.contains(t) }.count } }

    // MARK: changes

    private func edit(_ f: (inout LibraryData) -> Void) { f(&data); edits += 1; save() }
    private func save() { do { try store.save(data) } catch { NSLog("library: \(error)") } }

    /// Files are listed where they are; folders are watched from now on.
    @discardableResult func add(_ urls: [URL]) -> Int {
        var n = 0
        for u in urls.map(\.standardizedFileURL) {
            var dir: ObjCBool = false; guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { continue }
            if dir.boolValue, !ModelLoader.canLoad(u) { if !data.folders.contains(u.path) { edit { $0.folders.append(u.path); $0.dismissed.remove(u.path) }; n += 1; watch() } }
            else if ModelLoader.canLoad(u) { if !data.entries.contains(where: { $0.path == u.path }) { edit { $0.removed.remove(u.path); $0.entries.append(LibraryEntry(path: u.path, folder: nil)) }; n += 1 } }
        }
        if n > 0 { refresh() }; return n
    }
    func remove(_ e: LibraryEntry) { edit { d in d.entries.removeAll { $0.id == e.id }; d.removed.insert(e.path) }; thumbs[e.id] = nil }
    func removeMissing() { edit { $0.entries.removeAll(where: \.missing) }; place = .all }
    func removeFolder(_ f: String) { edit { d in d.folders.removeAll { $0 == f }; d.entries.removeAll { $0.folder == f && $0.tags.isEmpty } }; if place == .folder(f) { place = .all }; watch() }
    func wasOpened(_ u: URL) { let p = u.standardizedFileURL.path; if data.entries.contains(where: { $0.path == p }) { edit { d in for i in d.entries.indices where d.entries[i].path == p { d.entries[i].opened = Date() } } } }
    var showsScratch: Bool { get { data.showsScratch ?? false } set { edit { $0.showsScratch = newValue }; refresh() } }
    func dismiss(_ f: String) { edit { $0.dismissed.insert(f) } }
    func setTags(_ e: LibraryEntry, _ t: [String]) { edit { d in if let i = d.entries.firstIndex(where: { $0.id == e.id }) { d.entries[i].tags = t } }; if case .tag(let x) = place, !tags.contains(x) { place = .all } }

    func refresh() {
        guard !busy else { again = true; return }
        busy = true; again = false; let d = data, e = edits
        Task.detached(priority: .userInitiated) { let n = LibraryStore.refresh(d); await MainActor.run {
            self.busy = false
            if self.edits != e { self.refresh(); return }           // something was edited meanwhile: look again rather than lose it
            if n != self.data { self.data = n; self.save() }
            if self.again { self.refresh() } else { self.draw() }
        } }
    }

    // MARK: thumbnails, one after another on a renderer of their own

    private func draw() {
        guard !drawing else { return }; drawing = true; let list = data.entries, store = store
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: store.thumbs, withIntermediateDirectories: true); store.dropOldThumbnails(LibraryData(entries: list)); var r: Renderer?
            for e in list {
                let u = store.thumbnail(e); if await MainActor.run(body: { self.undrawable.contains(e.id) }) { continue }; if await MainActor.run(body: { self.thumbs[e.id] != nil && FileManager.default.fileExists(atPath: u.path) }) { continue }
                if !FileManager.default.fileExists(atPath: u.path) {
                    guard e.facts != nil, !e.missing else { continue }
                    if r == nil { r = try? Renderer() }; guard let r else { break }
                    autoreleasepool { if let i = Thumbnail.make(e.url, r) { try? ImageTools.write(i, to: u) } }
                    if !FileManager.default.fileExists(atPath: u.path) { await MainActor.run { _ = self.undrawable.insert(e.id) }; continue }
                }
                if let i = NSImage(contentsOf: u) { nonisolated(unsafe) let i = i; await MainActor.run { self.thumbs[e.id] = i } }
            }
            await MainActor.run { self.drawing = false; if self.data.entries.contains(where: { $0.facts != nil && !$0.missing && !self.undrawable.contains($0.id) && !FileManager.default.fileExists(atPath: self.store.thumbnail($0).path) && !list.contains($0) }) { self.draw() } }
        }
    }

    // MARK: watching

    /// The stream points back here without holding on, so it has to end first.
    private nonisolated func unwatch() { if let s = stream { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s); stream = nil } }
    deinit { unwatch() }
    private func watch() {
        unwatch()
        guard !data.folders.isEmpty else { return }
        var c = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in let m = Unmanaged<LibraryModel>.fromOpaque(info!).takeUnretainedValue(); MainActor.assumeIsolated { m.refresh() } }, &c, data.folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes))
        if let s = stream { FSEventStreamSetDispatchQueue(s, .main); FSEventStreamStart(s) }
    }
}

private extension LibraryData { init(entries: [LibraryEntry]) { self.init(); self.entries = entries } }

enum Thumbnail {
    static func make(_ u: URL, _ r: Renderer) -> CGImage? {
        guard let a = try? ModelLoader.load(u) else { return nil }; let s = ModelScene(a)
        guard let m = try? r.load(s) else { return nil }
        var f = Frame(); f.camera.fit(s.homeBounds, aspect: 4 / 3, margin: 1.05); f.background = .clear; f.floor = false; f.lamp = false; f.look = Look.named("studio"); f.exposure = 0.9
        return try? r.image(s, m, f, width: 640, height: 480, samples: 24)
    }
}
