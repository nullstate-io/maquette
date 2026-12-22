import Foundation

public struct LibraryEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID, path: String
    public var tags: [String] = []
    public var bytes: Int64 = 0, modified = Date.distantPast, added = Date()
    public var facts: ModelFacts?
    public var problem: String?                // why it can't be read, in plain words
    public var missing = false
    public var opened: Date?                   // last opened in the viewer
    public var folder: String?                 // the watched folder it came from; nil when added by hand
    /// Nobody chose this file, tagged it or opened it: it was only found in a watched folder.
    public var isUntouched: Bool { folder != nil && tags.isEmpty && opened == nil }
    public init(path: String, folder: String?) { id = UUID(); self.path = path; self.folder = folder }
    public var url: URL { URL(fileURLWithPath: path) }
    public var name: String { url.deletingPathExtension().lastPathComponent }
    public var title: String { facts?.title ?? name }
    public var format: String { url.pathExtension.uppercased() }
}

public struct LibraryData: Codable, Equatable, Sendable {
    public var version = 1
    public var folders: [String] = []
    public var entries: [LibraryEntry] = []
    public var removed: Set<String> = []       // taken out by hand: a rescan doesn't bring them back
    public var dismissed: Set<String> = []     // suggested folders turned down
    public var showsScratch: Bool?             // list scratch and test files, too
    public init() {}
}

public enum LibrarySort: String, CaseIterable, Codable, Sendable {
    case name, added, modified, size, triangles, clips
    public var title: String { switch self { case .name: "Name"; case .added: "Date added"; case .modified: "Date changed"; case .size: "File size"; case .triangles: "Triangles"; case .clips: "Clips" } }
}

/// Reads and writes the index and scans folders. Models are only ever read, never moved or changed.
public struct LibraryStore: Sendable {
    public let folder: URL
    public init(folder: URL = AppInfo.supportFolder) { self.folder = folder }
    var file: URL { folder.appendingPathComponent("library.json") }
    public var thumbs: URL { folder.appendingPathComponent("Thumbnails", isDirectory: true) }

    public func load() -> LibraryData? {
        guard let d = try? Data(contentsOf: file) else { return nil }
        if let l = try? JSONDecoder().decode(LibraryData.self, from: d) { return l }
        // keep an unreadable index aside rather than overwrite it
        try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("library-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
        return nil
    }

    public func save(_ l: LibraryData) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        try e.encode(l).write(to: file, options: .atomic)
    }

    /// Goes up when thumbnails are drawn differently, so that old ones are drawn again.
    static let look = 2
    public func thumbnail(_ e: LibraryEntry) -> URL { thumbs.appendingPathComponent("\(e.id.uuidString)-\(Int(e.modified.timeIntervalSince1970))-\(Self.look).png") }
    public func dropOldThumbnails(_ l: LibraryData) {
        let keep = Set(l.entries.map { thumbnail($0).lastPathComponent })
        for f in (try? FileManager.default.contentsOfDirectory(atPath: thumbs.path)) ?? [] where f.hasSuffix(".png") && !keep.contains(f) { try? FileManager.default.removeItem(at: thumbs.appendingPathComponent(f)) }
    }

    /// Folders and files that tools leave behind while they work: caches and builds, temp and scratch folders, and folders or files named like a test run (dshot_3, tmp-ab12, shot_old).
    /// Only names below the watched folder count, so watching a folder that is itself called "scratch" works.
    public static func isScratch(_ path: String, below folder: String) -> Bool {
        let path = (path as NSString).standardizingPath, folder = (folder as NSString).standardizingPath
        guard path.hasPrefix(folder + "/") else { return false }
        let parts = path.dropFirst(folder.count).split(separator: "/").map { $0.lowercased() }
        for (i, p) in parts.enumerated() {
            let last = i == parts.count - 1, n = last ? (p as NSString).deletingPathExtension : p
            if !last, ["tmp", "temp", "scratch", "cache", "caches", "deriveddata", "node_modules", "__pycache__", "build", ".build"].contains(n) { return true }
            if p.hasPrefix(".") || n.hasPrefix("~") || n.hasSuffix("~") { return true }
            let word = n.prefix { $0.isLetter }, rest = n.dropFirst(word.count)
            if ["dshot", "tmp", "temp", "scratch"].contains(String(word)), rest.isEmpty || !rest.first!.isLetter { return true }
            // one letter says a tool named it, not a person: m.glb, x.glb
            if last, parts.count > 1, n.count == 1 { return true }
        }
        return false
    }

    /// Model files in a folder and below. Packages, hidden folders and dependency folders are skipped, and scratch unless asked for.
    public static func scan(_ folder: URL, scratch: Bool = false, limit: Int = 5000) -> [URL] {
        guard let en = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var out: [URL] = []; let root = folder.standardizedFileURL.path
        for case let u as URL in en {
            if ["node_modules", "__pycache__", "build", "cache"].contains(u.lastPathComponent) { en.skipDescendants(); continue }
            if ModelLoader.canLoad(u), scratch || !isScratch(u.standardizedFileURL.path, below: root), (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { out.append(u) }
            if out.count >= limit { break }
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Brings the index in line with the disk. Known entries keep their id, tags and dates.
    public static func refresh(_ l: LibraryData) -> LibraryData {
        var l = l, known = Dictionary(l.entries.enumerated().map { ($1.path, $0) }, uniquingKeysWith: { a, _ in a })
        let scratch = l.showsScratch ?? false
        // found scratch goes when it isn't wanted; anything opened, tagged or added by hand stays
        if !scratch { l.entries.removeAll { e in e.isUntouched && isScratch(e.path, below: e.folder!) }; known = Dictionary(l.entries.enumerated().map { ($1.path, $0) }, uniquingKeysWith: { a, _ in a }) }
        for f in l.folders { for u in scan(URL(fileURLWithPath: f), scratch: scratch) where known[u.path] == nil && !l.removed.contains(u.path) { known[u.path] = l.entries.count; l.entries.append(LibraryEntry(path: u.path, folder: f)) } }
        let fm = FileManager.default
        for i in l.entries.indices {
            guard let a = try? fm.attributesOfItem(atPath: l.entries[i].path) else { l.entries[i].missing = true; continue }
            let size = (a[.size] as? NSNumber)?.int64Value ?? 0, date = a[.modificationDate] as? Date ?? .distantPast
            l.entries[i].missing = false
            if size != l.entries[i].bytes || abs(date.timeIntervalSince(l.entries[i].modified)) > 0.5 || (l.entries[i].facts == nil && l.entries[i].problem == nil) {
                l.entries[i].bytes = size; l.entries[i].modified = date; l.entries[i].facts = nil; l.entries[i].problem = nil
                do { l.entries[i].facts = try ModelFacts.read(l.entries[i].url) } catch { l.entries[i].problem = error.localizedDescription }
            }
        }
        // a file that came and went without anyone looking at it leaves no trace, as long as its folder is there (an unplugged drive is not a deletion)
        l.entries.removeAll { e in e.missing && e.isUntouched && fm.fileExists(atPath: e.folder!) }
        return l
    }

    /// For entries whose title isn't theirs alone: the shortest end of the path that tells them apart, such as "out/suit" and "models".
    public static func places(_ e: [LibraryEntry]) -> [UUID: String] {
        var o: [UUID: String] = [:]
        for g in Dictionary(grouping: e, by: { $0.title.lowercased() }).values where g.count > 1 {
            // same title in the same folder: the file names differ, so those tell them apart
            let dirs = g.map { Array($0.url.deletingLastPathComponent().pathComponents.dropFirst()) }
            for (i, x) in g.enumerated() {
                let others = dirs.indices.filter { $0 != i && dirs[$0] != dirs[i] }.map { dirs[$0] }
                var n = 1; while n < dirs[i].count, others.contains(where: { $0.suffix(n) == dirs[i].suffix(n) }) { n += 1 }
                let place = dirs[i].suffix(n).joined(separator: "/")
                let twin = dirs.indices.contains { $0 != i && dirs[$0] == dirs[i] }
                o[x.id] = twin ? (others.isEmpty ? "" : place + "/") + x.url.lastPathComponent : place
            }
        }
        return o
    }

    public static func filter(_ e: [LibraryEntry], search: String, tag: String?, folder: String?, sort: LibrarySort, ascending: Bool) -> [LibraryEntry] {
        let words = search.lowercased().split(separator: " ")
        let hit = e.filter { x in
            (tag == nil || x.tags.contains(tag!)) && (folder == nil || x.path.hasPrefix(folder! + "/")) &&
            words.allSatisfy { w in x.title.lowercased().contains(w) || x.name.lowercased().contains(w) || x.format.lowercased() == w || (x.path as NSString).deletingLastPathComponent.lowercased().split(separator: "/").suffix(3).contains { $0.contains(w) } || x.tags.contains { $0.lowercased().contains(w) } }
        }
        let s = hit.sorted { a, b in
            func by<T: Comparable>(_ x: T, _ y: T) -> Bool { x != y ? x < y : a.name.localizedStandardCompare(b.name) == .orderedAscending }
            switch sort {
            case .name: let c = a.title.localizedStandardCompare(b.title); return c == .orderedSame ? a.path < b.path : c == .orderedAscending
            case .added: return by(a.added, b.added)
            case .modified: return by(a.modified, b.modified)
            case .size: return by(a.bytes, b.bytes)
            case .triangles: return by(a.facts?.triangles ?? -1, b.facts?.triangles ?? -1)
            case .clips: return by(a.facts?.clips ?? -1, b.facts?.clips ?? -1)
            }
        }
        return ascending ? s : s.reversed()
    }

    /// Setpiece's output folders on this Mac, to offer on an empty library.
    public static func setpieceFolders() -> [String] {
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser
        var out: [String] = []
        let scratch = home.appendingPathComponent("work/scratch")
        for d in (try? fm.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil)) ?? [] where d.lastPathComponent.lowercased().hasPrefix("setpiece") { out.append(d.appendingPathComponent("out").path) }
        out += [home.appendingPathComponent("fleet/setpiece/models").path, home.appendingPathComponent("fleet/setpiece/out").path]
        return out.filter { p in
            guard let e = fm.enumerator(at: URL(fileURLWithPath: p), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return false }
            var n = 0; for case let u as URL in e { n += 1; if ModelLoader.canLoad(u) { return true }; if n > 3000 { break } }
            return false
        }
    }
}
