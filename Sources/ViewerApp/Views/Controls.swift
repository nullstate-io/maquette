import SwiftUI

/// A thin slider with an orange run and a square-shouldered cap.
struct CapSlider: View {
    @Binding var value: Float
    var range: ClosedRange<Float> = 0...1, center: Float? = nil, label: String
    var ended: () -> Void = {}
    init(_ label: String, value: Binding<Float>, in range: ClosedRange<Float> = 0...1, center: Float? = nil, ended: @escaping () -> Void = {}) { self.label = label; _value = value; self.range = range; self.center = center; self.ended = ended }

    var body: some View {
        GeometryReader { g in
            let span = max(range.upperBound - range.lowerBound, 1e-6), W = g.size.width - 12
            let x = { (v: Float) in CGFloat((min(max(v, range.lowerBound), range.upperBound) - range.lowerBound) / span) * W + 6 }
            let a = x(center ?? range.lowerBound), b = x(value)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.braunActiveSeam).frame(height: 3)
                Capsule().fill(Color.braunAccent).frame(width: abs(b - a), height: 3).offset(x: min(a, b))
                RoundedRectangle(cornerRadius: 3).fill(Color.braunInk).frame(width: 9, height: 15).offset(x: b - 4.5)
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in value = range.lowerBound + Float(min(max(0, (d.location.x - 6) / max(W, 1)), 1)) * span }.onEnded { _ in ended() })
            .simultaneousGesture(TapGesture(count: 2).onEnded { value = center ?? value })
        }.frame(height: 20)
        .accessibilityElement().accessibilityLabel(label).accessibilityValue(String(format: "%.2f", value))
        .accessibilityAdjustableAction { d in let s = (range.upperBound - range.lowerBound) / 20; value = min(range.upperBound, max(range.lowerBound, value + (d == .increment ? s : -s))) }
    }
}

struct SearchBox: View {
    let hint: String; @Binding var text: String
    init(_ h: String, text: Binding<String>) { hint = h; _text = text }
    var body: some View {
        HStack(spacing: 6) {
            BraunIcon(.search, size: 14).foregroundStyle(Color.braunMuted)
            TextField(hint, text: $text).textFieldStyle(.plain).font(BraunFont.ui).foregroundStyle(Color.braunInk)
            if !text.isEmpty { Button { text = "" } label: { BraunIcon(.close, size: 12).foregroundStyle(Color.braunMuted) }.buttonStyle(.plain).accessibilityLabel("Clear") }
        }.padding(.horizontal, 8).frame(height: 28).background(RoundedRectangle(cornerRadius: 6).fill(Color.braunWell)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.braunSeam))
    }
}

/// Buttons that wrap onto the next line and show which one is on.
struct ChoiceRow<T: Hashable>: View {
    let items: [(T, String)], on: T?, pick: (T) -> Void
    var body: some View { Flow(spacing: 5) { ForEach(items, id: \.0) { i in Chip(i.1, on: i.0 == on) { pick(i.0) } } } }
}

struct Chip: View {
    let title: String, on: Bool, run: () -> Void
    init(_ t: String, on: Bool = false, _ run: @escaping () -> Void) { title = t; self.on = on; self.run = run }
    var body: some View {
        Button(action: run) {
            HStack(spacing: 5) { if on { Circle().fill(Color.braunAccent).frame(width: 5, height: 5) }; Text(title).font(.system(size: 12, weight: on ? .semibold : .medium)) }
                .foregroundStyle(Color.braunInk).padding(.horizontal, 9).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.braunWell : Color.braunCard)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(on ? Color.braunActiveSeam : Color.braunSeam)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Switch: View {
    let title: String; @Binding var on: Bool
    init(_ t: String, _ b: Binding<Bool>) { title = t; _on = b }
    var body: some View {
        Button { on.toggle() } label: {
            HStack { Text(title).font(BraunFont.ui).foregroundStyle(Color.braunInk); Spacer()
                ZStack(alignment: on ? .trailing : .leading) { RoundedRectangle(cornerRadius: 5).fill(on ? Color.braunAccent : Color.braunWell).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(on ? Color.braunAccentHover : Color.braunActiveSeam)); RoundedRectangle(cornerRadius: 3.5).fill(on ? Color.braunAccentInk : Color.braunMuted).frame(width: 13, height: 13).padding(2.5) }.frame(width: 32, height: 18)
            }.frame(height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement().accessibilityLabel(title).accessibilityValue(on ? "On" : "Off").accessibilityAddTraits(.isToggle).accessibilityAction { on.toggle() }
    }
}

struct Section<C: View>: View {
    let title: String; @ViewBuilder let content: C
    init(_ t: String, @ViewBuilder _ c: () -> C) { title = t; content = c() }
    var body: some View { VStack(alignment: .leading, spacing: 7) { Text(title).font(BraunFont.uiSemibold).foregroundStyle(Color.braunInk); content }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8) }
}

struct Flow: Layout {
    var spacing: CGFloat = 6
    private func place(_ w: CGFloat, _ s: Subviews) -> (CGSize, [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, out: [CGPoint] = []
        for v in s { let z = v.sizeThatFits(.unspecified); if x > 0, x + z.width > w { x = 0; y += h + spacing; h = 0 }; out.append(CGPoint(x: x, y: y)); x += z.width + spacing; h = max(h, z.height) }
        return (CGSize(width: w, height: y + h), out)
    }
    func sizeThatFits(proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) -> CGSize { place(p.width ?? 260, s).0 }
    func placeSubviews(in b: CGRect, proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) { for (v, q) in zip(s, place(b.width, s).1) { v.place(at: CGPoint(x: b.minX + q.x, y: b.minY + q.y), proposal: .unspecified) } }
}
