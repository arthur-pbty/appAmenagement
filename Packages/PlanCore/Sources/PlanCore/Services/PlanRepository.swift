import Foundation

/// Enveloppe versionnée de tous les fichiers enregistrés.
public struct StoredDocument<Payload: Codable>: Codable {
    public var schemaVersion: Int
    public var savedAt: Date
    public var payload: Payload

    public init(schemaVersion: Int, savedAt: Date = Date(), payload: Payload) {
        self.schemaVersion = schemaVersion
        self.savedAt = savedAt
        self.payload = payload
    }
}

private struct VersionProbe: Decodable { var schemaVersion: Int }

public enum PersistenceError: Error, LocalizedError, Equatable {
    case unsupportedFutureVersion(Int)
    case unreadable(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFutureVersion(let v):
            return "Ce fichier a été créé par une version plus récente de l'application (format \(v))."
        case .unreadable(let name):
            return "Le fichier « \(name) » est illisible."
        }
    }
}

/// Stockage local en fichiers JSON :
/// - écriture **atomique** (fichier temporaire puis remplacement) : jamais de fichier à moitié écrit ;
/// - copie de sauvegarde `.bak` de la version précédente, utilisée si le fichier principal est illisible ;
/// - un fichier illisible n'est jamais écrasé sans être d'abord mis de côté (`.corrupt`) ;
/// - format versionné (`schemaVersion`) avec point d'entrée de migration.
public struct PlanRepository: Sendable {
    public static let currentSchemaVersion = 1

    public let baseURL: URL

    public init(baseURL: URL) {
        self.baseURL = baseURL
    }

    /// Dossier par défaut : Application Support/Amenagement (non visible dans Fichiers, sauvegardé par iCloud Backup).
    public static func defaultBaseURL() -> URL {
        let fm = FileManager.default
        let support = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        return support.appendingPathComponent("Amenagement", isDirectory: true)
    }

    private var projectsURL: URL { baseURL.appendingPathComponent("projects", isDirectory: true) }
    private var libraryURL: URL { baseURL.appendingPathComponent("library.json") }
    private var settingsURL: URL { baseURL.appendingPathComponent("settings.json") }

    // MARK: Encodage

    static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    // MARK: Primitives

    public func write<T: Codable>(_ value: T, to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let doc = StoredDocument(schemaVersion: Self.currentSchemaVersion, payload: value)
        let data = try Self.makeEncoder().encode(doc)
        let backup = url.appendingPathExtension("bak")
        if fm.fileExists(atPath: url.path) {
            // Conserve la version précédente seulement si elle est lisible.
            if (try? decode(T.self, from: Data(contentsOf: url), name: url.lastPathComponent)) != nil {
                try? fm.removeItem(at: backup)
                try? fm.copyItem(at: url, to: backup)
            }
        }
        try data.write(to: url, options: [.atomic])
    }

    public func read<T: Codable>(_ type: T.Type, from url: URL) throws -> T? {
        let fm = FileManager.default
        let backup = url.appendingPathExtension("bak")
        guard fm.fileExists(atPath: url.path) || fm.fileExists(atPath: backup.path) else { return nil }
        if let data = try? Data(contentsOf: url) {
            do {
                return try decode(type, from: data, name: url.lastPathComponent)
            } catch PersistenceError.unsupportedFutureVersion(let version) {
                // Ne jamais « réparer » un fichier plus récent : on refuse sans rien toucher.
                throw PersistenceError.unsupportedFutureVersion(version)
            } catch {
                // Met le fichier illisible de côté avant toute tentative de récupération.
                let stamp = Int(Date().timeIntervalSince1970)
                let corrupt = url.deletingPathExtension().appendingPathExtension("corrupt-\(stamp).json")
                try? fm.copyItem(at: url, to: corrupt)
            }
        }
        if let data = try? Data(contentsOf: backup), let value = try? decode(type, from: data, name: backup.lastPathComponent) {
            return value
        }
        throw PersistenceError.unreadable(url.lastPathComponent)
    }

    func decode<T: Codable>(_ type: T.Type, from data: Data, name: String) throws -> T {
        let decoder = Self.makeDecoder()
        let version = try decoder.decode(VersionProbe.self, from: data).schemaVersion
        if version > Self.currentSchemaVersion { throw PersistenceError.unsupportedFutureVersion(version) }
        let migrated = try Self.migrate(data, from: version)
        return try decoder.decode(StoredDocument<T>.self, from: migrated).payload
    }

    /// Point d'entrée des migrations de format (v1 → v2…). Aucune migration nécessaire en v1.
    static func migrate(_ data: Data, from version: Int) throws -> Data {
        data
    }

    // MARK: Projets

    public func projectURL(_ id: UUID) -> URL {
        projectsURL.appendingPathComponent("\(id.uuidString).json")
    }

    public func save(_ project: Project) throws {
        try write(project, to: projectURL(project.id))
    }

    /// Charge tous les projets lisibles. Les fichiers illisibles sont signalés sans bloquer les autres.
    public func loadProjects() -> (projects: [Project], failures: [String]) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: projectsURL, includingPropertiesForKeys: nil) else { return ([], []) }
        var projects: [Project] = []
        var failures: [String] = []
        var ids = Set<String>()
        for url in files {
            let name = url.lastPathComponent
            // Fichier principal « <uuid>.json », ou sauvegarde orpheline « <uuid>.json.bak ».
            let base: URL
            if name.hasSuffix(".json"), !name.contains(".corrupt-") {
                base = url
            } else if name.hasSuffix(".json.bak") {
                base = url.deletingPathExtension()
            } else { continue }
            guard ids.insert(base.lastPathComponent).inserted else { continue }
            do {
                if let p = try read(Project.self, from: base) { projects.append(p) }
            } catch {
                failures.append(base.lastPathComponent)
            }
        }
        return (projects.sorted { $0.updatedAt > $1.updatedAt }, failures)
    }

    public func deleteProject(_ id: UUID) throws {
        let fm = FileManager.default
        let url = projectURL(id)
        for u in [url, url.appendingPathExtension("bak")] where fm.fileExists(atPath: u.path) {
            try fm.removeItem(at: u)
        }
    }

    // MARK: Bibliothèque et réglages

    public func saveLibrary(_ library: FurnitureLibrary) throws { try write(library, to: libraryURL) }
    public func loadLibrary() throws -> FurnitureLibrary? { try read(FurnitureLibrary.self, from: libraryURL) }

    public func saveSettings(_ settings: AppSettings) throws { try write(settings, to: settingsURL) }
    public func loadSettings() -> AppSettings { (try? read(AppSettings.self, from: settingsURL)) ?? AppSettings() }

    // MARK: Échange

    /// Export d'un projet seul (partage / sauvegarde manuelle), avec les définitions de meubles utilisées.
    public struct ProjectBundle: Codable {
        public var project: Project
        public var definitions: [FurnitureDefinition]
    }

    public static func exportBundle(_ project: Project, library: FurnitureLibrary) throws -> Data {
        let used = Set(project.rooms.flatMap { $0.layouts.flatMap { $0.items.map(\.definitionID) } })
        let bundle = ProjectBundle(project: project, definitions: library.definitions.filter { used.contains($0.id) })
        let encoder = makeEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(StoredDocument(schemaVersion: currentSchemaVersion, payload: bundle))
    }
}
