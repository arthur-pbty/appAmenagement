import Foundation

/// Rectangle orienté (OBB) : emprise réelle d'un meuble rectangulaire.
/// `size.width` = longueur le long de l'axe local X, `size.height` = profondeur (axe local Y).
public struct OrientedBox: Hashable, Codable, Sendable {
    public var center: Vec2
    public var size: Size2
    /// Rotation en degrés, sens horaire à l'écran.
    public var rotation: Double

    public init(center: Vec2, size: Size2, rotation: Double = 0) {
        self.center = center
        self.size = size
        self.rotation = rotation
    }

    /// Axe local X (unitaire) exprimé dans le repère monde.
    public var axisX: Vec2 { Vec2(1, 0).rotated(degrees: rotation) }
    /// Axe local Y (unitaire) exprimé dans le repère monde.
    public var axisY: Vec2 { Vec2(0, 1).rotated(degrees: rotation) }

    /// Coins dans l'ordre : haut-gauche, haut-droit, bas-droit, bas-gauche (repère local).
    public var corners: [Vec2] {
        let hx = axisX * (size.width / 2)
        let hy = axisY * (size.height / 2)
        return [center - hx - hy, center + hx - hy, center + hx + hy, center - hx + hy]
    }

    /// Dimensions de la boîte englobante alignée après rotation :
    /// W' = |w·cosθ| + |h·sinθ| ; H' = |w·sinθ| + |h·cosθ|.
    public static func rotatedBoundingSize(_ size: Size2, rotation: Double) -> Size2 {
        let r = AngleMath.radians(fromDegrees: rotation)
        let c = abs(cos(r)), s = abs(sin(r))
        // Nettoie les résidus flottants (cos(90°) ≈ 6e-17).
        let cc = c < 1e-12 ? 0 : c, ss = s < 1e-12 ? 0 : s
        return Size2(width: size.width * cc + size.height * ss,
                     height: size.width * ss + size.height * cc)
    }

    public var boundingRect: Rect2 {
        Rect2(center: center, size: Self.rotatedBoundingSize(size, rotation: rotation))
    }

    /// Point monde → repère local (centré, non tourné).
    public func toLocal(_ p: Vec2) -> Vec2 { (p - center).rotated(degrees: -rotation) }
    /// Point local → monde.
    public func toWorld(_ p: Vec2) -> Vec2 { p.rotated(degrees: rotation) + center }

    public func contains(_ p: Vec2, tolerance: Double = 0) -> Bool {
        let l = toLocal(p)
        return abs(l.x) <= size.width / 2 + tolerance && abs(l.y) <= size.height / 2 + tolerance
    }

    public var polygon: [Vec2] { corners }
}
