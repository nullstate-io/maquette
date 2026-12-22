import Foundation
import simd

/// What the renderer draws for one part this frame.
public struct DrawItem {
    public var part: Int
    public var model: M4                       // skinned parts are already posed, so this only carries offsets
    public var weights: [Float] = []
    public var damage = DamageState.intact     // which twin of its materials to use
    public var dissolve: Float = 0             // 1 invisible ... 0 solid
    public var clip = V4(0, 0, 0, 1)           // keeps dot(clip, position) >= 0, in the mesh's own space
    public var ghost: Float = 0
    public var highlight: Float = 0
    public var selected = false
    public var bounds = Bounds()               // in world space, generous for skinned parts
}

/// A loaded model with everything the viewer can do to it. No drawing and no UI in here.
public final class ModelScene {
    public let asset: ModelAsset
    public let parts: [Part]
    public let player: Player
    public let poser: RigPoser?
    public let assembly: Assembly?
    public let helmetNode: Int?
    public var damage: Damage
    public private(set) var explodeOffsets: [V3]?
    /// What each damage state does, from the file's own table when it has one.
    public let looks: [DamageState: SetpieceExtras.StateLook]
    /// Per state, the material that stands in for a part's own: "<set>_worn", "<set>_damaged".
    public let damagedMaterials: [DamageState: [Int: Int]]
    /// A lamp takes no damage of its own: it goes when the plate it is bolted to goes.
    public let carriers: [Int: Int]
    public func material(_ m: Int, _ d: DamageState) -> Int { damagedMaterials[d]?[m] ?? m }

    // state the viewer sets
    public var hidden: Set<Int> = [], isolated: Set<Int> = [], ghostRest = false
    public var selected: Set<Int> = [], hovered: Int?
    public var explode: Float = 0
    public var assemblyTime: Float = .infinity
    public var helmetOff: Float = 0            // 0 on ... 1 standing on the floor beside the wearer
    public var showProp: String?               // forces a prop into the hands

    // results of the last update
    public private(set) var world: [M4]
    public private(set) var local: [TRS]
    public private(set) var jointMatrices: [M4] = []
    public private(set) var skinOffsets: [Int] = []
    public private(set) var items: [DrawItem] = []
    public private(set) var updates = 0        // counts calls to update(), so the renderer knows what it can keep

    public init(_ a: ModelAsset) {
        let list = PartList.build(a)
        asset = a; parts = list; player = Player(a); poser = Rig.build(a).map { RigPoser(a, $0) }
        assembly = Assembly(a, list); looks = a.setpiece.flatMap { $0.states.isEmpty ? nil : $0.states } ?? SetpieceExtras.StateLook.usual
        damage = Damage(list, states: DamageState.allCases.filter { [looks] d in d == .intact || looks[d] != nil || (d == .gone && looks[.wrecked] != nil) })
        helmetNode = a.setpiece?.helmet.flatMap { a.nodeByName[$0] }.flatMap { n in list.contains { $0.inHelmet } ? n : nil }
        var bolted: [Int: Int] = [:]
        for p in list where !p.takesDamage && p.wreckOf == nil && p.base.lowercased().contains("lamp") {
            var best = Float.infinity
            for q in list where q.takesDamage && q.wreckOf == nil && q.group == p.group {
                let lo = q.bounds.lo, hi = q.bounds.hi, c = p.center, size = simd_length(hi - lo)
                if size < best, c.x >= lo.x, c.y >= lo.y, c.z >= lo.z, c.x <= hi.x, c.y <= hi.y, c.z <= hi.z { best = size; bolted[p.id] = q.id }
            }
        }
        carriers = bolted
        let names = Dictionary(a.materials.enumerated().map { ($1.name, $0) }, uniquingKeysWith: { x, _ in x })
        func twins(_ ends: [String]) -> [Int: Int] { Dictionary(uniqueKeysWithValues: a.materials.enumerated().compactMap { i, m in ends.lazy.compactMap { names[m.name + $0] }.first.map { (i, $0) } }) }
        damagedMaterials = looks.mapValues { $0.material.isEmpty ? [:] : twins([$0.material, "_damaged"]) }   // older files have no "_worn"
        hidden = Set(list.filter { $0.wreckOf == nil && a.nodes[$0.node].hidden }.map(\.id))
        world = a.restWorld; local = a.nodes.map(\.rest)
        update()
    }

    public var visibleParts: [Part] { parts.filter { $0.wreckOf == nil } }
    /// The model itself: no wrecked stand-ins, nothing it holds.
    public var ownParts: [Part] { parts.filter { $0.wreckOf == nil && $0.prop == nil } }
    public var canExplode: Bool { ownParts.count > 1 }
    public var props: [String] { Array(Set(parts.compactMap(\.prop))).sorted() }
    /// Slow for big models, so the viewer calls it off the main thread.
    public func makeExplodeOffsets() -> [V3] { Explode.offsets(asset, parts) }
    public func setExplodeOffsets(_ o: [V3]) { if o.count == parts.count { explodeOffsets = o } }
    /// How much of each prop is there, 0...1: a forced one, or what the clips say.
    public var inHand: [String: Float] { showProp.map { [$0: 1] } ?? player.props }
    public var activeProp: String? { inHand.filter { $0.value > 0.001 }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }

    /// Works out the pose and what to draw.
    public func update() {
        updates += 1
        var (l, weights) = player.pose()
        let there = inHand, prop = activeProp
        poser?.prop = poser?.props.first { $0.name == prop }; poser?.poseHoldsProp = showProp == nil || player.entry?.prop == prop
        world = poser?.apply(&l) ?? asset.worldMatrices(l)
        local = l
        jointMatrices.removeAll(keepingCapacity: true); skinOffsets.removeAll(keepingCapacity: true)
        for s in asset.skins { skinOffsets.append(jointMatrices.count); for (j, b) in zip(s.joints, s.inverseBind) { jointMatrices.append(world[j] * b) } }
        let lift = helmetTransform()
        items.removeAll(keepingCapacity: true)
        let whole = assemblyTime >= (assembly?.duration ?? 0) - 0.39
        for p in parts {
            let presence = p.prop.map { there[$0] ?? 0 } ?? 1
            if presence <= 0.001 { continue }
            let owner = p.wreckOf.map { $0 } ?? p.id
            if owner < 0 { continue }
            let state = damage[owner], look = looks[state], wrecked = look?.wrecked == true
            if p.wreckOf != nil ? !wrecked : (state == .gone || (wrecked && p.wreck != nil)) { continue }
            if let c = carriers[owner], damage[c] == .gone { continue }
            if hidden.contains(owner) { continue }
            let outside = !isolated.isEmpty && !isolated.contains(owner)
            if outside && !ghostRest { continue }
            let node = asset.nodes[p.node], skinned = node.skin >= 0, rest = asset.restWorld[p.node]
            var o = M4.identity, item = DrawItem(part: p.id, model: .identity)
            if explode > 0, let e = explodeOffsets { o = M4(translation: e[p.id] * smoother(explode)) }
            var halves: (V4, V3)?
            if !whole, let a = assembly {
                guard let r = a.arrival(parts[owner], at: assemblyTime) else { continue }
                o *= r.offset; item.dissolve = r.dissolve
                if r.open > 0 { var n = V3(); n[r.splitAxis] = 1; halves = (V4(n, -r.splitAt), n * r.splitWidth) }
            }
            item.model = skinned ? o : world[p.node] * rest.inverse * o * rest
            if p.inHelmet, let lift { item.model = lift * item.model }
            item.weights = weights[p.node] ?? (node.weights.isEmpty ? asset.meshes[p.mesh].morphWeights : node.weights)
            if state != .intact, p.wreckOf == nil {
                item.damage = state
                if let d = look?.dent, d > 0 { for m in p.dents where item.weights.indices.contains(m) { item.weights[m] = d } }
            }
            item.dissolve = max(item.dissolve, 1 - presence)
            item.ghost = outside ? 1 : 0
            item.selected = selected.contains(owner); item.highlight = hovered == owner ? 1 : 0
            item.bounds = skinned ? skinnedBounds(p, o) : asset.meshes[p.mesh].bounds.transformed(item.model)
            if let (plane, shift) = halves {
                // the shell arrives as two halves: the same mesh twice, each keeping one side
                let toLocal = skinned ? M4.identity : rest, back = skinned ? M4.identity : rest.inverse
                for s in [Float(1), -1] {
                    var h = item; h.clip = toLocal.transpose * (plane * s)
                    h.model = item.model * back * M4(translation: shift * s) * (skinned ? .identity : rest); items.append(h)
                }
            } else { items.append(item) }
        }
    }

    private func skinnedBounds(_ p: Part, _ o: M4) -> Bounds {
        let s = asset.nodes[p.node].skin; var b = Bounds()
        let r = p.bounds.radius
        for j in asset.skins[s].joints { b.add(world[j].translation) }
        guard !b.isEmpty else { return p.bounds.transformed(o) }
        b.lo -= V3(repeating: r); b.hi += V3(repeating: r)
        return b.transformed(o)
    }

    /// The helmet leaves as one object: straight up off the head, then over to a spot on the floor.
    private func helmetTransform() -> M4? {
        guard let h = helmetNode, helmetOff > 0.0001 else { return nil }
        let now = world[h], rest = asset.restWorld[h]
        let box = parts.filter(\.inHelmet).reduce(into: Bounds()) { $0.add($1.bounds) }
        let size = asset.restBounds.size.y
        let up = smoothstep(helmetOff / 0.4), over = smoothstep((helmetOff - 0.3) / 0.7)
        // standing on the floor, clear of the wearer's left foot
        let placed = M4(translation: V3(size * 0.40 - box.center.x, asset.restBounds.lo.y - box.lo.y, size * 0.17 - box.center.z)) * rest
        let turn = Quat(angle: 0.5 * over, axis: V3(0, 1, 0)), lifted = V3(0, size * 0.17 * up * (1 - over), 0)
        let arc = V3(0, sin(.pi * over) * size * 0.08, 0)
        let p = (now.translation + lifted) * (1 - over) + placed.translation * over + arc
        let goal = M4(translation: p) * M4(now.rotation.blended(to: turn * rest.rotation, over))
        let plain = M4(translation: now.translation) * M4(now.rotation)
        // turn about the helmet's own middle on the floor, not about the neck joint
        let c = box.center - rest.translation, slip = over > 0 ? (c - turn.act(c)) * over * V3(1, 0, 1) : V3()
        return M4(translation: slip) * goal * plain.inverse
    }

    /// World-space box of what is on show.
    /// The model as it stands at rest, without props or wrecked stand-ins: what "show all" frames.
    public private(set) lazy var homeBounds: Bounds = { let b = parts.filter { $0.wreckOf == nil && $0.prop == nil }.reduce(into: Bounds()) { $0.add($1.bounds) }; return b.isEmpty ? asset.restBounds : b }()
    public var bounds: Bounds { items.reduce(into: Bounds()) { if $1.ghost < 1 { $0.add($1.bounds) } } }
    public func bounds(of ids: Set<Int>) -> Bounds { items.reduce(into: Bounds()) { if ids.contains($1.part) || ids.contains(parts[$1.part].wreckOf ?? -9) { $0.add($1.bounds) } } }

    /// Muzzle of the weapon in hand: a node called so, the extras' point, or the far end of the prop.
    public var muzzle: (position: V3, direction: V3)? {
        if let n = asset.nodes.firstIndex(where: { $0.name.lowercased().contains("muzzle") && $0.mesh < 0 }) { let w = world[n]; return (w.translation, w.rotation.act(V3(0, 0, 1))) }
        guard let q = activeProp, let p = parts.filter({ $0.prop == q }).max(by: { $0.bounds.radius < $1.bounds.radius }) else { return nil }
        let w = world[p.node], b = parts.filter { $0.prop == q }.reduce(into: Bounds()) { $0.add(asset.meshes[$1.mesh].bounds.transformed(w.inverse * world[$1.node])) }
        if let m = asset.setpiece?.props[q]["muzzle"].v3?.fromPythonAxes { return (w.point(m), w.direction(V3(0, 0, 1)).unit) }
        let s = b.size; var d = V3(); let ax = s.x > s.y && s.x > s.z ? 0 : s.y > s.z ? 1 : 2; d[ax] = 1
        // the grip sits near the origin, so the muzzle is the end farther from it
        if abs(b.lo[ax]) > abs(b.hi[ax]) { d = -d }
        var e = b.center; e[ax] = d[ax] > 0 ? b.hi[ax] : b.lo[ax]
        return (w.point(e), w.direction(d).unit)
    }
}
