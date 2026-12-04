import SwiftUI
import PlanCore

/// Liste filtrable de la bibliothèque, partagée par l'onglet « Meubles » et le sélecteur de l'éditeur.
struct LibraryBrowser: View {
    enum Mode {
        case manage
        case pick((FurnitureDefinition) -> Void)
    }

    let mode: Mode
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @State private var category: FurnitureCategory?
    @State private var favoritesOnly = false
    @State private var editing: FurnitureDefinition?
    @State private var creating = false
    @State private var deleting: FurnitureDefinition?

    var body: some View {
        let results = store.library.search(query, category: category, favoritesOnly: favoritesOnly)
        let unit = store.settings.unit
        List {
            Section {
                CategoryChips(selection: $category, favoritesOnly: $favoritesOnly)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            if results.isEmpty {
                ContentUnavailableView {
                    Label(query.isEmpty ? "Aucun meuble" : "Aucun résultat", systemImage: "sofa")
                } description: {
                    Text(query.isEmpty ? "Créez votre premier meuble avec ses dimensions réelles." : "Essayez un autre mot ou une autre catégorie.")
                } actions: {
                    Button("Créer un meuble") { creating = true }
                        .buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            } else if category == nil && query.isEmpty && !favoritesOnly {
                ForEach(FurnitureCategory.allCases) { cat in
                    let items = results.filter { $0.category == cat }
                    if !items.isEmpty {
                        Section(cat.label) {
                            ForEach(items) { row($0, unit: unit) }
                        }
                    }
                }
            } else {
                Section("\(results.count) résultat\(results.count > 1 ? "s" : "")") {
                    ForEach(results) { row($0, unit: unit) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher un meuble")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    creating = true
                } label: {
                    Label("Nouveau meuble", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack {
                FurnitureFormView(definition: nil, unit: unit) { def in
                    store.upsertDefinition(def)
                }
            }
        }
        .sheet(item: $editing) { def in
            NavigationStack {
                FurnitureFormView(definition: def, unit: unit) { updated in
                    store.upsertDefinition(updated)
                }
            }
        }
        .confirmationDialog("Supprimer « \(deleting?.name ?? "") » de la bibliothèque ?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                if let d = deleting { store.deleteDefinition(d.id) }
                deleting = nil
            }
        } message: {
            if let d = deleting, store.isDefinitionUsed(d.id) {
                Text("Ce meuble est utilisé dans vos plans : il restera en place dans les aménagements existants.")
            } else {
                Text("Cette action est définitive.")
            }
        }
    }

    private var isPicking: Bool {
        if case .pick = mode { return true }
        return false
    }

    @ViewBuilder
    private func row(_ def: FurnitureDefinition, unit: LengthUnit) -> some View {
        let content = HStack(spacing: 14) {
            FurnitureThumbnail(definition: def)
                .frame(width: 48, height: 48)
                .padding(4)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(def.name).foregroundStyle(.primary).lineLimit(2)
                Text(def.shape == .circle ? "Ø \(LengthFormat.string(def.width, unit: unit))" : LengthFormat.dimensions(def.width, def.depth, unit: unit))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if def.isFavorite {
                Image(systemName: "star.fill").foregroundStyle(.yellow).font(.footnote)
                    .accessibilityLabel("Favori")
            }
            if isPicking {
                Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor).font(.title2)
            }
        }
        .contentShape(Rectangle())

        Button {
            switch mode {
            case .manage: editing = def
            case .pick(let onPick): onPick(def)
            }
        } label: { content }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button(def.isFavorite ? "Retirer" : "Favori", systemImage: def.isFavorite ? "star.slash" : "star") {
                store.toggleFavorite(def.id)
            }
            .tint(.yellow)
        }
        .swipeActions(edge: .trailing) {
            Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = def }
            Button("Dupliquer", systemImage: "plus.square.on.square") { store.duplicateDefinition(def.id) }
                .tint(.blue)
        }
        .contextMenu {
            Button("Modifier", systemImage: "pencil") { editing = def }
            Button(def.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: "star") { store.toggleFavorite(def.id) }
            Button("Dupliquer", systemImage: "plus.square.on.square") { store.duplicateDefinition(def.id) }
            Button("Supprimer", systemImage: "trash", role: .destructive) { deleting = def }
        }
    }
}

/// Filtres par catégorie et favoris.
private struct CategoryChips: View {
    @Binding var selection: FurnitureCategory?
    @Binding var favoritesOnly: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Tout", systemImage: nil, isOn: selection == nil && !favoritesOnly) {
                    selection = nil; favoritesOnly = false
                }
                chip("Favoris", systemImage: "star.fill", isOn: favoritesOnly) { favoritesOnly.toggle() }
                ForEach(FurnitureCategory.allCases) { cat in
                    chip(cat.label, systemImage: cat.systemImage, isOn: selection == cat) {
                        selection = selection == cat ? nil : cat
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func chip(_ title: String, systemImage: String?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: {
            action()
            Haptics.selection()
        }) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.caption) }
                Text(title).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
            .foregroundStyle(isOn ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Onglet « Meubles ».
struct LibraryView: View {
    var body: some View {
        NavigationStack {
            LibraryBrowser(mode: .manage)
                .navigationTitle("Meubles")
        }
    }
}

/// Sélecteur de meuble ouvert depuis l'éditeur.
struct FurniturePickerView: View {
    let onPick: (FurnitureDefinition) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LibraryBrowser(mode: .pick(onPick))
                .navigationTitle("Ajouter un meuble")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                }
        }
    }
}

/// Création / modification d'un meuble de la bibliothèque.
struct FurnitureFormView: View {
    let isNew: Bool
    let unit: LengthUnit
    let onSave: (FurnitureDefinition) -> Void
    @State private var def: FurnitureDefinition
    @Environment(\.dismiss) private var dismiss

    init(definition: FurnitureDefinition?, unit: LengthUnit, onSave: @escaping (FurnitureDefinition) -> Void) {
        self.isNew = definition == nil
        self.unit = unit
        self.onSave = onSave
        _def = State(initialValue: definition ?? FurnitureDefinition(name: "", category: .livingRoom, symbol: .genericBox,
                                                                       width: 100, depth: 50))
    }

    private var isValid: Bool {
        def.width >= FurnitureDefinition.minDimension && def.depth >= FurnitureDefinition.minDimension
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    FurnitureThumbnail(symbol: def.symbol, shape: def.shape, size: Size2(width: def.width, height: def.shape.locksAspect ? def.width : def.depth), color: def.color)
                        .frame(height: 150)
                    Text(def.shape == .circle ? "Ø \(LengthFormat.string(def.width, unit: unit))"
                                              : LengthFormat.dimensions(def.width, def.shape.locksAspect ? def.width : def.depth, unit: unit))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section("Identité") {
                TextField("Nom (ex. Bureau chêne)", text: $def.name)
                Picker("Catégorie", selection: $def.category) {
                    ForEach(FurnitureCategory.allCases) { Label($0.label, systemImage: $0.systemImage).tag($0) }
                }
                .onChange(of: def.category) { old, new in
                    if !FurnitureSymbol.symbols(for: new).contains(def.symbol) { def.symbol = .genericBox }
                    if def.color == old.defaultColor { def.color = new.defaultColor }
                }
                Picker("Représentation", selection: $def.symbol) {
                    ForEach(FurnitureSymbol.symbols(for: def.category)) { Text($0.label).tag($0) }
                }
                .onChange(of: def.symbol) { _, sym in
                    if sym.prefersCircle && def.shape != .circle { def.shape = .circle }
                    if !sym.prefersCircle && def.shape == .circle && sym != .officeChair { def.shape = .rectangle }
                }
            }

            Section {
                Picker("Forme", selection: $def.shape) {
                    ForEach(FurnitureShape.allCases) { Label($0.label, systemImage: $0.systemImage).tag($0) }
                }
                .pickerStyle(.segmented)
                LengthField(title: def.shape == .circle ? "Diamètre" : "Longueur", centimeters: $def.width, unit: unit,
                            range: FurnitureDefinition.minDimension...FurnitureDefinition.maxDimension)
                if !def.shape.locksAspect {
                    LengthField(title: "Largeur", centimeters: $def.depth, unit: unit,
                                range: FurnitureDefinition.minDimension...FurnitureDefinition.maxDimension)
                }
                OptionalLengthField(title: "Hauteur", centimeters: $def.height, unit: unit, defaultValue: 75)
            } header: {
                Text("Dimensions réelles")
            } footer: {
                Text("La longueur est mesurée de gauche à droite, la largeur de l'arrière vers l'avant du meuble. La hauteur sert à savoir si un meuble bas peut passer sous une fenêtre.")
            }

            Section("Couleur") {
                ColorSwatchPicker(color: $def.color)
            }

            Section("Description") {
                TextField("Notes (facultatif)", text: $def.notes, axis: .vertical)
                    .lineLimit(2...5)
                Toggle("Favori", isOn: $def.isFavorite)
            }
        }
        .navigationTitle(isNew ? "Nouveau meuble" : "Modifier le meuble")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Créer" : "Enregistrer") {
                    var d = def
                    d.normalize()
                    onSave(d)
                    Haptics.success()
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(!isValid)
            }
        }
    }
}
