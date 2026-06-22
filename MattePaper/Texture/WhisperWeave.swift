import CoreImage
import CoreGraphics

/// **Whisper Weave**: a delicate woven-fabric texture with a very slight warmth.
///
/// Recipe: two perpendicular soft stripe patterns (warp + weft) multiplied to
/// form a fine crossing-thread grid, lightly modulated by noise for fabric
/// irregularity, then desaturated and given a *barely-there* warm tint. Stripe
/// period (8 px) divides the 512 px tile evenly, so it tiles seamlessly.
struct WhisperWeave: TextureEngine {
    let kind: TextureKind = .whisperWeave

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        let gray0 = CIColor(red: 0.42, green: 0.42, blue: 0.42)
        let gray1 = CIColor(red: 0.58, green: 0.58, blue: 0.58)

        // Warp: vertical soft stripes (period = 2 * width = 8 px).
        guard let warp = CIFilter(name: "CIStripesGenerator", parameters: [
            "inputColor0": gray0,
            "inputColor1": gray1,
            kCIInputWidthKey: 4.0,
            kCIInputSharpnessKey: 0.0,          // soft = thread-like, not hard bars
            kCIInputCenterKey: CIVector(x: 0, y: 0)
        ])?.outputImage else { return nil }

        // Weft: the same stripes rotated 90° → horizontal threads.
        let weft = warp.applyingFilter("CIAffineTransform", parameters: [
            kCIInputTransformKey: CGAffineTransform(rotationAngle: .pi / 2)
        ])

        // Crossing threads: multiply the two so intersections read as weave.
        var image = warp.applyingFilter("CIMultiplyCompositing", parameters: [
            kCIInputBackgroundImageKey: weft
        ])

        // Fabric irregularity: blend in a touch of fine noise.
        if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let softNoise = TextureCI.centerContrast(TextureCI.desaturate(noise), amount: 0.10)
            image = softNoise.applyingFilter("CISourceOverCompositing", parameters: [
                kCIInputBackgroundImageKey: image
            ]).applyingFilter("CISoftLightBlendMode", parameters: [
                kCIInputBackgroundImageKey: image
            ])
        }

        image = TextureCI.crop(image, size: size)
        image = TextureCI.desaturate(image)
        image = TextureCI.centerContrast(image, amount: 0.30)
        // Very mild warmth: nudge red up, blue down — stays well clear of a tint filter.
        image = TextureCI.tint(image, r: 1.0, g: 0.99, b: 0.96)

        return context.createCGImage(image, from: rect)
    }
}
