import Foundation
import CoreGraphics

/// The catalog of paper textures MattePaper can apply.
///
/// Milestone 1 ships `.classicMatte` and `.whisperWeave` fully working. The
/// remaining entries are declared here so the picker UI, persistence schema, and
/// texture-recipe dispatch already have stable hooks; they render as "coming soon"
/// until their recipes land in a later milestone.
enum TextureKind: String, CaseIterable, Identifiable, Codable {
    case classicMatte
    case whisperWeave
    case sunbakedParchment
    case saddleLinen
    case paintersPress
    case vellumMist
    case carbonLedger

    // Reserved "coming soon" placeholders (no recipe yet).
    case mulberryVeil
    case monasticFelt

    var id: String { rawValue }

    /// Human-facing name shown in the picker.
    var displayName: String {
        switch self {
        case .classicMatte: return "Classic Matte"
        case .whisperWeave: return "Whisper Weave"
        case .sunbakedParchment: return "Sunbaked Parchment"
        case .saddleLinen: return "Saddle Linen"
        case .paintersPress: return "Painter's Press"
        case .vellumMist: return "Vellum Mist"
        case .carbonLedger: return "Carbon Ledger"
        case .mulberryVeil: return "Mulberry Veil"
        case .monasticFelt: return "Monastic Felt"
        }
    }

    /// One-line description for the picker.
    var subtitle: String {
        switch self {
        case .classicMatte: return "Smooth, fine diffused grain · neutral"
        case .whisperWeave: return "Delicate woven fabric · slightly warm"
        case .sunbakedParchment: return "Heavier grain · warm amber, for night"
        case .saddleLinen: return "Coarse linen weave · earthy warm"
        case .paintersPress: return "Cold-press watercolor tooth"
        case .vellumMist: return "Soft translucent haze · neutral/cool"
        case .carbonLedger: return "Fine ruled · cool graphite"
        case .mulberryVeil: return "Coming soon"
        case .monasticFelt: return "Coming soon"
        }
    }

    /// Whether a real texture recipe exists for this kind yet.
    var isAvailable: Bool {
        switch self {
        case .mulberryVeil, .monasticFelt:
            return false   // reserved "coming soon" placeholders
        default:
            return true
        }
    }

    /// The textures offered (in order) to the user. "Coming soon" kinds are still
    /// listed so users can see what's planned, but are disabled in the UI.
    static var catalog: [TextureKind] { allCases }

    /// Returns the engine that generates this texture's image, or `nil` if the
    /// recipe is not implemented yet.
    func makeEngine() -> TextureEngine? {
        switch self {
        case .classicMatte: return ClassicMatte()
        case .whisperWeave: return WhisperWeave()
        case .sunbakedParchment: return SunbakedParchment()
        case .saddleLinen: return SaddleLinen()
        case .paintersPress: return PaintersPress()
        case .vellumMist: return VellumMist()
        case .carbonLedger: return CarbonLedger()
        case .mulberryVeil, .monasticFelt: return nil   // coming soon
        }
    }
}
