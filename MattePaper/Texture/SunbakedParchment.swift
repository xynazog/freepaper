import CoreImage
import CoreGraphics

/// **Sunbaked Parchment**: heavier, blotchy grain with a warm amber tint — meant
/// for night use. Uses multi-octave fBm (soft blotches + grain) and blends with
/// multiply so it gently warms and dims, easing glare in the dark.
struct SunbakedParchment: TextureEngine {
    let kind: TextureKind = .sunbakedParchment

    // Multiply gives a genuine warm wash at night (vs. neutral soft light).
    var blendFilterName: String { "CIMultiplyBlendMode" }

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        var image = TextureCI.fbmNoise(size: size, params: NoiseParams(
            baseFreq: 16, octaves: 5, lacunarity: 2, persistence: 0.60,
            seed: 7, turbulence: 0, amplitude: 0.55, bias: 0.55))

        image = TextureCI.centerContrast(image, amount: 1.0) // keep fBm contrast as-is
        // Warm amber tint — the most pronounced of the set, but still a tinted
        // gray rather than a flat color fill.
        image = TextureCI.tint(image, r: 1.0, g: 0.90, b: 0.74)

        return context.createCGImage(image, from: rect)
    }
}
