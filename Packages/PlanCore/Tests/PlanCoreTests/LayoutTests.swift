import XCTest
@testable import PlanCore

/// Jeu d'essai commun : chambre 400 × 350 cm.
struct Fixture {
    var library = FurnitureLibrary(definitions: [
        FurnitureDefinition(name: "Bureau", category: .office, symbol: .desk, width: 140, depth: 70),
        FurnitureDefinition(name: "Lit", category: .bedroom, symbol: .bedDouble, width: 140, depth: 190),
        FurnitureDefinition(name: "Tapis", category: .misc, symbol: .rug, width: 200, depth: 140),
        FurnitureDefinition(name: "Table ronde", category: .kitchen, symbol: .roundTable, shape: .circle, width: 100, depth: 100)
    ])
    var room = Room(name: "Chambre", type: .bedroom, width: 400, length: 350)

    var desk: FurnitureDefinition { library.definitions[0] }
    var bed: FurnitureDefinition { library.definitions[1] }
    var rug: FurnitureDefinition { library.definitions[2] }
    var roundTable: FurnitureDefinition { library.definitions[3] }

    func placed() -> [PlacedFurniture] { PlanScene.resolve(room.activeLayout, library: library) }

    func issues(_ settings: AppSettings = AppSettings()) -> [PlanIssue] {
        LayoutValidator(settings: settings).validate(room: room, furniture: placed())
    }
}

final class ValidationTests: XCTestCase {

    func testFurnitureInsideRoomHasNoOutsideIssue() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(70, 35), to: &f.room) // collé au coin haut-gauche
        XCTAssertFalse(f.issues().contains { $0.kind == .outsideRoom })
    }

    func testFurnitureOutsideRoomIsDetected() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(60, 35), to: &f.room) // dépasse de 10 cm à gauche
        let issue = f.issues().first { $0.kind == .outsideRoom }
        XCTAssertNotNil(issue)
        XCTAssertEqual(issue?.severity, .error)
    }

    func testRotationMakesFurnitureLeaveRoom() {
        var f = Fixture()
        let item = LayoutEditor.addItem(f.desk, at: Vec2(70, 200), to: &f.room)
        XCTAssertFalse(f.issues().contains { $0.kind == .outsideRoom })
        LayoutEditor.rotate([item.id], by: 90, in: &f.room) // 70 × 140 centré en x=70 → ok
        XCTAssertFalse(f.issues().contains { $0.kind == .outsideRoom })
        LayoutEditor.rotate([item.id], by: -45, in: &f.room) // diagonale ≈ 148 de large → sort à gauche
        XCTAssertTrue(f.issues().contains { $0.kind == .outsideRoom })
    }

    func testOverlapBetweenFurnitureIsDetected() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(150, 120), to: &f.room)
        let overlap = f.issues().filter { $0.kind == .overlap }
        XCTAssertEqual(overlap.count, 1)
        XCTAssertEqual(overlap.first?.severity, .error)
    }

    func testTouchingFurnitureIsNotOverlap() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(240, 100), to: &f.room) // bord à bord
        XCTAssertFalse(f.issues().contains { $0.kind == .overlap })
    }

    func testRugMayBeCoveredByFurniture() {
        var f = Fixture()
        LayoutEditor.addItem(f.rug, at: Vec2(200, 175), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(200, 175), to: &f.room)
        XCTAssertFalse(f.issues().contains { $0.kind == .overlap })
    }

    func testCircleOverlapUsesRealShape() {
        var f = Fixture()
        // Table ronde Ø100 centrée en (200,200) ; bureau dont le coin est dans l'AABB mais hors du disque.
        LayoutEditor.addItem(f.roundTable, at: Vec2(200, 200), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(80, 115), to: &f.room) // coin bas-droit en (150,150)
        XCTAssertFalse(f.issues().contains { $0.kind == .overlap })
        f.room.activeLayout.items[1].position = Vec2(100, 135) // coin (170,170) : dans le disque
        XCTAssertTrue(f.issues().contains { $0.kind == .overlap })
    }

    func testDoorSwingBlockedIsError() {
        var f = Fixture()
        // Porte de 80 cm sur le mur du haut, à 100 cm du coin gauche, ouvrant vers l'intérieur.
        f.room.openings = [Opening(kind: .door, wallIndex: 0, offset: 100, width: 80, hinge: .left, swing: .inward)]
        LayoutEditor.addItem(f.desk, at: Vec2(150, 60), to: &f.room)
        let issue = f.issues().first { $0.kind == .doorBlocked }
        XCTAssertNotNil(issue)
        XCTAssertEqual(issue?.severity, .error)
    }

    func testDoorClearanceIsOnlyWarning() {
        var f = Fixture()
        f.room.openings = [Opening(kind: .door, wallIndex: 0, offset: 100, width: 80, swing: .outward)]
        LayoutEditor.addItem(f.desk, at: Vec2(150, 60), to: &f.room)
        let kinds = f.issues().map(\.kind)
        XCTAssertFalse(kinds.contains(.doorBlocked))
        XCTAssertTrue(kinds.contains(.doorAccess))
    }

    func testRadiatorAndWindow() {
        var f = Fixture()
        f.room.openings = [
            Opening(kind: .radiator, wallIndex: 1, offset: 100, width: 80, depth: 12),
            Opening(kind: .window, wallIndex: 2, offset: 150, width: 100, sillHeight: 90)
        ]
        // Bureau tourné de 90° collé au radiateur (mur de droite, x = 400) : à 5 cm.
        let it = LayoutEditor.addItem(f.desk, at: Vec2(400 - 12 - 5 - 35, 140), to: &f.room)
        LayoutEditor.rotate([it.id], by: 90, in: &f.room)
        XCTAssertTrue(f.issues().contains { $0.kind == .radiatorBlocked })
        // Lit (hauteur 0 inconnue ⇒ considéré haut) devant la fenêtre du bas.
        LayoutEditor.addItem(f.bed, at: Vec2(200, 350 - 95), to: &f.room)
        XCTAssertTrue(f.issues().contains { $0.kind == .windowAccess })
    }

    func testNarrowPassageUsesConfigurableThreshold() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(100 + 140 + 40, 100), to: &f.room) // 40 cm d'écart
        var settings = AppSettings()
        settings.recommendedPassage = 60
        let narrow = f.issues(settings).filter { $0.kind == .narrowPassage && $0.itemIDs.count == 2 }
        XCTAssertEqual(narrow.count, 1)
        XCTAssertEqual(narrow.first?.severity, .warning)
        XCTAssertTrue(narrow.first!.message.contains("40 cm"))
        settings.recommendedPassage = 30
        XCTAssertTrue(f.issues(settings).filter { $0.kind == .narrowPassage && $0.itemIDs.count == 2 }.isEmpty)
    }

    func testSeverityOrdering() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(150, 120), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(100, 300), to: &f.room)
        let issues = f.issues()
        XCTAssertEqual(issues.first?.severity, .error)
        XCTAssertEqual(issues.map(\.severity), issues.map(\.severity).sorted(by: >))
        XCTAssertEqual(Set(issues.map(\.id)).count, issues.count, "Identifiants uniques")
    }
}

final class SnapTests: XCTestCase {

    func testSnapToWallWhenClose() {
        let f = Fixture()
        let engine = SnapEngine(settings: AppSettings())
        // Bureau dont le bord gauche est à 4 cm du mur gauche, échelle 1 pt/cm (seuil 12 cm).
        let moving = Rect2(x: 4, y: 100, width: 140, height: 70)
        let r = engine.snap(moving: moving, room: f.room, obstacles: [], scale: 1)
        XCTAssertEqual(r.correction.x, -4, accuracy: 1e-9)
        XCTAssertTrue(r.snappedX)
        XCTAssertTrue(r.guides.contains { $0.kind == .wall })
    }

    func testSnapToCorner() {
        let f = Fixture()
        let engine = SnapEngine(settings: AppSettings())
        let moving = Rect2(x: 400 - 140 + 6, y: 350 - 70 - 5, width: 140, height: 70)
        let r = engine.snap(moving: moving, room: f.room, obstacles: [], scale: 1)
        XCTAssertEqual(moving.maxX + r.correction.x, 400, accuracy: 1e-9)
        XCTAssertEqual(moving.maxY + r.correction.y, 350, accuracy: 1e-9)
    }

    func testSnapThresholdDependsOnZoom() {
        let f = Fixture()
        let engine = SnapEngine(settings: AppSettings())
        let moving = Rect2(x: 8, y: 100, width: 140, height: 70)
        // À 4 pt/cm, le seuil de 12 pt vaut 3 cm : 8 cm n'attire plus vers le mur.
        let zoomed = engine.snap(moving: moving, room: f.room, obstacles: [], scale: 4)
        XCTAssertFalse(zoomed.guides.contains { $0.kind == .wall })
        let far = engine.snap(moving: moving, room: f.room, obstacles: [], scale: 1)
        XCTAssertTrue(far.guides.contains { $0.kind == .wall })
    }

    func testSnapToOtherFurnitureEdge() {
        let f = Fixture()
        var settings = AppSettings()
        settings.snapToAlignment = false
        let engine = SnapEngine(settings: settings)
        let other = Rect2(x: 100, y: 100, width: 100, height: 50)
        let moving = Rect2(x: 205, y: 110, width: 50, height: 30)
        let r = engine.snap(moving: moving, room: f.room, obstacles: [other], scale: 1)
        XCTAssertEqual(moving.minX + r.correction.x, 200, accuracy: 1e-9)
        XCTAssertTrue(r.guides.contains { $0.kind == .furniture })
    }

    func testAlignmentSnap() {
        let f = Fixture()
        var settings = AppSettings()
        settings.snapToFurniture = false
        settings.snapToWalls = false
        let engine = SnapEngine(settings: settings)
        let other = Rect2(x: 100, y: 50, width: 100, height: 50) // centre x = 150
        let moving = Rect2(x: 127, y: 250, width: 50, height: 30) // centre x = 152
        let r = engine.snap(moving: moving, room: f.room, obstacles: [other], scale: 1)
        XCTAssertEqual(moving.midX + r.correction.x, 150, accuracy: 1e-9)
        XCTAssertTrue(r.guides.contains { $0.kind == .alignment })
    }

    func testGridSnapWhenNoMagnet() {
        let f = Fixture()
        var settings = AppSettings()
        settings.snapEnabled = false
        settings.gridMode = .cm10
        let engine = SnapEngine(settings: settings)
        let moving = Rect2(x: 123, y: 187, width: 50, height: 30)
        let r = engine.snap(moving: moving, room: f.room, obstacles: [], scale: 1)
        XCTAssertEqual(moving.minX + r.correction.x, 120, accuracy: 1e-9)
        XCTAssertEqual(moving.minY + r.correction.y, 190, accuracy: 1e-9)
        settings.gridMode = .off
        let none = SnapEngine(settings: settings).snap(moving: moving, room: f.room, obstacles: [], scale: 1)
        XCTAssertEqual(none.correction, .zero)
    }
}

final class EditorTests: XCTestCase {

    func testMoveRespectsLock() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let b = LayoutEditor.addItem(f.desk, at: Vec2(100, 250), to: &f.room)
        LayoutEditor.setLocked([b.id], locked: true, in: &f.room)
        LayoutEditor.move([a.id, b.id], by: Vec2(10, 5), in: &f.room)
        let items = f.room.activeLayout.items
        XCTAssertEqual(items[0].position, Vec2(110, 105))
        XCTAssertEqual(items[1].position, Vec2(100, 250))
    }

    func testDuplicateAndDeleteNeverTouchLibrary() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let copies = LayoutEditor.duplicate([a.id], in: &f.room)
        XCTAssertEqual(copies.count, 1)
        XCTAssertEqual(f.room.activeLayout.items.count, 2)
        XCTAssertEqual(f.room.activeLayout.items[1].definitionID, f.desk.id)
        XCTAssertEqual(f.room.activeLayout.items[1].position, Vec2(120, 120))
        LayoutEditor.delete([a.id] , in: &f.room)
        LayoutEditor.delete(Set(copies), in: &f.room)
        XCTAssertTrue(f.room.activeLayout.items.isEmpty)
        XCTAssertEqual(f.library.definitions.count, 4)
    }

    func testGroupRotationAroundCenter() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let b = LayoutEditor.addItem(f.desk, at: Vec2(300, 100), to: &f.room)
        for _ in 0..<4 { LayoutEditor.rotate([a.id, b.id], by: 90, in: &f.room) }
        let items = f.room.activeLayout.items
        XCTAssertTrue(items[0].position.isApproximatelyEqual(to: Vec2(100, 100), tolerance: 1e-6))
        XCTAssertTrue(items[1].position.isApproximatelyEqual(to: Vec2(300, 100), tolerance: 1e-6))
        XCTAssertEqual(items[0].rotation, 0)
        LayoutEditor.rotate([a.id, b.id], by: 90, in: &f.room)
        let rotated = f.room.activeLayout.items
        XCTAssertTrue(rotated[0].position.isApproximatelyEqual(to: Vec2(200, 0), tolerance: 1e-6))
        XCTAssertTrue(rotated[1].position.isApproximatelyEqual(to: Vec2(200, 200), tolerance: 1e-6))
    }

    func testResizeOverridesInstanceOnly() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.resize(a.id, width: 160, depth: 80, in: &f.room)
        let placed = f.placed()[0]
        XCTAssertEqual(placed.size, Size2(width: 160, height: 80))
        XCTAssertEqual(f.library.definitions[0].width, 140)
        LayoutEditor.resetSize(a.id, in: &f.room)
        XCTAssertEqual(f.placed()[0].size, Size2(width: 140, height: 70))
    }

    func testHitTestSelectsTopmostAndIgnoresEmpty() {
        var f = Fixture()
        let rug = LayoutEditor.addItem(f.rug, at: Vec2(200, 175), to: &f.room)
        let desk = LayoutEditor.addItem(f.desk, at: Vec2(200, 175), to: &f.room)
        let furniture = f.placed()
        XCTAssertEqual(PlanScene.hitTest(Vec2(200, 175), in: furniture)?.id, desk.id)
        XCTAssertEqual(PlanScene.hitTest(Vec2(110, 175), in: furniture)?.id, rug.id)
        XCTAssertNil(PlanScene.hitTest(Vec2(10, 10), in: furniture))
        // Rotation : le point hors du rectangle tourné n'est plus touché.
        LayoutEditor.rotate([desk.id], by: 90, in: &f.room)
        XCTAssertNotEqual(PlanScene.hitTest(Vec2(260, 175), in: f.placed())?.id, desk.id)
    }

    func testMarqueeSelection() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        _ = LayoutEditor.addItem(f.desk, at: Vec2(300, 300), to: &f.room)
        let ids = PlanScene.items(in: Rect2(x: 0, y: 0, width: 150, height: 150), furniture: f.placed())
        XCTAssertEqual(ids, [a.id])
    }

    func testBringInside() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(30, 340), to: &f.room)
        LayoutEditor.bringInside([a.id], furniture: f.placed(), in: &f.room)
        let r = f.placed()[0].boundingRect
        XCTAssertEqual(r.minX, 0, accuracy: 1e-9)
        XCTAssertEqual(r.maxY, 350, accuracy: 1e-9)
    }

    func testUndoRedo() {
        var f = Fixture()
        var history = UndoHistory<Room>()
        let s0 = f.room
        history.record(f.room)
        let a = LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let s1 = f.room
        history.record(f.room)
        LayoutEditor.move([a.id], by: Vec2(50, 0), in: &f.room)
        let s2 = f.room

        f.room = history.undo(current: f.room)!
        XCTAssertEqual(f.room, s1)
        f.room = history.undo(current: f.room)!
        XCTAssertEqual(f.room, s0)
        XCTAssertNil(history.undo(current: f.room))
        f.room = history.redo(current: f.room)!
        f.room = history.redo(current: f.room)!
        XCTAssertEqual(f.room, s2)
        XCTAssertFalse(history.canRedo)

        // Une nouvelle action efface la pile « rétablir ».
        f.room = history.undo(current: f.room)!
        history.record(f.room)
        LayoutEditor.delete([a.id], in: &f.room)
        XCTAssertFalse(history.canRedo)
    }

    func testUndoHistoryLimit() {
        var history = UndoHistory<Int>(limit: 3)
        for i in 0..<10 { history.record(i) }
        XCTAssertEqual(history.undoStack, [7, 8, 9])
    }
}

final class MeasurementTests: XCTestCase {

    func testDistancesToWalls() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(120, 80), to: &f.room) // x ∈ [50,190], y ∈ [45,115]
        let placed = f.placed()
        let (lines, summary) = MeasurementEngine.measure(selection: placed, others: [], room: f.room)
        XCTAssertEqual(summary.toLeftWall!, 50, accuracy: 1e-6)
        XCTAssertEqual(summary.toRightWall!, 210, accuracy: 1e-6)
        XCTAssertEqual(summary.toTopWall!, 45, accuracy: 1e-6)
        XCTAssertEqual(summary.toBottomWall!, 235, accuracy: 1e-6)
        XCTAssertEqual(lines.filter { $0.kind == .wall }.count, 4)
    }

    func testDistancesAfterRotationUseRealCorners() {
        var f = Fixture()
        let a = LayoutEditor.addItem(f.desk, at: Vec2(200, 175), to: &f.room)
        LayoutEditor.rotate([a.id], by: 90, in: &f.room) // 70 × 140
        let (_, summary) = MeasurementEngine.measure(selection: f.placed(), others: [], room: f.room)
        XCTAssertEqual(summary.toLeftWall!, 165, accuracy: 1e-6)
        XCTAssertEqual(summary.toTopWall!, 105, accuracy: 1e-6)
    }

    func testDistanceToNeighbourAndDoor() {
        var f = Fixture()
        f.room.openings = [Opening(kind: .door, wallIndex: 0, offset: 300, width: 80)]
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        LayoutEditor.addItem(f.desk, at: Vec2(100 + 140 + 30, 100), to: &f.room)
        let placed = f.placed()
        let (lines, summary) = MeasurementEngine.measure(selection: [placed[0]], others: [placed[1]], room: f.room)
        XCTAssertEqual(summary.nearestFurniture!.distance, 30, accuracy: 1e-6)
        XCTAssertNotNil(lines.first { $0.kind == .furniture && $0.direction == .right && abs($0.length - 30) < 1e-6 })
        XCTAssertNotNil(summary.nearestDoor)
    }
}

final class LayoutManagementTests: XCTestCase {

    func testCreateAndDuplicateLayouts() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let firstID = f.room.activeLayoutID
        let copy = f.room.duplicateLayout(firstID)!
        XCTAssertEqual(f.room.layouts.count, 2)
        XCTAssertEqual(f.room.activeLayoutID, copy.id)
        XCTAssertEqual(copy.items.count, 1)
        XCTAssertNotEqual(copy.items[0].id, f.room.layouts[0].items[0].id, "Nouvelles instances")
        XCTAssertEqual(copy.items[0].definitionID, f.room.layouts[0].items[0].definitionID, "Même définition (pas de duplication)")

        // Modifier la copie ne touche pas l'original.
        LayoutEditor.move([copy.items[0].id], by: Vec2(50, 0), in: &f.room)
        XCTAssertEqual(f.room.layouts[0].items[0].position, Vec2(100, 100))
        XCTAssertEqual(f.room.layouts[1].items[0].position, Vec2(150, 100))

        let empty = f.room.addLayout()
        XCTAssertEqual(empty.name, "Disposition 3")
        XCTAssertTrue(f.room.activeLayout.items.isEmpty)

        f.room.renameLayout(empty.id, to: "  Option bureau  ")
        XCTAssertEqual(f.room.activeLayout.name, "Option bureau")

        // Restaurer = réactiver une disposition.
        f.room.activateLayout(firstID)
        XCTAssertEqual(f.room.activeLayout.items.count, 1)
    }

    func testDeleteLayoutKeepsAtLeastOne() {
        var f = Fixture()
        let only = f.room.activeLayoutID
        XCTAssertFalse(f.room.deleteLayout(only))
        let second = f.room.addLayout()
        XCTAssertTrue(f.room.deleteLayout(second.id))
        XCTAssertEqual(f.room.activeLayoutID, only)
    }

    func testRoomResizeClampsOpenings() {
        var room = Room(name: "Test", width: 400, length: 300)
        room.openings = [Opening(kind: .window, wallIndex: 0, offset: 320, width: 100)]
        room.resize(width: 250, length: 300)
        XCTAssertEqual(room.width, 250)
        XCTAssertEqual(room.openings[0].offset + room.openings[0].width, 250, accuracy: 1e-9)
        XCTAssertEqual(room.area, 250 * 300, accuracy: 1e-9)
        XCTAssertTrue(room.isRectangle)
    }

    func testWallsHaveInwardNormals() {
        let room = Room(name: "Test", width: 400, length: 300)
        let walls = room.walls
        XCTAssertEqual(walls.count, 4)
        XCTAssertTrue(walls[0].inwardNormal.isApproximatelyEqual(to: Vec2(0, 1)))
        XCTAssertTrue(walls[1].inwardNormal.isApproximatelyEqual(to: Vec2(-1, 0)))
        XCTAssertTrue(walls[2].inwardNormal.isApproximatelyEqual(to: Vec2(0, -1)))
        XCTAssertTrue(walls[3].inwardNormal.isApproximatelyEqual(to: Vec2(1, 0)))
        XCTAssertEqual(walls[0].label, "Mur du haut")
        XCTAssertEqual(walls[3].label, "Mur de gauche")
    }

    func testDoorGeometry() {
        let room = Room(name: "Test", width: 400, length: 300,
                        openings: [Opening(kind: .door, wallIndex: 0, offset: 100, width: 80, hinge: .left, swing: .inward)])
        let og = OpeningGeometry(opening: room.openings[0], room: room)!
        XCTAssertEqual(og.hingePoint, Vec2(100, 0))
        XCTAssertTrue(og.openLeafEnd.isApproximatelyEqual(to: Vec2(100, 80)))
        // Le secteur couvre un quart de disque de rayon 80 (aire ≈ π·80²/4).
        XCTAssertEqual(PolygonGeometry.area(og.swingSector), .pi * 6400 / 4, accuracy: 60)
        XCTAssertTrue(og.swingSector.allSatisfy { $0.y >= -1e-9 }, "Débattement vers l'intérieur")
    }

    func testLibraryDeletionArchivesWhenUsed() {
        var f = Fixture()
        LayoutEditor.addItem(f.desk, at: Vec2(100, 100), to: &f.room)
        let project = Project(name: "Maison", rooms: [f.room])
        let used = PlanScene.isDefinitionUsed(f.desk.id, in: [project])
        XCTAssertTrue(used)
        f.library.remove(f.desk.id, inUse: used)
        XCTAssertNotNil(f.library.definition(f.desk.id))
        XCTAssertFalse(f.library.visible.contains { $0.id == f.desk.id })
        XCTAssertEqual(f.placed()[0].name, "Bureau", "Le meuble placé reste intact")
        let bedID = f.bed.id
        f.library.remove(bedID, inUse: false)
        XCTAssertNil(f.library.definition(bedID))
    }

    func testLibrarySearchIsAccentInsensitive() {
        var lib = FurnitureCatalog.initialLibrary()
        XCTAssertFalse(lib.search("refrigerateur").isEmpty)
        XCTAssertTrue(lib.search("", category: .bathroom).allSatisfy { $0.category == .bathroom })
        let id = lib.search("canapé")[0].id
        lib.toggleFavorite(id)
        XCTAssertEqual(lib.search("", favoritesOnly: true).map(\.id), [id])
        let dup = lib.duplicate(id)!
        XCTAssertNotEqual(dup.id, id)
        XCTAssertFalse(dup.isBuiltIn)
    }

    func testCatalogCoversAllCategoriesAndValidSizes() {
        let defs = FurnitureCatalog.defaults()
        for cat in FurnitureCategory.allCases {
            XCTAssertTrue(defs.contains { $0.category == cat }, "Catégorie vide : \(cat)")
        }
        for d in defs {
            XCTAssertGreaterThan(d.width, 0); XCTAssertGreaterThan(d.depth, 0)
            if d.shape.locksAspect { XCTAssertEqual(d.width, d.depth) }
        }
    }

    func testProjectDuplicationRegeneratesIDs() {
        let f = Fixture()
        let p = Project(name: "Appartement", rooms: [f.room])
        let copy = p.duplicated()
        XCTAssertNotEqual(copy.id, p.id)
        XCTAssertNotEqual(copy.rooms[0].id, p.rooms[0].id)
        XCTAssertEqual(copy.rooms[0].activeLayoutID, copy.rooms[0].layouts[0].id)
    }
}

final class SymbolTests: XCTestCase {

    /// Tous les dessins doivent rester dans l'emprise réelle du meuble (tolérance de trait).
    func testAllSymbolsStayWithinFootprint() {
        for symbol in FurnitureSymbol.allCases {
            for shape in FurnitureShape.allCases {
                for size in [Size2(width: 140, height: 70), Size2(width: 40, height: 40), Size2(width: 260, height: 180)] {
                    let s = shape.locksAspect ? Size2(width: size.width, height: size.width) : size
                    let prims = FurnitureSymbolGeometry.primitives(symbol: symbol, shape: shape, size: s)
                    XCTAssertFalse(prims.isEmpty, "\(symbol) \(shape)")
                    let bounds = Rect2(center: .zero, size: s).insetBy(-0.6)
                    for p in prims {
                        for pt in points(of: p.shape) {
                            XCTAssertTrue(bounds.contains(pt), "\(symbol)/\(shape)/\(s): point \(pt) hors emprise")
                        }
                    }
                }
            }
        }
    }

    private func points(of shape: DrawPrimitive.Shape) -> [Vec2] {
        switch shape {
        case .rect(let r, _), .ellipse(let r): return r.corners
        case .polygon(let pts, _): return pts
        case .line(let a, let b): return [a, b]
        case .arc(let c, let radius, _, _): return [c + Vec2(radius, 0)]
        }
    }
}
