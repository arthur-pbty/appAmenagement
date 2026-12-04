import Foundation

/// Couleur RVBA indépendante de la plateforme (composantes 0…1), sérialisable.
public struct RGBAColor: Hashable, Codable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
        self.alpha = Self.clamp(alpha)
    }

    /// `RGBAColor(hex: 0xD9C7A7)`
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    private static func clamp(_ v: Double) -> Double { Swift.min(1, Swift.max(0, v.isFinite ? v : 0)) }

    /// Mélange linéaire vers `other` (t = 0 → self, t = 1 → other).
    public func mixed(with other: RGBAColor, _ t: Double) -> RGBAColor {
        RGBAColor(red: red + (other.red - red) * t,
                  green: green + (other.green - green) * t,
                  blue: blue + (other.blue - blue) * t,
                  alpha: alpha + (other.alpha - alpha) * t)
    }

    public func darker(_ amount: Double) -> RGBAColor { mixed(with: .black, amount) }
    public func lighter(_ amount: Double) -> RGBAColor { mixed(with: .white, amount) }

    /// Luminance relative (pour choisir une couleur de trait lisible).
    public var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }

    public var hexString: String {
        String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    public static let black = RGBAColor(red: 0, green: 0, blue: 0)
    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
}

/// Palette sobre utilisée par défaut pour les catégories de meubles.
public enum Palette {
    public static let oak = RGBAColor(hex: 0xD8C3A0)
    public static let walnut = RGBAColor(hex: 0xA98463)
    public static let linen = RGBAColor(hex: 0xE9E2D4)
    public static let sage = RGBAColor(hex: 0xA9B8A0)
    public static let slate = RGBAColor(hex: 0x9AA6B2)
    public static let sky = RGBAColor(hex: 0xA9C6DB)
    public static let porcelain = RGBAColor(hex: 0xEEF1F3)
    public static let steel = RGBAColor(hex: 0xC3C8CD)
    public static let terracotta = RGBAColor(hex: 0xC99A80)
    public static let charcoal = RGBAColor(hex: 0x6E7277)
    public static let leaf = RGBAColor(hex: 0x86A97A)
    public static let rose = RGBAColor(hex: 0xD6B4B0)

    /// Couleurs proposées dans le sélecteur rapide.
    public static let swatches: [RGBAColor] = [oak, walnut, linen, sage, slate, sky, porcelain, steel, terracotta, charcoal, leaf, rose]
}

/// Revêtement de sol d'une pièce (rendu en motif vectoriel discret).
public enum FloorStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case plain
    case wood
    case tiles
    case concrete
    case carpet

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .plain: return "Uni"
        case .wood: return "Parquet"
        case .tiles: return "Carrelage"
        case .concrete: return "Béton ciré"
        case .carpet: return "Moquette"
        }
    }

    public var defaultColor: RGBAColor {
        switch self {
        case .plain: return RGBAColor(hex: 0xF4F1EC)
        case .wood: return RGBAColor(hex: 0xEBDDC6)
        case .tiles: return RGBAColor(hex: 0xEDEEEF)
        case .concrete: return RGBAColor(hex: 0xE2E1DE)
        case .carpet: return RGBAColor(hex: 0xE6E1DA)
        }
    }
}
