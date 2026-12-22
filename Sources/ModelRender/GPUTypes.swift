import ModelCore
import simd

// Mirrors of Shaders/1-Types.metal.
struct FrameU {
    var viewProj = M4.identity, view = M4.identity, invView = M4.identity
    var lightVP: (M4, M4, M4, M4) = (.identity, .identity, .identity, .identity)
    var lightDir: (V4, V4, V4, V4) = (.zero, .zero, .zero, .zero)
    var lightColor: (V4, V4, V4, V4) = (.zero, .zero, .zero, .zero)
    var camera = V4.zero, viewport = V4.zero, proj = V4.zero, light = V4.zero, floorPlane = V4.zero, center = V4.zero, accent = V4.zero
    var lampPos = V4.zero, lampDir = V4.zero, lampColor = V4.zero, flashPos = V4.zero, flashDir = V4.zero
    var bg0 = V4.zero, bg1 = V4.zero, look = V4.zero
}
struct DrawU { var model = M4.identity, normal = M4.identity, clip = V4(0, 0, 0, 1), fx = V4.zero, ids = SIMD4<UInt32>.zero }
struct MaterialU {
    var base = V4(1, 1, 1, 1), emissive = V4.zero, surface = V4.zero, alpha = V4.zero, flags = SIMD4<UInt32>.zero
    var uv: (V4, V4, V4, V4, V4, V4, V4, V4, V4, V4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
}
struct EnvU {
    var top = V4.zero, bottom = V4.zero, count = SIMD4<UInt32>.zero
    var center: (V4, V4, V4, V4, V4, V4, V4, V4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    var right: (V4, V4, V4, V4, V4, V4, V4, V4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    var up: (V4, V4, V4, V4, V4, V4, V4, V4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    var color: (V4, V4, V4, V4, V4, V4, V4, V4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
}
struct DeformU { var counts = SIMD4<UInt32>.zero, w0 = V4.zero, w1 = V4.zero, t0 = SIMD4<UInt32>.zero, t1 = SIMD4<UInt32>.zero }

/// Writes element i of a homogeneous tuple.
func setTuple<T, E>(_ t: inout T, _ i: Int, _ v: E) { withUnsafeMutableBytes(of: &t) { $0.bindMemory(to: E.self)[i] = v } }
