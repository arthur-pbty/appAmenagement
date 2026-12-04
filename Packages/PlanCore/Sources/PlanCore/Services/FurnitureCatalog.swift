import Foundation

/// Catalogue initial copié dans la bibliothèque personnelle au premier lancement.
/// Dimensions usuelles du commerce (indicatives), toutes modifiables par l'utilisateur.
public enum FurnitureCatalog {

    public static func defaults() -> [FurnitureDefinition] {
        func d(_ name: String, _ cat: FurnitureCategory, _ sym: FurnitureSymbol, _ w: Double, _ dp: Double, h: Double? = nil,
               shape: FurnitureShape = .rectangle, color: RGBAColor? = nil) -> FurnitureDefinition {
            FurnitureDefinition(name: name, category: cat, symbol: sym, shape: shape, width: w, depth: dp, height: h,
                                color: color, isBuiltIn: true)
        }
        return [
            // Chambre
            d("Lit simple 90 × 190", .bedroom, .bedSingle, 90, 190, h: 50),
            d("Lit double 140 × 190", .bedroom, .bedDouble, 140, 190, h: 50),
            d("Lit queen 160 × 200", .bedroom, .bedDouble, 160, 200, h: 50),
            d("Lit king size 180 × 200", .bedroom, .bedKing, 180, 200, h: 50),
            d("Table de chevet", .bedroom, .nightstand, 45, 40, h: 55, color: Palette.oak),
            d("Armoire 2 portes", .bedroom, .wardrobe, 100, 60, h: 200, color: Palette.walnut),
            d("Commode", .bedroom, .dresser, 80, 45, h: 80, color: Palette.oak),
            // Salon
            d("Canapé 3 places", .livingRoom, .sofa, 210, 95, h: 85),
            d("Canapé d'angle", .livingRoom, .cornerSofa, 260, 180, h: 85),
            d("Fauteuil", .livingRoom, .armchair, 80, 85, h: 85),
            d("Meuble TV", .livingRoom, .tvUnit, 160, 42, h: 50, color: Palette.walnut),
            d("Table basse", .livingRoom, .coffeeTable, 110, 60, h: 40, color: Palette.oak),
            d("Bibliothèque", .livingRoom, .bookcase, 80, 30, h: 180, color: Palette.oak),
            // Bureau
            d("Bureau 140 × 70", .office, .desk, 140, 70, h: 75),
            d("Chaise de bureau", .office, .officeChair, 60, 60, h: 110, color: Palette.charcoal),
            d("Écran 27\"", .office, .monitor, 62, 20, h: 45, color: Palette.charcoal),
            d("Caisson à tiroirs", .office, .filingCabinet, 42, 55, h: 60, color: Palette.steel),
            d("Rangement bas", .office, .kitchenCabinet, 80, 40, h: 80, color: Palette.oak),
            // Cuisine
            d("Réfrigérateur", .kitchen, .fridge, 60, 65, h: 180),
            d("Four / plaque de cuisson", .kitchen, .cooktop, 60, 60, h: 90),
            d("Meuble bas 60 cm", .kitchen, .kitchenCabinet, 60, 60, h: 90),
            d("Évier", .kitchen, .kitchenSink, 120, 60, h: 90),
            d("Table 4 personnes", .kitchen, .diningTable, 120, 80, h: 75, color: Palette.oak),
            d("Table ronde Ø 110", .kitchen, .roundTable, 110, 110, h: 75, shape: .circle, color: Palette.oak),
            d("Îlot central", .kitchen, .kitchenIsland, 180, 90, h: 90),
            d("Chaise", .kitchen, .chair, 45, 50, h: 85, color: Palette.walnut),
            // Salle de bain
            d("Douche 90 × 90", .bathroom, .shower, 90, 90, shape: .square),
            d("Baignoire", .bathroom, .bathtub, 170, 75, h: 60),
            d("Lavabo", .bathroom, .washbasin, 55, 45, h: 85, color: Palette.porcelain),
            d("Meuble vasque", .bathroom, .vanity, 80, 50, h: 85),
            d("WC", .bathroom, .toilet, 38, 65, h: 80, color: Palette.porcelain),
            d("Lave-linge", .bathroom, .washingMachine, 60, 60, h: 85, color: Palette.porcelain),
            // Rangement
            d("Étagère", .storage, .shelf, 80, 35, h: 180),
            d("Placard", .storage, .cupboard, 120, 60, h: 220),
            d("Penderie", .storage, .clothesRail, 120, 50, h: 170, color: Palette.steel),
            // Divers
            d("Plante", .misc, .plant, 50, 50, h: 120, shape: .circle),
            d("Tapis 160 × 230", .misc, .rug, 160, 230, h: 1, color: Palette.rose),
            d("Tapis rond Ø 150", .misc, .roundRug, 150, 150, h: 1, shape: .circle, color: Palette.rose),
            d("Miroir sur pied", .misc, .mirror, 60, 35, h: 170, color: Palette.sky),
            d("Décoration", .misc, .decor, 40, 40, h: 60, shape: .square, color: Palette.terracotta)
        ]
    }

    /// Bibliothèque initiale.
    public static func initialLibrary() -> FurnitureLibrary {
        FurnitureLibrary(definitions: defaults())
    }

    /// Réintègre les éléments du catalogue manquants (supprimés par l'utilisateur), sans toucher aux autres.
    public static func restoreMissingDefaults(in library: inout FurnitureLibrary) -> Int {
        let existing = Set(library.visible.filter(\.isBuiltIn).map { "\($0.symbol.rawValue)|\($0.name)" })
        var added = 0
        for def in defaults() where !existing.contains("\(def.symbol.rawValue)|\(def.name)") {
            library.definitions.append(def)
            added += 1
        }
        return added
    }
}
