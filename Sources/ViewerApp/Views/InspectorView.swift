import ModelCore
import ModelRender
import SwiftUI

struct InspectorView: View {
    @Bindable var session: ViewerSession
    var body: some View {
        VStack(spacing: 0) {
            if session.tabs.count > 1 { TabRow(tabs: session.tabs, tab: $session.tab).padding(.horizontal, 14).padding(.top, 8) }
            ScrollView { Group {
                switch session.tab { case .view: ViewTab(session: session); case .apart: ApartTab(session: session); case .animate: AnimateTab(session: session); case .rig: RigTab(session: session); case .damage: DamageTab(session: session) }
            }.padding(14) }
        }.background(Color.braunChrome)
    }
}

/// Five short tabs in a narrow panel: the detent segment, spread over the width.
struct TabRow: View {
    let tabs: [InspectorTab]; @Binding var tab: InspectorTab
    var body: some View {
        HStack(spacing: 0) { ForEach(tabs, id: \.self) { t in let on = t == tab; if t != tabs.first { if tabs.count > 3 { Spacer(minLength: 4) } else { Color.clear.frame(width: 20, height: 1) } }
            Button { tab = t } label: { VStack(spacing: 5) { Text(t.rawValue).font(.system(size: 12, weight: on ? .semibold : .medium)).foregroundStyle(on ? Color.braunInk : Color.braunMuted).fixedSize(); Rectangle().fill(on ? Color.braunAccent : .clear).frame(height: 2) }.fixedSize().padding(.top, 6).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []) }; if tabs.count <= 3 { Spacer(minLength: 0) } }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.braunSeam).frame(height: 1).zIndex(-1) }
    }
}

struct Named: View {
    let title: String, value: String
    init(_ t: String, _ v: String) { title = t; value = v }
    var body: some View { HStack { Text(title).font(BraunFont.ui).foregroundStyle(Color.braunInk); Spacer(); Text(value).font(BraunFont.mono(size: 12)).monospacedDigit().foregroundStyle(Color.braunMuted) } }
}

struct ViewTab: View {
    @Bindable var session: ViewerSession
    var body: some View {
        let _ = session.revision, f = session.frame
        VStack(alignment: .leading, spacing: 10) {
            Section("Light") {
                ChoiceRow(items: Look.all.map { ($0.id, $0.title) }, on: f.look.id) { session.setLook(Look.named($0)) }
                Named("Exposure", String(format: "%+.1f", f.exposure))
                CapSlider("Exposure", value: Binding(get: { session.frame.exposure }, set: { v in session.edit { $0.exposure = v } }), in: -2...2, center: 0)
                if session.model?.lampParts.isEmpty == false { Switch(session.scene?.helmetNode != nil || session.scene?.asset.setpiece != nil ? "Helmet lamp" : "Lamp", bind(\.lamp)) }
                Switch("Floor", bind(\.floor))
                if session.model?.hasBareMaterials == true { Switch("Fine surface grain", Binding(get: { f.detail > 0 }, set: { on in session.edit { $0.detail = on ? 0.8 : 0 } })) }
            }
            Section("Look from") {
                ChoiceRow(items: Camera.views.map { ($0.title, $0.title) }, on: session.isLookingFrom) { n in session.look(from: Camera.views.first { $0.title == n }!) }
                Switch("Parallel view", Binding(get: { session.goal.parallel }, set: { session.setParallel($0) }))
                Switch("Turntable", $session.turntable)
                if let u = session.url, !["glb", "gltf"].contains(u.pathExtension.lowercased()) { Switch("Stand it up (height runs along z)", Binding(get: { session.standsUp }, set: { session.setStandsUp($0) })) }
            }
            Section("Save") {
                Flow(spacing: 6) {
                    Button("Screenshot") { session.screenshot(clear: false) }; Button("Without background") { session.screenshot(clear: true) }
                    Button("Turntable video") { Task { await session.film(.turntable) } }
                    if session.scene?.assembly != nil { Button("Suit-up video") { Task { await session.film(.assembly) } } }
                }.buttonStyle(BraunCapButtonStyle()).disabled(session.recording != nil)
            }
            if let a = session.scene?.asset { Section("Model") {
                Named("Triangles", session.scene!.ownParts.reduce(0) { $0 + $1.triangles }.formatted()); Named("Parts", "\(session.scene!.ownParts.count)"); Named("Materials", "\(a.materials.count)")
                if !a.images.isEmpty { Named("Textures", "\(a.images.count), \(Say.bytes(Int64(session.model?.textureBytes ?? 0)))") }
                let s = session.scene!.homeBounds.size; Named("Size", String(format: "%.2f × %.2f × %.2f m", s.x, s.y, s.z))
                ForEach(Array(Set(a.notes + (session.model?.notes ?? []))).sorted(), id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(Color.braunFault) }
            } }
        }
    }
    private func bind(_ k: WritableKeyPath<Frame, Bool>) -> Binding<Bool> { Binding(get: { session.frame[keyPath: k] }, set: { v in session.edit { $0[keyPath: k] = v } }) }
}

struct ApartTab: View {
    @Bindable var session: ViewerSession
    var body: some View {
        let _ = session.revision, s = session.scene
        VStack(alignment: .leading, spacing: 10) {
            if s?.helmetNode != nil { Section("Helmet") { Switch("Helmet off", $session.helmetIsOff) } }
            if s?.canExplode == true { Section("Exploded view") {
                Named("Spread", "\(Int((session.explodeGoal * 100).rounded()))%"); CapSlider("Spread", value: $session.explodeGoal)
            } }
            if let a = s?.assembly { Section("Suit-up") {
                HStack(spacing: 6) { Button(session.assemblyPlaying ? "Pause" : session.assemblyBackward ? "Take off" : "Put on") { session.toggleAssembly() }.buttonStyle(BraunCapButtonStyle(isPrimary: true)); Button("Fully dressed") { session.setAssembly(.infinity) }.buttonStyle(BraunCapButtonStyle()); Button("Bare") { session.setAssembly(0) }.buttonStyle(BraunCapButtonStyle()) }
                Switch("Backward", $session.assemblyBackward)
                Named("Speed", String(format: "%.1f×", session.assemblySpeed)); CapSlider("Speed", value: $session.assemblySpeed, in: 0.25...4, center: 1)
                Named("Steps", "\(a.steps.count)")
            } }
            Section("Isolated parts") {
                Switch("Show the rest as a ghost", Binding(get: { s?.ghostRest ?? false }, set: { session.setGhost($0) }))
                Text("Pick a part, then press I to isolate it, H to hide it, F to look closer, A to show everything.").font(.system(size: 12)).foregroundStyle(Color.braunMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AnimateTab: View {
    @Bindable var session: ViewerSession
    var body: some View {
        let _ = session.revision, p = session.scene?.player
        VStack(alignment: .leading, spacing: 10) {
            if let p, !p.clips.isEmpty {
                if p.canIdle || p.hasInjured { VStack(spacing: 2) {
                    if p.canIdle { Switch("Idle at random", Binding(get: { p.idling }, set: { session.setIdling($0) })) }
                    if p.hasInjured { Switch("Injured", Binding(get: { p.injured }, set: { session.setInjured($0) })) }
                } }
                ForEach(groups(p), id: \.0) { g in Section(g.0) { VStack(spacing: 1) { ForEach(g.1) { clip($0, p) } } } }
                Section("Playback") {
                    Named("Speed", String(format: "%.2f×", p.speed)); CapSlider("Speed", value: Binding(get: { p.speed }, set: { p.speed = $0; session.changed() }), in: 0.1...2, center: 1)
                    Named("Crossfade", String(format: "%.2f s", p.crossfade)); CapSlider("Crossfade", value: Binding(get: { p.crossfade }, set: { p.crossfade = $0; session.changed(pose: false) }), in: 0...1)
                }
            }
            if let s = session.scene, !s.props.isEmpty { Section("In hand") {
                ChoiceRow(items: [(String?.none, "As the clip says")] + s.props.map { (Optional($0), Naming.pretty($0)) }, on: .some(s.showProp)) { session.setProp($0) }
            } }
        }
    }
    private func groups(_ p: Player) -> [(String, [ClipEntry])] { var o: [String] = [], d: [String: [ClipEntry]] = [:]; for c in p.listed { if d[c.group] == nil { o.append(c.group) }; d[c.group, default: []].append(c) }; return o.map { ($0, d[$0]!) } }
    private func clip(_ c: ClipEntry, _ p: Player) -> some View {
        let on = p.listedID == c.id
        return Button { session.play(c.id) } label: {
            HStack(spacing: 7) { Circle().fill(on ? Color.braunAccent : .clear).frame(width: 5, height: 5); Text(c.title).font(on ? BraunFont.uiSemibold : BraunFont.ui).lineLimit(1); Spacer(); if c.loops { Text("loop").font(.system(size: 12)).foregroundStyle(Color.braunMuted) }; Text(String(format: "%.1f s", c.duration)).font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted) }
                .foregroundStyle(Color.braunInk).padding(.horizontal, 7).frame(height: 26).background(RoundedRectangle(cornerRadius: 5).fill(on ? Color.braunWell : .clear)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct RigTab: View {
    @Bindable var session: ViewerSession
    @State private var open: Int?
    @State private var search = ""
    var body: some View {
        let _ = session.revision
        if let p = session.scene?.poser {
            VStack(alignment: .leading, spacing: 10) {
                Switch("Show the skeleton", $session.showsSkeleton)
                Section("Move a limb") {
                    Text("Drag the ringed handles in the picture. It works on top of a playing clip too.").font(.system(size: 12)).foregroundStyle(Color.braunMuted).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(p.rig.chains.enumerated()).filter { $0.element.title.lowercased().contains("foot") || $0.element.title.lowercased().contains("leg") }, id: \.offset) { i, c in Switch("Lock \(c.title.lowercased())", Binding(get: { p.locks[i] != nil }, set: { session.setLock(i, $0) })) }
                    ForEach(p.misses.sorted { $0.key < $1.key }.filter { $0.value > Rig.reachTolerance }, id: \.key) { k, v in Text("\(p.rig.chains[k].title) can't reach: \(String(format: "%.0f", v * 100)) cm short").font(.system(size: 12)).foregroundStyle(Color.braunFault) }
                    if let h = p.props.first(where: { $0.name == session.scene?.activeProp }) {
                        Named("\(h.second.capitalized) hand on the \(h.name)", p.holdsWithBoth ? "Held" : "")
                        ChoiceRow(items: [(RigPoser.SecondHand.auto, "As the clip says"), (.on, "Hold on"), (.off, "Let go")], on: p.secondHand) { session.setSecondHand($0) }
                    }
                    Button("Reset the pose") { session.resetPose() }.buttonStyle(BraunCapButtonStyle()).disabled(!p.isActive)
                }
                Section("Joints") {
                    let all = p.rig.joints.filter(\.isAdjustable)
                    if all.count > 14 { SearchBox("Search joints", text: $search) }
                    VStack(alignment: .leading, spacing: 1) { ForEach(all.filter { search.isEmpty || $0.label.localizedCaseInsensitiveContains(search) }) { j in joint(j, p) } }
                }
            }
        }
    }
    @ViewBuilder private func joint(_ j: RigJoint, _ p: RigPoser) -> some View {
        let on = open == j.id, bent = p.angles[j.id] != nil
        Button { open = on ? nil : j.id } label: { HStack(spacing: 6) { BraunIcon(on ? .chevronDown : .chevronRight, size: 12); Text(j.label).font(bent ? BraunFont.uiSemibold : BraunFont.ui); Spacer(); if bent { Circle().fill(Color.braunAccent).frame(width: 5, height: 5) } }.foregroundStyle(Color.braunInk).frame(height: 24).contentShape(Rectangle()) }.buttonStyle(.plain)
        if on { VStack(spacing: 2) { ForEach(Array(j.dofs.enumerated()), id: \.offset) { k, d in
            Named(Naming.pretty(d.name), String(format: "%.0f°", p.angle(j.id, k)))
            CapSlider("\(j.label) \(d.name)", value: Binding(get: { p.angle(j.id, k) }, set: { session.setAngle(j.id, k, $0) }), in: d.min...max(d.max, d.min + 0.1), center: 0) } }.padding(.leading, 18).padding(.bottom, 6) }
    }
}
