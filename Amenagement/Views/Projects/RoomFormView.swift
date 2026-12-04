import SwiftUI
import PlanCore

/// Création / modification d'une pièce : dimensions, sol, murs, portes, fenêtres et éléments fixes.
struct RoomFormView: View {
    let isNew: Bool
    let unit: LengthUnit
    let onSave: (Room) -> Void

    @State private var room: Room
    @State private var width: Double
    @State private var length: Double
    @State private var editingOpening: Opening?
    @Environment(\.dismiss) private var dismiss

    init(room: Room, unit: LengthUnit, isNew: Bool, onSave: @escaping (Room) -> Void) {
        self.isNew = isNew
        self.unit = unit
        self.onSave = onSave
        _room = State(initialValue: room)
        _width = State(initialValue: room.width)
        _length = State(initialValue: room.length)
    }

    private var preview: Room {
        var r = room
        r.resize(width: width, length: length)
        return r
    }

    var body: some View {
        Form {
            Section {
                StaticPlanView(room: preview, furniture: [], unit: unit,
                               options: PlanDrawOptions(showRoomDimensions: true, showFurnitureLabels: true, showOpeningSwings: true, showScaleBar: false),
                               padding: 34)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .listRowInsets(EdgeInsets())
                    .accessibilityLabel("Aperçu de la pièce")
            }

            Section("Pièce") {
                TextField("Nom (ex. Chambre parentale)", text: $room.name)
                Picker("Type", selection: $room.type) {
                    ForEach(RoomType.allCases) { Label($0.label, systemImage: $0.systemImage).tag($0) }
                }
            }

            Section {
                LengthField(title: "Longueur", centimeters: $width, unit: unit, range: Room.minDimension...Room.maxDimension)
                LengthField(title: "Largeur", centimeters: $length, unit: unit, range: Room.minDimension...Room.maxDimension)
                OptionalLengthField(title: "Hauteur sous plafond", centimeters: $room.ceilingHeight, unit: unit, defaultValue: 250)
                LengthField(title: "Épaisseur des murs", centimeters: $room.wallThickness, unit: unit, range: 2...80)
                LabeledContent("Surface", value: LengthFormat.area(width * length))
            } header: {
                Text("Dimensions intérieures")
            } footer: {
                Text("Mesurez d'un mur à l'autre, à l'intérieur de la pièce. La longueur correspond à l'axe horizontal du plan.")
            }

            Section("Sol") {
                Picker("Revêtement", selection: $room.floorStyle) {
                    ForEach(FloorStyle.allCases) { Text($0.label).tag($0) }
                }
                ColorPicker("Teinte du sol", selection: Binding(
                    get: { (room.floorColor ?? room.floorStyle.defaultColor).color },
                    set: { room.floorColor = RGBAColor($0) }
                ), supportsOpacity: false)
                if room.floorColor != nil {
                    Button("Teinte par défaut") { room.floorColor = nil }
                }
            }

            Section {
                if room.openings.isEmpty {
                    Text("Aucune ouverture. Ajoutez au moins la porte d'entrée de la pièce.")
                        .foregroundStyle(.secondary)
                }
                ForEach(room.openings) { o in
                    Button {
                        editingOpening = o
                    } label: {
                        HStack {
                            Label(o.displayName, systemImage: o.kind.systemImage)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(preview.wall(o.wallIndex)?.label ?? "") · \(LengthFormat.string(o.width, unit: unit))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { room.openings.remove(atOffsets: $0) }
                Menu {
                    ForEach(OpeningKind.allCases) { kind in
                        Button(kind.label, systemImage: kind.systemImage) { addOpening(kind) }
                    }
                } label: {
                    Label("Ajouter une ouverture ou un élément fixe", systemImage: "plus.circle.fill")
                }
            } header: {
                Text("Portes, fenêtres et éléments fixes")
            }
        }
        .navigationTitle(isNew ? "Nouvelle pièce" : "Modifier la pièce")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Créer" : "Enregistrer") {
                    var r = preview
                    r.name = r.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if r.name.isEmpty { r.name = r.type.label }
                    r.updatedAt = Date()
                    onSave(r)
                    Haptics.success()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(item: $editingOpening) { opening in
            NavigationStack {
                OpeningFormView(opening: opening, room: preview, unit: unit) { updated in
                    if let i = room.openings.firstIndex(where: { $0.id == updated.id }) {
                        room.openings[i] = updated
                    } else {
                        room.openings.append(updated)
                    }
                } onDelete: {
                    room.openings.removeAll { $0.id == opening.id }
                }
            }
        }
    }

    private func addOpening(_ kind: OpeningKind) {
        let wallIndex = kind == .radiator || kind == .window ? 2 : 0
        let wallLength = preview.wall(wallIndex)?.length ?? 100
        let w = min(kind.defaultWidth, wallLength)
        editingOpening = Opening(kind: kind, wallIndex: wallIndex, offset: max(0, (wallLength - w) / 2), width: w,
                                 sillHeight: kind == .window ? 90 : nil)
    }
}

/// Paramètres d'une ouverture sur un mur.
struct OpeningFormView: View {
    let room: Room
    let unit: LengthUnit
    let onSave: (Opening) -> Void
    let onDelete: () -> Void
    let isExisting: Bool
    @State private var opening: Opening
    @Environment(\.dismiss) private var dismiss

    init(opening: Opening, room: Room, unit: LengthUnit, onSave: @escaping (Opening) -> Void, onDelete: @escaping () -> Void) {
        self.room = room
        self.unit = unit
        self.onSave = onSave
        self.onDelete = onDelete
        self.isExisting = room.openings.contains { $0.id == opening.id }
        _opening = State(initialValue: opening)
    }

    private var wallLength: Double { room.wall(opening.wallIndex)?.length ?? 100 }

    private var previewRoom: Room {
        var r = room
        if let i = r.openings.firstIndex(where: { $0.id == opening.id }) { r.openings[i] = opening } else { r.openings.append(opening) }
        r.clampOpenings()
        return r
    }

    var body: some View {
        Form {
            Section {
                StaticPlanView(room: previewRoom, furniture: [], unit: unit,
                               options: PlanDrawOptions(showRoomDimensions: false, showFurnitureLabels: false, showOpeningSwings: true, showScaleBar: false),
                               padding: 20)
                    .frame(height: 180)
                    .listRowInsets(EdgeInsets())
            }
            Section("Type") {
                Picker("Type", selection: $opening.kind) {
                    ForEach(OpeningKind.allCases) { Label($0.label, systemImage: $0.systemImage).tag($0) }
                }
                TextField("Nom (facultatif)", text: Binding(get: { opening.name ?? "" }, set: { opening.name = $0.isEmpty ? nil : $0 }))
            }
            Section {
                Picker("Mur", selection: $opening.wallIndex) {
                    ForEach(room.walls, id: \.index) { w in
                        Text("\(w.label) (\(LengthFormat.string(w.length, unit: unit)))").tag(w.index)
                    }
                }
                LengthField(title: "Largeur", centimeters: $opening.width, unit: unit, range: 10...max(10, wallLength))
                LengthField(title: "Distance depuis le coin gauche", centimeters: $opening.offset, unit: unit,
                            range: 0...max(0, wallLength - opening.width))
                Slider(value: $opening.offset, in: 0...max(1, wallLength - opening.width), step: 1)
                    .accessibilityLabel("Position sur le mur")
                if opening.kind.occupiesFloor {
                    LengthField(title: "Profondeur dans la pièce", centimeters: $opening.depth, unit: unit, range: 1...300)
                }
            } header: {
                Text("Position")
            } footer: {
                Text("Le coin gauche est celui situé à votre gauche lorsque vous faites face au mur depuis l'intérieur de la pièce.")
            }
            if opening.kind == .door {
                Section("Ouverture de la porte") {
                    Picker("Charnières", selection: $opening.hinge) {
                        ForEach(HingeSide.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Sens d'ouverture", selection: $opening.swing) {
                        ForEach(SwingDirection.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            if opening.kind == .window {
                Section {
                    OptionalLengthField(title: "Hauteur d'allège", centimeters: $opening.sillHeight, unit: unit, defaultValue: 90)
                } footer: {
                    Text("Les meubles plus bas que l'allège peuvent être placés devant la fenêtre sans avertissement.")
                }
            }
            if isExisting {
                Section {
                    Button("Supprimer", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(opening.kind.label)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: opening.wallIndex) { _, _ in clamp() }
        .onChange(of: opening.width) { _, _ in clamp() }
        .onChange(of: opening.kind) { old, new in
            if opening.width == old.defaultWidth { opening.width = min(new.defaultWidth, wallLength) }
            if new.occupiesFloor && opening.depth <= 0 { opening.depth = new.defaultDepth }
            clamp()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("OK") {
                    clamp()
                    onSave(opening)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }

    private func clamp() {
        opening.width = min(max(opening.width, 10), wallLength)
        opening.offset = min(max(opening.offset, 0), max(0, wallLength - opening.width))
    }
}
