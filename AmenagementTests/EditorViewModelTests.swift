import XCTest
import PlanCore
@testable import Amenagement

/// Tests de l'éditeur exécutés dans le simulateur iOS : gestes, zoom, sélection, historique, sauvegarde.
@MainActor
final class EditorViewModelTests: XCTestCase {

    private var dir: URL!
    private var store: AppStore!
    private var projectID: UUID!
    private var roomID: UUID!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("AppTests-\(UUID().uuidString)")
        store = AppStore(repository: PlanRepository(baseURL: dir), saveDelay: .milliseconds(10))
        await store.load()
        let project = store.createProject(name: "Test", kind: .apartment)
        let room = Room(name: "Chambre", type: .bedroom, width: 400, length: 350)
        store.addRoom(room, to: project.id)
        projectID = project.id
        roomID = room.id
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makeEditor() -> EditorViewModel {
        let vm = EditorViewModel(store: store, projectID: projectID, roomID: roomID)
        vm.updateCanvasSize(CGSize(width: 390, height: 700))
        return vm
    }

    private var desk: FurnitureDefinition {
        store.library.visible.first { $0.symbol == .desk }!
    }

    func testCatalogIsSeededOnFirstLaunch() {
        XCTAssertFalse(store.library.visible.isEmpty)
    }

    func testAddSelectAndDragMovesRealData() {
        let vm = makeEditor()
        vm.addFurniture(desk)
        XCTAssertEqual(vm.furniture.count, 1)
        let f = vm.furniture[0]
        XCTAssertEqual(vm.selection, [f.id])

        // Désactive le magnétisme pour mesurer un déplacement pur.
        store.updateSettings { $0.snapEnabled = false; $0.gridMode = .off }
        let start = vm.viewport.toScreen(f.center).cgPoint
        vm.beginDrag(at: start)
        let dx = vm.viewport.toScreen(length: 50)
        vm.updateDrag(translation: CGPoint(x: dx, y: 0), location: CGPoint(x: start.x + dx, y: start.y), delta: CGPoint(x: dx, y: 0))
        vm.endDrag()

        let moved = vm.furniture[0]
        XCTAssertEqual(moved.center.x - f.center.x, 50, accuracy: 1e-6)
        // Les données du magasin sont à jour (pas seulement le dessin).
        let stored = store.room(projectID: projectID, roomID: roomID)!.activeLayout.items[0]
        XCTAssertEqual(stored.position.x, moved.center.x, accuracy: 1e-9)
    }

    func testDragAtDifferentZoomLevelsMovesSamePhysicalDistance() {
        let vm = makeEditor()
        store.updateSettings { $0.snapEnabled = false; $0.gridMode = .off }
        vm.addFurniture(desk)
        for factor in [2.0, 0.5, 3.3] {
            vm.zoom(by: factor, at: CGPoint(x: 100, y: 200))
            let f = vm.furniture[0]
            let start = vm.viewport.toScreen(f.center).cgPoint
            let screenDelta = vm.viewport.toScreen(length: 20) // 20 cm à ce zoom
            vm.beginDrag(at: start)
            vm.updateDrag(translation: CGPoint(x: 0, y: screenDelta), location: CGPoint(x: start.x, y: start.y + screenDelta),
                          delta: CGPoint(x: 0, y: screenDelta))
            vm.endDrag()
            XCTAssertEqual(vm.furniture[0].center.y - f.center.y, 20, accuracy: 1e-6, "zoom ×\(factor)")
        }
    }

    func testTapOnEmptyAreaDeselects() {
        let vm = makeEditor()
        vm.addFurniture(desk)
        XCTAssertFalse(vm.selection.isEmpty)
        vm.handleTap(at: vm.viewport.toScreen(Vec2(10, 10)).cgPoint)
        XCTAssertTrue(vm.selection.isEmpty)
        vm.handleTap(at: vm.viewport.toScreen(vm.furniture[0].center).cgPoint)
        XCTAssertEqual(vm.selection.count, 1)
    }

    func testLongPressEntersMultiSelectionAndGroupMove() {
        let vm = makeEditor()
        store.updateSettings { $0.snapEnabled = false; $0.gridMode = .off }
        vm.addFurniture(desk)
        vm.addFurniture(desk)
        let ids = vm.furniture.map(\.id)
        vm.perform {
            LayoutEditor.setPosition(ids[0], to: Vec2(100, 100), in: &$0)
            LayoutEditor.setPosition(ids[1], to: Vec2(280, 260), in: &$0)
        }
        let a = vm.furniture[0], b = vm.furniture[1]
        vm.clearSelection()
        vm.handleLongPress(at: vm.viewport.toScreen(a.center).cgPoint)
        XCTAssertTrue(vm.isMultiSelectMode)
        vm.handleTap(at: vm.viewport.toScreen(b.center + Vec2(0, 30)).cgPoint)
        XCTAssertEqual(vm.selection, [a.id, b.id])

        let start = vm.viewport.toScreen(a.center).cgPoint
        let d = vm.viewport.toScreen(length: 10)
        vm.beginDrag(at: start)
        vm.updateDrag(translation: CGPoint(x: d, y: d), location: CGPoint(x: start.x + d, y: start.y + d), delta: CGPoint(x: d, y: d))
        vm.endDrag()
        XCTAssertEqual(vm.furniture.first { $0.id == a.id }!.center.x - a.center.x, 10, accuracy: 1e-6)
        XCTAssertEqual(vm.furniture.first { $0.id == b.id }!.center.y - b.center.y, 10, accuracy: 1e-6)
    }

    func testRepeatedRotationsAndUndo() {
        let vm = makeEditor()
        vm.addFurniture(desk)
        for _ in 0..<8 { vm.rotateSelection(by: 90) }
        XCTAssertEqual(vm.furniture[0].rotation, 0)
        vm.rotateSelection(by: 15)
        XCTAssertEqual(vm.furniture[0].rotation, 15)
        vm.undo()
        XCTAssertEqual(vm.furniture[0].rotation, 0)
        vm.redo()
        XCTAssertEqual(vm.furniture[0].rotation, 15)
    }

    func testRotationHandleSnapsToStep() {
        let vm = makeEditor()
        vm.addFurniture(desk)
        let f = vm.furniture[0]
        guard let h = vm.handles else { return XCTFail("Poignées attendues") }
        let c = vm.viewport.toScreen(f.center).cgPoint
        vm.beginDrag(at: h.rotate)
        // Amène le doigt à droite du centre : +90° par rapport à la poignée (en haut).
        let target = CGPoint(x: c.x + 120, y: c.y + 4) // ≈ 92° → aimanté à 90°
        vm.updateDrag(translation: .zero, location: target, delta: .zero)
        vm.endDrag()
        XCTAssertEqual(vm.furniture[0].rotation, 90, accuracy: 1e-9)
    }

    func testDuplicateDeleteKeepLibraryIntact() {
        let vm = makeEditor()
        let count = store.library.definitions.count
        vm.addFurniture(desk)
        vm.duplicateSelection()
        XCTAssertEqual(vm.furniture.count, 2)
        vm.selectAll()
        vm.deleteSelection()
        XCTAssertTrue(vm.furniture.isEmpty)
        XCTAssertEqual(store.library.definitions.count, count)
    }

    func testLayoutsAreIndependent() {
        let vm = makeEditor()
        vm.addFurniture(desk)
        let first = vm.room.activeLayoutID
        vm.duplicateLayout(first)
        XCTAssertEqual(vm.room.layouts.count, 2)
        vm.deleteSelection()
        vm.selectAll()
        vm.deleteSelection()
        XCTAssertTrue(vm.furniture.isEmpty)
        vm.activateLayout(first)
        XCTAssertEqual(vm.furniture.count, 1)
    }

    func testFitKeepsRoomVisibleAfterZoom() {
        let vm = makeEditor()
        vm.zoom(by: 8, at: .zero)
        vm.fitToRoom()
        let r = vm.viewport.toScreen(vm.room.bounds)
        XCTAssertGreaterThanOrEqual(r.minX, 0)
        XCTAssertLessThanOrEqual(r.maxX, 390)
        XCTAssertEqual(r.width / r.height, 400.0 / 350.0, accuracy: 1e-9)
    }

    func testPersistenceAcrossRelaunch() async throws {
        let vm = makeEditor()
        vm.addFurniture(desk)
        vm.rotateSelection(by: 45)
        await store.flush()

        let relaunched = AppStore(repository: PlanRepository(baseURL: dir))
        await relaunched.load()
        let room = relaunched.room(projectID: projectID, roomID: roomID)
        XCTAssertNotNil(room)
        XCTAssertEqual(room?.activeLayout.items.count, 1)
        XCTAssertEqual(room?.activeLayout.items.first?.rotation, 45)
        XCTAssertEqual(relaunched.library.definitions.count, store.library.definitions.count)
    }
}
