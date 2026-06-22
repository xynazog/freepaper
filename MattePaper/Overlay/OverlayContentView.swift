import AppKit
import CoreImage

/// The view that paints the paper grain across a display.
///
/// It tiles a small cached grain tile (see `TextureEngine`) across its bounds at
/// native pixel scale using `CGContext.draw(_:in:byTiling:)`, so the grain is
/// crisp 1:1 with device pixels and memory stays tiny. The blend against the
/// desktop is done by the window server via the layer's `compositingFilter`
/// (set through `NSView.compositingFilter`) — no screen capture involved.
///
/// There is no animation: the view redraws only when the texture changes or the
/// display geometry changes, so CPU is ~0% at rest.
final class OverlayContentView: NSView {

    private var tile: CGImage?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // Layer-backed so `compositingFilter` and `alphaValue` apply to the
        // composited result against the backdrop.
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Flipped so tiling origin is top-left and stable across resizes.
    override var isFlipped: Bool { true }

    /// The view is purely decorative — make doubly sure it never handles a hit.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Apply a texture + intensity. `intensity` is the overall opacity of the
    /// grain (already clamped to the allowed range by the caller).
    func apply(kind: TextureKind, intensity: Double) {
        tile = TextureCache.shared.tile(for: kind)
        compositingFilter = CIFilter(name: TextureCache.shared.blendFilterName(for: kind))
        alphaValue = CGFloat(intensity)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let tile,
              let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Tile size in points = device pixels / backing scale, so each tile maps
        // 1:1 onto device pixels (crisp grain at any Retina scale).
        let scale = window?.backingScaleFactor ?? 2.0
        let tilePoints = CGFloat(tile.width) / scale
        let tileRect = CGRect(x: 0, y: 0, width: tilePoints, height: tilePoints)

        // Tiles across the entire current clip region to fill the display.
        ctx.draw(tile, in: tileRect, byTiling: true)
    }

    /// Redraw if the display's backing scale changes (e.g. moved to a Retina
    /// display) so the tile keeps mapping 1:1 to device pixels.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }
}
