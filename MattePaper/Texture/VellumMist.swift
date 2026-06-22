import CoreImage
import CoreGraphics

/// **Vellum Mist**: a soft, semi-translucent haze with a neutral/cool cast.
/// Low-frequency, low-amplitude fBm, gently blurred, for the most diffuse and
/// subtle of the textures.
struct VellumMist: TextureEngine {
    let kind: TextureKind = .vellumMist

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize
        let rect = CGRect(x: 0, y: 0, width: size, height: size)

        // Low frequency + low amplitude is already a soft haze. (No blur — a
        // gaussian blur on a finite tile would bleed at the edges and break
        // seamless tiling.)
        var image = TextureCI.fbmNoise(size: size, params: NoiseParams(
            baseFreq: 6, octaves: 4, lacunarity: 2, persistence: 0.55,
            seed: 53, turbulence: 0, amplitude: 0.32, bias: 0.5))

        image = TextureCI.desaturate(image)
        image = TextureCI.centerContrast(image, amount: 0.7)
        // Faint cool cast.
        image = TextureCI.tint(image, r: 0.96, g: 0.98, b: 1.0)

        return context.createCGImage(image, from: rect)
    }
}
