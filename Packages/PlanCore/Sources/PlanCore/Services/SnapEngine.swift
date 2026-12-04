import Foundation

/// Repère visuel affiché lorsque le magnétisme agit.
public struct SnapGuide: Hashable, Sendable {
    public enum Kind: String, Sendable {
        case wall, furniture, alignment, grid
    }
    public var kind: Kind
    public var segment: Segment2

    public init(kind: Kind, segment: Segment2) {
        self.kind = kind
        self.segment = segment
    }
}

public struct SnapResult: Hashable, Sendable {
    /// Correction (cm) à ajouter à la position brute.
    public var correction: Vec2
    public var guides: [SnapGuide]
    public var snappedX: Bool
    public var snappedY: Bool

    public static let none = SnapResult(correction: .zero, guides: [], snappedX: false, snappedY: false)
}

/// Magnétisme intelligent : murs, coins, autres meubles, axes d'alignement, puis grille.
///
/// Le seuil d'attraction est défini en **points d'écran** puis converti en cm selon le zoom :
/// l'attraction est donc identique au toucher quel que soit le niveau de zoom.
public struct SnapEngine: Sendable {
    public var settings: AppSettings

    public init(settings: AppSettings) {
        self.settings = settings
    }

    private struct Candidate {
        var delta: Double
        var target: Double
        var kind: SnapGuide.Kind
        var span: (Double, Double)
        var priority: Int
    }

    /// - Parameters:
    ///   - moving: boîte englobante (cm) de la sélection, à sa position brute.
    ///   - obstacles: boîtes englobantes des autres meubles.
    ///   - scale: échelle courante (points par cm).
    public func snap(moving: Rect2, room: Room, obstacles: [Rect2], scale: Double) -> SnapResult {
        let threshold = settings.snapDistancePoints / Swift.max(scale, 1e-6)
        var cx: Candidate?
        var cy: Candidate?

        if settings.snapEnabled {
            var xs: [Candidate] = []
            var ys: [Candidate] = []

            if settings.snapToWalls {
                for wall in room.walls {
                    let s = wall.segment
                    let n = wall.inwardNormal
                    if abs(s.vector.x) < 1e-6 {
                        // Mur vertical : la face du meuble qui le regarde vient s'y coller.
                        let x = s.a.x
                        let spanLo = Swift.min(s.a.y, s.b.y), spanHi = Swift.max(s.a.y, s.b.y)
                        guard moving.maxY > spanLo - threshold, moving.minY < spanHi + threshold else { continue }
                        let edge = n.x > 0 ? moving.minX : moving.maxX
                        xs.append(Candidate(delta: x - edge, target: x, kind: .wall, span: (spanLo, spanHi), priority: 0))
                    } else if abs(s.vector.y) < 1e-6 {
                        let y = s.a.y
                        let spanLo = Swift.min(s.a.x, s.b.x), spanHi = Swift.max(s.a.x, s.b.x)
                        guard moving.maxX > spanLo - threshold, moving.minX < spanHi + threshold else { continue }
                        let edge = n.y > 0 ? moving.minY : moving.maxY
                        ys.append(Candidate(delta: y - edge, target: y, kind: .wall, span: (spanLo, spanHi), priority: 0))
                    }
                }
            }

            for o in obstacles {
                // Contact bord à bord, seulement si les meubles sont voisins sur l'autre axe.
                if settings.snapToFurniture {
                    let nearY = moving.maxY > o.minY - threshold && moving.minY < o.maxY + threshold
                    let nearX = moving.maxX > o.minX - threshold && moving.minX < o.maxX + threshold
                    let spanY = (Swift.min(moving.minY, o.minY), Swift.max(moving.maxY, o.maxY))
                    let spanX = (Swift.min(moving.minX, o.minX), Swift.max(moving.maxX, o.maxX))
                    if nearY {
                        xs.append(Candidate(delta: o.maxX - moving.minX, target: o.maxX, kind: .furniture, span: spanY, priority: 1))
                        xs.append(Candidate(delta: o.minX - moving.maxX, target: o.minX, kind: .furniture, span: spanY, priority: 1))
                    }
                    if nearX {
                        ys.append(Candidate(delta: o.maxY - moving.minY, target: o.maxY, kind: .furniture, span: spanX, priority: 1))
                        ys.append(Candidate(delta: o.minY - moving.maxY, target: o.minY, kind: .furniture, span: spanX, priority: 1))
                    }
                }
                // Alignements (bords et axes centraux).
                if settings.snapToAlignment {
                    let spanY = (Swift.min(moving.minY, o.minY), Swift.max(moving.maxY, o.maxY))
                    let spanX = (Swift.min(moving.minX, o.minX), Swift.max(moving.maxX, o.maxX))
                    for (m, t) in [(moving.minX, o.minX), (moving.maxX, o.maxX), (moving.midX, o.midX)] {
                        xs.append(Candidate(delta: t - m, target: t, kind: .alignment, span: spanY, priority: 2))
                    }
                    for (m, t) in [(moving.minY, o.minY), (moving.maxY, o.maxY), (moving.midY, o.midY)] {
                        ys.append(Candidate(delta: t - m, target: t, kind: .alignment, span: spanX, priority: 2))
                    }
                }
            }

            cx = Self.best(xs, threshold: threshold)
            cy = Self.best(ys, threshold: threshold)
        }

        var correction = Vec2.zero
        var guides: [SnapGuide] = []

        if let c = cx {
            correction.x = c.delta
            guides.append(SnapGuide(kind: c.kind, segment: Segment2(Vec2(c.target, c.span.0), Vec2(c.target, c.span.1))))
        } else if let step = settings.gridMode.step {
            correction.x = (moving.minX / step).rounded() * step - moving.minX
        }

        if let c = cy {
            correction.y = c.delta
            guides.append(SnapGuide(kind: c.kind, segment: Segment2(Vec2(c.span.0, c.target), Vec2(c.span.1, c.target))))
        } else if let step = settings.gridMode.step {
            correction.y = (moving.minY / step).rounded() * step - moving.minY
        }

        return SnapResult(correction: correction, guides: guides, snappedX: cx != nil, snappedY: cy != nil)
    }

    /// Choisit le candidat le plus proche sous le seuil ; à distance quasi égale, la priorité
    /// (mur > meuble > alignement) départage.
    private static func best(_ candidates: [Candidate], threshold: Double) -> Candidate? {
        candidates
            .filter { abs($0.delta) <= threshold }
            .min { a, b in
                if abs(abs(a.delta) - abs(b.delta)) < 0.5 { return a.priority < b.priority }
                return abs(a.delta) < abs(b.delta)
            }
    }

    /// Arrondit une valeur au pas de grille (utile pour les dimensions saisies à la poignée).
    public static func round(_ value: Double, step: Double?) -> Double {
        guard let step, step > 0 else { return (value * 10).rounded() / 10 }
        return (value / step).rounded() * step
    }
}
