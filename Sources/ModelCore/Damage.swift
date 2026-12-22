import Foundation

public enum DamageState: Int, CaseIterable, Codable, Sendable {
    case intact, worn, dented, wrecked, gone
    public var title: String { switch self { case .intact: "Intact"; case .worn: "Worn"; case .dented: "Dented"; case .wrecked: "Wrecked"; case .gone: "Gone" } }
}

/// State per part, set by part or by zone.
public struct Damage {
    public private(set) var state: [Int: DamageState] = [:]
    public let zones: [(name: String, title: String, parts: [Int])]
    public let parts: [Int]
    public let states: [DamageState]           // the ones this model can show, mildest first

    public init(_ all: [Part], states s: [DamageState] = DamageState.allCases) {
        states = s
        let live = all.filter { $0.takesDamage && $0.wreckOf == nil }
        parts = live.map(\.id)
        let order = ["helmet", "chest", "back", "backpack", "shoulder_l", "shoulder_r", "forearm_l", "forearm_r", "pelvis", "thigh_l", "thigh_r", "shin_l", "shin_r", "boot_l", "boot_r"]
        zones = Dictionary(grouping: live.filter { $0.zone != nil }) { $0.zone! }.map { ($0.key, Self.title($0.key), $0.value.map(\.id)) }
            .sorted { a, b in (order.firstIndex(of: a.0) ?? 99, a.0) < (order.firstIndex(of: b.0) ?? 99, b.0) }
    }

    public static func title(_ z: String) -> String {
        if z.hasSuffix("_l") { return Naming.pretty(String(z.dropLast(2))) + ", left" }
        if z.hasSuffix("_r") { return Naming.pretty(String(z.dropLast(2))) + ", right" }
        return Naming.pretty(z)
    }

    public var available: Bool { !parts.isEmpty }
    /// 0...1: how far the whole model is gone, for the slider after a change made elsewhere.
    public var amount: Float { parts.isEmpty || states.count < 2 ? 0 : parts.reduce(0) { $0 + Float(states.firstIndex(of: self[$1]) ?? 0) } / Float(parts.count * (states.count - 1)) }
    public var isClean: Bool { state.isEmpty }
    public subscript(_ part: Int) -> DamageState { state[part] ?? .intact }
    public mutating func set(_ parts: [Int], _ s: DamageState) { let s = states.last { $0.rawValue <= s.rawValue } ?? .intact; for p in parts where self.parts.contains(p) { state[p] = s == .intact ? nil : s } }
    /// One step further, and from the last one back to intact.
    public func next(_ s: DamageState) -> DamageState { states.first { $0.rawValue > s.rawValue } ?? .intact }
    /// The zone's state is its worst part's.
    public func zoneState(_ i: Int) -> DamageState { zones[i].parts.map { self[$0] }.max { $0.rawValue < $1.rawValue } ?? .intact }
    public mutating func reset() { state = [:] }

    /// 0...1 over the whole model: zones go one after another, each through its states, so the slider reads as a fight going on.
    public mutating func setAll(_ amount: Float, seed: UInt64 = 1) {
        state = [:]
        guard amount > 0 else { return }
        for p in parts { var r = SeededRandom(seed &+ UInt64(p) &* 977); let bias = Float.random(in: -0.22...0.22, using: &r); set([p], states[Int((clamp(amount + bias * amount * (1 - amount) * 4) * Float(states.count - 1)).rounded())]) }
    }

    /// Battle damage: a few zones took the hits, the rest is scuffed.
    public mutating func randomize(_ seed: UInt64) {
        var r = SeededRandom(seed); state = [:]
        let groups = zones.isEmpty ? parts.map { [$0] } : zones.map(\.parts)
        for g in groups {
            let heat = Float.random(in: 0...1, using: &r)
            for p in g {
                let x = heat * 0.75 + Float.random(in: 0...0.45, using: &r)
                set([p], x > 1.1 ? .gone : x > 0.86 ? .wrecked : x > 0.55 ? .dented : x > 0.28 ? .worn : .intact)
            }
        }
    }
}
