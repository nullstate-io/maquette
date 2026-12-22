// Nullstate Braun v2 Design System — Generated from braun-tokens.json
// Supports SwiftUI + AppKit (macOS) + UIKit (iOS / iPhone Duo)

import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

public enum BraunMetrics {
    // Corner radius scale (r6)
    public static let radiusControl: CGFloat = 6
    public static let radiusCard: CGFloat = 8
    public static let radiusSheet: CGFloat = 12
    public static let radiusSegmentedTrack: CGFloat = 8
    public static let radiusSegmentedThumb: CGFloat = 5
    public static let radiusWordmarkSquare: CGFloat = 1.5

    // Masthead & bars (h44 compact)
    public static let mastheadHeightMac: CGFloat = 40
    public static let mastheadHeightIOS: CGFloat = 46
    public static let macTrafficLightClearance: CGFloat = 80
    public static let macTrafficLightZoomMaxX: CGFloat = 72
    public static let macTrafficLightGap: CGFloat = 8
    public static let macTrafficLightInsetX: CGFloat = 12
    public static let macTrafficLightTop: CGFloat = 13
    public static let statusBarHeight: CGFloat = 27

    // Detached squircle menu-bar popover (detached-squircle-14, ratified 2026-12-21)
    public static let menuBarPopoverWidth: CGFloat = 380
    public static let menuBarPopoverHeaderHeight: CGFloat = 44
    public static let menuBarPopoverCornerRadius: CGFloat = 14
    public static let menuBarPopoverBorderWidth: CGFloat = 1
    public static let menuBarPopoverGap: CGFloat = 6
    public static let menuBarPopoverEdgeInset: CGFloat = 8
    public static let menuBarPopoverAnimationDuration: TimeInterval = 0.14
    public static let menuBarPopoverAnimationOffsetY: CGFloat = -4
    public static let menuBarPopoverAnimationScaleFrom: CGFloat = 0.985
    public static let menuBarIconPointSize: CGFloat = 18
    public static let menuBarIcon2xPixelSize: Int = 36

    // iOS / iPhone Duo invariants
    public static let touchTargetFloor: CGFloat = 44
    public static let duoHingeGap: CGFloat = 28
    public static let duoHingeHalfGap: CGFloat = 14

    // Icon ladder (14 / 16 / 20 / 24)
    public static let iconCompact: CGFloat = 14
    public static let iconToolbar: CGFloat = 16
    public static let iconIOSTab: CGFloat = 20
    public static let iconSigil: CGFloat = 24
    public static let iconStrokeWidth: CGFloat = 1.5
    public static let detentDotSize: CGFloat = 5
    public static let wordmarkSquareSize: CGFloat = 6
}

public enum BraunPalette {
    public static let lightTray = (0.9176, 0.8941, 0.8706)
    public static let lightChrome = (0.9176, 0.8941, 0.8706)
    public static let lightCard = (0.9569, 0.9412, 0.9098)
    public static let lightWell = (0.8863, 0.8627, 0.8353)
    public static let lightInk = (0.1176, 0.1137, 0.1059)
    public static let lightMuted = (0.3686, 0.3490, 0.3255)
    public static let lightSeam = (0.8314, 0.8000, 0.7647)
    public static let lightActiveSeam = (0.7216, 0.6863, 0.6471)
    public static let lightPlate = (0.1098, 0.1137, 0.1216)
    public static let lightSuccess = (0.1804, 0.4157, 0.3059)
    public static let lightFault = (0.7216, 0.2235, 0.1137)

    public static let darkTray = (0.1098, 0.1137, 0.1216)
    public static let darkChrome = (0.1412, 0.1451, 0.1569)
    public static let darkCard = (0.1412, 0.1451, 0.1569)
    public static let darkWell = (0.0863, 0.0902, 0.0980)
    public static let darkInk = (0.9569, 0.9412, 0.9098)
    public static let darkMuted = (0.6196, 0.5961, 0.5647)
    public static let darkSeam = (0.2000, 0.2078, 0.2275)
    public static let darkActiveSeam = (0.2902, 0.3020, 0.3294)
    public static let darkPlate = (0.0863, 0.0902, 0.0980)
    public static let darkSuccess = (0.4510, 0.7216, 0.5882)
    public static let darkFault = (0.8784, 0.4706, 0.4196)

    public static let accent = (0.9098, 0.4863, 0.1098)
    public static let accentHover = (0.8314, 0.4314, 0.0784)
    public static let accentInk = (0.1176, 0.1137, 0.1059)
    public static let filament = (0.9647, 0.7059, 0.4706)
}

#if canImport(SwiftUI)
public extension Color {
    static func braunDynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1.0)
        })
        #elseif os(iOS) || os(tvOS) || os(visionOS)
        return Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1.0)
        })
        #else
        return Color(red: light.0, green: light.1, blue: light.2)
        #endif
    }

    static let braunTray = braunDynamic(light: BraunPalette.lightTray, dark: BraunPalette.darkTray)
    static let braunChrome = braunDynamic(light: BraunPalette.lightChrome, dark: BraunPalette.darkChrome)
    static let braunCard = braunDynamic(light: BraunPalette.lightCard, dark: BraunPalette.darkCard)
    static let braunWell = braunDynamic(light: BraunPalette.lightWell, dark: BraunPalette.darkWell)
    static let braunInk = braunDynamic(light: BraunPalette.lightInk, dark: BraunPalette.darkInk)
    static let braunMuted = braunDynamic(light: BraunPalette.lightMuted, dark: BraunPalette.darkMuted)
    static let braunSeam = braunDynamic(light: BraunPalette.lightSeam, dark: BraunPalette.darkSeam)
    static let braunActiveSeam = braunDynamic(light: BraunPalette.lightActiveSeam, dark: BraunPalette.darkActiveSeam)
    static let braunPlate = braunDynamic(light: BraunPalette.lightPlate, dark: BraunPalette.darkPlate)
    static let braunSuccess = braunDynamic(light: BraunPalette.lightSuccess, dark: BraunPalette.darkSuccess)
    static let braunFault = braunDynamic(light: BraunPalette.lightFault, dark: BraunPalette.darkFault)
    static let braunAccent = Color(red: BraunPalette.accent.0, green: BraunPalette.accent.1, blue: BraunPalette.accent.2)
    static let braunAccentHover = Color(red: BraunPalette.accentHover.0, green: BraunPalette.accentHover.1, blue: BraunPalette.accentHover.2)
    static let braunAccentInk = Color(red: BraunPalette.accentInk.0, green: BraunPalette.accentInk.1, blue: BraunPalette.accentInk.2)
    static let braunFilament = Color(red: BraunPalette.filament.0, green: BraunPalette.filament.1, blue: BraunPalette.filament.2)
}

public enum BraunFont {
    /// Dynamic Type scaling for body prose on iOS/macOS.
    public static let bodyReading: Font = .system(.subheadline, design: .default)
    /// Fixed optical sizing for compact instrument chrome (13pt).
    public static let ui: Font = .system(size: 13, weight: .regular, design: .default)
    public static let uiMedium: Font = .system(size: 13, weight: .medium, design: .default)
    public static let uiSemibold: Font = .system(size: 13, weight: .semibold, design: .default)
    public static let h1: Font = .system(size: 18, weight: .semibold, design: .default)
    public static let eyebrow: Font = .custom("Nullstate80Mono", size: 10.5).weight(.semibold)

    public static func mono(size: CGFloat = 12, relativeTo style: Font.TextStyle? = nil) -> Font {
        if let style {
            return .custom("Nullstate80Mono", size: size, relativeTo: style).monospacedDigit()
        }
        return .custom("Nullstate80Mono", size: size).monospacedDigit()
    }

    /// Optional reading-view serif toggle only (Iowan Old Style).
    public static func readingSerif(size: CGFloat = 15) -> Font {
        .custom("Iowan Old Style", size: size, relativeTo: .body)
    }
}

public struct BraunCapButtonStyle: ButtonStyle {
    public var isPrimary: Bool
    public init(isPrimary: Bool = false) { self.isPrimary = isPrimary }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: isPrimary ? .semibold : .medium))
            .foregroundStyle(isPrimary ? Color.braunAccentInk : Color.braunInk)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .background(
                RoundedRectangle(cornerRadius: BraunMetrics.radiusControl, style: .continuous)
                    .fill(isPrimary ? (configuration.isPressed ? Color.braunAccentHover : Color.braunAccent) : Color.braunCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: BraunMetrics.radiusControl, style: .continuous)
                    .strokeBorder(isPrimary ? Color.braunAccentHover : Color.braunSeam, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 1, x: 0, y: configuration.isPressed ? 0 : 1)
            .offset(y: configuration.isPressed ? 0.5 : 0)
    }
}

public struct BraunWordmark: View {
    public let appName: String
    public let viewName: String?

    public init(_ appName: String, view: String? = nil) {
        self.appName = appName
        self.viewName = view
    }

    public var body: some View {
        HStack(spacing: 7) {
            Text(appName.uppercased())
                .font(.system(size: 13, weight: .bold))
                .tracking(1.82) // 0.14em at 13pt
                .foregroundStyle(Color.braunInk)
            RoundedRectangle(cornerRadius: BraunMetrics.radiusWordmarkSquare, style: .continuous)
                .fill(Color.braunAccent)
                .frame(width: BraunMetrics.wordmarkSquareSize, height: BraunMetrics.wordmarkSquareSize)
            if let viewName, !viewName.isEmpty {
                Text(viewName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.braunMuted)
            }
        }
    }
}

public struct BraunDetentSegment<T: Hashable>: View {
    public let items: [(value: T, label: String)]
    @Binding public var selection: T

    public init(items: [(value: T, label: String)], selection: Binding<T>) {
        self.items = items
        self._selection = selection
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.value) { item in
                let active = item.value == selection
                Button {
                    selection = item.value
                } label: {
                    HStack(spacing: 5) {
                        if active {
                            Circle()
                                .fill(Color.braunAccent)
                                .frame(width: BraunMetrics.detentDotSize, height: BraunMetrics.detentDotSize)
                        }
                        Text(item.label)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? Color.braunInk : Color.braunMuted)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: BraunMetrics.radiusSegmentedThumb, style: .continuous)
                            .fill(active ? Color.braunCard : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: BraunMetrics.radiusSegmentedThumb, style: .continuous)
                            .strokeBorder(active ? Color.braunActiveSeam : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: BraunMetrics.radiusSegmentedTrack, style: .continuous)
                .fill(Color.braunWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: BraunMetrics.radiusSegmentedTrack, style: .continuous)
                .strokeBorder(Color.braunSeam, lineWidth: 1)
        )
    }
}

#if os(macOS)
/// Canonical Braun v2 macOS window chrome (`nullstate-braun-traffic-lights/v1`, Choice A).
/// Single unified 40pt masthead with empty `NSToolbar` + `.unifiedCompact` — dead-centers
/// traffic lights at `midY = 20pt` (`x=12, top=13, zoomMaxX=72`) with zero frame hacks.
///
/// **Important (avoid double-height 80pt mastheads):** `.unifiedCompact` adds a `40pt` top
/// safe-area inset. SwiftUI `NSHostingView` roots MUST set `hostingView.safeAreaRegions = []`
/// (use the `configure(_:hostingView:toolbarIdentifier:)` overload below) AND apply
/// `.ignoresSafeArea(.container, edges: .top)` on the root SwiftUI view.
public enum BraunWindowChrome {
    public static func configure(_ window: NSWindow, toolbarIdentifier: String = "nullstate.braun.masthead") {
        window.styleMask.insert(.fullSizeContentView)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        if window.toolbar == nil {
            let toolbar = NSToolbar(identifier: NSToolbar.Identifier(toolbarIdentifier))
            toolbar.showsBaselineSeparator = false
            window.toolbar = toolbar
        }
        window.toolbarStyle = .unifiedCompact
    }

    /// Preferred helper for SwiftUI `NSHostingView` roots: clears `safeAreaRegions` so the
    /// `40pt` masthead sits flush at `y = 0` dead-centered on the traffic lights.
    public static func configure<Content: View>(
        _ window: NSWindow,
        hostingView: NSHostingView<Content>,
        toolbarIdentifier: String = "nullstate.braun.masthead"
    ) {
        if #available(macOS 13.0, *) {
            hostingView.safeAreaRegions = []
        }
        configure(window, toolbarIdentifier: toolbarIdentifier)
    }
}
#endif
#endif
