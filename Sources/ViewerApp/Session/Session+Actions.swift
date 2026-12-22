import Foundation
import ModelCore
import ModelRender

/// What the panels and the menu can ask for.
extension ViewerSession {
    // parts
    var selected: Set<Int> { _ = revision; return scene?.selected ?? [] }
    func select(_ id: Int?, adding: Bool = false) {
        guard let s = scene else { return }
        let owner = id.map { s.parts[$0].wreckOf ?? $0 }
        if adding, let o = owner { s.selected.formSymmetricDifference([o]) } else { s.selected = owner.map { [$0] } ?? [] }
        changed()
    }
    func hover(_ id: Int?) { guard let s = scene else { return }; let o = id.map { s.parts[$0].wreckOf ?? $0 }; if s.hovered != o { s.hovered = o; changed() } }
    func isolate(_ ids: Set<Int>) { guard let s = scene else { return }; s.isolated = s.isolated == ids ? [] : ids; s.hidden.subtract(ids); changed(); focus(s.isolated) }
    func toggleHidden(_ ids: Set<Int>) { guard let s = scene, !ids.isEmpty else { return }; if ids.isSubset(of: s.hidden) { s.hidden.subtract(ids) } else { s.hidden.formUnion(ids); s.selected.subtract(ids) }; changed() }
    func showAll() { guard let s = scene else { return }; s.hidden = []; s.isolated = []; s.selected = []; changed(); focus() }
    func setGhost(_ on: Bool) { scene?.ghostRest = on; changed() }

    // look
    func setLook(_ l: Look) { frame.look = l; UserDefaults.standard.set(l.id, forKey: "look"); revision += 1 }
    func edit(_ f: (inout Frame) -> Void) { f(&frame); revision += 1 }
    func setParallel(_ on: Bool) { goal.parallel = on; frame.camera.parallel = on; revision += 1; wake() }

    // assembly
    func setAssembly(_ t: Float) { guard let s = scene, let a = s.assembly else { return }; assemblyPlaying = false; s.assemblyTime = t >= a.duration - 0.01 ? .infinity : max(0, t); changed() }
    func toggleAssembly() {
        guard let s = scene, let a = s.assembly else { return }
        if assemblyPlaying { assemblyPlaying = false; return }
        explodeGoal = 0
        if !assemblyBackward, s.assemblyTime >= a.duration { s.assemblyTime = 0 }
        if assemblyBackward, s.assemblyTime <= 0 { s.assemblyTime = a.duration }
        assemblyPlaying = true; changed()
    }

    // clips
    func play(_ id: Int) { scene?.player.play(id); assemblyDone(); changed() }
    func togglePlay() {
        guard let p = scene?.player else { return }
        if p.current == nil { if let f = p.breathing ?? p.listed.first { play(f.id) } else if scene?.assembly != nil { toggleAssembly() }; return }
        if !p.playing, let e = p.entry, let t = p.current?.time, t >= e.duration - 0.001, !p.isLooping { p.seek(0) }
        p.playing.toggle(); changed()
    }
    func stopClip() { scene?.player.stop(); changed() }
    func seek(_ t: Float) { guard let p = scene?.player else { return }; p.playing = false; p.seek(t); changed() }
    func nudge(_ frames: Float) { guard let p = scene?.player, let t = p.current?.time else { return }; seek(t + frames / 30) }
    func setIdling(_ on: Bool) { guard let p = scene?.player else { return }; p.setIdling(on); if on { assemblyDone() }; changed() }
    func setInjured(_ on: Bool) { scene?.player.setInjured(on); changed() }
    func setProp(_ p: String?) { scene?.showProp = p; changed() }
    private func assemblyDone() { assemblyPlaying = false; scene?.assemblyTime = .infinity }

    // rig
    func setAngle(_ j: Int, _ d: Int, _ v: Float) { scene?.poser?.setAngle(j, d, v); changed() }
    func setSecondHand(_ m: RigPoser.SecondHand) { scene?.poser?.secondHand = m; changed() }
    func resetPose() { scene?.poser?.reset(); changed() }
    func setLock(_ chain: Int, _ on: Bool) { guard let s = scene, let p = s.poser else { return }; p.setLock(chain, on, world: s.world); changed() }

    // damage
    func setDamage(_ ids: [Int], _ d: DamageState) { scene?.damage.set(ids, d); damageAmount = scene?.damage.amount ?? 0; changed() }
    func hit(_ id: Int) { guard let s = scene else { return }; let o = s.parts[id].wreckOf ?? id; setDamage([o], s.damage.next(s.damage[o])) }
    func damageAll(_ x: Float) { damageAmount = x; scene?.damage.setAll(x, seed: damageSeed); changed() }
    func battleDamage() { damageSeed = .random(in: 1...999_999); scene?.damage.randomize(damageSeed); damageAmount = scene?.damage.amount ?? 0; changed() }
    func repair() { damageAmount = 0; scene?.damage.reset(); changed() }
}
