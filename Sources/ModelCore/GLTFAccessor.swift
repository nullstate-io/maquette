import Foundation

extension GLTFFile {
    struct Accessor { var count: Int, width: Int, type: Int, normalized: Bool }
    static let maxCount = 200_000_000

    func describe(_ i: Int) throws -> Accessor {
        let a = json["accessors"][i]
        let widths = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16]
        guard let n = a["count"].int, n >= 0, n < Self.maxCount, let w = widths[a["type"].string ?? ""], let t = a["componentType"].int, Self.size(t) > 0
        else { throw LoadError.broken("data table \(i) is not described properly") }
        return Accessor(count: n, width: w, type: t, normalized: a["normalized"].bool ?? false)
    }

    static func size(_ t: Int) -> Int { switch t { case 5120, 5121: 1; case 5122, 5123: 2; case 5125, 5126: 4; default: 0 } }

    /// Reads any accessor as floats, `width` per element, sparse overrides applied.
    func floats(_ i: Int, width: Int? = nil) throws -> [Float] {
        let a = try describe(i)
        if let width, a.width != width { throw LoadError.broken("data table \(i) has \(a.width) numbers per row, not \(width)") }
        var out = [Float](repeating: 0, count: a.count * a.width)
        let j = json["accessors"][i]
        if let v = j["bufferView"].int {
            try read(view: v, offset: j["byteOffset"].int ?? 0, a, table: i) { raw, stride, sz in
                out.withUnsafeMutableBufferPointer { o in
                    if a.type == 5126, stride == sz * a.width { memcpy(o.baseAddress!, raw, o.count * 4); return }
                    for e in 0..<a.count { let p = raw + e * stride; for c in 0..<a.width { o[e * a.width + c] = Self.number(p + c * sz, a.type, a.normalized) } }
                }
            }
        }
        if let n = j["sparse"]["count"].int, n > 0 {
            let s = j["sparse"]
            guard n <= a.count, let iv = s["indices"]["bufferView"].int, let it = s["indices"]["componentType"].int, [5121, 5123, 5125].contains(it), let vv = s["values"]["bufferView"].int
            else { throw LoadError.broken("data table \(i) has a bad patch list") }
            var at = [Int]()
            try read(view: iv, offset: s["indices"]["byteOffset"].int ?? 0, Accessor(count: n, width: 1, type: it, normalized: false), table: i) { raw, stride, _ in
                for e in 0..<n { at.append(Int(Self.integer(raw + e * stride, it))) }
            }
            guard at.allSatisfy({ $0 < a.count }) else { throw LoadError.broken("data table \(i) patches a row that doesn't exist") }
            try read(view: vv, offset: s["values"]["byteOffset"].int ?? 0, Accessor(count: n, width: a.width, type: a.type, normalized: a.normalized), table: i) { raw, stride, sz in
                for e in 0..<n { for c in 0..<a.width { out[at[e] * a.width + c] = Self.number(raw + e * stride + c * sz, a.type, a.normalized) } }
            }
        }
        return out
    }

    func integers(_ i: Int) throws -> (values: [UInt32], width: Int) {
        let a = try describe(i)
        guard [5121, 5123, 5125].contains(a.type) else { throw LoadError.broken("data table \(i) should hold whole numbers") }
        var out = [UInt32](repeating: 0, count: a.count * a.width)
        guard let v = json["accessors"][i]["bufferView"].int else { return (out, a.width) }
        try read(view: v, offset: json["accessors"][i]["byteOffset"].int ?? 0, a, table: i) { raw, stride, sz in
            out.withUnsafeMutableBufferPointer { o in
                if a.type == 5125, stride == 4 * a.width { memcpy(o.baseAddress!, raw, o.count * 4); return }
                for e in 0..<a.count { for c in 0..<a.width { o[e * a.width + c] = Self.integer(raw + e * stride + c * sz, a.type) } }
            }
        }
        return (out, a.width)
    }

    private func read(view v: Int, offset: Int, _ a: Accessor, table: Int, _ body: (UnsafeRawPointer, Int, Int) -> Void) throws {
        guard a.count > 0 else { return }
        let (d, st) = try view(v), sz = Self.size(a.type), stride = st > 0 ? st : sz * a.width
        guard offset >= 0, stride >= sz * a.width, stride <= 4096, offset + stride * (a.count - 1) + sz * a.width <= d.count else { throw LoadError.broken("data table \(table) runs past the end") }
        d.withUnsafeBytes { body($0.baseAddress! + offset, stride, sz) }
    }

    private static func integer(_ p: UnsafeRawPointer, _ t: Int) -> UInt32 {
        switch t { case 5121: UInt32(p.loadUnaligned(as: UInt8.self)); case 5123: UInt32(p.loadUnaligned(as: UInt16.self)); default: p.loadUnaligned(as: UInt32.self) }
    }

    private static func number(_ p: UnsafeRawPointer, _ t: Int, _ norm: Bool) -> Float {
        switch t {
        case 5120: let x = Float(p.loadUnaligned(as: Int8.self)); return norm ? max(x / 127, -1) : x
        case 5121: let x = Float(p.loadUnaligned(as: UInt8.self)); return norm ? x / 255 : x
        case 5122: let x = Float(p.loadUnaligned(as: Int16.self)); return norm ? max(x / 32767, -1) : x
        case 5123: let x = Float(p.loadUnaligned(as: UInt16.self)); return norm ? x / 65535 : x
        case 5125: return Float(p.loadUnaligned(as: UInt32.self))
        default: return p.loadUnaligned(as: Float.self)
        }
    }
}
