import Foundation
import Observation
import PlanCore

/// Source de vérité de l'application : projets, bibliothèque, réglages.
/// Toute modification passe par ce magasin, qui planifie une sauvegarde automatique différée.
@Observable
@MainActor
final class AppStore {
    private(set) var projects: [Project] = []
    private(set) var library = FurnitureLibrary()
    private(set) var settings = AppSettings()
    private(set) var isLoaded = false
    /// Message destiné à l'utilisateur (chargement partiel, erreur d'écriture…).
    var notice: String?

    @ObservationIgnored private let persistence: PersistenceController
    @ObservationIgnored private var dirtyProjects = Set<UUID>()
    @ObservationIgnored private var deletedProjects = Set<UUID>()
    @ObservationIgnored private var libraryDirty = false
    @ObservationIgnored private var settingsDirty = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let saveDelay: Duration

    init(repository: PlanRepository = PlanRepository(baseURL: PlanRepository.defaultBaseURL()),
         saveDelay: Duration = .milliseconds(700)) {
        self.persistence = PersistenceController(repository: repository)
        self.saveDelay = saveDelay
    }

    // MARK: - Chargement

    func load() async {
        guard !isLoaded else { return }
        let result = await persistence.loadAll()
        projects = result.projects
        settings = result.settings
        if let lib = result.library {
            library = lib
        } else {
            library = FurnitureCatalog.initialLibrary()
            // Première ouverture : on enregistre le catalogue. En cas de fichier illisible,
            // l'original a été mis de côté par le dépôt avant toute réécriture.
            libraryDirty = result.libraryError == nil
        }
        var messages: [String] = []
        if !result.failures.isEmpty {
            messages.append("\(result.failures.count) projet(s) n'ont pas pu être lus. Les fichiers ont été conservés.")
        }
        if let e = result.libraryError {
            messages.append("Bibliothèque illisible (\(e)). Le catalogue par défaut est affiché.")
        }
        notice = messages.isEmpty ? nil : messages.joined(separator: "\n")
        isLoaded = true
        if libraryDirty { scheduleSave() }
    }

    // MARK: - Sauvegarde automatique

    private func scheduleSave() {
        saveTask?.cancel()
        let delay = saveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.flush()
        }
    }

    /// Écrit immédiatement toutes les modifications en attente.
    func flush() async {
        let toSave = projects.filter { dirtyProjects.contains($0.id) }
        let toDelete = Array(deletedProjects)
        let lib = libraryDirty ? library : nil
        let set = settingsDirty ? settings : nil
        guard !toSave.isEmpty || !toDelete.isEmpty || lib != nil || set != nil else { return }
        dirtyProjects.removeAll()
        deletedProjects.removeAll()
        libraryDirty = false
        settingsDirty = false
        do {
            try await persistence.save(projects: toSave, deleted: toDelete, library: lib, settings: set)
        } catch {
            // Les éléments restent marqués pour une nouvelle tentative.
            toSave.forEach { dirtyProjects.insert($0.id) }
            toDelete.forEach { deletedProjects.insert($0) }
            if lib != nil { libraryDirty = true }
            if set != nil { settingsDirty = true }
            notice = "La sauvegarde a échoué : \(error.localizedDescription)"
        }
    }

    private func markDirty(_ projectID: UUID) {
        dirtyProjects.insert(projectID)
        scheduleSave()
    }

    // MARK: - Projets

    func project(_ id: UUID) -> Project? { projects.first { $0.id == id } }

    @discardableResult
    func createProject(name: String, kind: ProjectKind) -> Project {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = Project(name: trimmed.isEmpty ? kind.label : trimmed, kind: kind)
        projects.insert(project, at: 0)
        markDirty(project.id)
        return project
    }

    func updateProject(_ id: UUID, _ mutate: (inout Project) -> Void) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        mutate(&projects[i])
        projects[i].updatedAt = Date()
        markDirty(id)
    }

    func deleteProject(_ id: UUID) {
        projects.removeAll { $0.id == id }
        dirtyProjects.remove(id)
        deletedProjects.insert(id)
        scheduleSave()
    }

    @discardableResult
    func duplicateProject(_ id: UUID) -> Project? {
        guard let p = project(id) else { return nil }
        let copy = p.duplicated()
        if let i = projects.firstIndex(where: { $0.id == id }) {
            projects.insert(copy, at: i)
        } else {
            projects.insert(copy, at: 0)
        }
        markDirty(copy.id)
        return copy
    }

    // MARK: - Pièces

    func room(projectID: UUID, roomID: UUID) -> Room? {
        project(projectID)?.rooms.first { $0.id == roomID }
    }

    func addRoom(_ room: Room, to projectID: UUID) {
        updateProject(projectID) { $0.rooms.append(room) }
    }

    func updateRoom(_ room: Room, in projectID: UUID) {
        updateProject(projectID) { p in
            if let i = p.rooms.firstIndex(where: { $0.id == room.id }) {
                p.rooms[i] = room
            }
        }
    }

    func deleteRoom(_ roomID: UUID, from projectID: UUID) {
        updateProject(projectID) { $0.rooms.removeAll { $0.id == roomID } }
    }

    func duplicateRoom(_ roomID: UUID, in projectID: UUID) {
        updateProject(projectID) { p in
            guard let i = p.rooms.firstIndex(where: { $0.id == roomID }) else { return }
            let source = p.rooms[i]
            var copy = source
            copy.id = UUID()
            copy.name = "\(source.name) (copie)"
            copy.openings = source.openings.map { var o = $0; o.id = UUID(); return o }
            let activeIndex = source.activeLayoutIndex
            copy.layouts = source.layouts.map { $0.duplicated(name: $0.name) }
            copy.activeLayoutID = copy.layouts[activeIndex].id
            p.rooms.insert(copy, at: i + 1)
        }
    }

    func moveRooms(in projectID: UUID, from: IndexSet, to: Int) {
        updateProject(projectID) { $0.rooms.move(fromOffsets: from, toOffset: to) }
    }

    // MARK: - Bibliothèque

    func definition(_ id: UUID) -> FurnitureDefinition? { library.definition(id) }

    func upsertDefinition(_ def: FurnitureDefinition) {
        library.upsert(def)
        libraryDirty = true
        scheduleSave()
    }

    @discardableResult
    func duplicateDefinition(_ id: UUID) -> FurnitureDefinition? {
        let copy = library.duplicate(id)
        libraryDirty = true
        scheduleSave()
        return copy
    }

    func toggleFavorite(_ id: UUID) {
        library.toggleFavorite(id)
        libraryDirty = true
        scheduleSave()
    }

    func isDefinitionUsed(_ id: UUID) -> Bool {
        PlanScene.isDefinitionUsed(id, in: projects)
    }

    /// Retire un meuble de la bibliothèque sans jamais altérer les plans existants.
    func deleteDefinition(_ id: UUID) {
        library.remove(id, inUse: isDefinitionUsed(id))
        libraryDirty = true
        scheduleSave()
    }

    @discardableResult
    func restoreCatalog() -> Int {
        let added = FurnitureCatalog.restoreMissingDefaults(in: &library)
        if added > 0 {
            libraryDirty = true
            scheduleSave()
        }
        return added
    }

    // MARK: - Réglages

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        var s = settings
        mutate(&s)
        guard s != settings else { return }
        settings = s
        settingsDirty = true
        scheduleSave()
    }
}
