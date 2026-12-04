import SwiftUI
import PlanCore

/// Gestion des dispositions d'une pièce : créer, renommer, dupliquer, supprimer, restaurer, comparer.
struct LayoutsView: View {
    let vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: RoomLayout?
    @State private var renameText = ""
    @State private var deleting: RoomLayout?
    @State private var showCompare = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(vm.room.layouts) { layout in
                        row(layout)
                    }
                } footer: {
                    Text("Chaque disposition conserve ses propres positions de meubles. Les dimensions de la pièce et la bibliothèque sont partagées.")
                }
                Section {
                    Button("Nouvelle disposition vide", systemImage: "plus") { vm.addLayout() }
                    Button("Dupliquer la disposition active", systemImage: "plus.square.on.square") {
                        vm.duplicateLayout(vm.room.activeLayoutID)
                    }
                    Button("Comparer des dispositions", systemImage: "square.split.2x1") { showCompare = true }
                        .disabled(vm.room.layouts.count < 2)
                }
            }
            .navigationTitle("Dispositions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
            .alert("Renommer la disposition", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Nom", text: $renameText)
                Button("Annuler", role: .cancel) { renaming = nil }
                Button("Renommer") {
                    if let r = renaming { vm.renameLayout(r.id, to: renameText) }
                    renaming = nil
                }
            }
            .confirmationDialog("Supprimer « \(deleting?.name ?? "") » ?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button("Supprimer la disposition", role: .destructive) {
                    if let d = deleting { vm.deleteLayout(d.id) }
                    deleting = nil
                }
            } message: {
                Text("Les meubles de cette disposition seront retirés du plan (ils restent dans la bibliothèque).")
            }
            .navigationDestination(isPresented: $showCompare) {
                LayoutCompareView(vm: vm)
            }
        }
    }

    private func row(_ layout: RoomLayout) -> some View {
        let isActive = layout.id == vm.room.activeLayoutID
        let furniture = vm.furniture(for: layout)
        let issues = vm.issues(for: layout)
        return Button {
            vm.activateLayout(layout.id)
            Haptics.selection()
        } label: {
            HStack(spacing: 14) {
                StaticPlanView(room: vm.room, furniture: furniture, unit: vm.unit)
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(layout.name).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text("\(layout.items.count) meuble\(layout.items.count > 1 ? "s" : "") · modifiée \(layout.updatedAt.relativeDescription)")
                        .font(.caption).foregroundStyle(.secondary)
                    IssueSummaryBadge(issues: issues).padding(.horizontal, -10).font(.caption)
                }
                Spacer()
                if isActive {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor).font(.title3)
                        .accessibilityLabel("Disposition active")
                }
            }
        }
        .swipeActions(edge: .trailing) {
            if vm.room.layouts.count > 1 {
                Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = layout }
            }
            Button("Renommer", systemImage: "pencil") {
                renameText = layout.name
                renaming = layout
            }
            .tint(.orange)
        }
        .swipeActions(edge: .leading) {
            Button("Dupliquer", systemImage: "plus.square.on.square") { vm.duplicateLayout(layout.id) }
                .tint(.blue)
        }
        .contextMenu {
            Button("Utiliser cette disposition", systemImage: "checkmark") { vm.activateLayout(layout.id) }
            Button("Renommer", systemImage: "pencil") { renameText = layout.name; renaming = layout }
            Button("Dupliquer", systemImage: "plus.square.on.square") { vm.duplicateLayout(layout.id) }
            if vm.room.layouts.count > 1 {
                Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = layout }
            }
        }
    }
}

/// Comparaison de deux dispositions côte à côte (ou l'une sous l'autre sur iPhone).
struct LayoutCompareView: View {
    let vm: EditorViewModel
    @State private var leftID: UUID?
    @State private var rightID: UUID?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let layouts = vm.room.layouts
        let left = layouts.first { $0.id == leftID } ?? layouts.first
        let right = layouts.first { $0.id == rightID } ?? layouts.dropFirst().first ?? layouts.first
        ScrollView {
            let stack = sizeClass == .regular ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
            stack {
                if let left { card(left, selection: $leftID, all: layouts) }
                if let right { card(right, selection: $rightID, all: layouts) }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Comparer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            leftID = leftID ?? left?.id
            rightID = rightID ?? right?.id
        }
    }

    private func card(_ layout: RoomLayout, selection: Binding<UUID?>, all: [RoomLayout]) -> some View {
        let furniture = vm.furniture(for: layout)
        let issues = vm.issues(for: layout)
        let occupied = furniture.filter { !$0.isFloorCovering }.reduce(0.0) { $0 + PolygonGeometry.area($1.footprint) }
        let ratio = vm.room.area > 0 ? occupied / vm.room.area : 0
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Disposition", selection: Binding(get: { selection.wrappedValue ?? layout.id }, set: { selection.wrappedValue = $0 })) {
                ForEach(all) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.menu)
            StaticPlanView(room: vm.room, furniture: furniture, unit: vm.unit,
                           options: PlanDrawOptions(showRoomDimensions: false, showFurnitureLabels: true, showOpeningSwings: true, showScaleBar: false),
                           severityByItem: issues.severityByItem())
                .aspectRatio(max(vm.room.width, 1) / max(vm.room.length, 1), contentMode: .fit)
                .frame(maxHeight: 360)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow { Text("Meubles").foregroundStyle(.secondary); Text("\(furniture.count)") }
                GridRow { Text("Surface occupée").foregroundStyle(.secondary); Text("\(Int((ratio * 100).rounded())) %") }
                GridRow { Text("Bloquants").foregroundStyle(.secondary); Text("\(issues.errorCount)").foregroundStyle(issues.errorCount > 0 ? Color.red : Color.primary) }
                GridRow { Text("Avertissements").foregroundStyle(.secondary); Text("\(issues.warningCount)").foregroundStyle(issues.warningCount > 0 ? Color.orange : Color.primary) }
            }
            .font(.subheadline.monospacedDigit())
            Button {
                vm.activateLayout(layout.id)
                Haptics.success()
            } label: {
                Label(layout.id == vm.room.activeLayoutID ? "Disposition active" : "Utiliser cette disposition",
                      systemImage: layout.id == vm.room.activeLayoutID ? "checkmark.circle.fill" : "arrow.uturn.backward.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(layout.id == vm.room.activeLayoutID)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
