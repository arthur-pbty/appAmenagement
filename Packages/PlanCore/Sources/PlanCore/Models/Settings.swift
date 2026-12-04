import Foundation

public enum GridMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case off
    case cm1
    case cm5
    case cm10

    public var id: String { rawValue }

    /// Pas de la grille en cm (nil si désactivée).
    public var step: Double? {
        switch self {
        case .off: return nil
        case .cm1: return 1
        case .cm5: return 5
        case .cm10: return 10
        }
    }

    public var label: String {
        switch self {
        case .off: return "Désactivée"
        case .cm1: return "1 cm"
        case .cm5: return "5 cm"
        case .cm10: return "10 cm"
        }
    }
}

public enum AppearancePreference: String, Codable, CaseIterable, Sendable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .system: return "Automatique"
        case .light: return "Clair"
        case .dark: return "Sombre"
        }
    }
}

/// Préférences utilisateur. Décodage tolérant : toute clé absente reprend sa valeur par défaut,
/// ce qui permet d'ajouter des réglages dans les versions futures sans migration.
public struct AppSettings: Hashable, Codable, Sendable {
    public var unit: LengthUnit = .centimeters
    public var gridMode: GridMode = .cm5
    public var snapEnabled: Bool = true
    public var snapToWalls: Bool = true
    public var snapToFurniture: Bool = true
    public var snapToAlignment: Bool = true
    /// Distance d'attraction du magnétisme, en points d'écran (indépendante du zoom).
    public var snapDistancePoints: Double = 12
    public var rotationStep: Double = 15
    public var showMeasurements: Bool = true
    public var showGrid: Bool = true
    /// Largeur de passage recommandée (cm) — valeur indicative paramétrable, pas une norme.
    public var recommendedPassage: Double = 60
    /// Profondeur de dégagement recommandée devant une porte (cm).
    public var doorClearance: Double = 70
    /// Profondeur de dégagement recommandée devant une fenêtre (cm).
    public var windowClearance: Double = 40
    /// Dégagement recommandé devant un radiateur (cm).
    public var radiatorClearance: Double = 20
    /// En deçà de cet écart (cm), deux éléments sont considérés comme « accolés ».
    public var contactTolerance: Double = 1
    public var appearance: AppearancePreference = .system
    public var hapticsEnabled: Bool = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case unit, gridMode, snapEnabled, snapToWalls, snapToFurniture, snapToAlignment, snapDistancePoints,
             rotationStep, showMeasurements, showGrid, recommendedPassage, doorClearance, windowClearance,
             radiatorClearance, contactTolerance, appearance, hapticsEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        unit = (try? c.decodeIfPresent(LengthUnit.self, forKey: .unit)) ?? d.unit
        gridMode = (try? c.decodeIfPresent(GridMode.self, forKey: .gridMode)) ?? d.gridMode
        snapEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .snapEnabled)) ?? d.snapEnabled
        snapToWalls = (try? c.decodeIfPresent(Bool.self, forKey: .snapToWalls)) ?? d.snapToWalls
        snapToFurniture = (try? c.decodeIfPresent(Bool.self, forKey: .snapToFurniture)) ?? d.snapToFurniture
        snapToAlignment = (try? c.decodeIfPresent(Bool.self, forKey: .snapToAlignment)) ?? d.snapToAlignment
        snapDistancePoints = (try? c.decodeIfPresent(Double.self, forKey: .snapDistancePoints)) ?? d.snapDistancePoints
        rotationStep = (try? c.decodeIfPresent(Double.self, forKey: .rotationStep)) ?? d.rotationStep
        showMeasurements = (try? c.decodeIfPresent(Bool.self, forKey: .showMeasurements)) ?? d.showMeasurements
        showGrid = (try? c.decodeIfPresent(Bool.self, forKey: .showGrid)) ?? d.showGrid
        recommendedPassage = (try? c.decodeIfPresent(Double.self, forKey: .recommendedPassage)) ?? d.recommendedPassage
        doorClearance = (try? c.decodeIfPresent(Double.self, forKey: .doorClearance)) ?? d.doorClearance
        windowClearance = (try? c.decodeIfPresent(Double.self, forKey: .windowClearance)) ?? d.windowClearance
        radiatorClearance = (try? c.decodeIfPresent(Double.self, forKey: .radiatorClearance)) ?? d.radiatorClearance
        contactTolerance = (try? c.decodeIfPresent(Double.self, forKey: .contactTolerance)) ?? d.contactTolerance
        appearance = (try? c.decodeIfPresent(AppearancePreference.self, forKey: .appearance)) ?? d.appearance
        hapticsEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled)) ?? d.hapticsEnabled
    }
}

/// Bibliothèque personnelle de meubles.
public struct FurnitureLibrary: Hashable, Codable, Sendable {
    public var definitions: [FurnitureDefinition]

    public init(definitions: [FurnitureDefinition] = []) {
        self.definitions = definitions
    }

    /// Définitions visibles (non archivées).
    public var visible: [FurnitureDefinition] { definitions.filter { !$0.isArchived } }

    public func definition(_ id: UUID) -> FurnitureDefinition? {
        definitions.first { $0.id == id }
    }

    /// Recherche insensible à la casse et aux accents, filtrée par catégorie et favoris.
    public func search(_ query: String, category: FurnitureCategory? = nil, favoritesOnly: Bool = false) -> [FurnitureDefinition] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        return visible.filter { def in
            if let category, def.category != category { return false }
            if favoritesOnly && !def.isFavorite { return false }
            guard !q.isEmpty else { return true }
            let haystack = "\(def.name) \(def.symbol.label) \(def.category.label) \(def.notes)"
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
            return haystack.contains(q)
        }
        .sorted { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    public mutating func upsert(_ def: FurnitureDefinition) {
        var d = def
        d.normalize()
        d.updatedAt = Date()
        if let i = definitions.firstIndex(where: { $0.id == d.id }) {
            definitions[i] = d
        } else {
            definitions.append(d)
        }
    }

    @discardableResult
    public mutating func duplicate(_ id: UUID) -> FurnitureDefinition? {
        guard let def = definition(id) else { return nil }
        let copy = def.duplicated()
        definitions.append(copy)
        return copy
    }

    public mutating func toggleFavorite(_ id: UUID) {
        guard let i = definitions.firstIndex(where: { $0.id == id }) else { return }
        definitions[i].isFavorite.toggle()
    }

    /// Supprime une définition. Si elle est encore utilisée dans un aménagement (`inUse`),
    /// elle est archivée (masquée) pour que les meubles placés restent intacts.
    public mutating func remove(_ id: UUID, inUse: Bool) {
        guard let i = definitions.firstIndex(where: { $0.id == id }) else { return }
        if inUse {
            definitions[i].isArchived = true
            definitions[i].isFavorite = false
        } else {
            definitions.remove(at: i)
        }
    }
}
