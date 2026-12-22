import ModelCore
import SwiftUI

struct DamageTab: View {
    @Bindable var session: ViewerSession
    @State private var zone: Int?

    var body: some View {
        let _ = session.revision
        if let s = session.scene {
            VStack(alignment: .leading, spacing: 10) {
                Section("Whole model") {
                    Named("Damage all", "\(Int((session.damageAmount * 100).rounded()))%")
                    CapSlider("Damage all", value: Binding(get: { session.damageAmount }, set: { session.damageAll($0) }))
                    HStack(spacing: 6) { Button("Random battle damage") { session.battleDamage() }.buttonStyle(BraunCapButtonStyle(isPrimary: true)); Button("Repair") { session.repair() }.buttonStyle(BraunCapButtonStyle()).disabled(s.damage.isClean) }
                }
                if !s.damage.zones.isEmpty { Section("By area") {
                    if BodyDiagram.fits(s.damage) { BodyDiagram(damage: s.damage, picked: $zone) { hit($0, s) }.frame(height: 250); legend }
                    let rest = s.damage.zones.indices.filter { !BodyDiagram.knows(s.damage.zones[$0].name) || !BodyDiagram.fits(s.damage) }
                    if !rest.isEmpty { ChoiceRow(items: rest.map { ($0, s.damage.zones[$0].title) }, on: zone) { zone = $0 } }
                    if let z = zone, s.damage.zones.indices.contains(z) { states(s.damage.zones[z].title, s.damage.zones[z].parts, s.damage.zoneState(z)) }
                } }
                let picked = s.selected.filter { s.parts[$0].takesDamage }.sorted()
                if !picked.isEmpty { Section(picked.count == 1 ? "Picked plate" : "Picked plates") { states(picked.count == 1 ? s.parts[picked[0]].title : "\(picked.count) plates", picked, picked.map { s.damage[$0] }.max { $0.rawValue < $1.rawValue }!) } }
                else { Text("Click a plate in the picture to damage it one step further.").font(.system(size: 12)).foregroundStyle(Color.braunMuted) }
            }
        }
    }
    private func hit(_ z: Int, _ s: ModelScene) { if zone == z { session.setDamage(s.damage.zones[z].parts, s.damage.next(s.damage.zoneState(z))) } else { zone = z } }
    private func states(_ t: String, _ parts: [Int], _ now: DamageState) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(t).font(BraunFont.ui).foregroundStyle(Color.braunInk); ChoiceRow(items: (session.scene?.damage.states ?? []).map { ($0, $0.title) }, on: now) { session.setDamage(parts, $0) } }
    }
    private var legend: some View { Flow(spacing: 8) { ForEach(session.scene?.damage.states ?? [], id: \.self) { d in HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(BodyDiagram.fill(d)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.braunMuted, style: StrokeStyle(lineWidth: 1, dash: d == .gone ? [2, 2] : []))).frame(width: 11, height: 11); Text(d.title).font(.system(size: 12)).foregroundStyle(Color.braunMuted) } } } }
}

/// Front and back of a figure in plates. Seen from the front, the wearer's left is on the right.
struct BodyDiagram: View {
    let damage: Damage; @Binding var picked: Int?; let hit: (Int) -> Void

    static func fill(_ d: DamageState) -> Color { switch d { case .intact: .braunCard; case .worn: .braunFilament.opacity(0.55); case .dented: .braunAccent; case .wrecked: .braunFault; case .gone: .clear } }
    /// x, y, width, height, corner in a 100 x 200 field; `back` ones sit on the second figure.
    private static let plates: [(zone: String, back: Bool, box: CGRect, r: CGFloat)] = {
        func both(_ z: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> [(String, Bool, CGRect, CGFloat)] { [(z + "_l", false, CGRect(x: 50 + x, y: y, width: w, height: h), r), (z + "_r", false, CGRect(x: 50 - x - w, y: y, width: w, height: h), r)] }
        return [("helmet", false, CGRect(x: 38, y: 4, width: 24, height: 27), 10), ("chest", false, CGRect(x: 30, y: 35, width: 40, height: 40), 7), ("pelvis", false, CGRect(x: 32, y: 79, width: 36, height: 17), 6)]
            + both("shoulder", 23, 34, 19, 20, 8) + both("forearm", 26, 68, 13, 30, 5) + both("thigh", 2, 99, 18, 36, 7) + both("shin", 3, 138, 15, 36, 5) + both("boot", 2, 177, 20, 13, 5)
            + [("back", true, CGRect(x: 30, y: 35, width: 40, height: 61), 7), ("backpack", true, CGRect(x: 36, y: 42, width: 28, height: 40), 4)]
    }()
    static func knows(_ z: String) -> Bool { plates.contains { $0.zone == z } }
    static func fits(_ d: Damage) -> Bool { d.zones.filter { knows($0.name) }.count >= 5 }

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.height / 194, g.size.width / 192), back = damage.zones.contains { z in Self.plates.contains { $0.back && $0.zone == z.name } }, left = (g.size.width - (back ? 192 : 100) * k) / 2
            ZStack(alignment: .topLeading) {
                if back { ForEach(Array(Self.plates.filter { !$0.back && !["chest"].contains($0.zone) }.enumerated()), id: \.offset) { _, p in RoundedRectangle(cornerRadius: p.r * k).strokeBorder(Color.braunSeam).frame(width: p.box.width * k, height: p.box.height * k).offset(x: left + (p.box.minX + 96) * k, y: p.box.minY * k) } }
                ForEach(Array(Self.plates.enumerated()), id: \.offset) { _, p in if let i = damage.zones.firstIndex(where: { $0.name == p.zone }) { plate(p, i, k, left) } }
            }
        }
    }
    private func plate(_ p: (zone: String, back: Bool, box: CGRect, r: CGFloat), _ i: Int, _ k: CGFloat, _ left: CGFloat) -> some View {
        let d = damage.zoneState(i), s = RoundedRectangle(cornerRadius: p.r * k)
        return Button { hit(i) } label: { s.fill(Color.braunWell).overlay(s.fill(Self.fill(d))).overlay(s.strokeBorder(picked == i ? Color.braunInk : Color.braunMuted, style: StrokeStyle(lineWidth: picked == i ? 2 : 1, dash: d == .gone ? [3, 3] : []))).contentShape(s) }
            .buttonStyle(.plain).frame(width: p.box.width * k, height: p.box.height * k).offset(x: left + (p.box.minX + (p.back ? 96 : 0)) * k, y: p.box.minY * k)
            .help("\(damage.zones[i].title): \(d.title.lowercased())").accessibilityLabel(damage.zones[i].title).accessibilityValue(d.title)
    }
}
