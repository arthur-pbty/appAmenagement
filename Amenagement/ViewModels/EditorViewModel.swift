import Foundation
import CoreGraphics
import Observation
import PlanCore

/// Logique de l'éditeur 2D : sélection, gestes, magnétisme, historique, validation.
/// Les gestes sont exprimés en coordonnées écran puis convertis en cm via `viewport`.
@Observable
@MainActor
final class EditorViewModel {
    let store: AppStore
    let projectID: UUID
    let roomID: UUID

    /// Copie de travail de la pièce (persistée dans le magasin à chaque fin d'action).
    private(set) var room: Room
    private(set) var furniture: [PlacedFurniture] = []
    private(set) var issues: [PlanIssue] = []

    private var selectionStore: Set<UUID> = []
    /// Sélection courante ; toute modification recalcule les cotes.
    var selection: Set<UUID> {
        get { selectionStore }
        set {
            guard newValue != selectionStore else { return }
            selectionStore = newValue
            refreshDerived()
        }
    }
    var isMultiSelectMode = false
    var viewport = Viewport(scale: 1, offset: .zero)
    private(set) var canvasSize: CGSize = .zero
    private(set) var guides: [SnapGuide] = []
    private(set) var marquee: Rect2?
    private(set) var liveAngle: Double?
    private(set) var measurementLines: [DimensionLine] = []
    private(set) var measurementSummary = MeasurementSummary()
    private(set) var isInteracting = false
    private var history = UndoHistory<Room>(limit: 200)
    private var hasFitted = false

    /// Taille des poignées et zones tactiles (points), indépendante du zoom.
    static let handleHitRadius: CGFloat = 26
    static let rotateHandleDistance: CGFloat = 34

    private enum Interaction {
        case move(start: [UUID: Vec2], startBounds: Rect2, didRecord: Bool)
        case rotate(id: UUID, pivot: Vec2, startPointerAngle: Double, startRotation: Double, didRecord: Bool)
        case resize(id: UUID, anchor: Vec2, rotation: Double, keepsAspect: Bool, didRecord: Bool)
        case pan
        case marquee(start: Vec2)
    }
    private var interaction: Interaction?

    init(store: AppStore, projectID: UUID, roomID: UUID) {
        self.store = store
        self.projectID = projectID
        self.roomID = roomID
        self.room = store.room(projectID: projectID, roomID: roomID) ?? Room(name: "Pièce", width: 300, length: 300)
        refreshDerived()
    }

    var settings: AppSettings { store.settings }
    var unit: LengthUnit { settings.unit }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    var selectedFurniture: [PlacedFurniture] { furniture.filter { selection.contains($0.id) } }
    var singleSelection: PlacedFurniture? {
        let s = selectedFurniture
        return s.count == 1 ? s.first : nil
    }

    // MARK: - Données dérivées

    /// Recalcule meubles résolus, problèmes et cotes.
    func refreshDerived() {
        furniture = PlanScene.resolve(room.activeLayout, library: store.library)
        issues = LayoutValidator(settings: settings).validate(room: room, furniture: furniture)
        let validIDs = Set(furniture.map(\.id))
        if !selectionStore.isSubset(of: validIDs) { selectionStore = selectionStore.intersection(validIDs) }
        let selected = selectedFurniture
        if settings.showMeasurements, !selected.isEmpty {
            let others = furniture.filter { !selection.contains($0.id) }
            let result = MeasurementEngine.measure(selection: selected, others: others, room: room)
            measurementLines = result.lines
            measurementSummary = result.summary
        } else {
            measurementLines = []
            measurementSummary = MeasurementSummary()
        }
    }

    /// Recharge depuis le magasin (après une modification de la bibliothèque, par exemple).
    func reloadFromStore() {
        if let r = store.room(projectID: projectID, roomID: roomID) { room = r }
        refreshDerived()
    }

    var issuesForSelection: [PlanIssue] {
        issues.filter { !Set($0.itemIDs).isDisjoint(with: selection) }
    }

    // MARK: - Modifications (avec historique)

    /// Applique une modification discrète : historique + sauvegarde.
    func perform(_ change: (inout Room) -> Void) {
        var copy = room
        change(&copy)
        guard copy != room else { return }
        history.record(room)
        room = copy
        commit()
    }

    private func commit() {
        refreshDerived()
        store.updateRoom(room, in: projectID)
    }

    func undo() {
        guard let previous = history.undo(current: room) else { return }
        room = previous
        commit()
        Haptics.selection()
    }

    func redo() {
        guard let next = history.redo(current: room) else { return }
        room = next
        commit()
        Haptics.selection()
    }

    // MARK: - Vue

    func updateCanvasSize(_ size: CGSize) {
        let changed = size != canvasSize
        canvasSize = size
        if changed, !hasFitted, size.width > 10, size.height > 10 {
            fitToRoom(animated: false)
            hasFitted = true
        }
    }

    /// Cadre la pièce entière (avec ses murs et ses cotes).
    func fitToRoom(animated: Bool = true) {
        guard canvasSize.width > 10 else { return }
        let margin = room.wallThickness + 30
        var world = room.bounds.insetBy(-margin)
        for f in furniture { world = world.union(f.boundingRect.insetBy(-10)) }
        viewport = Viewport.fitting(world, in: Size2(canvasSize), padding: 24)
    }

    func zoom(by factor: Double, at anchor: CGPoint) {
        viewport = viewport.zoomed(by: factor, anchor: Vec2(anchor))
    }

    func zoomButton(_ factor: Double) {
        zoom(by: factor, at: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2))
    }

    func pan(by delta: CGPoint) {
        viewport = viewport.panned(by: Vec2(delta))
    }

    // MARK: - Poignées

    var handles: SelectionHandles? {
        guard !isMultiSelectMode, let f = singleSelection, !f.isLocked else { return nil }
        let box = f.box
        let topMid = box.toWorld(Vec2(0, -f.size.height / 2))
        let anchor = viewport.toScreen(topMid).cgPoint
        let up = (-box.axisY)
        let rotate = CGPoint(x: anchor.x + up.x * Self.rotateHandleDistance, y: anchor.y + up.y * Self.rotateHandleDistance)
        let corner = box.toWorld(Vec2(f.size.width / 2, f.size.height / 2))
        let c = viewport.toScreen(corner)
        let diag = (corner - f.center).normalized
        let resize = CGPoint(x: c.x + diag.x * 12, y: c.y + diag.y * 12)
        return SelectionHandles(anchor: anchor, rotate: rotate, resize: resize)
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    // MARK: - Gestes

    /// Tolérance de sélection : au moins 10 pt à l'écran pour attraper les petits meubles.
    private var hitTolerance: Double { viewport.toWorld(length: 10) }

    func handleTap(at point: CGPoint) {
        let world = viewport.toWorld(Vec2(point))
        if let hit = PlanScene.hitTest(world, in: furniture, tolerance: hitTolerance) {
            if isMultiSelectMode {
                if selection.contains(hit.id) { selection.remove(hit.id) } else { selection.insert(hit.id) }
            } else {
                selection = [hit.id]
            }
            Haptics.selection()
        } else if !selection.isEmpty {
            selection = []
        }
    }

    func handleLongPress(at point: CGPoint) {
        let world = viewport.toWorld(Vec2(point))
        guard let hit = PlanScene.hitTest(world, in: furniture, tolerance: hitTolerance) else { return }
        if !isMultiSelectMode {
            isMultiSelectMode = true
            selection.insert(hit.id)
        } else if selection.contains(hit.id) {
            selection.remove(hit.id)
        } else {
            selection.insert(hit.id)
        }
        Haptics.impact(.medium)
    }

    func beginDrag(at point: CGPoint) {
        isInteracting = true
        liveAngle = nil
        // 1. Poignées de la sélection unique.
        if let h = handles, let f = singleSelection {
            if distance(point, h.rotate) <= Self.handleHitRadius {
                let c = viewport.toScreen(f.center)
                let a = AngleMath.degrees(fromRadians: atan2(Double(point.y) - c.y, Double(point.x) - c.x))
                interaction = .rotate(id: f.id, pivot: f.center, startPointerAngle: a, startRotation: f.rotation, didRecord: false)
                liveAngle = f.rotation
                return
            }
            if let rz = h.resize, distance(point, rz) <= Self.handleHitRadius {
                let anchor = f.box.toWorld(Vec2(-f.size.width / 2, -f.size.height / 2))
                interaction = .resize(id: f.id, anchor: anchor, rotation: f.rotation, keepsAspect: f.shape.locksAspect, didRecord: false)
                return
            }
        }
        // 2. Meuble sous le doigt (priorité aux éléments déjà sélectionnés).
        let world = viewport.toWorld(Vec2(point))
        let selectedHit = selectedFurniture.last { $0.contains(world, tolerance: hitTolerance) }
        let hit = selectedHit ?? PlanScene.hitTest(world, in: furniture, tolerance: hitTolerance)
        if let hit, !hit.isLocked {
            if !selection.contains(hit.id) {
                if isMultiSelectMode { selection.insert(hit.id) } else { selection = [hit.id] }
            }
            let moving = furniture.filter { selection.contains($0.id) && !$0.isLocked }
            let start = Dictionary(uniqueKeysWithValues: moving.map { ($0.id, $0.center) })
            let bounds = Rect2(enclosing: moving.flatMap(\.footprint)) ?? hit.boundingRect
            interaction = .move(start: start, startBounds: bounds, didRecord: false)
            Haptics.impact(.light)
            return
        }
        if let hit, hit.isLocked {
            selection = [hit.id]
            Haptics.warning()
        }
        // 3. Fond : sélection rectangulaire en mode multiple, sinon déplacement du plan.
        interaction = isMultiSelectMode ? .marquee(start: world) : .pan
    }

    func updateDrag(translation: CGPoint, location: CGPoint, delta: CGPoint) {
        guard let interaction else { return }
        switch interaction {
        case .pan:
            pan(by: delta)

        case .marquee(let start):
            let current = viewport.toWorld(Vec2(location))
            marquee = Rect2(minX: start.x, minY: start.y, maxX: current.x, maxY: current.y)

        case .move(let start, let startBounds, let didRecord):
            if !didRecord {
                history.record(room)
                self.interaction = .move(start: start, startBounds: startBounds, didRecord: true)
            }
            let raw = Vec2(Double(translation.x), Double(translation.y)) / viewport.scale
            let obstacles = furniture.filter { start[$0.id] == nil && !$0.isFloorCovering }.map(\.boundingRect)
            let snap = SnapEngine(settings: settings).snap(moving: startBounds.offsetBy(raw), room: room,
                                                           obstacles: obstacles, scale: viewport.scale)
            let delta = raw + snap.correction
            if guides.isEmpty != snap.guides.isEmpty, !snap.guides.isEmpty { Haptics.selection() }
            guides = snap.guides
            var layout = room.activeLayout
            for i in layout.items.indices {
                if let origin = start[layout.items[i].id] { layout.items[i].position = origin + delta }
            }
            room.activeLayout = layout
            refreshDerived()

        case .rotate(let id, let pivot, let startPointer, let startRotation, let didRecord):
            if !didRecord {
                history.record(room)
                self.interaction = .rotate(id: id, pivot: pivot, startPointerAngle: startPointer, startRotation: startRotation, didRecord: true)
            }
            let c = viewport.toScreen(pivot)
            let a = AngleMath.degrees(fromRadians: atan2(Double(location.y) - c.y, Double(location.x) - c.x))
            var angle = AngleMath.normalize(startRotation + AngleMath.difference(a, startPointer))
            // Pas fin de 1°, aimanté aux multiples du pas de rotation (15° par défaut) à ±4°.
            let step = max(settings.rotationStep, 1)
            let snapped = AngleMath.snap(angle, step: step)
            if abs(AngleMath.difference(angle, snapped)) <= 4 {
                if liveAngle.map({ abs(AngleMath.difference($0, snapped)) > 0.01 }) ?? true { Haptics.selection() }
                angle = snapped
            } else {
                angle = AngleMath.snap(angle, step: 1)
            }
            liveAngle = angle
            if let i = room.activeLayout.items.firstIndex(where: { $0.id == id }) {
                room.activeLayout.items[i].rotation = angle
            }
            refreshDerived()

        case .resize(let id, let anchor, let rotation, let keepsAspect, let didRecord):
            if !didRecord {
                history.record(room)
                self.interaction = .resize(id: id, anchor: anchor, rotation: rotation, keepsAspect: keepsAspect, didRecord: true)
            }
            let world = viewport.toWorld(Vec2(location))
            let local = (world - anchor).rotated(degrees: -rotation)
            let step = settings.gridMode.step ?? 1
            var w = SnapEngine.round(max(local.x, 5), step: step)
            var d = SnapEngine.round(max(local.y, 5), step: step)
            w = FurnitureDefinition.clampDimension(w)
            d = FurnitureDefinition.clampDimension(d)
            if keepsAspect { let m = max(w, d); w = m; d = m }
            if let i = room.activeLayout.items.firstIndex(where: { $0.id == id }) {
                room.activeLayout.items[i].customWidth = w
                room.activeLayout.items[i].customDepth = d
                room.activeLayout.items[i].position = anchor + Vec2(w / 2, d / 2).rotated(degrees: rotation)
            }
            refreshDerived()
        }
    }

    func endDrag() {
        defer {
            interaction = nil
            guides = []
            marquee = nil
            liveAngle = nil
            isInteracting = false
        }
        guard let interaction else { return }
        switch interaction {
        case .marquee:
            if let m = marquee {
                let ids = PlanScene.items(in: m, furniture: furniture)
                selection.formUnion(ids)
                if !ids.isEmpty { Haptics.selection() }
            }
        case .move(_, _, let didRecord), .rotate(_, _, _, _, let didRecord), .resize(_, _, _, _, let didRecord):
            if didRecord {
                room.updatedAt = Date()
                room.activeLayout.updatedAt = Date()
                commit()
            }
        case .pan:
            break
        }
    }

    func cancelDrag() { endDrag() }

    // MARK: - Actions rapides

    func addFurniture(_ def: FurnitureDefinition) {
        var newID: UUID?
        perform { room in
            // Place le meuble au centre de la zone visible s'il est dans la pièce, sinon au centre de la pièce.
            var p: Vec2? = nil
            let center = viewport.toWorld(Vec2(canvasSize.width / 2, canvasSize.height / 2))
            if PolygonGeometry.contains(room.outline, point: center) { p = Vec2(center.x.rounded(), center.y.rounded()) }
            newID = LayoutEditor.addItem(def, at: p, to: &room).id
        }
        if let newID {
            isMultiSelectMode = false
            selection = [newID]
            Haptics.impact(.medium)
        }
    }

    func rotateSelection(by degrees: Double) {
        perform { LayoutEditor.rotate(selection, by: degrees, in: &$0) }
        Haptics.selection()
    }

    func setRotation(_ degrees: Double) {
        guard let f = singleSelection else { return }
        perform { LayoutEditor.setRotation(f.id, to: degrees, in: &$0) }
    }

    func duplicateSelection() {
        var newIDs: [UUID] = []
        perform { newIDs = LayoutEditor.duplicate(selection, in: &$0) }
        if !newIDs.isEmpty {
            selection = Set(newIDs)
            Haptics.impact(.light)
        }
    }

    func deleteSelection() {
        let ids = selection
        perform { LayoutEditor.delete(ids, in: &$0) }
        selection = []
        isMultiSelectMode = false
        Haptics.impact(.rigid)
    }

    var selectionIsLocked: Bool { !selectedFurniture.isEmpty && selectedFurniture.allSatisfy(\.isLocked) }

    func toggleLock() {
        let lock = !selectionIsLocked
        perform { LayoutEditor.setLocked(selection, locked: lock, in: &$0) }
        Haptics.selection()
    }

    func setColor(_ color: RGBAColor?) {
        perform { LayoutEditor.setColor(selection, color: color, in: &$0) }
    }

    func resizeSelected(width: Double, depth: Double) {
        guard let f = singleSelection else { return }
        perform { LayoutEditor.resize(f.id, width: width, depth: depth, in: &$0) }
    }

    func resetSelectedSize() {
        guard let f = singleSelection else { return }
        perform { LayoutEditor.resetSize(f.id, in: &$0) }
    }

    func renameSelected(_ name: String) {
        guard let f = singleSelection else { return }
        perform { LayoutEditor.rename(f.id, to: name, in: &$0) }
    }

    /// Position du coin haut-gauche de l'emprise (pour la saisie précise).
    func setSelectedTopLeft(x: Double, y: Double) {
        guard let f = singleSelection else { return }
        let r = f.boundingRect
        perform { LayoutEditor.setPosition(f.id, to: f.center + Vec2(x - r.minX, y - r.minY), in: &$0) }
    }

    func bringSelectionInside() {
        perform { LayoutEditor.bringInside(selection, furniture: furniture, in: &$0) }
    }

    func selectAll() {
        isMultiSelectMode = true
        selection = Set(furniture.map(\.id))
    }

    func clearSelection() {
        selection = []
        isMultiSelectMode = false
    }

    func select(_ ids: [UUID]) {
        selection = Set(ids)
        isMultiSelectMode = ids.count > 1
    }

    // MARK: - Pièce et dispositions

    func updateRoom(_ edited: Room) {
        perform { room in
            var r = edited
            r.layouts = room.layouts
            r.activeLayoutID = room.activeLayoutID
            r.clampOpenings()
            r.updatedAt = Date()
            room = r
        }
        fitToRoom()
    }

    func activateLayout(_ id: UUID) {
        selection = []
        perform { $0.activateLayout(id) }
    }

    func addLayout() {
        selection = []
        perform { $0.addLayout() }
    }

    func duplicateLayout(_ id: UUID) {
        selection = []
        perform { $0.duplicateLayout(id) }
    }

    func renameLayout(_ id: UUID, to name: String) {
        perform { $0.renameLayout(id, to: name) }
    }

    func deleteLayout(_ id: UUID) {
        selection = []
        perform { $0.deleteLayout(id) }
    }

    func furniture(for layout: RoomLayout) -> [PlacedFurniture] {
        PlanScene.resolve(layout, library: store.library)
    }

    func issues(for layout: RoomLayout) -> [PlanIssue] {
        LayoutValidator(settings: settings).validate(room: room, furniture: furniture(for: layout))
    }
}
