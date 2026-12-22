import Foundation

/// Read-only view over parsed JSON. Every accessor is optional, so a malformed file can't crash a reader.
public struct JSON {
    public let raw: Any?
    public init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }
    public init(data: Data) throws { self.init(try JSONSerialization.jsonObject(with: data)) }
    // looked up in place: casting to [Any] or [String: Any] would copy the whole list each time, and a suit with 90 clips has tens of thousands of entries
    public subscript(_ k: String) -> JSON { JSON((raw as? NSDictionary)?[k]) }
    public subscript(_ i: Int) -> JSON { guard let a = raw as? NSArray, i >= 0, i < a.count else { return JSON(nil) }; return JSON(a[i]) }
    public var exists: Bool { raw != nil }
    public var string: String? { raw as? String }
    public var double: Double? { (raw as? NSNumber)?.doubleValue }
    public var float: Float? { double.map { Float($0) } }
    /// Whole numbers only, and only ones that fit: 1e300 or 3.5 as an index is a broken file, not a trap.
    public var int: Int? { double.flatMap { $0.isFinite && abs($0) < 9e15 && $0 == $0.rounded() ? Int($0) : nil } }
    public var bool: Bool? { (raw as? NSNumber)?.boolValue }
    public var array: [JSON]? { (raw as? [Any])?.map { JSON($0) } }
    public var list: [JSON] { array ?? [] }
    public var object: [String: JSON]? { (raw as? [String: Any])?.mapValues { JSON($0) } }
    public var strings: [String] { list.compactMap(\.string) }
    public var floats: [Float]? { (raw as? [Any])?.compactMap { ($0 as? NSNumber)?.floatValue } }
    public var v3: V3? { floats.flatMap { $0.count >= 3 ? V3($0[0], $0[1], $0[2]) : nil } }
    public var v4: V4? { floats.flatMap { $0.count >= 4 ? V4($0[0], $0[1], $0[2], $0[3]) : nil } }
}
