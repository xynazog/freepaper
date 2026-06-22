import CoreImage
import CoreGraphics

/// **Classic Matte** (default): smooth, fine diffused grain with a neutral tone.
///
/// Recipe: high-frequency random noise (which *is* fine grain) → desaturated to
/// neutral gray → contrast compressed around mid-gray so it's a gentle deviation
/// from 0.5. Composited with soft light so whites stay white.
struct ClassicMatte: TextureEngine {
    let kind: TextureKind = .classicMatte

    func makeTile(context: CIContext) -> CGImage? {
        let size = tileSize

        // CIRandomGenerator emits per-pixel colored white noise over an infinite
        // extent — crisp fine grain at native resolution.
        guard let random = CIFilter(name: "CIRandomGenerator")?.outputImage else {
            return nil
        }

        var image = TextureCI.crop(random, size: size)
        image = TextureCI.desaturate(image)
        // Keep the grain subtle: ~22% of full noise amplitude around mid-gray.
        image = TextureCI.centerContrast(image, amount: 0.22)

        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        return context.createCGImage(image, from: rect)
    }
}
