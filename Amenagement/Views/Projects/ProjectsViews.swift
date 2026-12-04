import SwiftUI
import PlanCore

enum Route: Hashable {
    case project(UUID)
    case room(project: UUID, room: UUID)
    case overview(UUID)
}

/// Accueil : liste des logements.
struct ProjectsListView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [Route] = []
    @State private var showNew = false
    @State private var renaming: Project?
    @State private var deleting: Project?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.projects.isEmpty {
                    ContentUnavailableView {
                        Label("Aucun logement", systemImage: "house")
                    } description: {
                        Text("Créez votre maison ou votre appartement, ajoutez ses pièces à leurs dimensions exactes, puis aménagez-les.")
                    } actions: {
                        Button("Créer un logement") { showNew = true }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                } else {
                    List {
                        ForEach(store.projects) { project in
                            NavigationLink(value: Route.project(project.id)) {
                                ProjectRow(project: project, unit: store.settings.unit)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = project }
                                Button("Dupliquer", systemImage: "plus.square.on.square") { store.duplicateProject(project.id) }
                                    .tint(.blue)
                            }
                            .contextMenu {
                                Button("Modifier", systemImage: "pencil") { renaming = project }
                                Button("Dupliquer", systemImage: "plus.square.on.square") { store.duplicateProject(project.id) }
                                Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = project }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Logements")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: { Label("Nouveau logement", systemImage: "plus") }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .project(let id):
                    ProjectDetailView(projectID: id, path: $path)
                case .room(let projectID, let roomID):
                    EditorView(store: store, projectID: projectID, roomID: roomID)
                case .overview(let id):
                    ProjectOverviewView(projectID: id, path: $path)
                }
            }
            .sheet(isPresented: $showNew) {
                NavigationStack {
                    ProjectFormView(project: nil) { name, kind in
                        let p = store.createProject(name: name, kind: kind)
                        path.append(.project(p.id))
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $renaming) { project in
                NavigationStack {
                    ProjectFormView(project: project) { name, kind in
                        store.updateProject(project.id) { $0.name = name; $0.kind = kind }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .confirmationDialog("Supprimer « \(deleting?.name ?? "") » ?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button("Supprimer le logement", role: .destructive) {
                    if let d = deleting { store.deleteProject(d.id) }
                    deleting = nil
                }
            } message: {
                Text("Toutes ses pièces et dispositions seront supprimées. Les meubles de votre bibliothèque sont conservés.")
            }
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    let unit: LengthUnit

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: project.kind.systemImage)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name).font(.headline)
                Text("\(project.kind.label) · \(project.rooms.count) pièce\(project.rooms.count > 1 ? "s" : "") · \(LengthFormat.area(project.totalArea))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Modifié \(project.updatedAt.relativeDescription)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Création / modification d'un logement.
struct ProjectFormView: View {
    let project: Project?
    let onSave: (String, ProjectKind) -> Void
    @State private var name: String
    @State private var kind: ProjectKind
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    init(project: Project?, onSave: @escaping (String, ProjectKind) -> Void) {
        self.project = project
        self.onSave = onSave
        _name = State(initialValue: project?.name ?? "")
        _kind = State(initialValue: project?.kind ?? .apartment)
    }

    var body: some View {
        Form {
            Section {
                TextField("Nom (ex. Mon appartement)", text: $name)
                    .focused($focused)
                    .submitLabel(.done)
            }
            Section("Type de logement") {
                Picker("Type", selection: $kind) {
                    ForEach(ProjectKind.allCases) { Label($0.label, systemImage: $0.systemImage).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .navigationTitle(project == nil ? "Nouveau logement" : "Modifier le logement")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = project == nil }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(project == nil ? "Créer" : "Enregistrer") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(trimmed.isEmpty ? kind.label : trimmed, kind)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }
}

/// Liste des pièces d'un logement.
struct ProjectDetailView: View {
    let projectID: UUID
    @Binding var path: [Route]
    @Environment(AppStore.self) private var store
    @State private var showNewRoom = false
    @State private var editingRoom: Room?
    @State private var deletingRoom: Room?
    @State private var renaming = false
    @State private var shareItem: ShareItem?

    var body: some View {
        if let project = store.project(projectID) {
            content(project)
        } else {
            ContentUnavailableView("Logement introuvable", systemImage: "questionmark.folder")
        }
    }

    private func content(_ project: Project) -> some View {
        let unit = store.settings.unit
        return List {
            if project.rooms.isEmpty {
                ContentUnavailableView {
                    Label("Aucune pièce", systemImage: "square.dashed")
                } description: {
                    Text("Ajoutez une pièce avec ses dimensions intérieures, ses portes et ses fenêtres.")
                } actions: {
                    Button("Ajouter une pièce") { showNewRoom = true }
                        .buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    HStack {
                        summaryItem("\(project.rooms.count)", "pièce\(project.rooms.count > 1 ? "s" : "")")
                        Divider()
                        summaryItem(LengthFormat.area(project.totalArea), "surface")
                        Divider()
                        summaryItem("\(project.furnitureCount)", "meubles placés")
                    }
                    .frame(maxWidth: .infinity)
                    Button {
                        path.append(.overview(project.id))
                    } label: {
                        Label("Vue d'ensemble à l'échelle", systemImage: "square.grid.2x2")
                    }
                }
                Section("Pièces") {
                    ForEach(project.rooms) { room in
                        NavigationLink(value: Route.room(project: project.id, room: room.id)) {
                            RoomRow(room: room, unit: unit, library: store.library)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Supprimer", systemImage: "trash", role: .destructive) { deletingRoom = room }
                            Button("Modifier", systemImage: "pencil") { editingRoom = room }
                                .tint(.orange)
                        }
                        .contextMenu {
                            Button("Modifier", systemImage: "pencil") { editingRoom = room }
                            Button("Dupliquer", systemImage: "plus.square.on.square") { store.duplicateRoom(room.id, in: project.id) }
                            Button("Supprimer", systemImage: "trash", role: .destructive) { deletingRoom = room }
                        }
                    }
                    .onMove { store.moveRooms(in: project.id, from: $0, to: $1) }
                }
            }
        }
        .navigationTitle(project.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNewRoom = true } label: { Label("Nouvelle pièce", systemImage: "plus") }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Modifier le logement", systemImage: "pencil") { renaming = true }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Exporter les données (sauvegarde)", systemImage: "externaldrive") { exportData(project) }
            }
        }
        .sheet(isPresented: $showNewRoom) {
            NavigationStack {
                RoomFormView(room: Room(name: "", type: .bedroom, width: 400, length: 350,
                                        openings: [Opening(kind: .door, wallIndex: 0, offset: 30, width: 83)]),
                             unit: unit, isNew: true) { room in
                    store.addRoom(room, to: project.id)
                }
            }
        }
        .sheet(item: $editingRoom) { room in
            NavigationStack {
                RoomFormView(room: room, unit: unit, isNew: false) { edited in
                    var r = edited
                    r.layouts = room.layouts
                    r.activeLayoutID = room.activeLayoutID
                    store.updateRoom(r, in: project.id)
                }
            }
        }
        .sheet(isPresented: $renaming) {
            NavigationStack {
                ProjectFormView(project: project) { name, kind in
                    store.updateProject(project.id) { $0.name = name; $0.kind = kind }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .confirmationDialog("Supprimer « \(deletingRoom?.name ?? "") » ?",
                            isPresented: Binding(get: { deletingRoom != nil }, set: { if !$0 { deletingRoom = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer la pièce", role: .destructive) {
                if let r = deletingRoom { store.deleteRoom(r.id, from: project.id) }
                deletingRoom = nil
            }
        } message: {
            Text("La pièce et toutes ses dispositions seront supprimées.")
        }
    }

    private func summaryItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func exportData(_ project: Project) {
        do {
            let data = try PlanRepository.exportBundle(project, library: store.library)
            let safeName = project.name.replacingOccurrences(of: "/", with: "-")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).amenagement.json")
            try data.write(to: url, options: .atomic)
            shareItem = ShareItem(url: url)
        } catch {
            store.notice = "Export impossible : \(error.localizedDescription)"
        }
    }
}

private struct RoomRow: View {
    let room: Room
    let unit: LengthUnit
    let library: FurnitureLibrary

    var body: some View {
        HStack(spacing: 14) {
            StaticPlanView(room: room, furniture: PlanScene.resolve(room.activeLayout, library: library), unit: unit, padding: 4)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(room.name).font(.headline)
                Text("\(room.type.label) · \(LengthFormat.dimensions(room.width, room.length, unit: unit))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("\(LengthFormat.area(room.area)) · \(room.layouts.count) disposition\(room.layouts.count > 1 ? "s" : "")")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Vue d'ensemble : toutes les pièces dessinées à la **même échelle**.
struct ProjectOverviewView: View {
    let projectID: UUID
    @Binding var path: [Route]
    @Environment(AppStore.self) private var store

    var body: some View {
        if let project = store.project(projectID) {
            GeometryReader { geo in
                let maxWidth = project.rooms.map { $0.width + 2 * $0.wallThickness }.max() ?? 1
                let scale: Double = max(0.05, Double(geo.size.width - 64) / max(maxWidth, 1))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        Text("Échelle commune : 1 m = \(Int((scale * 100).rounded())) pt")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        ForEach(project.rooms) { room in
                            Button {
                                path.append(.room(project: project.id, room: room.id))
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(room.name).font(.headline)
                                        Spacer()
                                        Text(LengthFormat.dimensions(room.width, room.length, unit: store.settings.unit))
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    StaticPlanView(room: room, furniture: PlanScene.resolve(room.activeLayout, library: store.library),
                                                   unit: store.settings.unit,
                                                   options: PlanDrawOptions(showRoomDimensions: false, showFurnitureLabels: true, showOpeningSwings: true, showScaleBar: false),
                                                   fixedScale: scale)
                                        .frame(height: (room.length + 2 * room.wallThickness) * scale + 16)
                                }
                                .padding()
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Vue d'ensemble")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
