import Foundation

public enum RoomType: String, Codable, CaseIterable, Sendable, Identifiable {
    case livingRoom, bedroom, kitchen, bathroom, office, diningRoom, entrance, corridor, laundry, toilet, other

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .livingRoom: return "Salon"
        case .bedroom: return "Chambre"
        case .kitchen: return "Cuisine"
        case .bathroom: return "Salle de bain"
        case .office: return "Bureau"
        case .diningRoom: return "Salle à manger"
        case .entrance: return "Entrée"
        case .corridor: return "Couloir"
        case .laundry: return "Buanderie"
        case .toilet: return "WC"
        case .other: return "Autre"
        }
    }

    public var systemImage: String {
        switch self {
        case .livingRoom: return "sofa"
        case .bedroom: return "bed.double"
        case .kitchen: return "fork.knife"
        case .bathroom: return "shower"
        case .office: return "desktopcomputer"
        case .diningRoom: return "takeoutbag.and.cup.and.straw"
        case .entrance: return "door.left.hand.open"
        case .corridor: return "arrow.left.and.right"
        case .laundry: return "washer"
        case .toilet: return "toilet"
        case .other: return "square.dashed"
        }
    }
}

// MARK: - Ouvertures et éléments fixes

public enum OpeningKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case door
    case window
    case bayWindow
    case radiator
    case fixedElement

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .door: return "Porte"
        case .window: return "Fenêtre"
        case .bayWindow: return "Baie vitrée"
        case .radiator: return "Radiateur"
        case .fixedElement: return "Élément fixe"
        }
    }

    public var systemImage: String {
        switch self {
        case .door: return "door.left.hand.open"
        case .window: return "window.casement"
        case .bayWindow: return "door.sliding.left.hand.open"
        case .radiator: return "heater.vertical"
        case .fixedElement: return "square.fill"
        }
    }

    /// Ouverture pratiquée dans le mur (interrompt le trait du mur).
    public var cutsWall: Bool { self == .door || self == .window || self == .bayWindow }
    /// Élément qui occupe une emprise dans la pièce.
    public var occupiesFloor: Bool { self == .radiator || self == .fixedElement }

    public var defaultWidth: Double {
        switch self {
        case .door: return 83
        case .window: return 100
        case .bayWindow: return 220
        case .radiator: return 80
        case .fixedElement: return 40
        }
    }

    public var defaultDepth: Double {
        switch self {
        case .radiator: return 12
        case .fixedElement: return 40
        default: return 0
        }
    }
}

/// Côté des charnières, vu depuis l'intérieur de la pièce en faisant face au mur.
public enum HingeSide: String, Codable, CaseIterable, Sendable, Identifiable {
    case left
    case right

    public var id: String { rawValue }
    public var label: String { self == .left ? "Gauche" : "Droite" }
}

public enum SwingDirection: String, Codable, CaseIterable, Sendable, Identifiable {
    case inward
    case outward

    public var id: String { rawValue }
    public var label: String { self == .inward ? "Vers l'intérieur" : "Vers l'extérieur" }
}

/// Porte, fenêtre, radiateur… positionné sur un mur.
public struct Opening: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var kind: OpeningKind
    /// Index du mur (arête du contour de la pièce).
    public var wallIndex: Int
    /// Distance en cm entre le début du mur (coin gauche vu de l'intérieur) et le début de l'ouverture.
    public var offset: Double
    public var width: Double
    /// Profondeur dans la pièce (radiateur, élément fixe), en cm.
    public var depth: Double
    public var hinge: HingeSide
    public var swing: SwingDirection
    /// Hauteur d'allège des fenêtres (cm), facultative.
    public var sillHeight: Double?
    public var name: String?

    public init(id: UUID = UUID(), kind: OpeningKind, wallIndex: Int, offset: Double, width: Double? = nil,
                depth: Double? = nil, hinge: HingeSide = .left, swing: SwingDirection = .inward,
                sillHeight: Double? = nil, name: String? = nil) {
        self.id = id
        self.kind = kind
        self.wallIndex = wallIndex
        self.offset = offset
        self.width = width ?? kind.defaultWidth
        self.depth = depth ?? kind.defaultDepth
        self.hinge = hinge
        self.swing = swing
        self.sillHeight = sillHeight
        self.name = name
    }

    public var displayName: String {
        if let n = name, !n.trimmingCharacters(in: .whitespaces).isEmpty { return n }
        return kind.label
    }
}

/// Mur dérivé d'une arête du contour (non stocké : calculé à partir du polygone).
public struct Wall: Hashable, Sendable {
    public var index: Int
    public var segment: Segment2
    public var thickness: Double
    /// Normale unitaire pointant vers l'intérieur de la pièce.
    public var inwardNormal: Vec2

    public var length: Double { segment.length }
    public var direction: Vec2 { segment.direction }

    /// Point situé à `offset` cm du début du mur.
    public func point(at offset: Double) -> Vec2 { segment.a + direction * offset }

    /// Nom lisible (orientation sur le plan : haut = « Nord » du plan).
    public var label: String {
        let n = inwardNormal
        if abs(n.y) >= abs(n.x) {
            return n.y > 0 ? "Mur du haut" : "Mur du bas"
        } else {
            return n.x > 0 ? "Mur de gauche" : "Mur de droite"
        }
    }
}

// MARK: - Dispositions

/// Une disposition = un jeu de positions de meubles pour une pièce.
public struct RoomLayout: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var items: [FurnitureItem]
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, items: [FurnitureItem] = [], createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.items = items
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Duplique la disposition : nouveaux identifiants pour la disposition et chaque instance,
    /// mêmes références de définition (la bibliothèque n'est jamais dupliquée).
    public func duplicated(name newName: String) -> RoomLayout {
        RoomLayout(name: newName, items: items.map { item in
            var copy = item
            copy.id = UUID()
            return copy
        })
    }
}

// MARK: - Pièce

public struct Room: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var type: RoomType
    /// Contour intérieur de la pièce (cm), sens horaire à l'écran. Rectangle en V1,
    /// mais tout polygone simple est pris en charge par le moteur (pièces en L, etc.).
    public var outline: [Vec2]
    public var wallThickness: Double
    public var ceilingHeight: Double?
    public var floorStyle: FloorStyle
    public var floorColor: RGBAColor?
    public var openings: [Opening]
    public var layouts: [RoomLayout]
    public var activeLayoutID: UUID
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, type: RoomType = .other, width: Double, length: Double,
                wallThickness: Double = 12, ceilingHeight: Double? = nil, floorStyle: FloorStyle = .wood,
                floorColor: RGBAColor? = nil, openings: [Opening] = [], layouts: [RoomLayout]? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.outline = Room.rectangle(width: width, length: length)
        self.wallThickness = wallThickness
        self.ceilingHeight = ceilingHeight
        self.floorStyle = floorStyle
        self.floorColor = floorColor
        self.openings = openings
        let initial = layouts ?? [RoomLayout(name: "Disposition 1")]
        self.layouts = initial.isEmpty ? [RoomLayout(name: "Disposition 1")] : initial
        self.activeLayoutID = self.layouts[0].id
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    public static func rectangle(width: Double, length: Double) -> [Vec2] {
        [Vec2(0, 0), Vec2(width, 0), Vec2(width, length), Vec2(0, length)]
    }

    public static let minDimension = 50.0
    public static let maxDimension = 5_000.0

    // MARK: Géométrie dérivée

    public var bounds: Rect2 { Rect2(enclosing: outline) ?? Rect2(x: 0, y: 0, width: 0, height: 0) }
    /// Longueur (axe horizontal du plan).
    public var width: Double { bounds.width }
    /// Largeur (axe vertical du plan).
    public var length: Double { bounds.height }
    public var area: Double { PolygonGeometry.area(outline) }

    public var isRectangle: Bool {
        guard outline.count == 4 else { return false }
        return outline == Room.rectangle(width: width, length: length).map { $0 + Vec2(bounds.minX, bounds.minY) }
    }

    public var walls: [Wall] {
        let poly = outline
        let orientation: Double = PolygonGeometry.signedArea(poly) >= 0 ? 1 : -1
        return PolygonGeometry.edges(poly).enumerated().map { i, seg in
            Wall(index: i, segment: seg, thickness: wallThickness,
                 inwardNormal: seg.direction.perpendicular * orientation)
        }
    }

    public func wall(_ index: Int) -> Wall? {
        let w = walls
        return w.indices.contains(index) ? w[index] : nil
    }

    /// Redimensionne une pièce rectangulaire ; les ouvertures sont ramenées dans leurs murs.
    public mutating func resize(width: Double, length: Double) {
        let w = Swift.min(Room.maxDimension, Swift.max(Room.minDimension, width))
        let l = Swift.min(Room.maxDimension, Swift.max(Room.minDimension, length))
        outline = Room.rectangle(width: w, length: l)
        clampOpenings()
    }

    /// Garantit que chaque ouverture tient dans son mur.
    public mutating func clampOpenings() {
        let w = walls
        openings = openings.compactMap { o in
            var o = o
            guard !w.isEmpty else { return nil }
            if !w.indices.contains(o.wallIndex) { o.wallIndex = 0 }
            let wallLength = w[o.wallIndex].length
            o.width = Swift.min(Swift.max(o.width, 10), wallLength)
            o.offset = Swift.min(Swift.max(o.offset, 0), wallLength - o.width)
            return o
        }
    }

    // MARK: Dispositions

    public var activeLayoutIndex: Int {
        layouts.firstIndex { $0.id == activeLayoutID } ?? 0
    }

    public var activeLayout: RoomLayout {
        get { layouts[activeLayoutIndex] }
        set { layouts[activeLayoutIndex] = newValue }
    }

    /// Nom proposé pour une nouvelle disposition (« Disposition N »).
    public func nextLayoutName() -> String {
        var n = layouts.count + 1
        let names = Set(layouts.map(\.name))
        while names.contains("Disposition \(n)") { n += 1 }
        return "Disposition \(n)"
    }

    @discardableResult
    public mutating func addLayout(name: String? = nil, activate: Bool = true) -> RoomLayout {
        let layout = RoomLayout(name: name ?? nextLayoutName())
        layouts.append(layout)
        if activate { activeLayoutID = layout.id }
        return layout
    }

    @discardableResult
    public mutating func duplicateLayout(_ id: UUID, activate: Bool = true) -> RoomLayout? {
        guard let source = layouts.first(where: { $0.id == id }) else { return nil }
        let copy = source.duplicated(name: "\(source.name) (copie)")
        if let idx = layouts.firstIndex(where: { $0.id == id }) {
            layouts.insert(copy, at: idx + 1)
        } else {
            layouts.append(copy)
        }
        if activate { activeLayoutID = copy.id }
        return copy
    }

    public mutating func renameLayout(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = layouts.firstIndex(where: { $0.id == id }) else { return }
        layouts[i].name = trimmed
        layouts[i].updatedAt = Date()
    }

    /// Supprime une disposition. Une pièce conserve toujours au moins une disposition.
    @discardableResult
    public mutating func deleteLayout(_ id: UUID) -> Bool {
        guard layouts.count > 1, let i = layouts.firstIndex(where: { $0.id == id }) else { return false }
        layouts.remove(at: i)
        if activeLayoutID == id { activeLayoutID = layouts[Swift.max(0, i - 1)].id }
        return true
    }

    public mutating func activateLayout(_ id: UUID) {
        if layouts.contains(where: { $0.id == id }) { activeLayoutID = id }
    }
}

// MARK: - Projet

public enum ProjectKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case house, apartment, studio, other

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .house: return "Maison"
        case .apartment: return "Appartement"
        case .studio: return "Studio"
        case .other: return "Autre"
        }
    }

    public var systemImage: String {
        switch self {
        case .house: return "house"
        case .apartment: return "building.2"
        case .studio: return "square.split.bottomrightquarter"
        case .other: return "square.grid.2x2"
        }
    }
}

public struct Project: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: ProjectKind
    public var rooms: [Room]
    public var notes: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, kind: ProjectKind = .apartment, rooms: [Room] = [], notes: String = "",
                createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.kind = kind
        self.rooms = rooms
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var totalArea: Double { rooms.reduce(0) { $0 + $1.area } }
    public var furnitureCount: Int { rooms.reduce(0) { $0 + $1.activeLayout.items.count } }

    /// Duplique un projet complet avec de nouveaux identifiants.
    public func duplicated() -> Project {
        var copy = self
        copy.id = UUID()
        copy.name = "\(name) (copie)"
        copy.createdAt = Date()
        copy.updatedAt = Date()
        copy.rooms = rooms.map { room in
            var r = room
            r.id = UUID()
            r.openings = room.openings.map { var o = $0; o.id = UUID(); return o }
            let activeIndex = room.activeLayoutIndex
            r.layouts = room.layouts.map { $0.duplicated(name: $0.name) }
            r.activeLayoutID = r.layouts[activeIndex].id
            return r
        }
        return copy
    }
}
