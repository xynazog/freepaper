import SwiftUI

/// A small live swatch of a texture, rendered from the same tile the overlay
/// uses (so the preview matches reality). "Coming soon" kinds show a placeholder.
struct TexturePreview: View {
    let kind: TextureKind
    var cornerRadius: CGFloat = 8

    private var tile: CGImage? { TextureCache.shared.tile(for: kind) }

    var body: some View {
        ZStack {
            // A neutral "paper white" base so the grain reads against something.
            Color(white: 0.96)

            if let tile {
                // Tile the real grain and blend it the way the overlay does
                // (soft light). Opacity is boosted vs. the live overlay so the
                // texture is visible at swatch size.
                Image(decorative: tile, scale: 6)
                    .resizable(resizingMode: .tile)
                    .blendMode(.softLight)
                    .opacity(0.85)
            } else {
                Image(systemName: "hourglass")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.black.opacity(0.08), lineWidth: 1)
        )
    }
}
