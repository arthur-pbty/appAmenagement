import Foundation

/// Segment de droite en centimètres.
public struct Segment2: Hashable, Codable, Sendable {
    public var a: Vec2
    public var b: Vec2

    public init(_ a: Vec2, _ b: Vec2) {
        self.a = a
        self.b = b
    }

    public var vector: Vec2 { b - a }
    public var length: Double { vector.length }
    public var direction: Vec2 { vector.normalized }
    public var midpoint: Vec2 { (a + b) / 2 }

    /// Point du segment le plus proche de `p`.
    public func closestPoint(to p: Vec2) -> Vec2 {
        let v = vector
        let l2 = v.lengthSquared
        guard l2 > 0 else { return a }
        let t = Swift.max(0, Swift.min(1, (p - a).dot(v) / l2))
        return a + v * t
    }

    public func distance(to p: Vec2) -> Double { closestPoint(to: p).distance(to: p) }

    /// Position (paramètre en cm depuis `a`) de la projection de `p` sur la droite porteuse.
    public func projectedOffset(of p: Vec2) -> Double {
        (p - a).dot(direction)
    }
}

/// Algorithmes sur polygones. Les polygones sont des listes de sommets (fermeture implicite).
public enum PolygonGeometry {

    public static let epsilon = 1e-9

    /// Aire signée (formule du lacet). Positive si les sommets tournent dans le sens horaire
    /// à l'écran (Y vers le bas).
    public static func signedArea(_ poly: [Vec2]) -> Double {
        guard poly.count >= 3 else { return 0 }
        var s = 0.0
        for i in poly.indices {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            s += p.x * q.y - q.x * p.y
        }
        return s / 2
    }

    public static func area(_ poly: [Vec2]) -> Double { abs(signedArea(poly)) }

    public static func perimeter(_ poly: [Vec2]) -> Double {
        edges(poly).reduce(0) { $0 + $1.length }
    }

    public static func edges(_ poly: [Vec2]) -> [Segment2] {
        guard poly.count >= 2 else { return [] }
        return poly.indices.map { Segment2(poly[$0], poly[($0 + 1) % poly.count]) }
    }

    public static func centroid(_ poly: [Vec2]) -> Vec2 {
        let a = signedArea(poly)
        guard abs(a) > epsilon else {
            return poly.reduce(Vec2.zero, +) / Double(Swift.max(poly.count, 1))
        }
        var cx = 0.0, cy = 0.0
        for i in poly.indices {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            let f = p.x * q.y - q.x * p.y
            cx += (p.x + q.x) * f
            cy += (p.y + q.y) * f
        }
        return Vec2(cx / (6 * a), cy / (6 * a))
    }

    /// Test point dans polygone (règle pair-impair), points du bord inclus avec tolérance.
    public static func contains(_ poly: [Vec2], point p: Vec2, tolerance: Double = 1e-6) -> Bool {
        guard poly.count >= 3 else { return false }
        for e in edges(poly) where e.distance(to: p) <= tolerance { return true }
        var inside = false
        var j = poly.count - 1
        for i in poly.indices {
            let pi = poly[i], pj = poly[j]
            if (pi.y > p.y) != (pj.y > p.y) {
                let xCross = (pj.x - pi.x) * (p.y - pi.y) / (pj.y - pi.y) + pi.x
                if p.x < xCross { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    /// Intersection stricte de deux segments (croisement de leurs intérieurs).
    public static func segmentsCross(_ s1: Segment2, _ s2: Segment2) -> Bool {
        let d1 = s1.vector, d2 = s2.vector
        let denom = d1.cross(d2)
        guard abs(denom) > epsilon else { return false }
        let t = (s2.a - s1.a).cross(d2) / denom
        let u = (s2.a - s1.a).cross(d1) / denom
        let e = 1e-7
        return t > e && t < 1 - e && u > e && u < 1 - e
    }

    /// Point d'intersection de deux segments s'il existe (bords inclus).
    public static func intersection(_ s1: Segment2, _ s2: Segment2) -> Vec2? {
        let d1 = s1.vector, d2 = s2.vector
        let denom = d1.cross(d2)
        guard abs(denom) > epsilon else { return nil }
        let t = (s2.a - s1.a).cross(d2) / denom
        let u = (s2.a - s1.a).cross(d1) / denom
        guard t >= -epsilon, t <= 1 + epsilon, u >= -epsilon, u <= 1 + epsilon else { return nil }
        return s1.a + d1 * t
    }

    public static func segmentDistance(_ s1: Segment2, _ s2: Segment2) -> Double {
        if intersection(s1, s2) != nil { return 0 }
        return Swift.min(s1.distance(to: s2.a), s1.distance(to: s2.b),
                         s2.distance(to: s1.a), s2.distance(to: s1.b))
    }

    /// Indique si `inner` est entièrement contenu dans `outer` (outer peut être concave).
    public static func polygon(_ inner: [Vec2], isInside outer: [Vec2], tolerance: Double = 1e-6) -> Bool {
        for p in inner where !contains(outer, point: p, tolerance: tolerance) { return false }
        let oe = edges(outer)
        for e in edges(inner) {
            for o in oe where segmentsCross(e, o) { return false }
        }
        return true
    }

    // MARK: - Polygones convexes (SAT)

    private static func axes(_ poly: [Vec2]) -> [Vec2] {
        edges(poly).compactMap { e in
            let n = e.vector.perpendicular
            return n.lengthSquared > epsilon ? n.normalized : nil
        }
    }

    private static func project(_ poly: [Vec2], on axis: Vec2) -> (Double, Double) {
        var lo = Double.infinity, hi = -Double.infinity
        for p in poly {
            let d = p.dot(axis)
            lo = Swift.min(lo, d); hi = Swift.max(hi, d)
        }
        return (lo, hi)
    }

    /// Profondeur de recouvrement minimale de deux polygones convexes (théorème des axes séparateurs).
    /// Retourne 0 (ou négatif) s'ils ne se recouvrent pas : la valeur négative est alors l'écart
    /// le long du meilleur axe séparateur. Un contact bord à bord renvoie 0.
    public static func convexOverlapDepth(_ a: [Vec2], _ b: [Vec2]) -> Double {
        var minOverlap = Double.infinity
        for axis in axes(a) + axes(b) {
            let (amin, amax) = project(a, on: axis)
            let (bmin, bmax) = project(b, on: axis)
            let overlap = Swift.min(amax, bmax) - Swift.max(amin, bmin)
            if overlap < minOverlap { minOverlap = overlap }
        }
        return minOverlap == .infinity ? 0 : minOverlap
    }

    /// Vrai si les intérieurs de deux polygones convexes se recouvrent d'au moins `tolerance` cm.
    public static func convexOverlap(_ a: [Vec2], _ b: [Vec2], tolerance: Double = 0.01) -> Bool {
        convexOverlapDepth(a, b) > tolerance
    }

    /// Distance minimale entre deux polygones (0 s'ils se touchent ou se recouvrent).
    public static func distance(_ a: [Vec2], _ b: [Vec2]) -> Double {
        if a.count >= 3, b.count >= 3 {
            if contains(a, point: b[0]) || contains(b, point: a[0]) { return 0 }
        }
        var best = Double.infinity
        for e1 in edges(a) {
            for e2 in edges(b) {
                best = Swift.min(best, segmentDistance(e1, e2))
                if best == 0 { return 0 }
            }
        }
        return best
    }

    /// Distance minimale entre un polygone et un segment.
    public static func distance(_ poly: [Vec2], _ segment: Segment2) -> Double {
        if contains(poly, point: segment.a) { return 0 }
        return edges(poly).map { segmentDistance($0, segment) }.min() ?? .infinity
    }

    /// Approximation d'un cercle par un polygone régulier **circonscrit** (ne sous-estime jamais
    /// l'emprise). Avec 64 côtés, l'erreur maximale est r·(1/cos(π/64) − 1) ≈ 0,12 % du rayon.
    public static func circle(center: Vec2, radius: Double, segments: Int = 64) -> [Vec2] {
        let n = Swift.max(8, segments)
        let r = radius / cos(.pi / Double(n))
        return (0..<n).map { i in
            let t = 2 * Double.pi * Double(i) / Double(n)
            return Vec2(center.x + r * cos(t), center.y + r * sin(t))
        }
    }

    /// Polygone d'un secteur circulaire (quart de cercle d'ouverture de porte, etc.).
    /// Angles en degrés, mesurés depuis l'axe +X, sens horaire à l'écran.
    public static func sector(center: Vec2, radius: Double, from start: Double, to end: Double,
                              segments: Int = 16) -> [Vec2] {
        var pts = [center]
        let n = Swift.max(2, segments)
        for i in 0...n {
            let t = AngleMath.radians(fromDegrees: start + (end - start) * Double(i) / Double(n))
            pts.append(Vec2(center.x + radius * cos(t), center.y + radius * sin(t)))
        }
        return pts
    }
}
