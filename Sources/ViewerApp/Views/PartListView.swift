import ModelCore
import SwiftUI

/// Every part by area; left and right share a row.
struct PartListView: View {
    @Bindable var session: ViewerSession
    @State private var shut: Set<String> = []

    struct Row: Identifiable { var id: String { title }; var title: String, parts: [Part] }
    struct Area: Identifiable { var id: String { title }; var title: String, rows: [Row]; var all: Set<Int> { Set(rows.flatMap { $0.parts.map(\.id) }) } }

    private var areas: [Area] {
        guard let s = session.scene else { return [] }
        let words = session.partSearch.lowercased().split(separator: " "); var order: [String] = [], rows: [String: [String: [Part]]] = [:]
        for p in s.visibleParts where words.allSatisfy({ p.title.lowercased().contains($0) || p.name.lowercased().contains($0) || p.group.lowercased().contains($0) }) {
            if rows[p.group] == nil { order.append(p.group) }
            let t = p.side.isEmpty ? p.title : p.title.components(separatedBy: ", ").dropLast().joined(separator: ", "); rows[p.group, default: [:]][t.isEmpty ? p.title : t, default: []].append(p)
        }
        return order.map { g in Area(title: g, rows: rows[g]!.map { Row(title: $0, parts: $1) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) }
    }

    var body: some View {
        let _ = session.revision, s = session.scene
        VStack(spacing: 0) {
            HStack(spacing: 6) { SearchBox("Search parts", text: $session.partSearch); Button("Show all") { session.showAll() }.buttonStyle(BraunCapButtonStyle()) }.padding(10)
            ScrollViewReader { reader in ScrollView { LazyVStack(alignment: .leading, spacing: 0) {
                let list = areas
                if list.isEmpty { Text("No part is called that").font(BraunFont.ui).foregroundStyle(Color.braunMuted).padding(14) }
                ForEach(list) { a in
                    if list.count > 1 || a.title != "Parts" { head(a, s) }
                    if !shut.contains(a.id) || !session.partSearch.isEmpty { ForEach(a.rows) { r in row(r, s).id("\(a.id)/\(r.id)") } }
                }
            }.padding(.bottom, 10) }
            .onChange(of: session.selected) { _, n in if let i = n.first, n.count == 1, let a = areas.first(where: { $0.all.contains(i) }), let r = a.rows.first(where: { $0.parts.contains { $0.id == i } }) { reader.scrollTo("\(a.id)/\(r.id)") } } }
        }.background(Color.braunChrome)
    }

    private func head(_ a: Area, _ s: ModelScene?) -> some View {
        let ids = a.all, gone = ids.isSubset(of: s?.hidden ?? []), only = s?.isolated == ids
        return HStack(spacing: 6) {
            Button { if shut.contains(a.id) { shut.remove(a.id) } else { shut.insert(a.id) } } label: { HStack(spacing: 5) { BraunIcon(shut.contains(a.id) ? .chevronRight : .chevronDown, size: 12); Text(a.title).font(BraunFont.uiSemibold); Spacer() }.contentShape(Rectangle()) }.buttonStyle(.plain)
            Text("\(ids.count)").font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted)
            Button("Only") { session.isolate(ids) }.buttonStyle(.plain).font(.system(size: 12, weight: only ? .bold : .medium)).foregroundStyle(only ? Color.braunInk : Color.braunMuted).help("Show only this area")
            Button(gone ? "Show" : "Hide") { session.toggleHidden(ids) }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(gone ? Color.braunInk : Color.braunMuted).frame(width: 34, alignment: .trailing)
        }.foregroundStyle(Color.braunInk).padding(.horizontal, 12).frame(height: 30)
    }

    private func row(_ r: Row, _ s: ModelScene?) -> some View {
        let ids = Set(r.parts.map(\.id)), sel = s?.selected ?? [], on = !ids.isDisjoint(with: sel), dim = ids.isSubset(of: s?.hidden ?? [])
        return HStack(spacing: 2) {
            Text(r.title).font(BraunFont.ui).lineLimit(1).truncationMode(.middle).foregroundStyle(dim ? Color.braunMuted.opacity(0.6) : Color.braunInk).strikethrough(dim)
            Spacer(minLength: 4)
            if r.parts.count > 1, r.parts.allSatisfy({ !$0.side.isEmpty }) { ForEach(r.parts.sorted { $0.side < $1.side }) { p in
                Button(p.side.prefix(1).uppercased()) { session.select(p.id) }.buttonStyle(.plain).font(BraunFont.mono(size: 12)).foregroundStyle(sel.contains(p.id) ? Color.braunInk : Color.braunMuted).frame(width: 18, height: 22).background(RoundedRectangle(cornerRadius: 4).fill(sel.contains(p.id) ? Color.braunAccent.opacity(0.35) : .clear)).accessibilityLabel(p.title) } }
        }
        .padding(.leading, 29).padding(.trailing, 12).frame(height: 24).background(on ? Color.braunWell : .clear).contentShape(Rectangle())
        .onTapGesture { session.scene?.selected = ids; session.changed() }
        .onHover { session.hover($0 ? r.parts[0].id : nil) }
        .contextMenu { Button("Focus") { session.focus(ids) }; Button("Isolate") { session.isolate(ids) }; Button(dim ? "Show" : "Hide") { session.toggleHidden(ids) } }
    }
}
