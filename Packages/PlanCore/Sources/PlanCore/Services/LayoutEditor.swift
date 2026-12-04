import Foundation

/// Résolution des meubles d'une disposition (instance + définition de bibliothèque).
public enum PlanScene {

    /// Définition de secours si une définition a disparu (fichier corrompu, import partiel…).
    public static func placeholderDefinition(id: UUID) -> FurnitureDefinition {
        FurnitureDefinition(id: id, name: "Meuble introuvable", category: .misc, symbol: .genericBox,
                            width: 50, depth: 50, color: Palette.charcoal)
    }

    /// Meubles dans l'ordre de dessin : revêtements de sol d'abord, puis les autres.
    public static func resolve(_ layout: RoomLayout, library: FurnitureLibrary) -> [PlacedFurniture] {
        let index = Dictionary(library.definitions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let placed = layout.items.map { item in
            PlacedFurniture(item: item, definition: index[item.definitionID] ?? placeholderDefinition(id: item.definitionID))
        }
        return placed.filter(\.isFloorCovering) + placed.filter { !$0.isFloorCovering }
    }

    /// Meuble le plus haut (dernier dessiné) sous un point, avec tolérance en cm.
    public static func hitTest(_ point: Vec2, in furniture: [PlacedFurniture], tolerance: Double = 0) -> PlacedFurniture? {
        if let exact = furniture.last(where: { $0.contains(point) }) { return exact }
        guard tolerance > 0 else { return nil }
        // Tolérance : on retient le plus proche parmi ceux touchés avec marge (petits meubles).
        return furniture
            .filter { $0.contains(point, tolerance: tolerance) }
            .min { $0.center.distance(to: point) < $1.center.distance(to: point) }
    }

    /// Meubles dont l'emprise intersecte un rectangle de sélection.
    public static func items(in rect: Rect2, furniture: [PlacedFurniture]) -> [UUID] {
        let poly = rect.corners
        return furniture.filter { f in
            f.boundingRect.intersects(rect) && (PolygonGeometry.convexOverlapDepth(f.footprint, poly) > 0 || rect.contains(f.center))
        }.map(\.id)
    }

    /// Indique si une définition est utilisée dans au moins une disposition.
    public static func isDefinitionUsed(_ id: UUID, in projects: [Project]) -> Bool {
        projects.contains { p in
            p.rooms.contains { r in r.layouts.contains { l in l.items.contains { $0.definitionID == id } } }
        }
    }
}

/// Opérations d'édition pures sur la disposition active d'une pièce.
/// Toutes les actions modifient les données réelles (et non le seul dessin).
public enum LayoutEditor {

    /// Ajoute une instance d'un meuble de la bibliothèque (au centre de la pièce par défaut),
    /// décalée en cascade si la place exacte est déjà prise par une autre instance.
    @discardableResult
    public static func addItem(_ definition: FurnitureDefinition, at position: Vec2? = nil, to room: inout Room) -> FurnitureItem {
        var p = position ?? room.bounds.center
        do {
            // Évite d'empiler deux instances exactement au même endroit (ajouts successifs).
            let existing = Set(room.activeLayout.items.map { Vec2(($0.position.x).rounded(), ($0.position.y).rounded()) })
            var guardCount = 0
            while existing.contains(Vec2(p.x.rounded(), p.y.rounded())) && guardCount < 50 {
                p += Vec2(20, 20)
                guardCount += 1
            }
        }
        let item = FurnitureItem(definitionID: definition.id, position: p)
        room.activeLayout.items.append(item)
        touch(&room)
        return item
    }

    /// Déplace les meubles non verrouillés.
    public static func move(_ ids: Set<UUID>, by delta: Vec2, in room: inout Room) {
        guard delta != .zero else { return }
        mutateItems(ids, in: &room) { item in
            guard !item.isLocked else { return }
            item.position += delta
        }
    }

    /// Positionne précisément un meuble (centre, en cm).
    public static func setPosition(_ id: UUID, to position: Vec2, in room: inout Room) {
        mutateItems([id], in: &room) { item in
            guard !item.isLocked else { return }
            item.position = position
        }
    }

    /// Pivote d'un angle relatif. Une sélection multiple pivote en bloc autour de son centre.
    public static func rotate(_ ids: Set<UUID>, by degrees: Double, in room: inout Room) {
        let movable = room.activeLayout.items.filter { ids.contains($0.id) && !$0.isLocked }
        guard !movable.isEmpty, degrees != 0 else { return }
        let pivot = movable.count == 1 ? movable[0].position
            : movable.map(\.position).reduce(Vec2.zero, +) / Double(movable.count)
        mutateItems(Set(movable.map(\.id)), in: &room) { item in
            item.rotation = AngleMath.normalize(item.rotation + degrees)
            if movable.count > 1 {
                item.position = item.position.rotated(degrees: degrees, around: pivot)
                // Évite l'accumulation d'erreurs flottantes sur des rotations répétées.
                item.position = Vec2((item.position.x * 1e6).rounded() / 1e6, (item.position.y * 1e6).rounded() / 1e6)
            }
        }
    }

    /// Fixe l'angle absolu d'un meuble.
    public static func setRotation(_ id: UUID, to degrees: Double, in room: inout Room) {
        mutateItems([id], in: &room) { item in
            guard !item.isLocked else { return }
            item.rotation = AngleMath.normalize(degrees)
        }
    }

    /// Duplique les meubles (décalage de 20 cm) et renvoie les nouveaux identifiants.
    @discardableResult
    public static func duplicate(_ ids: Set<UUID>, in room: inout Room, offset: Vec2 = Vec2(20, 20)) -> [UUID] {
        var newIDs: [UUID] = []
        let sources = room.activeLayout.items.filter { ids.contains($0.id) }
        for source in sources {
            var copy = source
            copy.id = UUID()
            copy.position += offset
            copy.isLocked = false
            room.activeLayout.items.append(copy)
            newIDs.append(copy.id)
        }
        if !newIDs.isEmpty { touch(&room) }
        return newIDs
    }

    /// Retire des meubles de la disposition (la bibliothèque n'est jamais modifiée).
    public static func delete(_ ids: Set<UUID>, in room: inout Room) {
        let before = room.activeLayout.items.count
        room.activeLayout.items.removeAll { ids.contains($0.id) }
        if room.activeLayout.items.count != before { touch(&room) }
    }

    public static func setLocked(_ ids: Set<UUID>, locked: Bool, in room: inout Room) {
        mutateItems(ids, in: &room) { $0.isLocked = locked }
    }

    /// Dimensions propres à cette instance (la définition de bibliothèque reste inchangée).
    public static func resize(_ id: UUID, width: Double, depth: Double, in room: inout Room) {
        mutateItems([id], in: &room) { item in
            item.customWidth = FurnitureDefinition.clampDimension(width)
            item.customDepth = FurnitureDefinition.clampDimension(depth)
        }
    }

    public static func resetSize(_ id: UUID, in room: inout Room) {
        mutateItems([id], in: &room) { item in
            item.customWidth = nil
            item.customDepth = nil
        }
    }

    public static func setColor(_ ids: Set<UUID>, color: RGBAColor?, in room: inout Room) {
        mutateItems(ids, in: &room) { $0.customColor = color }
    }

    public static func rename(_ id: UUID, to name: String?, in room: inout Room) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        mutateItems([id], in: &room) { $0.customName = (trimmed?.isEmpty ?? true) ? nil : trimmed }
    }

    /// Ramène les meubles sélectionnés à l'intérieur des limites de la pièce.
    public static func bringInside(_ ids: Set<UUID>, furniture: [PlacedFurniture], in room: inout Room) {
        let bounds = room.bounds
        for f in furniture where ids.contains(f.id) && !f.isLocked {
            let r = f.boundingRect
            var d = Vec2.zero
            if r.width <= bounds.width {
                if r.minX < bounds.minX { d.x = bounds.minX - r.minX } else if r.maxX > bounds.maxX { d.x = bounds.maxX - r.maxX }
            } else { d.x = bounds.midX - r.midX }
            if r.height <= bounds.height {
                if r.minY < bounds.minY { d.y = bounds.minY - r.minY } else if r.maxY > bounds.maxY { d.y = bounds.maxY - r.maxY }
            } else { d.y = bounds.midY - r.midY }
            move([f.id], by: d, in: &room)
        }
    }

    // MARK: - Interne

    private static func mutateItems(_ ids: Set<UUID>, in room: inout Room, _ body: (inout FurnitureItem) -> Void) {
        var changed = false
        var layout = room.activeLayout
        for i in layout.items.indices where ids.contains(layout.items[i].id) {
            let before = layout.items[i]
            body(&layout.items[i])
            if layout.items[i] != before { changed = true }
        }
        if changed {
            room.activeLayout = layout
            touch(&room)
        }
    }

    private static func touch(_ room: inout Room) {
        let now = Date()
        room.activeLayout.updatedAt = now
        room.updatedAt = now
    }
}
