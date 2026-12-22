import Foundation
import simd

/// One thing you can click: a node with a mesh.
public struct Part: Identifiable {
    public var id: Int                         // place in the list, also the number the renderer writes for picking
    public var node: Int, mesh: Int
    public var name: String, base: String, side: String
    public var title: String, group: String
    public var zone: String?
    public var center = V3(), bounds = Bounds()       // at rest, in model space
    public var triangles = 0
    public var prop: String?                   // "rifle": shown only while a clip or the user calls for it
    public var wreckOf: Int?                   // this is the wrecked version of that part
    public var wreck: Int?                     // and the other way round
    public var morph: Int?                     // shape that bends it into its dented form
    public var takesDamage = false
    public var dents: [Int] = []               // morph targets that dent it
    public var inHelmet = false
}

public enum PartList {
    public static func build(_ m: ModelAsset) -> [Part] {
        let x = m.setpiece
        var parts: [Part] = []
        var helmetNodes = Set<Int>()
        if let h = x?.helmet, let n = m.nodeByName[h] { var s = [n]; while let k = s.popLast() { helmetNodes.insert(k); s.append(contentsOf: m.nodes[k].children) } }
        // in one-piece skinned files the helmet meshes don't hang from the joint: they say so by name or by what moves them
        func onHelmet(_ i: Int) -> Bool {
            let n = m.nodes[i]; if helmetNodes.contains(i) { return true }; guard !helmetNodes.isEmpty, n.skin >= 0, n.mesh >= 0 else { return false }
            if n.name.lowercased().split(separator: "_").contains("helmet") { return true }
            let on = Set(m.skins[n.skin].joints.indices.filter { helmetNodes.contains(m.skins[n.skin].joints[$0]) }); guard !on.isEmpty else { return false }
            return m.meshes[n.mesh].primitives.allSatisfy { p in !p.skin.isEmpty && p.skin.allSatisfy { v in (0..<4).allSatisfy { v.weights[$0] < 0.01 || on.contains(Int(v.joints[$0])) } } }
        }
        // zones name parts with or without their side
        var zoneOf: [String: [String]] = [:]
        for (z, names) in x?.zones ?? [:] { for n in names { zoneOf[n, default: []].append(z) } }
        func zone(_ n: String, _ base: String, _ side: String) -> String? {
            if let z = zoneOf[n]?.first { return z }
            guard let zs = zoneOf[base]?.sorted() else { return nil }
            return zs.first { side.isEmpty || $0.hasSuffix("_" + side.prefix(1)) || $0.hasSuffix(side) } ?? zs.first { !$0.hasSuffix("_l") && !$0.hasSuffix("_r") }
        }
        let ends = Set((x?.states ?? [:]).values.map(\.material)).subtracting([""]), names = Set(m.materials.map(\.name)), twinned = names.filter { n in ends.contains { names.contains(n + $0) } }
        for i in m.order where m.nodes[i].mesh >= 0 && !m.meshes[m.nodes[i].mesh].primitives.isEmpty {
            let node = m.nodes[i], name = node.name.isEmpty ? "part_\(parts.count + 1)" : node.name
            let mesh = m.meshes[node.mesh], isWreck = name.contains("__wrecked")
            let (base, side) = Naming.split(name.replacingOccurrences(of: "__wrecked", with: ""))
            var p = Part(id: parts.count, node: i, mesh: node.mesh, name: name, base: base, side: side, title: "", group: "")
            p.bounds = mesh.bounds.transformed(node.skin >= 0 ? m.skinRestMatrix(node.skin) : m.restWorld[i]); p.center = p.bounds.center
            p.triangles = mesh.triangleCount; p.zone = zone(name, base, side); p.inHelmet = onHelmet(i)
            if base.hasPrefix("prop_") { p.prop = base.split(separator: "_").dropFirst().first.map(String.init) }
            let d = x?.damage[name] ?? x?.damage[base]
            if let d, !isWreck {
                p.morph = d.morph.flatMap { mesh.morphNames.firstIndex(of: $0) } ?? d.morphIndex.flatMap { mesh.morphNames.indices.contains($0) ? $0 : nil }
            }
            p.takesDamage = d != nil || p.zone != nil; p.dents = p.morph.map { [$0] } ?? []
            // merged files name no plates: what has a damaged material takes damage, with every dent it carries
            if d == nil, !isWreck, p.prop == nil, x?.damage.isEmpty == true, mesh.primitives.contains(where: { $0.material >= 0 && twinned.contains(m.materials[$0.material].name) }) {
                p.takesDamage = true; p.dents = mesh.morphNames.indices.filter { mesh.morphNames[$0].hasPrefix("dent") }
            }
            if isWreck { p.wreckOf = -1 }
            parts.append(p)
        }
        // wrecks point at the part they replace
        let index = Dictionary(parts.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })
        for i in parts.indices where parts[i].wreckOf != nil {
            let (b, s) = (parts[i].base, parts[i].side)
            let owner = [parts[i].name.replacingOccurrences(of: "__wrecked", with: ""), s + "_" + b, b + "_" + s, b].compactMap { index[$0] }.first
            parts[i].wreckOf = owner ?? -1
            if let o = owner { parts[o].wreck = i }
        }
        for i in parts.indices where parts[i].wreck == nil && parts[i].wreckOf == nil {
            if let w = (x?.damage[parts[i].name] ?? x?.damage[parts[i].base])?.wrecked, let k = index[w] { parts[i].wreck = k; parts[k].wreckOf = i }
        }
        groups(&parts, m)
        return parts
    }

    /// Groups: the extras' areas, else the first word of the names when that makes sense, else the parent part.
    private static func groups(_ parts: inout [Part], _ m: ModelAsset) {
        let areas = m.setpiece?.areas ?? [:]
        let heads = Dictionary(grouping: parts.filter { $0.wreckOf == nil }) { $0.base.split(separator: "_").first.map(String.init) ?? "" }
        let byName = parts.count >= 12 && heads.count >= 2 && heads.count * 3 <= parts.count
        // a rifle on its own is the model, not something in a hand
        if parts.allSatisfy({ $0.prop != nil }) { for i in parts.indices { parts[i].prop = nil } }
        for i in parts.indices {
            let h = parts[i].base.split(separator: "_").first.map(String.init) ?? ""
            if parts[i].prop != nil { parts[i].group = "Props" }
            else if let a = areas[h] { parts[i].group = a }
            else if byName { parts[i].group = Naming.pretty(h) }
            else { let p = m.nodes[parts[i].node].parent; parts[i].group = p >= 0 && !m.nodes[p].name.isEmpty && m.nodes[p].parent >= 0 ? Naming.pretty(m.nodes[p].name) : "Parts" }
            parts[i].title = Naming.partTitle(parts[i].name.replacingOccurrences(of: "__wrecked", with: ""), group: parts[i].group)
        }
    }
}
