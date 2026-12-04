import SwiftUI
import PlanCore

/// Panneau compact affiché quand un ou plusieurs meubles sont sélectionnés :
/// identité, dimensions, rotation, distances utiles et barre d'actions rapide.
struct SelectionPanel: View {
    let vm: EditorViewModel
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onIssues: () -> Void

    var body: some View {
        let selected = vm.selectedFurniture
        let unit = vm.unit
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if let f = vm.singleSelection {
                    FurnitureThumbnail(symbol: f.symbol, shape: f.shape, size: f.size, color: f.color)
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name).font(.headline).lineLimit(1)
                        Text("\(LengthFormat.dimensions(f.size.width, f.size.height, unit: unit)) · \(LengthFormat.angle(f.rotation))")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "square.stack.3d.up")
                        .font(.title2)
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selected.count) meubles").font(.headline)
                        Text("Déplacez-les ensemble en glissant l'un d'eux")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                let selIssues = vm.issuesForSelection
                if let worst = selIssues.map(\.severity).max() {
                    Button(action: onIssues) {
                        SeverityIcon(severity: worst)
                            .font(.title3)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("\(selIssues.count) problème(s) sur la sélection")
                }
            }

            if vm.settings.showMeasurements, vm.singleSelection != nil {
                DistanceStrip(summary: vm.measurementSummary, unit: unit)
            }

            HStack(spacing: 0) {
                action("rotate.left", "Pivoter de −90°") { vm.rotateSelection(by: -90) }
                action("rotate.right", "Pivoter de 90°") { vm.rotateSelection(by: 90) }
                action("goforward", "Pivoter de \(Int(vm.settings.rotationStep))°") { vm.rotateSelection(by: vm.settings.rotationStep) }
                action("plus.square.on.square", "Dupliquer") { vm.duplicateSelection() }
                action(vm.selectionIsLocked ? "lock.fill" : "lock.open", vm.selectionIsLocked ? "Déverrouiller" : "Verrouiller",
                       tint: vm.selectionIsLocked ? .orange : nil) { vm.toggleLock() }
                action("slider.horizontal.3", "Modifier", action: onEdit)
                action("trash", "Supprimer du plan", tint: .red, action: onDelete)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private func action(_ icon: String, _ label: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(tint ?? Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Distances aux murs, meuble voisin et porte la plus proche.
private struct DistanceStrip: View {
    let summary: MeasurementSummary
    let unit: LengthUnit

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("arrow.left.to.line", summary.toLeftWall, "Mur gauche")
                chip("arrow.right.to.line", summary.toRightWall, "Mur droit")
                chip("arrow.up.to.line", summary.toTopWall, "Mur du haut")
                chip("arrow.down.to.line", summary.toBottomWall, "Mur du bas")
                if let n = summary.nearestFurniture {
                    chip("square.on.square.dashed", n.distance, "Meuble le plus proche : \(n.name)")
                }
                if let d = summary.nearestDoor {
                    chip("door.left.hand.open", d.distance, "Porte la plus proche : \(d.name)")
                }
            }
        }
    }

    @ViewBuilder
    private func chip(_ icon: String, _ value: Double?, _ label: String) -> some View {
        if let value {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption2.weight(.bold))
                Text(LengthFormat.string(value, unit: unit)).font(.caption.weight(.semibold).monospacedDigit())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label) : \(LengthFormat.string(value, unit: unit))")
        }
    }
}

/// Feuille de propriétés détaillées du (des) meuble(s) sélectionné(s).
struct ItemInspectorView: View {
    let vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var width = 100.0
    @State private var depth = 100.0
    @State private var angle = 0.0
    @State private var angleText = ""
    @State private var posX = 0.0
    @State private var posY = 0.0
    @State private var color = Palette.oak
    @State private var loadedID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                if let f = vm.singleSelection {
                    singleContent(f)
                } else if !vm.selectedFurniture.isEmpty {
                    multiContent
                } else {
                    ContentUnavailableView("Aucune sélection", systemImage: "hand.tap",
                                           description: Text("Touchez un meuble sur le plan pour le modifier."))
                }
            }
            .navigationTitle(vm.singleSelection?.name ?? "\(vm.selection.count) meubles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
            .onAppear(perform: load)
            .onChange(of: vm.singleSelection?.item) { _, _ in load() }
        }
    }

    private func load() {
        guard let f = vm.singleSelection else {
            if let first = vm.selectedFurniture.first { color = first.color }
            return
        }
        loadedID = f.id
        name = f.item.customName ?? ""
        width = f.size.width
        depth = f.size.height
        angle = f.rotation
        angleText = String(Int(f.rotation.rounded()))
        posX = f.boundingRect.minX
        posY = f.boundingRect.minY
        color = f.color
    }

    @ViewBuilder
    private func singleContent(_ f: PlacedFurniture) -> some View {
        let unit = vm.unit
        Section {
            HStack {
                Spacer()
                FurnitureThumbnail(symbol: f.symbol, shape: f.shape, size: Size2(width: width, height: depth), color: color, rotation: angle)
                    .frame(height: 120)
                Spacer()
            }
            .listRowBackground(Color.clear)
        }

        Section("Nom") {
            TextField(f.definition.name, text: $name)
                .onSubmit { vm.renameSelected(name) }
            if name != (f.item.customName ?? "") {
                Button("Enregistrer le nom") { vm.renameSelected(name) }
            }
        }

        Section {
            LengthField(title: f.shape == .circle ? "Diamètre" : "Longueur", centimeters: $width, unit: unit)
            if !f.shape.locksAspect {
                LengthField(title: "Largeur", centimeters: $depth, unit: unit)
            }
            if abs(width - f.size.width) > 0.01 || (!f.shape.locksAspect && abs(depth - f.size.height) > 0.01) {
                Button("Appliquer les dimensions") {
                    vm.resizeSelected(width: width, depth: f.shape.locksAspect ? width : depth)
                }
                .fontWeight(.semibold)
            }
            if f.item.customWidth != nil || f.item.customDepth != nil {
                Button("Revenir aux dimensions de la bibliothèque (\(LengthFormat.dimensions(f.definition.width, f.definition.depth, unit: unit)))") {
                    vm.resetSelectedSize()
                    load()
                }
            }
        } header: {
            Text("Dimensions")
        } footer: {
            Text("Ces dimensions ne concernent que ce meuble sur ce plan ; la bibliothèque n'est pas modifiée.")
        }

        Section("Rotation") {
            HStack {
                Slider(value: $angle, in: 0...359, step: 1, onEditingChanged: { editing in
                    if !editing { vm.setRotation(angle) }
                })
                .accessibilityLabel("Angle")
                TextField("0", text: $angleText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                    .monospacedDigit()
                    .onSubmit(applyAngleText)
                Text("°").foregroundStyle(.secondary)
            }
            HStack {
                ForEach([0.0, 90, 180, 270], id: \.self) { a in
                    Button(LengthFormat.angle(a)) {
                        angle = a
                        vm.setRotation(a)
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                }
            }
            if Int(angleText) != Int(f.rotation.rounded()) {
                Button("Appliquer \(angleText)°", action: applyAngleText)
            }
        }
        .onChange(of: angle) { _, v in angleText = String(Int(v.rounded())) }

        Section {
            LengthField(title: "Depuis le mur gauche", centimeters: $posX, unit: unit, range: -5_000...10_000)
            LengthField(title: "Depuis le mur du haut", centimeters: $posY, unit: unit, range: -5_000...10_000)
            if abs(posX - f.boundingRect.minX) > 0.01 || abs(posY - f.boundingRect.minY) > 0.01 {
                Button("Déplacer à cette position") { vm.setSelectedTopLeft(x: posX, y: posY) }
                    .fontWeight(.semibold)
            }
        } header: {
            Text("Position précise")
        } footer: {
            Text("Distance entre le bord de l'emprise du meuble et les murs.")
        }

        colorSection(defaultColor: f.definition.color, hasCustom: f.item.customColor != nil)
        commonActions(locked: f.isLocked)
        issuesSection
    }

    @ViewBuilder
    private var multiContent: some View {
        Section {
            Button("Pivoter le groupe de 90°", systemImage: "rotate.right") { vm.rotateSelection(by: 90) }
            Button("Pivoter le groupe de −90°", systemImage: "rotate.left") { vm.rotateSelection(by: -90) }
        }
        colorSection(defaultColor: nil, hasCustom: vm.selectedFurniture.contains { $0.item.customColor != nil })
        commonActions(locked: vm.selectionIsLocked)
        issuesSection
    }

    @ViewBuilder
    private func colorSection(defaultColor: RGBAColor?, hasCustom: Bool) -> some View {
        Section("Couleur") {
            ColorSwatchPicker(color: Binding(get: { color }, set: { c in color = c; vm.setColor(c) }))
            if hasCustom {
                Button("Couleur de la bibliothèque") {
                    vm.setColor(nil)
                    if let d = defaultColor { color = d }
                }
            }
        }
    }

    @ViewBuilder
    private func commonActions(locked: Bool) -> some View {
        Section {
            Toggle("Verrouillé", isOn: Binding(get: { locked }, set: { _ in vm.toggleLock() }))
            Button("Ramener dans la pièce", systemImage: "arrow.down.right.and.arrow.up.left") { vm.bringSelectionInside() }
            Button("Dupliquer", systemImage: "plus.square.on.square") { vm.duplicateSelection() }
            Button("Supprimer du plan", systemImage: "trash", role: .destructive) {
                vm.deleteSelection()
                dismiss()
            }
        } footer: {
            Text("Un meuble verrouillé ne peut plus être déplacé ni pivoté par erreur.")
        }
    }

    @ViewBuilder
    private var issuesSection: some View {
        let list = vm.issuesForSelection
        if !list.isEmpty {
            Section("À vérifier") {
                ForEach(list) { issue in
                    Label {
                        Text(issue.message).font(.subheadline)
                    } icon: {
                        SeverityIcon(severity: issue.severity)
                    }
                }
            }
        }
    }

    private func applyAngleText() {
        guard let v = Double(angleText.replacingOccurrences(of: ",", with: ".")) else { return }
        let normalized = AngleMath.normalize(v)
        angle = normalized
        vm.setRotation(normalized)
    }
}

/// Liste des problèmes détectés, par gravité.
struct IssuesListView: View {
    let vm: EditorViewModel
    let onSelect: ([UUID]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if vm.issues.isEmpty {
                    ContentUnavailableView("Aucun problème détecté", systemImage: "checkmark.seal",
                                           description: Text("Les meubles sont dans la pièce, sans chevauchement ni passage bloqué."))
                } else {
                    ForEach(IssueSeverity.allCases.reversed(), id: \.self) { severity in
                        let list = vm.issues.filter { $0.severity == severity }
                        if !list.isEmpty {
                            Section(sectionTitle(severity, count: list.count)) {
                                ForEach(list) { issue in
                                    Button {
                                        onSelect(issue.itemIDs)
                                    } label: {
                                        Label {
                                            Text(issue.message).foregroundStyle(.primary)
                                        } icon: {
                                            SeverityIcon(severity: issue.severity)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    Text("Les seuils de circulation et de dégagement sont des recommandations indicatives, réglables dans les Réglages. Ils ne constituent pas une vérification de conformité réglementaire.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Vérification du plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
    }

    private func sectionTitle(_ s: IssueSeverity, count: Int) -> String {
        switch s {
        case .error: return "Problèmes bloquants (\(count))"
        case .warning: return "Avertissements (\(count))"
        case .info: return "Informations (\(count))"
        }
    }
}
