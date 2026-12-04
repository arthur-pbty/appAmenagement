import Foundation
import PlanCore

/// Accès disque sérialisé hors du thread principal : l'éditeur n'est jamais ralenti par une sauvegarde.
actor PersistenceController {
    struct LoadResult: Sendable {
        var projects: [Project]
        var failures: [String]
        var library: FurnitureLibrary?
        var libraryError: String?
        var settings: AppSettings
    }

    let repository: PlanRepository

    init(repository: PlanRepository) {
        self.repository = repository
    }

    func loadAll() -> LoadResult {
        let (projects, failures) = repository.loadProjects()
        var library: FurnitureLibrary?
        var libraryError: String?
        do {
            library = try repository.loadLibrary()
        } catch {
            libraryError = error.localizedDescription
        }
        return LoadResult(projects: projects, failures: failures, library: library,
                          libraryError: libraryError, settings: repository.loadSettings())
    }

    func save(projects: [Project], deleted: [UUID], library: FurnitureLibrary?, settings: AppSettings?) throws {
        var firstError: Error?
        for p in projects {
            do { try repository.save(p) } catch { firstError = firstError ?? error }
        }
        for id in deleted {
            do { try repository.deleteProject(id) } catch { firstError = firstError ?? error }
        }
        if let library {
            do { try repository.saveLibrary(library) } catch { firstError = firstError ?? error }
        }
        if let settings {
            do { try repository.saveSettings(settings) } catch { firstError = firstError ?? error }
        }
        if let firstError { throw firstError }
    }
}
