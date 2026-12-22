import Foundation

/// The app's name lives here and nowhere else: change `name` and everything (menus, wordmark, bundle, icon file) follows.
/// scripts/make-app.sh reads both values from this file.
public enum AppInfo {
    public static let name = "Maquette"
    public static let bundleID = "com.nullstate.maquette"

    /// Application Support folder, tied to the bundle id so that a new name keeps the library.
    public static var supportFolder: URL {
        if let p = ProcessInfo.processInfo.environment["VIEWER_SUPPORT_DIR"] { return URL(fileURLWithPath: p, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(bundleID, isDirectory: true)
    }
}
