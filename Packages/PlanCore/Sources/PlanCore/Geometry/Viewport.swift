import Foundation

/// Transformation monde (cm) ⇄ écran (points).
///
/// `screen = world * scale + offset` — aucune rotation de caméra (vue de dessus stricte),
/// une seule échelle pour X et Y (proportions physiques toujours conservées).
public struct Viewport: Hashable, Codable, Sendable {
    /// Points d'écran par centimètre.
    public var scale: Double
    /// Position écran (points) de l'origine monde.
    public var offset: Vec2

    public static let minScale = 0.05   // 1 m ≈ 5 pt
    public static let maxScale = 40.0   // 1 cm ≈ 40 pt

    public init(scale: Double = 1, offset: Vec2 = .zero) {
        self.scale = Self.clampScale(scale)
        self.offset = offset
    }

    public static func clampScale(_ s: Double) -> Double {
        guard s.isFinite, s > 0 else { return 1 }
        return Swift.min(maxScale, Swift.max(minScale, s))
    }

    // MARK: Conversions

    public func toScreen(_ p: Vec2) -> Vec2 { p * scale + offset }
    public func toWorld(_ p: Vec2) -> Vec2 { (p - offset) / scale }
    public func toScreen(length cm: Double) -> Double { cm * scale }
    public func toWorld(length points: Double) -> Double { points / scale }

    public func toScreen(_ r: Rect2) -> Rect2 {
        Rect2(minX: r.minX * scale + offset.x, minY: r.minY * scale + offset.y,
              maxX: r.maxX * scale + offset.x, maxY: r.maxY * scale + offset.y)
    }

    /// Zone du monde visible dans un écran de taille `size`.
    public func visibleWorldRect(screenSize size: Size2) -> Rect2 {
        Rect2(minX: toWorld(.zero).x, minY: toWorld(.zero).y,
              maxX: toWorld(Vec2(size.width, size.height)).x, maxY: toWorld(Vec2(size.width, size.height)).y)
    }

    // MARK: Navigation

    /// Zoom d'un facteur autour d'un point écran fixe (le point du monde sous les doigts ne bouge pas).
    public func zoomed(by factor: Double, anchor: Vec2) -> Viewport {
        guard factor.isFinite, factor > 0 else { return self }
        let worldAnchor = toWorld(anchor)
        let newScale = Self.clampScale(scale * factor)
        return Viewport(scale: newScale, offset: anchor - worldAnchor * newScale)
    }

    public func panned(by delta: Vec2) -> Viewport {
        Viewport(scale: scale, offset: offset + delta)
    }

    /// Cadre `world` au centre d'un écran `size` avec une marge `padding` (points).
    public static func fitting(_ world: Rect2, in size: Size2, padding: Double = 40) -> Viewport {
        let w = Swift.max(world.width, 1), h = Swift.max(world.height, 1)
        let availableW = Swift.max(size.width - 2 * padding, 10)
        let availableH = Swift.max(size.height - 2 * padding, 10)
        let s = clampScale(Swift.min(availableW / w, availableH / h))
        let screenCenter = Vec2(size.width / 2, size.height / 2)
        return Viewport(scale: s, offset: screenCenter - world.center * s)
    }
}

/// Système d'unités d'affichage. Le stockage interne est **toujours** en centimètres.
public enum LengthUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case centimeters
    case meters

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .centimeters: return "cm"
        case .meters: return "m"
        }
    }

    public var label: String {
        switch self {
        case .centimeters: return "Centimètres"
        case .meters: return "Mètres"
        }
    }

    public func fromCentimeters(_ cm: Double) -> Double {
        switch self {
        case .centimeters: return cm
        case .meters: return cm / 100
        }
    }

    public func toCentimeters(_ value: Double) -> Double {
        switch self {
        case .centimeters: return value
        case .meters: return value * 100
        }
    }
}

/// Formatage et analyse des longueurs (virgule décimale française acceptée).
public enum LengthFormat {

    /// Formate une longueur exprimée en cm dans l'unité choisie.
    /// - cm : arrondi au dixième, décimale masquée si entière (« 140 cm », « 72,5 cm »).
    /// - m : deux décimales (« 1,40 m »).
    public static func string(_ cm: Double, unit: LengthUnit, includeSymbol: Bool = true) -> String {
        let value = unit.fromCentimeters(cm)
        let text: String
        switch unit {
        case .centimeters:
            let rounded = (value * 10).rounded() / 10
            if abs(rounded - rounded.rounded()) < 1e-9 {
                text = String(Int(rounded.rounded()))
            } else {
                text = String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
            }
        case .meters:
            text = String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
        }
        return includeSymbol ? "\(text) \(unit.symbol)" : text
    }

    /// « 140 × 70 cm »
    public static func dimensions(_ w: Double, _ h: Double, unit: LengthUnit) -> String {
        "\(string(w, unit: unit, includeSymbol: false)) × \(string(h, unit: unit, includeSymbol: false)) \(unit.symbol)"
    }

    /// Analyse une saisie utilisateur dans l'unité donnée et renvoie des centimètres.
    /// Accepte « 1,4 », « 1.4 », « 140 », espaces et symbole d'unité éventuel.
    public static func parse(_ text: String, unit: LengthUnit) -> Double? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var effectiveUnit = unit
        if t.hasSuffix("cm") {
            effectiveUnit = .centimeters; t.removeLast(2)
        } else if t.hasSuffix("m") {
            effectiveUnit = .meters; t.removeLast(1)
        }
        t = t.replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
        guard let v = Double(t), v.isFinite else { return nil }
        return effectiveUnit.toCentimeters(v)
    }

    public static func angle(_ degrees: Double) -> String {
        let r = (degrees * 10).rounded() / 10
        if abs(r - r.rounded()) < 1e-9 { return "\(Int(r.rounded()))°" }
        return String(format: "%.1f°", r).replacingOccurrences(of: ".", with: ",")
    }

    public static func area(_ squareCentimeters: Double) -> String {
        let m2 = squareCentimeters / 10_000
        return String(format: "%.2f m²", m2).replacingOccurrences(of: ".", with: ",")
    }
}
