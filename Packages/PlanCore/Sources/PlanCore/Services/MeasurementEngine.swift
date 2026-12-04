import Foundation

/// Ligne de cote affichée sur le plan.
public struct DimensionLine: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case wall
        case furniture
        case opening
        case size
    }

    public enum Direction: String, Sendable {
        case left, right, up, down, other
    }

    public var kind: Kind
    public var direction: Direction
    public var start: Vec2
    public var end: Vec2

    public init(kind: Kind, direction: Direction, start: Vec2, end: Vec2) {
        self.kind = kind
        self.direction = direction
        self.start = start
        self.end = end
    }

    public var id: String { "\(kind.rawValue)-\(direction.rawValue)-\(start)-\(end)" }
    public var length: Double { start.distance(to: end) }
}

/// Résumé chiffré pour le panneau d'informations.
public struct MeasurementSummary: Hashable, Sendable {
    public var toLeftWall: Double?
    public var toRightWall: Double?
    public var toTopWall: Double?
    public var toBottomWall: Double?
    public var nearestFurniture: (name: String, distance: Double)?
    public var nearestDoor: (name: String, distance: Double)?

    public init() {}

    public static func == (a: MeasurementSummary, b: MeasurementSummary) -> Bool {
        a.toLeftWall == b.toLeftWall && a.toRightWall == b.toRightWall && a.toTopWall == b.toTopWall &&
        a.toBottomWall == b.toBottomWall && a.nearestFurniture?.distance == b.nearestFurniture?.distance &&
        a.nearestDoor?.distance == b.nearestDoor?.distance
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(toLeftWall); hasher.combine(toRightWall)
        hasher.combine(toTopWall); hasher.combine(toBottomWall)
    }
}

/// Calcule les distances utiles autour d'une sélection.
public enum MeasurementEngine {

    /// Distances murs / meubles dans les 4 directions + porte la plus proche.
    public static func measure(selection: [PlacedFurniture], others: [PlacedFurniture], room: Room) -> (lines: [DimensionLine], summary: MeasurementSummary) {
        var summary = MeasurementSummary()
        guard !selection.isEmpty else { return ([], summary) }
        let points = selection.flatMap(\.footprint)
        guard let bounds = Rect2(enclosing: points) else { return ([], summary) }
        var lines: [DimensionLine] = []
        let walls = room.walls.map(\.segment)
        let blockers = others.filter { !$0.isFloorCovering }

        let directions: [(DimensionLine.Direction, Vec2)] = [(.left, Vec2(-1, 0)), (.right, Vec2(1, 0)), (.up, Vec2(0, -1)), (.down, Vec2(0, 1))]
        for (dirName, dir) in directions {
            let origin = extremePoint(points, along: dir)
            // Mur atteint par un rayon partant du point extrême.
            if let hit = rayCast(from: origin, direction: dir, segments: walls) {
                let d = origin.distance(to: hit)
                if d > 0.05 {
                    lines.append(DimensionLine(kind: .wall, direction: dirName, start: origin, end: hit))
                }
                switch dirName {
                case .left: summary.toLeftWall = d
                case .right: summary.toRightWall = d
                case .up: summary.toTopWall = d
                case .down: summary.toBottomWall = d
                case .other: break
                }
            }
            // Meuble le plus proche dans cette direction (recouvrement de projection requis).
            if let (line, _) = nearestObstacle(bounds: bounds, direction: dirName, obstacles: blockers) {
                lines.append(line)
            }
        }

        // Meuble le plus proche toutes directions confondues.
        var bestFurniture: (String, Double)?
        for o in blockers {
            let d = selection.map { PolygonGeometry.distance($0.footprint, o.footprint) }.min() ?? .infinity
            if d < (bestFurniture?.1 ?? .infinity) { bestFurniture = (o.name, d) }
        }
        if let b = bestFurniture { summary.nearestFurniture = (b.0, b.1) }

        // Porte la plus proche.
        var bestDoor: (String, Double, Segment2)?
        for og in room.openings.compactMap({ OpeningGeometry(opening: $0, room: room) }) where og.opening.kind == .door || og.opening.kind == .bayWindow {
            for p in points {
                let q = og.segment.closestPoint(to: p)
                let d = p.distance(to: q)
                if d < (bestDoor?.1 ?? .infinity) { bestDoor = (og.opening.displayName, d, Segment2(p, q)) }
            }
        }
        if let b = bestDoor {
            summary.nearestDoor = (b.0, b.1)
            if b.1 > 0.5 {
                lines.append(DimensionLine(kind: .opening, direction: .other, start: b.2.a, end: b.2.b))
            }
        }
        return (lines, summary)
    }

    /// Point de l'emprise le plus avancé dans une direction (milieu si plusieurs points ex aequo).
    static func extremePoint(_ points: [Vec2], along dir: Vec2) -> Vec2 {
        guard let maxValue = points.map({ $0.dot(dir) }).max() else { return .zero }
        let extremes = points.filter { abs($0.dot(dir) - maxValue) < 0.01 }
        return extremes.reduce(Vec2.zero, +) / Double(extremes.count)
    }

    /// Premier point d'impact d'un rayon sur une liste de segments.
    static func rayCast(from origin: Vec2, direction: Vec2, segments: [Segment2], maxLength: Double = 100_000) -> Vec2? {
        let ray = Segment2(origin - direction * 0.001, origin + direction * maxLength)
        var best: Vec2?
        var bestD = Double.infinity
        for s in segments {
            if let p = PolygonGeometry.intersection(ray, s) {
                let d = (p - origin).dot(direction)
                if d >= -0.01, d < bestD { bestD = d; best = p }
            }
        }
        return best
    }

    static func nearestObstacle(bounds r: Rect2, direction: DimensionLine.Direction, obstacles: [PlacedFurniture]) -> (DimensionLine, Double)? {
        var best: (DimensionLine, Double)?
        for o in obstacles {
            let b = o.boundingRect
            let line: DimensionLine?
            switch direction {
            case .left, .right:
                let lo = Swift.max(r.minY, b.minY), hi = Swift.min(r.maxY, b.maxY)
                guard hi > lo else { continue }
                let y = (lo + hi) / 2
                if direction == .left, b.maxX <= r.minX + 0.01 {
                    line = DimensionLine(kind: .furniture, direction: .left, start: Vec2(r.minX, y), end: Vec2(b.maxX, y))
                } else if direction == .right, b.minX >= r.maxX - 0.01 {
                    line = DimensionLine(kind: .furniture, direction: .right, start: Vec2(r.maxX, y), end: Vec2(b.minX, y))
                } else { line = nil }
            case .up, .down:
                let lo = Swift.max(r.minX, b.minX), hi = Swift.min(r.maxX, b.maxX)
                guard hi > lo else { continue }
                let x = (lo + hi) / 2
                if direction == .up, b.maxY <= r.minY + 0.01 {
                    line = DimensionLine(kind: .furniture, direction: .up, start: Vec2(x, r.minY), end: Vec2(x, b.maxY))
                } else if direction == .down, b.minY >= r.maxY - 0.01 {
                    line = DimensionLine(kind: .furniture, direction: .down, start: Vec2(x, r.maxY), end: Vec2(x, b.minY))
                } else { line = nil }
            case .other:
                line = nil
            }
            if let line, line.length > 0.05, line.length < (best?.1 ?? .infinity) {
                best = (line, line.length)
            }
        }
        return best
    }
}
