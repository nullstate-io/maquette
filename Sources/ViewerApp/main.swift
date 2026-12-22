import AppKit
import Fixtures

// ViewerApp --write-test-figure out.glb: a model with everything in it (skin, shapes, textures, clips, damage, suit-up)
if let i = CommandLine.arguments.firstIndex(of: "--write-test-figure"), CommandLine.arguments.count > i + 1 {
    do { try TestFigure.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])); exit(0) } catch { print(error.localizedDescription); exit(1) }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(Capture.isOn ? .prohibited : .regular)
    withExtendedLifetime(delegate) { app.run() }
}
