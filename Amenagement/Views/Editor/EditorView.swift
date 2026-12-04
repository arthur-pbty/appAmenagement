import SwiftUI
import PlanCore

/// Éditeur de plan 2D : le plan occupe tout l'écran, les commandes flottent discrètement par-dessus.
struct EditorView: View {
    @State private var vm: EditorViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var showPicker = false
    @State private var showInspector = false
    @State private var showIssues = false
    @State private var showLayouts = false
    @State private var showRoomForm = false
    @State private var showExport = false
    @State private var confirmDelete = false

    init(store: AppStore, projectID: UUID, roomID: UUID) {
        _vm = State(initialValue: EditorViewModel(store: store, projectID: projectID, roomID: roomID))
    }

    var body: some View {
        ZStack {
            planLayer
            controlsLayer
        }
        .navigationTitle(vm.room.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showPicker) {
            FurniturePickerView { def in
                vm.addFurniture(def)
                showPicker = false
            }
        }
        .sheet(isPresented: $showInspector) {
            ItemInspectorView(vm: vm)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(isPresented: $showIssues) {
            IssuesListView(vm: vm) { ids in
                vm.select(ids)
                showIssues = false
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showLayouts) {
            LayoutsView(vm: vm)
        }
        .sheet(isPresented: $showRoomForm) {
            NavigationStack {
                RoomFormView(room: vm.room, unit: vm.unit, isNew: false) { edited in
                    vm.updateRoom(edited)
                }
            }
        }
        .sheet(isPresented: $showExport) {
            ExportView(room: vm.room, furniture: vm.furniture, layoutName: vm.room.activeLayout.name,
                       projectName: vm.store.project(vm.projectID)?.name ?? "", unit: vm.unit, issues: vm.issues)
        }
        .confirmationDialog("Supprimer \(vm.selection.count > 1 ? "ces \(vm.selection.count) meubles" : "ce meuble") du plan ?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer du plan", role: .destructive) { vm.deleteSelection() }
        } message: {
            Text("Les meubles restent disponibles dans votre bibliothèque.")
        }
        .onChange(of: vm.store.library) { _, _ in vm.refreshDerived() }
        .onChange(of: vm.store.settings) { _, newValue in
            Haptics.isEnabled = newValue.hapticsEnabled
            vm.refreshDerived()
        }
    }

    // MARK: - Plan

    private var drawing: PlanDrawing {
        let settings = vm.settings
        var options = PlanDrawOptions()
        options.gridStep = settings.showGrid ? settings.gridMode.step : nil
        options.showRoomDimensions = true
        options.showFurnitureLabels = true
        options.scaleBarAtTop = true
        options.scaleBarInset = CGPoint(x: 16, y: vm.isMultiSelectMode ? 56 : 8)
        let markers = vm.selection.isEmpty ? [] : vm.issuesForSelection.filter { $0.marker != nil }
        return PlanDrawing(room: vm.room, furniture: vm.furniture, viewport: vm.viewport, options: options,
                           unit: vm.unit, theme: PlanTheme.make(for: colorScheme), selection: vm.selection,
                           severityByItem: vm.issues.severityByItem(), issueMarkers: markers,
                           measurementLines: vm.measurementLines, guides: vm.guides, marquee: vm.marquee,
                           handles: vm.handles, liveAngle: vm.liveAngle)
    }

    private var planLayer: some View {
        let drawing = self.drawing
        return GeometryReader { geo in
            Canvas(rendersAsynchronously: false) { ctx, size in
                drawing.draw(in: &ctx, size: size)
            }
            .overlay {
                PlanGestureView(
                    onTap: { vm.handleTap(at: $0) },
                    onDoubleTap: { point in withAnimation(.snappy) { vm.zoom(by: 1.6, at: point) } },
                    onLongPress: { vm.handleLongPress(at: $0) },
                    onDragBegan: { vm.beginDrag(at: $0) },
                    onDragChanged: { t, l, d in vm.updateDrag(translation: t, location: l, delta: d) },
                    onDragEnded: { vm.endDrag() },
                    onPan: { vm.pan(by: $0) },
                    onPinch: { factor, anchor in vm.zoom(by: Double(factor), at: anchor) }
                )
            }
            .onAppear { vm.updateCanvasSize(geo.size) }
            .onChange(of: geo.size) { _, newSize in vm.updateCanvasSize(newSize) }
            .accessibilityElement()
            .accessibilityLabel("Plan de \(vm.room.name), \(LengthFormat.dimensions(vm.room.width, vm.room.length, unit: vm.unit)), \(vm.furniture.count) meubles")
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Commandes flottantes

    private var controlsLayer: some View {
        VStack(spacing: 0) {
            if vm.isMultiSelectMode {
                MultiSelectBanner(count: vm.selection.count, onSelectAll: { vm.selectAll() }, onDone: { vm.clearSelection() })
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                Spacer()
                VStack(spacing: 10) {
                    FloatingIconButton(systemImage: "plus.magnifyingglass", label: "Zoom avant") {
                        withAnimation(.snappy) { vm.zoomButton(1.4) }
                    }
                    FloatingIconButton(systemImage: "minus.magnifyingglass", label: "Zoom arrière") {
                        withAnimation(.snappy) { vm.zoomButton(1 / 1.4) }
                    }
                    FloatingIconButton(systemImage: "arrow.up.left.and.down.right.magnifyingglass", label: "Voir toute la pièce") {
                        withAnimation(.snappy) { vm.fitToRoom() }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)

            if vm.selection.isEmpty {
                EditorBottomBar(vm: vm, onAdd: { showPicker = true }, onIssues: { showIssues = true })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                SelectionPanel(vm: vm,
                               onEdit: { showInspector = true },
                               onDelete: { confirmDelete = true },
                               onIssues: { showIssues = true })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: vm.selection.isEmpty)
        .animation(.snappy(duration: 0.25), value: vm.isMultiSelectMode)
    }

    // MARK: - Barre de navigation

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Menu {
                Section("Dispositions") {
                    ForEach(vm.room.layouts) { layout in
                        Button {
                            vm.activateLayout(layout.id)
                        } label: {
                            if layout.id == vm.room.activeLayoutID {
                                Label(layout.name, systemImage: "checkmark")
                            } else {
                                Text(layout.name)
                            }
                        }
                    }
                }
                Button("Nouvelle disposition", systemImage: "plus") { vm.addLayout() }
                Button("Gérer et comparer…", systemImage: "square.on.square") { showLayouts = true }
            } label: {
                VStack(spacing: 0) {
                    Text(vm.room.name).font(.headline).lineLimit(1)
                    HStack(spacing: 3) {
                        Text(vm.room.activeLayout.name).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .foregroundStyle(.primary)
            }
            .accessibilityLabel("Disposition : \(vm.room.activeLayout.name)")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { vm.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!vm.canUndo)
                .accessibilityLabel("Annuler")
            Button { vm.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!vm.canRedo)
                .accessibilityLabel("Rétablir")
            Menu {
                Button("Modifier la pièce…", systemImage: "square.and.pencil") { showRoomForm = true }
                Button("Dispositions…", systemImage: "square.on.square") { showLayouts = true }
                Button("Exporter le plan…", systemImage: "square.and.arrow.up") { showExport = true }
                Divider()
                Button("Sélection multiple", systemImage: "checklist") { vm.isMultiSelectMode = true }
                Button("Tout sélectionner", systemImage: "checkmark.circle") { vm.selectAll() }
                    .disabled(vm.furniture.isEmpty)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Plus d'options")
        }
    }
}

// MARK: - Barre inférieure (aucune sélection)

private struct EditorBottomBar: View {
    let vm: EditorViewModel
    let onAdd: () -> Void
    let onIssues: () -> Void

    var body: some View {
        let settings = vm.settings
        HStack(spacing: 6) {
            Button(action: onAdd) {
                Label("Ajouter", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Menu {
                Picker("Grille", selection: Binding(
                    get: { settings.gridMode },
                    set: { mode in vm.store.updateSettings { $0.gridMode = mode } }
                )) {
                    ForEach(GridMode.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Afficher la grille", isOn: Binding(
                    get: { settings.showGrid },
                    set: { v in vm.store.updateSettings { $0.showGrid = v } }
                ))
                Toggle("Magnétisme", isOn: Binding(
                    get: { settings.snapEnabled },
                    set: { v in vm.store.updateSettings { $0.snapEnabled = v } }
                ))
            } label: {
                barIcon(settings.snapEnabled ? "dot.squareshape.split.2x2" : "squareshape.split.2x2", label: "Grille et magnétisme")
            }

            Button {
                vm.store.updateSettings { $0.showMeasurements.toggle() }
            } label: {
                barIcon("ruler", label: "Cotes", active: settings.showMeasurements)
            }
            .buttonStyle(.plain)

            Button(action: onIssues) {
                IssueSummaryBadge(issues: vm.issues)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Problèmes : \(vm.issues.errorCount) bloquants, \(vm.issues.warningCount) avertissements")
        }
        .padding(6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func barIcon(_ name: String, label: String, active: Bool = false) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 44, height: 44)
            .foregroundStyle(active ? Color.accentColor : Color.primary)
            .accessibilityLabel(label)
    }
}

/// Indicateur discret du nombre de problèmes.
struct IssueSummaryBadge: View {
    let issues: [PlanIssue]

    var body: some View {
        let errors = issues.errorCount, warnings = issues.warningCount
        HStack(spacing: 6) {
            if errors == 0 && warnings == 0 {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
            } else {
                if errors > 0 {
                    HStack(spacing: 2) { SeverityIcon(severity: .error); Text("\(errors)") }
                }
                if warnings > 0 {
                    HStack(spacing: 2) { SeverityIcon(severity: .warning); Text("\(warnings)") }
                }
            }
        }
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .padding(.horizontal, 10)
    }
}

private struct MultiSelectBanner: View {
    let count: Int
    let onSelectAll: () -> Void
    let onDone: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "checklist")
            Text(count == 0 ? "Touchez les meubles à sélectionner" : "\(count) sélectionné\(count > 1 ? "s" : "")")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("Tout", action: onSelectAll)
            Button("Terminé", action: onDone).fontWeight(.semibold)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(.regularMaterial, in: Capsule())
    }
}
