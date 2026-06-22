import CoreImage
import CoreGraphics
import Foundation

/// A texture engine produces a single small, seamlessly **tileable** grain tile
/// as a `CGImage`. The overlay view tiles this image across the whole display at
/// native pixel scale (see `OverlayContentView`), so we keep memory tiny — one
/// ~1 MB tile per texture, reused on every display — while the grain stays crisp
/// 1:1 with device pixels at any Retina scale.
///
/// Tiles are generated **once** and cached. There is no animation or timer, so
/// CPU is ~0% at rest.
protocol TextureEngine {
    var kind: TextureKind { get }

    /// The Core Image blend filter used to composite this texture against the
    /// desktop behind the (transparent) overlay window. The window server does
    /// the blend — we never read screen pixels, so no Screen Recording permission
    /// is needed. Neutral grain uses soft light (affects luminance, not hue);
    /// warm textures may use multiply with a faint tint.
    var blendFilterName: String { get }

    /// Generate the tileable grain tile.
    func makeTile(context: CIContext) -> CGImage?
}

extension TextureEngine {
    // Soft light keeps mid-gray (0.5) neutral: lighter grain lightens, darker
    // darkens, with minimal hue shift. This is why whites stay white.
    var blendFilterName: String { "CISoftLightBlendMode" }

    /// Edge length (device pixels) of every generated tile. Chosen so weave
    /// periods divide it evenly (seamless tiling) while staying ~1 MB.
    var tileSize: Int { 512 }
}

/// Process-wide cache of generated texture tiles, keyed by texture kind.
/// Thread-safe; tiles are immutable once generated.
final class TextureCache {
    static let shared = TextureCache()

    /// One shared GPU-backed Core Image context for all tile generation.
    private let context = CIContext(options: [.useSoftwareRenderer: false])
    private var tiles: [TextureKind: CGImage] = [:]
    private let lock = NSLock()

    private init() {}

    /// Returns the (cached) grain tile for `kind`, or `nil` if the texture's
    /// recipe is not implemented yet ("coming soon").
    func tile(for kind: TextureKind) -> CGImage? {
        lock.lock()
        if let cached = tiles[kind] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let engine = kind.makeEngine(),
              let image = engine.makeTile(context: context) else {
            return nil
        }

        lock.lock()
        tiles[kind] = image
        lock.unlock()
        return image
    }

    /// The compositing filter name to use for `kind` (soft light by default).
    func blendFilterName(for kind: TextureKind) -> String {
        kind.makeEngine()?.blendFilterName ?? "CISoftLightBlendMode"
    }
}

// MARK: - Core Image helpers shared by texture recipes

enum TextureCI {
    /// Crop a (possibly infinite-extent) generator output to a square tile.
    static func crop(_ image: CIImage, size: Int) -> CIImage {
        image.cropped(to: CGRect(x: 0, y: 0, width: size, height: size))
    }

    /// Convert to grayscale (saturation 0) — keeps the grain neutral so it
    /// affects luminance, not hue.
    static func desaturate(_ image: CIImage) -> CIImage {
        image.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 0.0
        ])
    }

    /// Compress contrast around mid-gray (0.5) by `amount` (0...1), so the grain
    /// is a gentle deviation from neutral rather than harsh black/white noise.
    /// output = 0.5 + (input - 0.5) * amount
    static func centerContrast(_ image: CIImage, amount: CGFloat) -> CIImage {
        let bias = 0.5 * (1.0 - amount)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: amount, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: amount, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: amount, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
        ])
    }

    /// Apply a very mild tint by nudging the per-channel multipliers. Kept close
    /// to 1.0 so the texture never reads as a color filter.
    static func tint(_ image: CIImage, r: CGFloat, g: CGFloat, b: CGFloat) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    }

    // MARK: - Metal fractal noise (with Core Image fallback)

    /// Tileable fBm noise as a `CIImage`. Uses the Metal engine when available,
    /// otherwise falls back to Core Image random noise so the app still renders.
    static func fbmNoise(size: Int, params: NoiseParams) -> CIImage {
        if let cg = MetalNoiseGenerator.shared?.makeNoise(size: size, params: params) {
            return CIImage(cgImage: cg)
        }
        // Fallback: high-frequency random noise shaped to a similar amplitude.
        let random = CIFilter(name: "CIRandomGenerator")?.outputImage
            ?? CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5))
        let cropped = crop(random, size: size)
        return centerContrast(desaturate(cropped), amount: CGFloat(params.amplitude))
    }

    /// Tileable ruled lines as a `CIImage` (Metal only; `nil` if unavailable).
    static func ruling(size: Int, params: LineParams) -> CIImage? {
        guard let cg = MetalNoiseGenerator.shared?.makeRuling(size: size, params: params) else {
            return nil
        }
        return CIImage(cgImage: cg)
    }

    /// Multiply two perpendicular soft stripe patterns to form a woven grid.
    /// `width` is the half-period in pixels (must divide the tile for seamless
    /// tiling). Returns a grayscale CIImage.
    static func weave(width: Double, gray0: CIColor, gray1: CIColor) -> CIImage? {
        guard let warp = CIFilter(name: "CIStripesGenerator", parameters: [
            "inputColor0": gray0,
            "inputColor1": gray1,
            kCIInputWidthKey: width,
            kCIInputSharpnessKey: 0.0,
            kCIInputCenterKey: CIVector(x: 0, y: 0)
        ])?.outputImage else { return nil }

        let weft = warp.applyingFilter("CIAffineTransform", parameters: [
            kCIInputTransformKey: CGAffineTransform(rotationAngle: .pi / 2)
        ])
        return warp.applyingFilter("CIMultiplyCompositing", parameters: [
            kCIInputBackgroundImageKey: weft
        ])
    }
}
