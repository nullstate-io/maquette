import Foundation
import simd

/// One vertex as the GPU reads it: 64 bytes, all scalars, so Swift and Metal agree on the layout.
public struct Vertex {
    public var px: Float = 0, py: Float = 0, pz: Float = 0
    public var nx: Float = 0, ny: Float = 0, nz: Float = 0
    public var tx: Float = 0, ty: Float = 0, tz: Float = 0, tw: Float = 0
    public var u: Float = 0, v: Float = 0, u1: Float = 0, v1: Float = 0
    public var color: UInt32 = 0xFFFF_FFFF
    public var pad: UInt32 = 0
    public init() {}
    public var position: V3 { get { V3(px, py, pz) } set { px = newValue.x; py = newValue.y; pz = newValue.z } }
    public var normal: V3 { get { V3(nx, ny, nz) } set { nx = newValue.x; ny = newValue.y; nz = newValue.z } }
    public var tangent: V4 { get { V4(tx, ty, tz, tw) } set { tx = newValue.x; ty = newValue.y; tz = newValue.z; tw = newValue.w } }
}

public struct SkinVertex {
    public var joints: SIMD4<UInt16> = .zero
    public var weights: V4 = .zero
    public init() {}
}

public struct MorphTarget {
    public var positions: [V3] = [], normals: [V3] = []
    public init() {}
}

public struct Primitive {
    public var vertices: [Vertex] = []
    public var indices: [UInt32] = []
    public var material: Int = -1
    public var skin: [SkinVertex] = []        // empty when the primitive has no weights
    public var morphs: [MorphTarget] = []
    public var hasUV = false
    public var bounds = Bounds()
    public init() {}
    public var triangleCount: Int { indices.count / 3 }
}

public struct Mesh {
    public var name = ""
    public var primitives: [Primitive] = []
    public var morphNames: [String] = []
    public var morphWeights: [Float] = []
    public init() {}
    public var bounds: Bounds { primitives.reduce(into: Bounds()) { $0.add($1.bounds) } }
    public var triangleCount: Int { primitives.reduce(0) { $0 + $1.triangleCount } }
}

public struct TextureRef: Equatable {
    public var image: Int
    public var uvSet = 0
    public var offset = V2(0, 0), scale = V2(1, 1), rotation: Float = 0
    public init(image: Int) { self.image = image }
}

public struct Material {
    public enum Alpha: Int { case opaque, mask, blend }
    public var name = ""
    public var baseColor = V4(0.72, 0.72, 0.70, 1)
    public var metallic: Float = 0, roughness: Float = 0.55
    public var emissive = V3()                 // strength already multiplied in
    public var normalScale: Float = 1, occlusionStrength: Float = 1
    public var alpha = Alpha.opaque, cutoff: Float = 0.5
    public var doubleSided = false, unlit = false
    public var baseTexture: TextureRef?, mrTexture: TextureRef?, normalTexture: TextureRef?
    public var occlusionTexture: TextureRef?, emissiveTexture: TextureRef?
    public init() {}
    public var hasTextures: Bool { baseTexture != nil || mrTexture != nil || normalTexture != nil }
}

/// A picture that is still encoded: it is decoded when the GPU needs it.
public struct ImageSource {
    public enum Content { case data(Data), file(URL) }
    public var name = ""
    public var content: Content
    public init(name: String, content: Content) { self.name = name; self.content = content }
    public var data: Data? { switch content { case .data(let d): d; case .file(let u): try? Data(contentsOf: u, options: .mappedIfSafe) } }
}

public struct Node {
    public var name = ""
    public var parent = -1
    public var children: [Int] = []
    public var rest = TRS()
    public var mesh = -1, skin = -1
    public var weights: [Float] = []
    public var hidden = false                  // the file switches it off (KHR_node_visibility, extras.hidden)
    public init() {}
}

public struct Skin {
    public var joints: [Int] = []
    public var inverseBind: [M4] = []
    public init() {}
}

public struct Channel {
    public enum Path { case translation, rotation, scale, weights }
    public enum Interpolation { case linear, step, cubic }
    public var node: Int
    public var path: Path
    public var interpolation: Interpolation
    public var times: [Float]
    public var values: [Float]                 // flat; cubic holds in-tangent, value, out-tangent per key
    public var width: Int
}

public struct Animation {
    public var name = ""
    public var channels: [Channel] = []
    public var duration: Float = 0
    public init() {}
}

public final class ModelAsset {
    public var name = ""
    public var url: URL?
    public var nodes: [Node] = []
    public var roots: [Int] = []
    public var meshes: [Mesh] = []
    public var materials: [Material] = []
    public var images: [ImageSource] = []
    public var skins: [Skin] = []
    public var animations: [Animation] = []
    public var setpiece: SetpieceExtras?
    public var notes: [String] = []            // things that were skipped while loading, in plain words
    public var order: [Int] = []               // nodes, parents before children
    public init() {}

    public var triangleCount: Int { nodes.reduce(0) { $0 + ($1.mesh >= 0 ? meshes[$1.mesh].triangleCount : 0) } }
    public var vertexCount: Int { meshes.reduce(0) { $0 + $1.primitives.reduce(0) { $0 + $1.vertices.count } } }
    public private(set) var restWorld: [M4] = []
    public private(set) var nodeByName: [String: Int] = [:]
    public private(set) var restBounds = Bounds()

    /// Checks the tree and works out rest positions. Call once after filling the model.
    public func finish() throws {
        var state = [UInt8](repeating: 0, count: nodes.count)
        order = []; order.reserveCapacity(nodes.count)
        for i in nodes.indices { nodes[i].parent = -1 }
        for i in nodes.indices { for c in nodes[i].children {
            guard nodes[c].parent == -1, c != i else { throw LoadError.broken("part \(c) hangs from two parents") }
            nodes[c].parent = i
        } }
        var stack = Array(nodes.indices.filter { nodes[$0].parent < 0 }.reversed())
        while let n = stack.popLast() { state[n] = 1; order.append(n); stack.append(contentsOf: nodes[n].children.reversed()) }
        guard order.count == nodes.count else { throw LoadError.broken("the parts form a loop") }
        restWorld = worldMatrices(nodes.map(\.rest))
        nodeByName = [:]
        for (i, n) in nodes.enumerated() where !n.name.isEmpty && nodeByName[n.name] == nil { nodeByName[n.name] = i }
        restBounds = Bounds()
        for (i, n) in nodes.enumerated() where n.mesh >= 0 { restBounds.add(meshes[n.mesh].bounds.transformed(n.skin >= 0 ? skinRestMatrix(n.skin) : restWorld[i])) }
    }

    /// Stands a model up that was made with z as its height (common in STL and OBJ files).
    public func standUp() throws {
        var n = Node(); n.name = "stand_up"; n.children = nodes.indices.filter { nodes[$0].parent < 0 }; n.rest.r = Quat(angle: -.pi / 2, axis: V3(1, 0, 0))
        roots = [nodes.count]; nodes.append(n); try finish()
    }

    /// Skinned meshes are placed by their joints; at rest that is usually close to identity.
    public func skinRestMatrix(_ s: Int) -> M4 {
        guard let j = skins[s].joints.first, let b = skins[s].inverseBind.first else { return .identity }
        return restWorld[j] * b
    }

    public func worldMatrices(_ local: [TRS]) -> [M4] {
        var w = [M4](repeating: .identity, count: nodes.count)
        for i in order { let m = local[i].matrix; w[i] = nodes[i].parent >= 0 ? w[nodes[i].parent] * m : m }
        return w
    }
}

public enum LoadError: LocalizedError, Equatable {
    case unreadable(String), notThisFormat(String), broken(String), needs(String), empty
    public var errorDescription: String? {
        switch self {
        case .unreadable(let s): "The file can't be read: \(s)."
        case .notThisFormat(let s): "This doesn't look like a \(s) file."
        case .broken(let s): "The file is damaged: \(s)."
        case .needs(let s): "The file uses \(s), which isn't supported yet."
        case .empty: "The file has no surfaces to show."
        }
    }
}
