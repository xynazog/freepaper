import AppKit

/// Owns one `OverlayWindow` per **enabled** connected display and keeps them in
/// sync with the current texture/intensity, the per-display enablement set, and
/// the set of attached screens.
///
/// On `didChangeScreenParametersNotification` (monitor plugged/unplugged,
/// resolution or arrangement change) it rebuilds so the overlay always covers
/// exactly the current, enabled displays.
@MainActor
final class OverlayController {

    private var windows: [OverlayWindow] = []

    /// Keys (per `DisplayCatalog`) of the displays we currently have a window on.
    private var shownKeys: Set<String> = []

    private(set) var isShowing = false

    // Last-applied settings, retained so screen-change rebuilds use them.
    private var kind: TextureKind = .classicMatte
    private var intensity: Double = 0.20
    private var disabledKeys: Set<String> = []

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    /// Single entry point: reconcile the overlay windows with the desired state.
    /// Rebuilds windows when the set of target displays changes; otherwise
    /// updates texture/intensity live (so slider drags don't recreate windows).
    func apply(visible: Bool, kind: TextureKind, intensity: Double, disabledKeys: Set<String>) {
        self.kind = kind
        self.intensity = intensity
        self.disabledKeys = disabledKeys

        guard visible, kind.isAvailable else {
            teardownWindows()
            isShowing = false
            return
        }
        isShowing = true

        let targets = targetScreens()
        let targetKeys = Set(targets.map { DisplayCatalog.key(for: $0) })

        if targetKeys != shownKeys {
            rebuild(on: targets)
        } else {
            for window in windows {
                window.overlayView?.apply(kind: kind, intensity: intensity)
            }
        }
    }

    /// Hide and release all overlay windows.
    func hide() {
        teardownWindows()
        isShowing = false
    }

    // MARK: - Internals

    /// Screens that are not disabled in the per-display settings.
    private func targetScreens() -> [NSScreen] {
        NSScreen.screens.filter { !disabledKeys.contains(DisplayCatalog.key(for: $0)) }
    }

    private func rebuild(on screens: [NSScreen]) {
        teardownWindows()
        for screen in screens {
            let window = OverlayWindow(screen: screen)
            window.overlayView?.apply(kind: kind, intensity: intensity)
            window.orderFrontRegardless()   // show without taking focus
            windows.append(window)
        }
        shownKeys = Set(screens.map { DisplayCatalog.key(for: $0) })
    }

    private func teardownWindows() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        shownKeys.removeAll()
    }

    @objc private func screensChanged() {
        guard isShowing else { return }
        // Force a rebuild against the new screen arrangement.
        rebuild(on: targetScreens())
    }
}
