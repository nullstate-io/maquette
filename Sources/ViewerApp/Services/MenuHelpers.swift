import AppKit

/// Menu items that carry a closure.
final class ActionItem: NSMenuItem {
    let run: () -> Void, allowed: () -> Bool
    init(_ t: String, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, enabled: @escaping () -> Bool = { true }, _ run: @escaping () -> Void) {
        self.run = run; self.allowed = enabled; super.init(title: t, action: #selector(fire), keyEquivalent: key); keyEquivalentModifierMask = mods; target = self }
    required init(coder: NSCoder) { fatalError() }
    @objc func fire() { run() }
}
extension ActionItem: NSMenuItemValidation { func validateMenuItem(_ m: NSMenuItem) -> Bool { allowed() } }

extension NSMenu {
    func add(_ t: String, on: Bool = false, _ run: @escaping () -> Void) { let i = ActionItem(t, "", .command, enabled: { true }, run); i.state = on ? .on : .off; addItem(i) }
}
extension NSMenuItem { static func header(_ t: String) -> NSMenuItem { .sectionHeader(title: t) } }
