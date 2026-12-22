// swift-tools-version: 6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let package = Package(
    name: "ViewerApp",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "ViewerApp", targets: ["ViewerApp"])],
    targets: [
        // Model data, loaders, rig, animation, damage, library. No drawing, no UI.
        .target(name: "ModelCore", swiftSettings: v5 + [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        // The Metal renderer. Shaders are compiled from source at launch: the offline Metal toolchain is not needed.
        .target(name: "ModelRender", dependencies: ["ModelCore"], resources: [.copy("Shaders")], swiftSettings: v5),
        // Writes test models (skin, morph, textures, clips, extras).
        .target(name: "Fixtures", dependencies: ["ModelCore"], swiftSettings: v5),
        .executableTarget(name: "ViewerApp", dependencies: ["ModelCore", "ModelRender", "Fixtures"], swiftSettings: v5),
        .testTarget(name: "ModelCoreTests", dependencies: ["ModelCore", "Fixtures"], resources: [.copy("Data")], swiftSettings: v5),
        // Mouse, keys, drops, open-file and folder watching, in a window that is never put on the screen.
        .testTarget(name: "ViewerAppTests", dependencies: ["ViewerApp", "ModelCore", "ModelRender", "Fixtures"], swiftSettings: v5),
        .testTarget(name: "ModelRenderTests", dependencies: ["ModelCore", "ModelRender", "Fixtures"], swiftSettings: v5),
    ]
)
