import Foundation

/// Géométrie calculée d'une ouverture sur son mur.
public struct OpeningGeometry: Hashable, Sendable {
    public var opening: Opening
    public var wall: Wall
    /// Début et fin de l'ouverture le long du mur (face intérieure).
    public var start: Vec2
    public var end: Vec2

    public init?(opening: Opening, room: Room) {
        guard let wall = room.wall(opening.wallIndex) else { return nil }
        self.opening = opening
        self.wall = wall
        let offset = Swift.min(Swift.max(opening.offset, 0), Swift.max(wall.length - opening.width, 0))
        self.start = wall.point(at: offset)
        self.end = wall.point(at: offset + Swift.min(opening.width, wall.length))
    }

    public var segment: Segment2 { Segment2(start, end) }
    public var center: Vec2 { (start + end) / 2 }
    public var inward: Vec2 { wall.inwardNormal }
    public var direction: Vec2 { wall.direction }

    /// Pivot de la porte : charnière gauche = début du mur (vu de l'intérieur).
    public var hingePoint: Vec2 { opening.hinge == .left ? start : end }
    /// Extrémité libre du battant fermé.
    public var latchPoint: Vec2 { opening.hinge == .left ? end : start }

    /// Direction de débattement du battant (intérieur ou extérieur de la pièce).
    public var swingNormal: Vec2 { opening.swing == .inward ? inward : -inward }

    /// Extrémité du battant ouvert à 90°.
    public var openLeafEnd: Vec2 { hingePoint + swingNormal * opening.width }

    /// Secteur balayé par le battant (polygone convexe, quart de disque).
    public var swingSector: [Vec2] {
        let closed = latchPoint - hingePoint
        let open = openLeafEnd - hingePoint
        let a1 = AngleMath.degrees(fromRadians: atan2(closed.y, closed.x))
        var a2 = AngleMath.degrees(fromRadians: atan2(open.y, open.x))
        // Choisit l'arc de 90° (et non de 270°).
        let diff = AngleMath.difference(a2, a1)
        a2 = a1 + diff
        return PolygonGeometry.sector(center: hingePoint, radius: opening.width, from: a1, to: a2, segments: 18)
    }

    /// Rectangle (dans la pièce) de profondeur `depth` devant l'ouverture.
    public func frontZone(depth: Double) -> [Vec2] {
        let d = inward * depth
        return [start, end, end + d, start + d]
    }

    /// Emprise au sol des éléments fixes (radiateur, élément fixe).
    public var bodyPolygon: [Vec2] { frontZone(depth: Swift.max(opening.depth, 1)) }

    /// Zone de dégagement devant un élément fixe, au-delà de son emprise.
    public func clearanceZone(depth: Double) -> [Vec2] {
        let base = inward * opening.depth
        let d = inward * (opening.depth + depth)
        return [start + base, end + base, end + d, start + d]
    }
}
