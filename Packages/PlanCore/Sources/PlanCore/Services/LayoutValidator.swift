import Foundation

public enum IssueSeverity: Int, Codable, Comparable, Sendable, CaseIterable {
    case info = 0
    case warning = 1
    case error = 2

    public static func < (a: IssueSeverity, b: IssueSeverity) -> Bool { a.rawValue < b.rawValue }

    public var label: String {
        switch self {
        case .info: return "Information"
        case .warning: return "Avertissement"
        case .error: return "Problème bloquant"
        }
    }
}

public enum IssueKind: String, Codable, Sendable {
    case outsideRoom
    case overlap
    case overlapsFixedElement
    case doorBlocked
    case doorAccess
    case windowAccess
    case radiatorBlocked
    case narrowPassage
    case tooClose
}

/// Problème détecté dans une disposition.
public struct PlanIssue: Identifiable, Hashable, Sendable {
    public var id: String
    public var kind: IssueKind
    public var severity: IssueSeverity
    public var message: String
    /// Meubles concernés.
    public var itemIDs: [UUID]
    /// Ouverture concernée éventuelle.
    public var openingID: UUID?
    /// Segment utile pour visualiser le problème (ex. passage étroit).
    public var marker: Segment2?

    public init(kind: IssueKind, severity: IssueSeverity, message: String, itemIDs: [UUID],
                openingID: UUID? = nil, marker: Segment2? = nil) {
        self.kind = kind
        self.severity = severity
        self.message = message
        self.itemIDs = itemIDs
        self.openingID = openingID
        self.marker = marker
        let ids = itemIDs.map(\.uuidString).sorted().joined(separator: "+")
        self.id = "\(kind.rawValue):\(ids):\(openingID?.uuidString ?? "-")"
    }
}

/// Analyse une disposition et produit erreurs, avertissements et informations.
/// L'utilisateur reste libre : rien n'est bloqué, les problèmes sont seulement signalés.
public struct LayoutValidator: Sendable {
    public var settings: AppSettings

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    public func validate(room: Room, furniture: [PlacedFurniture]) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        let unit = settings.unit
        let outline = room.outline
        let openings = room.openings.compactMap { OpeningGeometry(opening: $0, room: room) }
        let footprints = furniture.map(\.footprint)

        // 1. Sortie de pièce
        for (i, f) in furniture.enumerated() where !PolygonGeometry.polygon(footprints[i], isInside: outline, tolerance: 0.05) {
            issues.append(PlanIssue(kind: .outsideRoom, severity: .error,
                                    message: "« \(f.name) » dépasse des murs de la pièce.",
                                    itemIDs: [f.id]))
        }

        // 2. Chevauchements entre meubles (les tapis peuvent être recouverts)
        for i in furniture.indices {
            for j in furniture.indices where j > i {
                let a = furniture[i], b = furniture[j]
                if a.isFloorCovering || b.isFloorCovering { continue }
                guard a.boundingRect.intersects(b.boundingRect) else { continue }
                if PolygonGeometry.convexOverlap(footprints[i], footprints[j], tolerance: 0.05) {
                    issues.append(PlanIssue(kind: .overlap, severity: .error,
                                            message: "« \(a.name) » et « \(b.name) » se chevauchent.",
                                            itemIDs: [a.id, b.id]))
                }
            }
        }

        // 3. Ouvertures et éléments fixes
        for og in openings {
            let o = og.opening
            for (i, f) in furniture.enumerated() where !f.isFloorCovering {
                let fp = footprints[i]
                switch o.kind {
                case .door:
                    if o.swing == .inward, PolygonGeometry.convexOverlap(fp, og.swingSector, tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .doorBlocked, severity: .error,
                                                message: "« \(f.name) » bloque l'ouverture de la porte « \(o.displayName) ».",
                                                itemIDs: [f.id], openingID: o.id))
                    } else if PolygonGeometry.convexOverlap(fp, og.frontZone(depth: settings.doorClearance), tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .doorAccess, severity: .warning,
                                                message: "« \(f.name) » gêne le passage devant « \(o.displayName) » (dégagement conseillé : \(LengthFormat.string(settings.doorClearance, unit: unit))).",
                                                itemIDs: [f.id], openingID: o.id))
                    }
                case .bayWindow:
                    if PolygonGeometry.convexOverlap(fp, og.frontZone(depth: settings.doorClearance), tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .windowAccess, severity: .warning,
                                                message: "« \(f.name) » encombre l'accès à « \(o.displayName) ».",
                                                itemIDs: [f.id], openingID: o.id))
                    }
                case .window:
                    let sill = o.sillHeight ?? 90
                    let isLow = (f.height ?? .infinity) <= sill
                    if !isLow, PolygonGeometry.convexOverlap(fp, og.frontZone(depth: settings.windowClearance), tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .windowAccess, severity: .warning,
                                                message: "« \(f.name) » rend « \(o.displayName) » difficilement accessible.",
                                                itemIDs: [f.id], openingID: o.id))
                    }
                case .radiator, .fixedElement:
                    if PolygonGeometry.convexOverlap(fp, og.bodyPolygon, tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .overlapsFixedElement, severity: .error,
                                                message: "« \(f.name) » chevauche « \(o.displayName) ».",
                                                itemIDs: [f.id], openingID: o.id))
                    } else if o.kind == .radiator,
                              PolygonGeometry.convexOverlap(fp, og.clearanceZone(depth: settings.radiatorClearance), tolerance: 0.05) {
                        issues.append(PlanIssue(kind: .radiatorBlocked, severity: .warning,
                                                message: "« \(f.name) » est trop près de « \(o.displayName) » (chaleur bloquée).",
                                                itemIDs: [f.id], openingID: o.id))
                    }
                }
            }
        }

        // 4. Passages étroits et éléments trop proches (meuble ↔ meuble)
        let passage = settings.recommendedPassage
        let contact = settings.contactTolerance
        for i in furniture.indices {
            for j in furniture.indices where j > i {
                let a = furniture[i], b = furniture[j]
                if a.isFloorCovering || b.isFloorCovering { continue }
                // Filtre rapide : boîtes englobantes trop éloignées.
                let ra = a.boundingRect, rb = b.boundingRect
                let dx = Swift.max(0, Swift.max(ra.minX - rb.maxX, rb.minX - ra.maxX))
                let dy = Swift.max(0, Swift.max(ra.minY - rb.maxY, rb.minY - ra.maxY))
                if (dx * dx + dy * dy).squareRoot() >= passage { continue }
                let (gap, marker) = Self.gap(footprints[i], footprints[j])
                guard gap > contact else { continue }
                // Ne signale un passage que si les meubles se font réellement face.
                guard Self.facingLength(ra, rb) >= 20 else { continue }
                if gap < 10 {
                    issues.append(PlanIssue(kind: .tooClose, severity: .info,
                                            message: "Espace de \(LengthFormat.string(gap, unit: unit)) entre « \(a.name) » et « \(b.name) » : à accoler ou à élargir ?",
                                            itemIDs: [a.id, b.id], marker: marker))
                } else if gap < passage {
                    issues.append(PlanIssue(kind: .narrowPassage, severity: .warning,
                                            message: "Passage de \(LengthFormat.string(gap, unit: unit)) entre « \(a.name) » et « \(b.name) » (recommandation : \(LengthFormat.string(passage, unit: unit))).",
                                            itemIDs: [a.id, b.id], marker: marker))
                }
            }
        }

        // 5. Passages étroits meuble ↔ mur
        let walls = room.walls
        for (i, f) in furniture.enumerated() where !f.isFloorCovering {
            for wall in walls {
                let d = PolygonGeometry.distance(footprints[i], wall.segment)
                guard d > contact, d < passage else { continue }
                // Le mur doit faire face au meuble sur une longueur significative.
                let projections = footprints[i].map { wall.segment.projectedOffset(of: $0) }
                let lo = Swift.max(0, projections.min() ?? 0), hi = Swift.min(wall.length, projections.max() ?? 0)
                guard hi - lo >= 20 else { continue }
                let closest = footprints[i].min { wall.segment.distance(to: $0) < wall.segment.distance(to: $1) } ?? f.center
                let marker = Segment2(closest, wall.segment.closestPoint(to: closest))
                if d < 10 {
                    issues.append(PlanIssue(kind: .tooClose, severity: .info,
                                            message: "« \(f.name) » est à \(LengthFormat.string(d, unit: unit)) du \(wall.label.lowercased()) : à plaquer contre le mur ?",
                                            itemIDs: [f.id], marker: marker))
                } else {
                    issues.append(PlanIssue(kind: .narrowPassage, severity: .warning,
                                            message: "Passage de \(LengthFormat.string(d, unit: unit)) entre « \(f.name) » et le \(wall.label.lowercased()) (recommandation : \(LengthFormat.string(passage, unit: unit))).",
                                            itemIDs: [f.id], marker: marker))
                }
            }
        }

        // Dédoublonnage (un même identifiant ne doit apparaître qu'une fois) et tri par gravité.
        var seen = Set<String>()
        var unique: [PlanIssue] = []
        for issue in issues {
            var issue = issue
            if seen.contains(issue.id) {
                issue.id += ":\(unique.count)"
            }
            seen.insert(issue.id)
            unique.append(issue)
        }
        return unique.sorted { $0.severity > $1.severity }
    }

    /// Écart minimal entre deux polygones et segment matérialisant cet écart.
    static func gap(_ a: [Vec2], _ b: [Vec2]) -> (Double, Segment2?) {
        if PolygonGeometry.convexOverlapDepth(a, b) > 0 { return (0, nil) }
        var best = Double.infinity
        var marker: Segment2?
        for p in a {
            for e in PolygonGeometry.edges(b) {
                let q = e.closestPoint(to: p)
                let d = p.distance(to: q)
                if d < best { best = d; marker = Segment2(p, q) }
            }
        }
        for p in b {
            for e in PolygonGeometry.edges(a) {
                let q = e.closestPoint(to: p)
                let d = p.distance(to: q)
                if d < best { best = d; marker = Segment2(q, p) }
            }
        }
        return (best, marker)
    }

    /// Longueur sur laquelle deux boîtes se font face (recouvrement de leurs projections
    /// sur l'axe perpendiculaire à leur séparation).
    static func facingLength(_ a: Rect2, _ b: Rect2) -> Double {
        let overlapX = Swift.min(a.maxX, b.maxX) - Swift.max(a.minX, b.minX)
        let overlapY = Swift.min(a.maxY, b.maxY) - Swift.max(a.minY, b.minY)
        return Swift.max(overlapX, overlapY)
    }
}

public extension Array where Element == PlanIssue {
    var errorCount: Int { filter { $0.severity == .error }.count }
    var warningCount: Int { filter { $0.severity == .warning }.count }
    var infoCount: Int { filter { $0.severity == .info }.count }

    /// Gravité maximale par meuble.
    func severityByItem() -> [UUID: IssueSeverity] {
        var result: [UUID: IssueSeverity] = [:]
        for issue in self {
            for id in issue.itemIDs {
                result[id] = Swift.max(result[id] ?? .info, issue.severity)
            }
        }
        return result
    }
}
