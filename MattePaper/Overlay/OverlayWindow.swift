import AppKit

/// A single borderless, fully click-through overlay window covering one display.
///
/// Key behaviors (see inline notes) make it an inert sheet of glass over the
/// screen: it never takes focus, never appears in ⌘-Tab, ignores all mouse and
/// keyboard input (everything passes through to the app beneath), floats above
/// normal windows, and is present on every Space including over fullscreen apps.
final class OverlayWindow: NSWindow {

    init(screen: NSScreen) {
        // `screen.frame` is already in global coordinates, so the designated
        // initializer (no `screen:` argument) places the window correctly.
        super.init(
            contentRect: screen.frame,
            // Borderless: no title bar, no chrome — just a clear canvas.
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        // Transparent canvas: we draw only the grain; the desktop shows through.
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        // Click-through: all mouse events pass straight to whatever is beneath.
        // Combined with `canBecomeKey`/`canBecomeMain` returning false, the
        // overlay can never intercept input or steal focus.
        ignoresMouseEvents = true

        // Float above normal app windows. `.statusBar` sits high but below the
        // system's own critical UI; since we ignore mouse events anyway, this
        // never blocks the user's clicks on the menu bar or other apps.
        level = .statusBar

        // Cover every Space, don't slide with Space switches, overlay fullscreen
        // apps, and stay out of window cycling (⌘-`).
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        // Don't participate in window restoration or appear in the app switcher.
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        tabbingMode = .disallowed

        let view = OverlayContentView(frame: screen.frame)
        view.autoresizingMask = [.width, .height]
        contentView = view
    }

    /// Never become the key/main window — guarantees the overlay never steals
    /// focus and never shows in ⌘-Tab.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Convenience access to the typed content view.
    var overlayView: OverlayContentView? { contentView as? OverlayContentView }
}
