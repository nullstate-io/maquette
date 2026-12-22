import AppKit
import Fixtures
import ModelCore

// ViewerApp --write-test-figure out.glb: a model with everything in it (skin, shapes, textures, clips, damage, suit-up)
if let i = CommandLine.arguments.firstIndex(of: "--write-test-figure"), CommandLine.arguments.count > i + 1 {
    do { try TestFigure.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])); exit(0) } catch { print(error.localizedDescription); exit(1) }
}
// any other --flag is a question, not a wish to see a window
if let f = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("--") }) {
    print("\(AppInfo.name) \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")\n  --write-test-figure out.glb   write a small model with everything in it"); exit(f == "--help" || f == "--version" ? 0 : 2)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(Capture.isOn ? .prohibited : .regular)
    withExtendedLifetime(delegate) { app.run() }
}
