import SwiftUI

/// MattePaper — a menu-bar utility that overlays a subtle paper-like grain to
/// soften screen glare. Agent app (no Dock icon via `LSUIElement` in Info.plist);
/// its only UI is the `MenuBarExtra` popover.
@main
struct MattePaperApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(state: state)
        } label: {
            // Icon reflects active/paused state.
            Image(systemName: state.menuBarSymbol)
        }
        // `.window` gives us the rich popover (sliders, grid) rather than a menu.
        .menuBarExtraStyle(.window)
    }
}
