import Foundation

/// Vecteur / point 2D exprimé en **centimètres** dans le repère monde du plan.
///
/// Convention du repère monde : origine au coin intérieur haut-gauche de la pièce,
/// axe X vers la droite, axe Y vers le bas (identique à l'écran), afin que
/// les transformations monde ⇄ écran soient de simples homothéties + translations
/// sans inversion d'axe, source classique d'erreurs.
public struct Vec2: Hashable, Codable, Sendable, CustomStringConvertible {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var length: Double { (x * x + y * y).squareRoot() }
    public var lengthSquared: Double { x * x + y * y }

    public var normalized: Vec2 {
        let l = length
        return l > 0 ? Vec2(x / l, y / l) : .zero
    }

    /// Perpendiculaire (rotation de +90° dans un repère Y vers le bas : sens horaire visuel).
    public var perpendicular: Vec2 { Vec2(-y, x) }

    public func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
    public func cross(_ o: Vec2) -> Double { x * o.y - y * o.x }

    public func distance(to o: Vec2) -> Double { (self - o).length }

    /// Rotation autour de l'origine. Angle en degrés, positif = sens horaire à l'écran
    /// (puisque Y pointe vers le bas).
    public func rotated(degrees: Double) -> Vec2 {
        let r = degrees * .pi / 180
        let c = cos(r), s = sin(r)
        return Vec2(x * c - y * s, x * s + y * c)
    }

    public func rotated(degrees: Double, around pivot: Vec2) -> Vec2 {
        (self - pivot).rotated(degrees: degrees) + pivot
    }

    public func isApproximatelyEqual(to o: Vec2, tolerance: Double = 1e-6) -> Bool {
        abs(x - o.x) <= tolerance && abs(y - o.y) <= tolerance
    }

    public var description: String { "(\(x), \(y))" }

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static func * (s: Double, a: Vec2) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    public static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    public static func += (a: inout Vec2, b: Vec2) { a = a + b }
    public static func -= (a: inout Vec2, b: Vec2) { a = a - b }
}

/// Taille physique en centimètres.
public struct Size2: Hashable, Codable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let zero = Size2(width: 0, height: 0)
}

public enum AngleMath {
    /// Ramène un angle en degrés dans l'intervalle [0, 360).
    public static func normalize(_ degrees: Double) -> Double {
        var d = degrees.truncatingRemainder(dividingBy: 360)
        if d < 0 { d += 360 }
        // Élimine les -0 et les résidus d'arrondi type 359.9999999.
        if abs(d - 360) < 1e-9 || abs(d) < 1e-9 { d = 0 }
        return d
    }

    /// Arrondit l'angle au multiple de `step` le plus proche, puis normalise.
    public static func snap(_ degrees: Double, step: Double) -> Double {
        guard step > 0 else { return normalize(degrees) }
        return normalize((degrees / step).rounded() * step)
    }

    /// Plus petite différence signée a - b dans (-180, 180].
    public static func difference(_ a: Double, _ b: Double) -> Double {
        var d = normalize(a) - normalize(b)
        if d > 180 { d -= 360 }
        if d <= -180 { d += 360 }
        return d
    }

    public static func degrees(fromRadians r: Double) -> Double { r * 180 / .pi }
    public static func radians(fromDegrees d: Double) -> Double { d * .pi / 180 }
}
