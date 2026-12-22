import ModelCore
import SwiftUI

/// The bar under the picture: the clip that plays, or the suit-up when no clip does.
struct Transport: View {
    @Bindable var session: ViewerSession
    var body: some View {
        let _ = session.revision, _ = session.clock
        if let s = session.scene {
            Group { if let c = s.player.current, let e = s.player.entry { clip(s, c, e) } else if let a = s.assembly, session.tab != .animate || s.player.clips.isEmpty { suit(s, a) } else if !s.player.clips.isEmpty { idle(s) } }
                .padding(.horizontal, 14).frame(height: 62).frame(maxWidth: .infinity).background(Color.braunChrome).overlay(alignment: .top) { Rectangle().fill(Color.braunSeam).frame(height: 1) }
        }
    }
    static func shows(_ s: ModelScene) -> Bool { s.assembly != nil || !s.player.clips.isEmpty }

    private func key(_ i: BraunIconName, _ t: String, _ run: @escaping () -> Void) -> some View { Button(action: run) { BraunIcon(i, size: 16, showPip: false).foregroundStyle(Color.braunInk).frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 6).fill(Color.braunCard)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.braunSeam)) }.buttonStyle(.plain).help(t).accessibilityLabel(t) }

    private func clip(_ s: ModelScene, _ c: Player.Track, _ e: ClipEntry) -> some View {
        HStack(spacing: 12) {
            key(s.player.playing ? .pause : .play, s.player.playing ? "Pause" : "Play") { session.togglePlay() }; key(.stop, "Stop") { session.stopClip() }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) { Text(e.title).font(BraunFont.uiSemibold); if let n = session.eventNote { Text(n).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 7).background(Capsule().fill(Color.braunAccent)).foregroundStyle(Color.braunAccentInk) }; Spacer(); Text("\(Say.time(c.time)) / \(Say.time(e.duration))").font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted) }.foregroundStyle(Color.braunInk)
                Track(value: c.time, length: e.duration, marks: e.events.map { ($0.time, $0.label) }, label: "Time") { session.seek($0) }
            }
            Chip("Loop", on: s.player.isLooping) { s.player.loopOverride = !s.player.isLooping; session.changed() }
        }
    }
    private func suit(_ s: ModelScene, _ a: Assembly) -> some View {
        let t = min(s.assemblyTime, a.duration), all = a.steps.reduce(0) { $0 + $1.parts.count }
        return HStack(spacing: 12) {
            key(session.assemblyPlaying ? .pause : .play, session.assemblyPlaying ? "Pause" : "Play the suit-up") { session.toggleAssembly() }
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text(t >= a.duration - 0.4 ? "Fully assembled" : a.step(at: t)?.title ?? "Nothing on yet").font(BraunFont.uiSemibold).foregroundStyle(Color.braunInk); Spacer(); Text("\(a.arrived(at: t)) of \(all) parts · \(Say.time(t)) / \(Say.time(a.duration))").font(BraunFont.mono(size: 12)).foregroundStyle(Color.braunMuted) }
                Track(value: t, length: a.duration, marks: areas(a), label: "Suit-up") { session.setAssembly($0) }
            }
        }
    }
    private func areas(_ a: Assembly) -> [(Float, String)] { var out: [(Float, String)] = []; for x in a.steps where out.last?.1 != x.area { out.append((x.start, x.area)) }; return out }
    private func idle(_ s: ModelScene) -> some View { HStack(spacing: 12) { key(.play, "Play") { session.togglePlay() }; Text("Pick a clip on the right, or press Space").font(BraunFont.ui).foregroundStyle(Color.braunMuted); Spacer() } }
}

struct Track: View {
    let value: Float, length: Float, marks: [(Float, String)], label: String, seek: (Float) -> Void
    var body: some View {
        GeometryReader { g in let W = g.size.width, k = length > 0 ? CGFloat(value / length) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.braunActiveSeam).frame(height: 4); Capsule().fill(Color.braunAccent).frame(width: max(0, W * k), height: 4)
                ForEach(Array(marks.enumerated()), id: \.offset) { _, m in Rectangle().fill(Color.braunInk.opacity(0.55)).frame(width: 1.5, height: 11).offset(x: W * CGFloat(m.0 / max(length, 1e-4))).help(m.1) }
                RoundedRectangle(cornerRadius: 3).fill(Color.braunInk).frame(width: 8, height: 18).offset(x: W * k - 4)
            }.frame(maxHeight: .infinity).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { seek(Float(min(max(0, $0.location.x / max(W, 1)), 1)) * length) })
        }.frame(height: 20).accessibilityElement().accessibilityLabel(label).accessibilityValue(Say.time(value)).accessibilityAdjustableAction { seek(min(length, max(0, value + ($0 == .increment ? 0.1 : -0.1)))) }
    }
}
