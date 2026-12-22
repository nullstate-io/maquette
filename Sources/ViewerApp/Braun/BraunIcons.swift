// Nullstate Braun v2 Icons — Generated from braun-icons.json (48 bespoke 1.5px + Signal Orange pip icons)
import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

public enum BraunIconName: String, CaseIterable, Sendable {
    case sidebar = "sidebar"
    case search = "search"
    case plus = "plus"
    case close = "close"
    case check = "check"
    case chevronDown = "chevron-down"
    case chevronRight = "chevron-right"
    case chevronLeft = "chevron-left"
    case arrowUpRight = "arrow-up-right"
    case menu = "menu"
    case moreHorizontal = "more-horizontal"
    case home = "home"
    case settings = "settings"
    case sliders = "sliders"
    case sun = "sun"
    case moon = "moon"
    case refresh = "refresh"
    case filter = "filter"
    case sort = "sort"
    case command = "command"
    case pin = "pin"
    case bookmark = "bookmark"
    case play = "play"
    case pause = "pause"
    case stop = "stop"
    case record = "record"
    case volume = "volume"
    case mic = "mic"
    case camera = "camera"
    case waveform = "waveform"
    case broadcast = "broadcast"
    case scissors = "scissors"
    case inbox = "inbox"
    case send = "send"
    case archive = "archive"
    case trash = "trash"
    case folder = "folder"
    case document = "document"
    case edit = "edit"
    case copy = "copy"
    case link = "link"
    case download = "download"
    case alert = "alert"
    case info = "info"
    case help = "help"
    case clock = "clock"
    case terminal = "terminal"
    case shield = "shield"
}

#if canImport(SwiftUI)
enum BraunIconElement {
    case path(String)
    case circle(cx: CGFloat, cy: CGFloat, r: CGFloat)
    case rect(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, rx: CGFloat)
    case polygon([CGPoint])
}

public struct BraunIcon: View {
    public let name: BraunIconName
    public var size: CGFloat
    public var showPip: Bool
    public var pipColor: Color
    public var strokeWidth: CGFloat

    public init(
        _ name: BraunIconName,
        size: CGFloat = BraunMetrics.iconToolbar,
        showPip: Bool = true,
        pipColor: Color = .braunAccent,
        strokeWidth: CGFloat = BraunMetrics.iconStrokeWidth
    ) {
        self.name = name
        self.size = size
        self.showPip = showPip
        self.pipColor = pipColor
        self.strokeWidth = strokeWidth
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let scale = min(canvasSize.width, canvasSize.height) / 24.0
            let spec = Self.spec(for: name)
            var strokePath = Path()
            for el in spec.elements {
                switch el {
                case .path(let d):
                    strokePath.addPath(BraunSVGPathParser.parse(d))
                case .circle(let cx, let cy, let r):
                    strokePath.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                case .rect(let x, let y, let w, let h, let rx):
                    strokePath.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: rx, height: rx))
                case .polygon(let pts):
                    if let first = pts.first {
                        strokePath.move(to: first)
                        for p in pts.dropFirst() { strokePath.addLine(to: p) }
                        strokePath.closeSubpath()
                    }
                }
            }
            var scaled = strokePath.applying(CGAffineTransform(scaleX: scale, y: scale))
            _ = scaled
            scaled = strokePath.applying(CGAffineTransform(scaleX: scale, y: scale))
            context.stroke(
                scaled,
                with: .foreground,
                style: StrokeStyle(lineWidth: strokeWidth * scale, lineCap: .round, lineJoin: .round)
            )
            if showPip, let pip = spec.pip {
                let r = spec.pipRadius * scale
                let rect = CGRect(x: pip.x * scale - r, y: pip.y * scale - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(pipColor))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func spec(for name: BraunIconName) -> (elements: [BraunIconElement], pip: CGPoint?, pipRadius: CGFloat) {
        switch name {
        case .sidebar: return ([.rect(x: 3, y: 4, w: 18, h: 16, rx: 2), .path("M9 4v16")], nil, 0)
        case .search: return ([.circle(cx: 11, cy: 11, r: 6.5), .path("m19.5 19.5-3.9-3.9")], CGPoint(x: 11, y: 11), 1.8)
        case .plus: return ([.path("M12 5v14M5 12h14")], nil, 0)
        case .close: return ([.path("M18 6 6 18M6 6l12 12")], nil, 0)
        case .check: return ([.path("m5 12.5 4.5 4.5L19 7.5")], nil, 0)
        case .chevronDown: return ([.path("m6.5 9.5 5.5 5 5.5-5")], nil, 0)
        case .chevronRight: return ([.path("m9.5 6.5 5 5.5-5 5.5")], nil, 0)
        case .chevronLeft: return ([.path("m14.5 6.5-5 5.5 5 5.5")], nil, 0)
        case .arrowUpRight: return ([.path("M7 17 17 7M9.5 7H17v7.5")], nil, 0)
        case .menu: return ([.path("M4 7h16M4 12h16M4 17h16")], nil, 0)
        case .moreHorizontal: return ([.circle(cx: 6, cy: 12, r: 1.1), .circle(cx: 12, cy: 12, r: 1.1), .circle(cx: 18, cy: 12, r: 1.1)], nil, 0)
        case .home: return ([.path("M4 10.5 12 4l8 6.5V19a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 19z"), .path("M9.5 20.5V14h5v6.5")], nil, 0)
        case .settings: return ([.circle(cx: 12, cy: 12, r: 7.5), .path("M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4")], CGPoint(x: 12, y: 12), 2.2)
        case .sliders: return ([.path("M4 6.5h16M4 12h16M4 17.5h16"), .circle(cx: 9, cy: 6.5, r: 1.8), .circle(cx: 15, cy: 12, r: 1.8), .circle(cx: 10.5, cy: 17.5, r: 1.8)], CGPoint(x: 15, y: 12), 2.2)
        case .sun: return ([.circle(cx: 12, cy: 12, r: 4), .path("M12 2.5v2.2M12 19.3v2.2M4.9 4.9l1.6 1.6M17.5 17.5l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.9 19.1l1.6-1.6M17.5 6.5l1.6-1.6")], nil, 0)
        case .moon: return ([.path("M20.5 13.2A8.5 8.5 0 1 1 10.8 3.5a6.6 6.6 0 0 0 9.7 9.7z")], nil, 0)
        case .refresh: return ([.path("M20 12a8 8 0 1 1-2.3-5.7L20 8.5"), .path("M20 3.5v5h-5")], nil, 0)
        case .filter: return ([.path("M3.5 5.5h17l-6.5 7.2v5.8l-4-2v-3.8z")], CGPoint(x: 19, y: 5.5), 2.1)
        case .sort: return ([.path("M8 5v14M4.5 8.5 8 5l3.5 3.5M16 19V5M12.5 15.5 16 19l3.5-3.5")], nil, 0)
        case .command: return ([.path("M9 9V6.5a2.5 2.5 0 1 0-2.5 2.5H9m0 0h6m-6 0v6m6-6V6.5A2.5 2.5 0 1 1 17.5 9H15m0 0v6m0 0h2.5A2.5 2.5 0 1 1 15 17.5V15m0 0H9m0 0v2.5A2.5 2.5 0 1 1 6.5 15H9")], nil, 0)
        case .pin: return ([.path("M12 16.5v5"), .path("M8.5 3.5h7l-1 6.5 3 3h-11l3-3z")], CGPoint(x: 18.5, y: 5.5), 2.1)
        case .bookmark: return ([.path("M6.5 4h11v16.5L12 16.5l-5.5 4z")], nil, 0)
        case .play: return ([.polygon([CGPoint(x: 6.5, y: 4.5), CGPoint(x: 19.5, y: 12.0), CGPoint(x: 6.5, y: 19.5)])], CGPoint(x: 11, y: 12), 1.9)
        case .pause: return ([.rect(x: 6, y: 4.5, w: 4, h: 15, rx: 1), .rect(x: 14, y: 4.5, w: 4, h: 15, rx: 1)], nil, 0)
        case .stop: return ([.rect(x: 5.5, y: 5.5, w: 13, h: 13, rx: 1.8)], nil, 0)
        case .record: return ([.circle(cx: 12, cy: 12, r: 7.5)], CGPoint(x: 12, y: 12), 2.6)
        case .volume: return ([.path("M4.5 9.5h3.5l5-4v13l-5-4H4.5z"), .path("M16.5 9a4.5 4.5 0 0 1 0 6M19 6.5a8 8 0 0 1 0 11")], nil, 0)
        case .mic: return ([.rect(x: 9, y: 3.5, w: 6, h: 10.5, rx: 3), .path("M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v2.5M9 20.5h6")], nil, 0)
        case .camera: return ([.path("M4 7.5h3.2l1.8-2.5h6l1.8 2.5H20a1.5 1.5 0 0 1 1.5 1.5v9A1.5 1.5 0 0 1 20 19.5H4A1.5 1.5 0 0 1 2.5 18V9A1.5 1.5 0 0 1 4 7.5z"), .circle(cx: 12, cy: 13.5, r: 3.5)], CGPoint(x: 18.2, y: 10.2), 1.4)
        case .waveform: return ([.path("M3 12h2.2l1.6-4.5 2.4 9 2.6-12 2.4 15 2.3-9 1.5 1.5H21")], CGPoint(x: 11.8, y: 4.5), 1.8)
        case .broadcast: return ([.path("M7.8 16.2a6 6 0 0 1 0-8.4M16.2 7.8a6 6 0 0 1 0 8.4M5 19a10 10 0 0 1 0-14M19 5a10 10 0 0 1 0 14")], CGPoint(x: 12, y: 12), 2.2)
        case .scissors: return ([.circle(cx: 6.5, cy: 7, r: 2.5), .circle(cx: 6.5, cy: 17, r: 2.5), .path("m8.6 8.5 11.4 9M8.6 15.5 20 6.5")], nil, 0)
        case .inbox: return ([.path("M3.5 12.5h4.8l1.7 2.5h4l1.7-2.5h4.8"), .path("M5 5h14l1.5 7.5v6A1.5 1.5 0 0 1 19 20H5a1.5 1.5 0 0 1-1.5-1.5v-6z")], CGPoint(x: 18.8, y: 6.2), 2.1)
        case .send: return ([.path("M20.5 3.5 10 14M20.5 3.5l-6.5 17-4-6.5-6.5-4z")], nil, 0)
        case .archive: return ([.rect(x: 3, y: 4.5, w: 18, h: 4, rx: 1), .path("M5 8.5v10a1.5 1.5 0 0 0 1.5 1.5h11a1.5 1.5 0 0 0 1.5-1.5v-10M10 12.5h4")], nil, 0)
        case .trash: return ([.path("M4 6.5h16M9.5 6.5V4.8A1.3 1.3 0 0 1 10.8 3.5h2.4a1.3 1.3 0 0 1 1.3 1.3v1.7M6.5 6.5l.8 12.5a1.5 1.5 0 0 0 1.5 1.5h6.4a1.5 1.5 0 0 0 1.5-1.5l.8-12.5M10 10.5v6M14 10.5v6")], nil, 0)
        case .folder: return ([.path("M3.5 7A1.5 1.5 0 0 1 5 5.5h4.2l2 2H19A1.5 1.5 0 0 1 20.5 9v9.5A1.5 1.5 0 0 1 19 20H5a1.5 1.5 0 0 1-1.5-1.5z")], nil, 0)
        case .document: return ([.path("M6 3.5h8l4 4v11.5a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5V5A1.5 1.5 0 0 1 6 3.5z"), .path("M14 3.5V8h4M8.5 12h7M8.5 15.5h5")], nil, 0)
        case .edit: return ([.path("M14.5 5 19 9.5M4.5 19.5l1-4.5L16 4.5a1.8 1.8 0 0 1 2.5 0l1 1a1.8 1.8 0 0 1 0 2.5L9 18.5z")], nil, 0)
        case .copy: return ([.rect(x: 8.5, y: 8.5, w: 11.5, h: 11.5, rx: 1.8), .path("M15.5 8.5V6A1.8 1.8 0 0 0 13.7 4.2H6A1.8 1.8 0 0 0 4.2 6v7.7A1.8 1.8 0 0 0 6 15.5h2.5")], nil, 0)
        case .link: return ([.path("M10 14a4.5 4.5 0 0 0 6.4 0l2.8-2.8a4.5 4.5 0 0 0-6.4-6.4l-1.4 1.4"), .path("M14 10a4.5 4.5 0 0 0-6.4 0l-2.8 2.8a4.5 4.5 0 0 0 6.4 6.4l1.4-1.4")], nil, 0)
        case .download: return ([.path("M12 4v11.5M7.5 11l4.5 4.5 4.5-4.5M4.5 19.5h15")], nil, 0)
        case .alert: return ([.path("M12 3.5 2.8 19.5h18.4z"), .path("M12 9.5v4.5")], CGPoint(x: 12, y: 16.8), 1.3)
        case .info: return ([.circle(cx: 12, cy: 12, r: 8.5), .path("M12 11.5v5"), .circle(cx: 12, cy: 8.2, r: 0.7)], nil, 0)
        case .help: return ([.circle(cx: 12, cy: 12, r: 8.5), .path("M9.6 9.2a2.5 2.5 0 0 1 4.9.6c0 1.4-2.5 2-2.5 3.4"), .circle(cx: 12, cy: 16.6, r: 0.7)], nil, 0)
        case .clock: return ([.circle(cx: 12, cy: 12, r: 8.5), .path("M12 7v5l3.2 2")], nil, 0)
        case .terminal: return ([.rect(x: 3, y: 4.5, w: 18, h: 15, rx: 2), .path("m7 9.5 3 2.5-3 2.5M12 15h4.5")], CGPoint(x: 17.8, y: 7.8), 1.5)
        case .shield: return ([.path("M12 3 4.5 6.2v5.6c0 4.6 3.2 7.8 7.5 9.2 4.3-1.4 7.5-4.6 7.5-9.2V6.2z")], CGPoint(x: 12, y: 11.8), 2.1)
        }
    }
}

enum BraunSVGPathParser {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let tokens = tokenize(d)
        var idx = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero
        var start = CGPoint.zero

        func nextNum() -> CGFloat {
            guard idx < tokens.count, let v = Double(tokens[idx]) else { return 0 }
            idx += 1
            return CGFloat(v)
        }

        func isCommand(_ s: String) -> Bool {
            s.count == 1 && s.first!.isLetter
        }

        while idx < tokens.count {
            if isCommand(tokens[idx]) {
                cmd = tokens[idx].first!
                idx += 1
            }
            switch cmd {
            case "M":
                cur = CGPoint(x: nextNum(), y: nextNum())
                path.move(to: cur)
                start = cur
                cmd = "L"
            case "m":
                cur = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                path.move(to: cur)
                start = cur
                cmd = "l"
            case "L":
                cur = CGPoint(x: nextNum(), y: nextNum())
                path.addLine(to: cur)
            case "l":
                cur = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                path.addLine(to: cur)
            case "H":
                cur = CGPoint(x: nextNum(), y: cur.y)
                path.addLine(to: cur)
            case "h":
                cur = CGPoint(x: cur.x + nextNum(), y: cur.y)
                path.addLine(to: cur)
            case "V":
                cur = CGPoint(x: cur.x, y: nextNum())
                path.addLine(to: cur)
            case "v":
                cur = CGPoint(x: cur.x, y: cur.y + nextNum())
                path.addLine(to: cur)
            case "C":
                let c1 = CGPoint(x: nextNum(), y: nextNum())
                let c2 = CGPoint(x: nextNum(), y: nextNum())
                let end = CGPoint(x: nextNum(), y: nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                cur = end
            case "c":
                let c1 = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                let c2 = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                let end = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                cur = end
            case "A", "a":
                let rel = (cmd == "a")
                let rx = abs(nextNum())
                let ry = abs(nextNum())
                let rotDeg = nextNum()
                let largeArc = nextNum() != 0
                let sweep = nextNum() != 0
                let ex = nextNum()
                let ey = nextNum()
                let end = rel ? CGPoint(x: cur.x + ex, y: cur.y + ey) : CGPoint(x: ex, y: ey)
                addSVGArc(&path, from: cur, to: end, rx: rx, ry: ry, rotationDeg: rotDeg, largeArc: largeArc, sweep: sweep)
                cur = end
            case "Z", "z":
                path.closeSubpath()
                cur = start
            default:
                idx += 1
            }
        }
        return path
    }

    private static func addSVGArc(
        _ path: inout Path,
        from p1: CGPoint,
        to p2: CGPoint,
        rx rawRx: CGFloat,
        ry rawRy: CGFloat,
        rotationDeg: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        guard rawRx > 0, rawRy > 0, p1 != p2 else {
            path.addLine(to: p2)
            return
        }
        var rx = rawRx
        var ry = rawRy
        let phi = rotationDeg * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (p1.x - p2.x) / 2.0
        let dy = (p1.y - p2.y) / 2.0
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1.0 {
            let s = sqrt(lambda)
            rx *= s
            ry *= s
        }
        let rx2 = rx * rx
        let ry2 = ry * ry
        let x1p2 = x1p * x1p
        let y1p2 = y1p * y1p
        let num = max(0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let den = max(1e-9, rx2 * y1p2 + ry2 * x1p2)
        let sign: CGFloat = (largeArc == sweep) ? -1 : 1
        let factor = sign * sqrt(num / den)
        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)
        let cx = cosPhi * cxp - sinPhi * cyp + (p1.x + p2.x) / 2.0
        let cy = sinPhi * cxp + cosPhi * cyp + (p1.y + p2.y) / 2.0

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let mag = max(1e-9, sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy)))
            let a = acos(min(1, max(-1, dot / mag)))
            return (ux * vy - uy * vx) < 0 ? -a : a
        }
        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var dTheta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && dTheta > 0 { dTheta -= 2 * .pi }
        if sweep && dTheta < 0 { dTheta += 2 * .pi }

        let steps = max(8, Int(ceil(abs(dTheta) / (.pi / 8))))
        for i in 1...steps {
            let t = theta1 + dTheta * (CGFloat(i) / CGFloat(steps))
            let ex = rx * cos(t)
            let ey = ry * sin(t)
            let px = cosPhi * ex - sinPhi * ey + cx
            let py = sinPhi * ex + cosPhi * ey + cy
            path.addLine(to: CGPoint(x: px, y: py))
        }
    }

    private static func tokenize(_ d: String) -> [String] {
        var out: [String] = []
        let chars = Array(d)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace || c == "," {
                i += 1
            } else if c.isLetter {
                out.append(String(c))
                i += 1
            } else {
                var s = String(c)
                i += 1
                var hasDot = (c == ".")
                while i < chars.count {
                    let ch = chars[i]
                    if ch.isNumber {
                        s.append(ch); i += 1
                    } else if ch == "." && !hasDot {
                        hasDot = true; s.append(ch); i += 1
                    } else {
                        break
                    }
                }
                out.append(s)
            }
        }
        return out
    }
}
#endif
