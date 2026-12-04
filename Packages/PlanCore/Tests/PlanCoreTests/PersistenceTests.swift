import XCTest
@testable import PlanCore

final class PersistenceTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("PlanCoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func sampleProject() -> (Project, FurnitureLibrary) {
        var f = Fixture()
        f.room.openings = [Opening(kind: .door, wallIndex: 0, offset: 50, width: 83, hinge: .right, swing: .outward),
                           Opening(kind: .radiator, wallIndex: 2, offset: 100, width: 80, depth: 10)]
        let item = LayoutEditor.addItem(f.desk, at: Vec2(123.4, 56.7), to: &f.room)
        LayoutEditor.rotate([item.id], by: 37.5, in: &f.room)
        LayoutEditor.resize(item.id, width: 150, depth: 75, in: &f.room)
        LayoutEditor.setColor([item.id], color: Palette.sage, in: &f.room)
        f.room.duplicateLayout(f.room.activeLayoutID)
        f.room.ceilingHeight = 250
        return (Project(name: "Ma maison", kind: .house, rooms: [f.room]), f.library)
    }

    func testSaveAndReloadProjectRoundTrip() throws {
        let repo = PlanRepository(baseURL: dir)
        let (project, library) = sampleProject()
        try repo.save(project)
        try repo.saveLibrary(library)

        let loaded = repo.loadProjects()
        XCTAssertTrue(loaded.failures.isEmpty)
        XCTAssertEqual(loaded.projects.count, 1)
        let p = loaded.projects[0]
        XCTAssertEqual(p.id, project.id)
        XCTAssertEqual(p.name, "Ma maison")
        XCTAssertEqual(p.rooms[0].openings, project.rooms[0].openings)
        XCTAssertEqual(p.rooms[0].layouts.count, 2)
        XCTAssertEqual(p.rooms[0].layouts.map(\.items), project.rooms[0].layouts.map(\.items))
        XCTAssertEqual(p.rooms[0].activeLayoutID, project.rooms[0].activeLayoutID)
        XCTAssertEqual(p.rooms[0].ceilingHeight, 250)
        let item = p.rooms[0].layouts[0].items[0]
        XCTAssertEqual(item.position, Vec2(123.4, 56.7))
        XCTAssertEqual(item.rotation, 37.5)
        XCTAssertEqual(item.customWidth, 150)

        let lib = try repo.loadLibrary()
        // Les dates ISO 8601 sont stockées à la seconde : on compare le contenu métier.
        XCTAssertEqual(lib?.definitions.map(\.id), library.definitions.map(\.id))
        XCTAssertEqual(lib?.definitions.map(\.name), library.definitions.map(\.name))
        XCTAssertEqual(lib?.definitions.map(\.size), library.definitions.map(\.size))
        XCTAssertEqual(lib?.definitions.map(\.color), library.definitions.map(\.color))
    }

    func testSettingsRoundTripAndTolerantDecoding() throws {
        let repo = PlanRepository(baseURL: dir)
        var s = AppSettings()
        s.unit = .meters
        s.gridMode = .cm1
        s.recommendedPassage = 75
        try repo.saveSettings(s)
        XCTAssertEqual(repo.loadSettings(), s)

        // Ancien format sans certaines clés : les valeurs par défaut sont utilisées.
        let json = #"{"schemaVersion":1,"savedAt":"2026-01-01T00:00:00Z","payload":{"unit":"meters"}}"#
        try json.data(using: .utf8)!.write(to: dir.appendingPathComponent("settings.json"))
        let partial = repo.loadSettings()
        XCTAssertEqual(partial.unit, .meters)
        XCTAssertEqual(partial.gridMode, AppSettings().gridMode)
    }

    func testCorruptedFileFallsBackToBackup() throws {
        let repo = PlanRepository(baseURL: dir)
        var (project, _) = sampleProject()
        try repo.save(project)          // version 1
        project.name = "Version 2"
        try repo.save(project)          // version 2 ; la v1 passe en .bak
        // Corruption du fichier principal (coupure pendant une écriture non atomique, disque plein…).
        try Data("{ pas du json".utf8).write(to: repo.projectURL(project.id))
        let loaded = repo.loadProjects()
        XCTAssertEqual(loaded.projects.count, 1)
        XCTAssertEqual(loaded.projects[0].id, project.id, "Récupération depuis la sauvegarde")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("projects").path)
        XCTAssertTrue(files.contains { $0.contains(".corrupt-") }, "Le fichier illisible est conservé")
    }

    func testFutureVersionIsRejectedWithoutDataLoss() throws {
        let repo = PlanRepository(baseURL: dir)
        let url = dir.appendingPathComponent("library.json")
        let json = #"{"schemaVersion":99,"savedAt":"2026-01-01T00:00:00Z","payload":{"definitions":[]}}"#
        try json.data(using: .utf8)!.write(to: url)
        XCTAssertThrowsError(try repo.loadLibrary()) { error in
            XCTAssertEqual(error as? PersistenceError, .unsupportedFutureVersion(99))
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), json, "Fichier intact")
    }

    func testDeleteProject() throws {
        let repo = PlanRepository(baseURL: dir)
        let (project, _) = sampleProject()
        try repo.save(project)
        try repo.save(project)
        try repo.deleteProject(project.id)
        XCTAssertTrue(repo.loadProjects().projects.isEmpty)
    }

    func testMissingFilesReturnEmpty() throws {
        let repo = PlanRepository(baseURL: dir.appendingPathComponent("absent"))
        XCTAssertTrue(repo.loadProjects().projects.isEmpty)
        XCTAssertNil(try repo.loadLibrary())
        XCTAssertEqual(repo.loadSettings(), AppSettings())
    }

    func testExportBundleContainsOnlyUsedDefinitions() throws {
        let (project, library) = sampleProject()
        let data = try PlanRepository.exportBundle(project, library: library)
        let doc = try PlanRepository.makeDecoder().decode(StoredDocument<PlanRepository.ProjectBundle>.self, from: data)
        XCTAssertEqual(doc.payload.definitions.count, 1)
        XCTAssertEqual(doc.payload.project.id, project.id)
    }
}
