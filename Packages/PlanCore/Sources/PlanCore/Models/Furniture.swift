import Foundation

/// Catégories de la bibliothèque. Chaque catégorie a une teinte par défaut distincte.
public enum FurnitureCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case bedroom
    case livingRoom
    case office
    case kitchen
    case bathroom
    case storage
    case misc

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .bedroom: return "Chambre"
        case .livingRoom: return "Salon"
        case .office: return "Bureau"
        case .kitchen: return "Cuisine"
        case .bathroom: return "Salle de bain"
        case .storage: return "Rangement"
        case .misc: return "Divers"
        }
    }

    /// Nom de symbole SF utilisé par l'interface.
    public var systemImage: String {
        switch self {
        case .bedroom: return "bed.double"
        case .livingRoom: return "sofa"
        case .office: return "desktopcomputer"
        case .kitchen: return "refrigerator"
        case .bathroom: return "bathtub"
        case .storage: return "cabinet"
        case .misc: return "leaf"
        }
    }

    public var defaultColor: RGBAColor {
        switch self {
        case .bedroom: return Palette.linen
        case .livingRoom: return Palette.sage
        case .office: return Palette.oak
        case .kitchen: return Palette.steel
        case .bathroom: return Palette.sky
        case .storage: return Palette.walnut
        case .misc: return Palette.leaf
        }
    }
}

/// Représentation vectorielle (vue de dessus) d'un meuble.
public enum FurnitureSymbol: String, Codable, CaseIterable, Sendable, Identifiable {
    // Chambre
    case bedSingle, bedDouble, bedKing, nightstand, wardrobe, dresser
    // Salon
    case sofa, cornerSofa, armchair, tvUnit, coffeeTable, bookcase
    // Bureau
    case desk, officeChair, monitor, filingCabinet
    // Cuisine
    case fridge, cooktop, kitchenCabinet, kitchenSink, diningTable, roundTable, kitchenIsland, chair
    // Salle de bain
    case shower, bathtub, washbasin, vanity, toilet, washingMachine
    // Rangement
    case shelf, cupboard, clothesRail
    // Divers
    case plant, rug, roundRug, mirror, decor
    // Génériques
    case genericBox, genericRound

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .bedSingle: return "Lit simple"
        case .bedDouble: return "Lit double"
        case .bedKing: return "Lit king size"
        case .nightstand: return "Table de chevet"
        case .wardrobe: return "Armoire"
        case .dresser: return "Commode"
        case .sofa: return "Canapé"
        case .cornerSofa: return "Canapé d'angle"
        case .armchair: return "Fauteuil"
        case .tvUnit: return "Meuble TV"
        case .coffeeTable: return "Table basse"
        case .bookcase: return "Bibliothèque"
        case .desk: return "Bureau"
        case .officeChair: return "Chaise de bureau"
        case .monitor: return "Écran"
        case .filingCabinet: return "Caisson"
        case .fridge: return "Réfrigérateur"
        case .cooktop: return "Four / plaque"
        case .kitchenCabinet: return "Meuble de cuisine"
        case .kitchenSink: return "Évier"
        case .diningTable: return "Table"
        case .roundTable: return "Table ronde"
        case .kitchenIsland: return "Îlot"
        case .chair: return "Chaise"
        case .shower: return "Douche"
        case .bathtub: return "Baignoire"
        case .washbasin: return "Lavabo"
        case .vanity: return "Meuble vasque"
        case .toilet: return "WC"
        case .washingMachine: return "Lave-linge"
        case .shelf: return "Étagère"
        case .cupboard: return "Placard"
        case .clothesRail: return "Penderie"
        case .plant: return "Plante"
        case .rug: return "Tapis"
        case .roundRug: return "Tapis rond"
        case .mirror: return "Miroir"
        case .decor: return "Décoration"
        case .genericBox: return "Forme rectangulaire"
        case .genericRound: return "Forme ronde"
        }
    }

    /// Un revêtement posé au sol (tapis) peut être recouvert par d'autres meubles sans conflit.
    public var isFloorCovering: Bool { self == .rug || self == .roundRug }

    /// Symboles naturellement ronds.
    public var prefersCircle: Bool {
        switch self {
        case .roundTable, .roundRug, .plant, .genericRound: return true
        default: return false
        }
    }

    /// Symboles pertinents pour une catégorie (proposés dans le formulaire de création).
    public static func symbols(for category: FurnitureCategory) -> [FurnitureSymbol] {
        let specific: [FurnitureSymbol]
        switch category {
        case .bedroom: specific = [.bedSingle, .bedDouble, .bedKing, .nightstand, .wardrobe, .dresser]
        case .livingRoom: specific = [.sofa, .cornerSofa, .armchair, .tvUnit, .coffeeTable, .bookcase]
        case .office: specific = [.desk, .officeChair, .monitor, .bookcase, .filingCabinet]
        case .kitchen: specific = [.fridge, .cooktop, .kitchenCabinet, .kitchenSink, .diningTable, .roundTable, .kitchenIsland, .chair]
        case .bathroom: specific = [.shower, .bathtub, .washbasin, .vanity, .toilet, .washingMachine]
        case .storage: specific = [.shelf, .cupboard, .clothesRail]
        case .misc: specific = [.plant, .rug, .roundRug, .mirror, .decor]
        }
        return specific + [.genericBox, .genericRound]
    }
}

/// Forme de l'emprise au sol.
public enum FurnitureShape: String, Codable, CaseIterable, Sendable, Identifiable {
    case rectangle
    case square
    case circle

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .rectangle: return "Rectangle"
        case .square: return "Carré"
        case .circle: return "Cercle"
        }
    }

    public var systemImage: String {
        switch self {
        case .rectangle: return "rectangle"
        case .square: return "square"
        case .circle: return "circle"
        }
    }

    /// Les formes carrées et circulaires imposent une profondeur égale à la longueur.
    public var locksAspect: Bool { self != .rectangle }
}

/// Définition d'un meuble dans la bibliothèque personnelle (indépendante des pièces).
public struct FurnitureDefinition: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var category: FurnitureCategory
    public var symbol: FurnitureSymbol
    public var shape: FurnitureShape
    /// Longueur (axe local X), en cm.
    public var width: Double
    /// Largeur / profondeur (axe local Y), en cm.
    public var depth: Double
    /// Hauteur facultative, en cm.
    public var height: Double?
    public var color: RGBAColor
    public var notes: String
    public var isFavorite: Bool
    /// Élément fourni par le catalogue initial (modifiable comme les autres).
    public var isBuiltIn: Bool
    /// Supprimé de la bibliothèque mais conservé car encore utilisé dans un aménagement.
    public var isArchived: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, category: FurnitureCategory, symbol: FurnitureSymbol,
                shape: FurnitureShape = .rectangle, width: Double, depth: Double, height: Double? = nil,
                color: RGBAColor? = nil, notes: String = "", isFavorite: Bool = false, isBuiltIn: Bool = false,
                isArchived: Bool = false, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.category = category
        self.symbol = symbol
        self.shape = shape
        self.width = width
        self.depth = shape.locksAspect ? width : depth
        self.height = height
        self.color = color ?? category.defaultColor
        self.notes = notes
        self.isFavorite = isFavorite
        self.isBuiltIn = isBuiltIn
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var size: Size2 { Size2(width: width, height: depth) }

    /// Copie indépendante (nouvel identifiant) pour la duplication dans la bibliothèque.
    public func duplicated(name newName: String? = nil) -> FurnitureDefinition {
        var copy = self
        copy.id = UUID()
        copy.name = newName ?? "\(name) (copie)"
        copy.isBuiltIn = false
        copy.isArchived = false
        copy.createdAt = Date()
        copy.updatedAt = Date()
        return copy
    }

    /// Normalise les dimensions selon la forme et des bornes raisonnables.
    public mutating func normalize() {
        width = FurnitureDefinition.clampDimension(width)
        depth = shape.locksAspect ? width : FurnitureDefinition.clampDimension(depth)
        if let h = height { height = h > 0 ? Swift.min(h, 1_000) : nil }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = symbol.label }
    }

    public static let minDimension = 1.0
    public static let maxDimension = 2_000.0

    public static func clampDimension(_ v: Double) -> Double {
        guard v.isFinite else { return minDimension }
        return Swift.min(maxDimension, Swift.max(minDimension, v))
    }
}

/// Instance d'un meuble placée dans une disposition. Ne duplique pas la définition :
/// seules les valeurs personnalisées (surcharges) sont stockées.
public struct FurnitureItem: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var definitionID: UUID
    /// Centre de l'emprise, en cm (repère monde de la pièce).
    public var position: Vec2
    /// Rotation en degrés [0, 360), sens horaire.
    public var rotation: Double
    public var isLocked: Bool
    public var customName: String?
    public var customWidth: Double?
    public var customDepth: Double?
    public var customColor: RGBAColor?

    public init(id: UUID = UUID(), definitionID: UUID, position: Vec2, rotation: Double = 0, isLocked: Bool = false,
                customName: String? = nil, customWidth: Double? = nil, customDepth: Double? = nil,
                customColor: RGBAColor? = nil) {
        self.id = id
        self.definitionID = definitionID
        self.position = position
        self.rotation = AngleMath.normalize(rotation)
        self.isLocked = isLocked
        self.customName = customName
        self.customWidth = customWidth
        self.customDepth = customDepth
        self.customColor = customColor
    }
}

/// Vue résolue d'un meuble placé (instance + définition) utilisée pour le rendu et les calculs.
public struct PlacedFurniture: Identifiable, Hashable, Sendable {
    public var item: FurnitureItem
    public var definition: FurnitureDefinition

    public init(item: FurnitureItem, definition: FurnitureDefinition) {
        self.item = item
        self.definition = definition
    }

    public var id: UUID { item.id }
    public var name: String { item.customName ?? definition.name }
    public var symbol: FurnitureSymbol { definition.symbol }
    public var shape: FurnitureShape { definition.shape }
    public var category: FurnitureCategory { definition.category }
    public var color: RGBAColor { item.customColor ?? definition.color }
    public var height: Double? { definition.height }
    public var isLocked: Bool { item.isLocked }
    public var center: Vec2 { item.position }
    public var rotation: Double { item.rotation }

    public var size: Size2 {
        let w = item.customWidth ?? definition.width
        let d = shape.locksAspect ? w : (item.customDepth ?? definition.depth)
        return Size2(width: w, height: d)
    }

    public var box: OrientedBox { OrientedBox(center: center, size: size, rotation: rotation) }

    /// Emprise au sol exacte (rectangle orienté) ou cercle/ellipse circonscrit en polygone.
    public var footprint: [Vec2] {
        switch shape {
        case .rectangle, .square:
            return box.corners
        case .circle:
            let unit = PolygonGeometry.circle(center: .zero, radius: 1, segments: 48)
            return unit.map { p in
                Vec2(p.x * size.width / 2, p.y * size.height / 2).rotated(degrees: rotation) + center
            }
        }
    }

    public var boundingRect: Rect2 {
        switch shape {
        case .circle where abs(size.width - size.height) < 1e-9:
            return Rect2(center: center, size: size)
        default:
            return box.boundingRect
        }
    }

    public var isFloorCovering: Bool { symbol.isFloorCovering }

    public func contains(_ p: Vec2, tolerance: Double = 0) -> Bool {
        switch shape {
        case .rectangle, .square:
            return box.contains(p, tolerance: tolerance)
        case .circle:
            let l = box.toLocal(p)
            let a = size.width / 2 + tolerance, b = size.height / 2 + tolerance
            guard a > 0, b > 0 else { return false }
            return (l.x * l.x) / (a * a) + (l.y * l.y) / (b * b) <= 1
        }
    }
}
