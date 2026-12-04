import SwiftUI
import PlanCore

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var restoredMessage: String?

    var body: some View {
        let s = store.settings
        NavigationStack {
            Form {
                Section("Unités") {
                    Picker("Unité d'affichage", selection: bind(\.unit)) {
                        ForEach(LengthUnit.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Picker("Grille", selection: bind(\.gridMode)) {
                        ForEach(GridMode.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Afficher la grille", isOn: bind(\.showGrid))
                    Toggle("Afficher les cotes en direct", isOn: bind(\.showMeasurements))
                    Picker("Pas de rotation", selection: bind(\.rotationStep)) {
                        ForEach([1.0, 5, 15, 45, 90], id: \.self) { Text(LengthFormat.angle($0)).tag($0) }
                    }
                } header: {
                    Text("Éditeur")
                } footer: {
                    Text("La grille sert aussi de pas de déplacement et de redimensionnement lorsque le magnétisme n'agit pas.")
                }

                Section("Magnétisme") {
                    Toggle("Magnétisme intelligent", isOn: bind(\.snapEnabled))
                    if s.snapEnabled {
                        Toggle("Murs et coins", isOn: bind(\.snapToWalls))
                        Toggle("Bords des autres meubles", isOn: bind(\.snapToFurniture))
                        Toggle("Axes d'alignement", isOn: bind(\.snapToAlignment))
                        LabeledContent("Force d'attraction") {
                            Stepper("\(Int(s.snapDistancePoints)) pt", value: bind(\.snapDistancePoints), in: 4...30, step: 2)
                                .fixedSize()
                        }
                    }
                }

                Section {
                    LengthField(title: "Passage", centimeters: bind(\.recommendedPassage), unit: s.unit, range: 20...200)
                    LengthField(title: "Dégagement devant une porte", centimeters: bind(\.doorClearance), unit: s.unit, range: 20...200)
                    LengthField(title: "Dégagement devant une fenêtre", centimeters: bind(\.windowClearance), unit: s.unit, range: 10...200)
                    LengthField(title: "Dégagement devant un radiateur", centimeters: bind(\.radiatorClearance), unit: s.unit, range: 5...100)
                    Button("Valeurs par défaut") {
                        let d = AppSettings()
                        store.updateSettings {
                            $0.recommendedPassage = d.recommendedPassage
                            $0.doorClearance = d.doorClearance
                            $0.windowClearance = d.windowClearance
                            $0.radiatorClearance = d.radiatorClearance
                        }
                    }
                } header: {
                    Text("Recommandations de circulation")
                } footer: {
                    Text("Ces seuils sont des valeurs indicatives de confort, à adapter à vos besoins (accessibilité, usage). L'application ne certifie aucune conformité réglementaire.")
                }

                Section("Apparence") {
                    Picker("Thème", selection: bind(\.appearance)) {
                        ForEach(AppearancePreference.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Retour haptique", isOn: bind(\.hapticsEnabled))
                }

                Section {
                    Button("Restaurer les meubles du catalogue") {
                        let n = store.restoreCatalog()
                        restoredMessage = n == 0 ? "Le catalogue est déjà complet." : "\(n) meuble(s) ajouté(s) à la bibliothèque."
                    }
                    if let restoredMessage {
                        Text(restoredMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Bibliothèque")
                } footer: {
                    Text("Réajoute les meubles d'origine que vous avez supprimés, sans modifier vos propres meubles.")
                }

                Section("À propos") {
                    LabeledContent("Version", value: Bundle.main.versionString)
                    LabeledContent("Logements", value: "\(store.projects.count)")
                    LabeledContent("Meubles en bibliothèque", value: "\(store.library.visible.count)")
                    Label("Vos données restent sur cet appareil et sont incluses dans la sauvegarde iCloud de l'iPhone. Aucun compte n'est nécessaire.",
                          systemImage: "lock.shield")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Réglages")
        }
    }

    private func bind<T: Equatable>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { value in store.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }
}

extension Bundle {
    var versionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
