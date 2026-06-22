import AppKit

/// A user-facing application entry (for the exclusion picker / list).
struct AppInfo: Identifiable, Hashable {
    let bundleID: String
    let name: String
    var id: String { bundleID }
}

/// Tracks which application is frontmost, so the overlay can auto-hide when an
/// excluded app (e.g. Photoshop, a video player) is in focus and restore when a
/// non-excluded app returns.
///
/// Uses `NSWorkspace.didActivateApplicationNotification` (posted on the
/// workspace's *own* notification center) — event driven, no polling.
@MainActor
final class FrontmostAppMonitor {

    /// Called with the new frontmost bundle identifier whenever it changes.
    var onChange: ((String?) -> Void)?

    private(set) var frontmostBundleID: String?

    init() {
        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func appActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        frontmostBundleID = app?.bundleIdentifier
            ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        onChange?(frontmostBundleID)
    }
}

/// Helpers for discovering apps the user can exclude and resolving their
/// names/icons from a stored bundle identifier.
enum AppCatalog {

    /// Currently-running, ordinary (Dock-visible) apps, sorted by name.
    static func runningApps() -> [AppInfo] {
        var seen = Set<String>()
        var result: [AppInfo] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier, !seen.contains(bundleID) else { continue }
            seen.insert(bundleID)
            let name = app.localizedName ?? bundleID
            result.append(AppInfo(bundleID: bundleID, name: name))
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Resolve a display name for a stored bundle identifier (falls back to the
    /// identifier itself if the app can't be located).
    static func displayName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "")
        }
        return bundleID
    }

    /// The app icon for a stored bundle identifier, if resolvable.
    static func icon(for bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Present an open panel scoped to applications and return the chosen app's
    /// bundle identifier. Must be called on the main thread.
    static func chooseApplication() -> String? {
        NSApp.activate(ignoringOtherApps: true)   // LSUIElement apps must activate first
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Exclude"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }
}
