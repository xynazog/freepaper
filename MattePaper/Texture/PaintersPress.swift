import CoreImage
import CoreGraphics

/// **Painter's Press**: the irregular "tooth" of cold-press watercolor paper.
/// Uses ridged (turbulence-mode) fBm at mid frequency for the bumpy surface,
/// kept neutral so it reads as texture, not color.
struct PaintersPress: TextureEngine {
    let kind: TextureKind = .paintersPress

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        var image = TextureCI.fbmNoise(size: size, params: NoiseParams(
            baseFreq: 24, octaves: 5, lacunarity: 2, persistence: 0.50,
            seed: 31, turbulence: 1, amplitude: 0.55, bias: 0.5))

        image = TextureCI.desaturate(image)
        image = TextureCI.centerContrast(image, amount: 0.85)
        // Essentially neutral with the faintest cool edge.
        image = TextureCI.tint(image, r: 0.99, g: 0.99, b: 1.0)

        return context.createCGImage(image, from: rect)
    }
}
