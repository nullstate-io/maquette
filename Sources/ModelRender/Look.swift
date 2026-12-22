import Foundation
import ModelCore
import simd

/// A lighting setup: soft boxes for reflections, three lights with shadows, a background. The numbers come from the web viewer's stage.
public struct Look: Identifiable, Equatable {
    struct Box: Equatable { var az: Float, el: Float, dist: Float, w: Float, h: Float, color: UInt32, k: Float }
    struct Light: Equatable { var az: Float, el: Float, color: UInt32, k: Float, soft: Float }
    public let id: String, title: String
    let bg: (UInt32, UInt32), amb: (UInt32, UInt32)
    let exposure: Float, contrast: Float, floor: Float
    let boxes: [Box], lights: [Light]
    public static func == (a: Look, b: Look) -> Bool { a.id == b.id }
    /// Light behind the model: text and lines drawn over it should be dark.
    public var isBright: Bool { let c = Look.display(bg.0); return c.x + c.y + c.z > 1.5 }

    static func display(_ h: UInt32) -> V3 { V3(Float(h >> 16 & 255), Float(h >> 8 & 255), Float(h & 255)) / 255 }
    static func linear(_ h: UInt32) -> V3 { let c = display(h); return V3(f(c.x), f(c.y), f(c.z)); func f(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) } }
    /// Azimuth from the front toward the wearer's left, elevation up; degrees.
    static func direction(_ az: Float, _ el: Float) -> V3 { let a = az * .pi / 180, e = el * .pi / 180; return V3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) }

    public static let all: [Look] = [
        Look(id: "studio", title: "Studio", bg: (0x2b2c2e, 0x101112), amb: (0x2a2b2e, 0x0b0a0a), exposure: 1, contrast: 1, floor: 1,
             boxes: [.init(az: -78, el: 18, dist: 4, w: 1.5, h: 4.6, color: 0xfff6ec, k: 11), .init(az: 72, el: 14, dist: 4, w: 1.1, h: 4.6, color: 0xeaf0ff, k: 9), .init(az: -28, el: 62, dist: 4, w: 2.6, h: 1.8, color: 0xfff4e6, k: 6), .init(az: 168, el: 38, dist: 4, w: 2.6, h: 1.4, color: 0xe8efff, k: 8), .init(az: 128, el: 10, dist: 4, w: 0.5, h: 4, color: 0xdfe8ff, k: 9), .init(az: -140, el: 12, dist: 4, w: 0.6, h: 4, color: 0xfff0dd, k: 7)],
             lights: [.init(az: -42, el: 48, color: 0xfff1e0, k: 2.6, soft: 0.16), .init(az: 70, el: 22, color: 0xdfe8ff, k: 1.1, soft: 0.2), .init(az: 165, el: 40, color: 0xe8efff, k: 1.8, soft: 0.15)]),
        Look(id: "sheet", title: "Sheet", bg: (0xffffff, 0xffffff), amb: (0x4a4848, 0x2a2827), exposure: 1.05, contrast: 1.07, floor: 0.55,
             boxes: [.init(az: -84, el: 24, dist: 2.6, w: 0.9, h: 3, color: 0xfffdfb, k: 10.4), .init(az: 100, el: 15, dist: 2.6, w: 0.8, h: 3, color: 0xfffdfb, k: 8.5), .init(az: -30, el: 46, dist: 3.2, w: 2.2, h: 1.6, color: 0xfffdfb, k: 6), .init(az: 170, el: 60, dist: 3, w: 2, h: 1, color: 0xffffff, k: 8), .init(az: -8, el: -20, dist: 3.2, w: 2.2, h: 1.4, color: 0xfffbf8, k: 4.5), .init(az: 0, el: -14, dist: 3.4, w: 3.2, h: 2.2, color: 0xfffbf8, k: 1.1), .init(az: 0, el: -32, dist: 2.2, w: 1.8, h: 0.6, color: 0xfffbf8, k: 3.5)],
             lights: [.init(az: -34, el: 46, color: 0xfffaf5, k: 1.6, soft: 0.2), .init(az: 84, el: 18, color: 0xfffaf5, k: 0.9, soft: 0.22), .init(az: -84, el: 24, color: 0xfffaf5, k: 1.0, soft: 0.22)]),
        Look(id: "overcast", title: "Overcast", bg: (0xa9adb0, 0x7f8386), amb: (0xc9d0d6, 0x4c4740), exposure: 0.85, contrast: 1, floor: 1,
             boxes: [.init(az: 0, el: 88, dist: 4, w: 6, h: 6, color: 0xe8f0f8, k: 2.4), .init(az: -60, el: 30, dist: 4, w: 3, h: 3, color: 0xffffff, k: 1.4)],
             lights: [.init(az: -50, el: 58, color: 0xfffaf0, k: 1.5, soft: 0.4), .init(az: 60, el: 40, color: 0xdfe8f2, k: 0.6, soft: 0.4), .init(az: 170, el: 40, color: 0xdfe8f2, k: 0.7, soft: 0.4)]),
        Look(id: "workshop", title: "Workshop", bg: (0x2b241d, 0x0f0c0a), amb: (0x3a2c1e, 0x120d08), exposure: 1, contrast: 1, floor: 1,
             boxes: [.init(az: -35, el: 68, dist: 3.4, w: 3.2, h: 0.5, color: 0xffd9a0, k: 20), .init(az: 30, el: 68, dist: 3.4, w: 3.2, h: 0.5, color: 0xffd9a0, k: 16), .init(az: 100, el: 10, dist: 4, w: 0.9, h: 3, color: 0xffb070, k: 6), .init(az: -110, el: 15, dist: 4, w: 1, h: 3, color: 0x9fc0ff, k: 4), .init(az: 178, el: 40, dist: 4, w: 2, h: 1, color: 0xffc58a, k: 8)],
             lights: [.init(az: -25, el: 62, color: 0xffd8a4, k: 2.8, soft: 0.12), .init(az: 80, el: 18, color: 0xffb980, k: 1.0, soft: 0.16), .init(az: -150, el: 35, color: 0x9fc0ff, k: 1.5, soft: 0.12)]),
        Look(id: "night", title: "Night", bg: (0x151a21, 0x07090b), amb: (0x465466, 0x1b2027), exposure: 2.7, contrast: 1, floor: 0.8,
             boxes: [.init(az: 150, el: 24, dist: 4, w: 0.7, h: 4.5, color: 0x8fb4ff, k: 9), .init(az: -128, el: 24, dist: 4, w: 0.5, h: 4.5, color: 0x9ab8e8, k: 8), .init(az: -60, el: 40, dist: 4, w: 2.2, h: 2.4, color: 0xa8bbdc, k: 1.5), .init(az: 50, el: 20, dist: 4, w: 1.2, h: 3, color: 0xb8c4d8, k: 0.9)],
             lights: [.init(az: -55, el: 55, color: 0xa9bde0, k: 1.6, soft: 0.25), .init(az: 120, el: 28, color: 0x86aaff, k: 0.9, soft: 0.15), .init(az: -140, el: 32, color: 0x9cbcff, k: 1.4, soft: 0.12)]),
    ]
    public static func named(_ id: String) -> Look { all.first { $0.id == id } ?? all[0] }

    var environment: EnvU {
        var e = EnvU(); e.top = V4(Self.linear(amb.0), 1); e.bottom = V4(Self.linear(amb.1), 1); e.count.x = UInt32(min(8, boxes.count))
        for (i, b) in boxes.prefix(8).enumerated() {
            let n = Self.direction(b.az, b.el), r = simd_cross(V3(0, 1, 0), n).unit, u = simd_cross(n, r)
            setTuple(&e.center, i, V4(n * b.dist, 0)); setTuple(&e.right, i, V4(r, b.w / 2)); setTuple(&e.up, i, V4(u, b.h / 2)); setTuple(&e.color, i, V4(Self.linear(b.color) * b.k, 1))
        }
        return e
    }
}
