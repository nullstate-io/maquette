import ModelCore
import SwiftUI

struct ModelCard: View {
    let entry: LibraryEntry, image: NSImage?, picked: Bool, library: LibraryModel, open: () -> Void
    @State private var tagging = false
    @State private var newTag = ""
    @State private var over = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color.braunWell
                if let image { Image(nsImage: image).resizable().scaledToFit().padding(6).opacity(entry.missing ? 0.08 : 1) }
                else if library.undrawable.contains(entry.id) { note("No picture", "The model couldn't be drawn. Open it to see why.") } else if entry.problem == nil, !entry.missing { ProgressView().controlSize(.small) }
                if entry.missing { note("File is missing", "It was at \((entry.path as NSString).abbreviatingWithTildeInPath)") } else if let p = entry.problem { note("Can't be read", p) }
            }.aspectRatio(4 / 3, contentMode: .fit).clipped()
            .overlay(alignment: .bottomTrailing) { if let n = entry.facts?.clips, n > 0, !entry.missing { Text("\(n) clip\(n == 1 ? "" : "s")").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.braunInk).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(Color.braunCard)).overlay(Capsule().strokeBorder(Color.braunSeam)).padding(7) } }
            Rectangle().fill(Color.braunSeam).frame(height: 1)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) { Text(entry.title).font(BraunFont.uiSemibold).lineLimit(1).truncationMode(.middle).help(entry.path); Spacer(minLength: 4); Text(entry.format).font(BraunFont.mono(size: 10.5)).foregroundStyle(Color.braunMuted) }
                if let p = library.places[entry.id] { Text(p).font(.system(size: 12)).foregroundStyle(Color.braunInk).lineLimit(1).truncationMode(.head).help(entry.path) }
                Text(facts).font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted).lineLimit(1)
                if !entry.tags.isEmpty { HStack(spacing: 4) { ForEach(entry.tags.prefix(4), id: \.self) { Text($0).font(.system(size: 11)).padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Color.braunWell)) } } }
            }.padding(10).foregroundStyle(Color.braunInk)
        }
        .background(Color.braunCard).clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(picked ? Color.braunAccent : over ? Color.braunActiveSeam : Color.braunSeam, lineWidth: picked ? 2 : 1))
        .contentShape(Rectangle()).onHover { over = $0 }
        .onTapGesture(count: 2) { if !entry.missing { open() } }
        .simultaneousGesture(TapGesture().onEnded { library.picked = entry.id })
        .contextMenu { menu }
        .popover(isPresented: $tagging) { tagEditor }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { open() }
    }

    private func note(_ t: String, _ why: String) -> some View { VStack(spacing: 3) { BraunIcon(.alert, size: 18); Text(t).font(BraunFont.uiSemibold); Text(why).font(.system(size: 12)).multilineTextAlignment(.center).lineLimit(3) }.foregroundStyle(Color.braunFault).padding(12) }

    private var facts: String {
        guard let f = entry.facts else { return Say.bytes(entry.bytes) }
        return "\(Say.triangles(f.triangles)) · \(Say.bytes(entry.bytes))"
    }

    @ViewBuilder private var menu: some View {
        Button("Open") { open() }.disabled(entry.missing)
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }.disabled(entry.missing)
        Button("Tags") { tagging = true }
        Divider(); Button("Remove from Library") { library.remove(entry) }
    }

    private var tagEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Set(library.tags + entry.tags)).sorted(), id: \.self) { t in Toggle(t, isOn: Binding(get: { entry.tags.contains(t) }, set: { on in library.setTags(entry, on ? entry.tags + [t] : entry.tags.filter { $0 != t }) })) }
            TextField("New tag", text: $newTag).textFieldStyle(.roundedBorder).frame(width: 160).onSubmit { let t = newTag.trimmingCharacters(in: .whitespaces); if !t.isEmpty, !entry.tags.contains(t) { library.setTags(entry, entry.tags + [t]) }; newTag = "" }
        }.font(BraunFont.ui).padding(12)
    }
}

/// Numbers in plain words.
enum Say {
    static func triangles(_ n: Int) -> String { n >= 1_000_000 ? String(format: "%.2fM triangles", Double(n) / 1e6) : n >= 10_000 ? "\(n / 1000)K triangles" : "\(n.formatted()) triangles" }
    static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    static func time(_ t: Float) -> String { String(format: "%d:%05.2f", Int(t) / 60, Double(t).truncatingRemainder(dividingBy: 60)) }
}
