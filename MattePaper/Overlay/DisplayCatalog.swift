import AppKit
import CoreGraphics

/// A connected display, identified by a key that's stable across reconnects.
struct DisplayInfo: Identifiable, Hashable {
    let id: String     // stable key (display UUID when available)
    let name: String
}

/// Maps `NSScreen`s to stable identifiers + names for the per-display picker and
/// for deciding which screens get an overlay window.
enum DisplayCatalog {

    /// A stable key for a screen. Uses the display's UUID (survives unplug/replug
    /// and resolution changes); falls back to the display ID or name.
    static func key(for screen: NSScreen) -> String {
        guard let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else {
            return screen.localizedName
        }
        if let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() {
            return (CFUUIDCreateString(nil, uuid) as String?) ?? "\(number)"
        }
        return "\(number)"
    }

    /// All currently-connected displays, in `NSScreen.screens` order.
    static func current() -> [DisplayInfo] {
        NSScreen.screens.map { DisplayInfo(id: key(for: $0), name: $0.localizedName) }
    }
}
