import CoreImage
import CoreGraphics

/// **Saddle Linen**: a coarse linen weave with earthy, warm tones. Combines a
/// coarse perpendicular thread grid with fBm fiber irregularity so it reads as
/// fabric rather than a regular grid.
struct SaddleLinen: TextureEngine {
    let kind: TextureKind = .saddleLinen

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        // Coarse weave (half-period 8 px → 16 px period, divides 512).
        let gray0 = CIColor(red: 0.40, green: 0.40, blue: 0.40)
        let gray1 = CIColor(red: 0.60, green: 0.60, blue: 0.60)
        var image = (TextureCI.weave(width: 8, gray0: gray0, gray1: gray1)
                     ?? CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)))
        image = TextureCI.crop(image, size: size)

        // Fiber irregularity: blend fBm noise over the weave with soft light.
        let fiber = TextureCI.fbmNoise(size: size, params: NoiseParams(
            baseFreq: 32, octaves: 3, lacunarity: 2, persistence: 0.55,
            seed: 19, turbulence: 0, amplitude: 0.45, bias: 0.5))
        image = fiber.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ])

        image = TextureCI.crop(image, size: size)
        image = TextureCI.desaturate(image)
        image = TextureCI.centerContrast(image, amount: 0.55)
        // Earthy warmth.
        image = TextureCI.tint(image, r: 1.0, g: 0.94, b: 0.84)

        return context.createCGImage(image, from: rect)
    }
}
