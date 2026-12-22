import ModelCore
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Bindable var library: LibraryModel
    let open: (URL) -> Void
    @State private var dropping = false
    @FocusState private var searching: Bool

    var body: some View {
        HStack(spacing: 0) {
            LibrarySidebar(library: library).frame(width: 216)
            Rectangle().fill(Color.braunSeam).frame(width: 1)
            VStack(spacing: 0) { bar; content }
        }
        .background(Color.braunTray)
        .overlay { if dropping { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.braunAccent, lineWidth: 2).padding(6).allowsHitTesting(false) } }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { p in Drops.urls(p) { library.add($0) }; return true }
        .background { Button("") { searching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true) }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            SearchBox("Search models, tags or a format", text: $library.search).focused($searching).frame(maxWidth: 300)
            Spacer(minLength: 8)
            Menu { ForEach(LibrarySort.allCases, id: \.self) { s in Button { library.sort = s } label: { if s == library.sort { Label(s.title, systemImage: "checkmark") } else { Text(s.title) } } }; Divider(); Toggle("Show scratch files", isOn: Binding(get: { library.showsScratch }, set: { library.showsScratch = $0 })) }
                label: { Text("Sort by \(library.sort.title.lowercased())").font(BraunFont.ui) }.menuStyle(.borderlessButton).tint(Color.braunInk).fixedSize()
            Button { library.ascending.toggle() } label: { BraunIcon(library.ascending ? .chevronDown : .chevronDown, size: 14).rotationEffect(.degrees(library.ascending ? 180 : 0)).frame(width: 24, height: 28) }.buttonStyle(.plain).help(library.ascending ? "Smallest or first on top" : "Largest or last on top").accessibilityLabel("Turn the order around")
            Button("Add models or folders") { Panels.add(library) }.buttonStyle(BraunCapButtonStyle(isPrimary: true))
        }.padding(.horizontal, 16).frame(height: 48)
    }

    @ViewBuilder private var content: some View {
        let list = library.shown
        ScrollView {
            VStack(spacing: 14) {
                ForEach(library.openOffers, id: \.self) { f in offer(f) }
                if list.isEmpty { empty } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 212, maximum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                        ForEach(list) { e in ModelCard(entry: e, image: library.thumbs[e.id], picked: library.picked == e.id, library: library) { open(e.url) } }
                    }
                }
            }.padding(16)
        }.onTapGesture { library.picked = nil }
    }

    private func offer(_ f: String) -> some View {
        HStack(spacing: 10) {
            BraunIcon(.folder, size: 16)
            Text("Setpiece saves models in \(Text((f as NSString).abbreviatingWithTildeInPath).font(BraunFont.mono(size: 12)))").font(BraunFont.ui).foregroundStyle(Color.braunInk).lineLimit(1).truncationMode(.middle)
            Spacer(); Button("Watch this folder") { library.add([URL(fileURLWithPath: f)]) }.buttonStyle(BraunCapButtonStyle()); Button("No thanks") { library.dismiss(f) }.buttonStyle(.plain).font(BraunFont.ui).foregroundStyle(Color.braunMuted)
        }.padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Color.braunCard)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.braunSeam))
    }

    private var empty: some View {
        VStack(spacing: 8) {
            if library.busy { Text("Looking through your folders").font(BraunFont.h1) }
            else if !library.search.isEmpty { Text("Nothing matches \u{201C}\(library.search)\u{201D}").font(BraunFont.h1); Button("Clear the search") { library.search = "" }.buttonStyle(BraunCapButtonStyle()) }
            else if library.data.entries.isEmpty {
                Text("No models yet").font(BraunFont.h1)
                Text("Drop GLB, glTF, OBJ, STL, PLY or USDZ files here, or a whole folder.\nFiles stay where they are. Anything you put in ~/Models shows up by itself.").font(BraunFont.ui).foregroundStyle(Color.braunMuted).multilineTextAlignment(.center)
            } else { Text("Nothing here").font(BraunFont.h1) }
        }.foregroundStyle(Color.braunInk).frame(maxWidth: .infinity).padding(.top, 120)
    }
}

struct LibrarySidebar: View {
    @Bindable var library: LibraryModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                row(.all, "All models")
                if library.missing > 0 { row(.missing, "Missing files").contextMenu { Button("Remove all missing from the library") { library.removeMissing() } } }
                head("Folders")
                ForEach(library.data.folders, id: \.self) { f in row(.folder(f), title(f)).help(f).contextMenu {
                    Button("Show in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: f)) }; Button("Stop watching") { library.removeFolder(f) } } }
                if !library.tags.isEmpty { head("Tags"); ForEach(library.tags, id: \.self) { row(.tag($0), $0) } }
            }.padding(10)
        }
    }
    /// "out" alone says little, so short folder names carry their parent's.
    private func title(_ f: String) -> String { let u = URL(fileURLWithPath: f), n = u.lastPathComponent; return n.count < 5 ? u.deletingLastPathComponent().lastPathComponent + "/" + n : n }
    private func head(_ t: String) -> some View { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.braunMuted).padding(.leading, 8).padding(.top, 14).padding(.bottom, 2) }
    private func row(_ p: LibraryModel.Place, _ t: String) -> some View {
        let on = library.place == p
        return Button { library.place = p } label: {
            HStack { Text(t).font(on ? BraunFont.uiSemibold : BraunFont.ui).lineLimit(1).truncationMode(.middle); Spacer(); Text("\(library.count(p))").font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted) }
                .foregroundStyle(p == .missing ? Color.braunFault : Color.braunInk).padding(.horizontal, 8).frame(height: 28).background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.braunWell : .clear)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
