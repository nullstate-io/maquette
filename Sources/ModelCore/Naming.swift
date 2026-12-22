import Foundation

public enum Naming {
    /// "left_abdomen_hose" or "abdomen_hose_left" -> ("abdomen_hose", "left")
    public static func split(_ n: String) -> (base: String, side: String) {
        for s in ["left", "right"] {
            if n.hasPrefix(s + "_") { return (String(n.dropFirst(s.count + 1)), s) }
            if n.hasSuffix("_" + s) { return (String(n.dropLast(s.count + 1)), s) }
        }
        return (n, "")
    }

    /// File-style names in plain words: "chest_plate_02" -> "Chest plate 02", "LeftArm" -> "Left arm".
    public static func pretty(_ n: String) -> String {
        var out = ""; var last: Character = " "
        for c in n {
            if c == "_" || c == "-" || c == "." || c == ":" { if last != " " { out.append(" "); last = " " }; continue }
            if c.isUppercase, last.isLowercase { out.append(" "); out.append(c.lowercased()); last = c; continue }
            out.append(c); last = c
        }
        out = out.trimmingCharacters(in: .whitespaces)
        return out.isEmpty ? n : out.prefix(1).uppercased() + out.dropFirst()
    }

    public static func partTitle(_ n: String, group: String) -> String {
        let (b, s) = split(n)
        var words = b
        // inside "Helmet", "helmet_brow_ridge" reads better as "Brow ridge"
        if let first = b.split(separator: "_").first, group.lowercased().hasPrefix(first.lowercased()), b.count > first.count + 1 { words = String(b.dropFirst(first.count + 1)) }
        return pretty(words) + (s.isEmpty ? "" : ", " + s)
    }
}

/// Patterns in the extras are JavaScript-style regular expressions; a bad one matches nothing.
public struct Pattern {
    let re: NSRegularExpression?
    public init(_ s: String) { re = try? NSRegularExpression(pattern: s) }
    public func matches(_ s: String) -> Bool { re?.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
}
