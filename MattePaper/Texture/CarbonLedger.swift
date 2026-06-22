import CoreImage
import CoreGraphics

/// **Carbon Ledger**: fine, evenly-ruled lines over a cool graphite grain.
/// Ruling comes from the Metal lines kernel (thin horizontal rules, seamlessly
/// tiled); a fine fBm grain adds graphite texture. Falls back to grain-only if
/// Metal is unavailable.
struct CarbonLedger: TextureEngine {
    let kind: TextureKind = .carbonLedger

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        // Fine graphite grain.
        var image = TextureCI.fbmNoise(size: size, params: NoiseParams(
            baseFreq: 64, octaves: 3, lacunarity: 2, persistence: 0.50,
            seed: 71, turbulence: 0, amplitude: 0.30, bias: 0.5))

        // Thin horizontal rules every 32 px (divides 512 → seamless).
        if let rules = TextureCI.ruling(size: size, params: LineParams(
            spacing: 32, thickness: 1, darkness: 0.32, horizontal: 1)) {
            // Multiply so the rules read as darker lines over the grain.
            image = image.applyingFilter("CIMultiplyCompositing", parameters: [
                kCIInputBackgroundImageKey: rules
            ])
        }

        image = TextureCI.crop(image, size: size)
        image = TextureCI.desaturate(image)
        image = TextureCI.centerContrast(image, amount: 0.85)
        // Cool graphite cast.
        image = TextureCI.tint(image, r: 0.95, g: 0.97, b: 1.0)

        return context.createCGImage(image, from: rect)
    }
}
