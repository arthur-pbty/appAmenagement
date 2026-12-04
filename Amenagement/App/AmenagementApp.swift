import SwiftUI
import PlanCore

@main
struct AmenagementApp: App {
    @State private var store: AppStore

    init() {
        // Mode test d'interface : données isolées dans un dossier temporaire.
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("UITest-\(UUID().uuidString)")
            _store = State(initialValue: AppStore(repository: PlanRepository(baseURL: dir)))
        } else {
            _store = State(initialValue: AppStore())
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}

/// Racine : écran de lancement pendant le chargement, puis onglets.
struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if store.isLoaded {
                MainTabView()
                    .transition(.opacity)
            } else {
                LaunchView()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: store.isLoaded)
        .preferredColorScheme(colorScheme(for: store.settings.appearance))
        .task {
            await store.load()
            Haptics.isEnabled = store.settings.hapticsEnabled
        }
        .onChange(of: scenePhase) { _, phase in
            // Protection contre la perte de données : écriture immédiate en arrière-plan.
            if phase != .active { Task { await store.flush() } }
        }
        .alert("Information", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
            Button("OK", role: .cancel) { store.notice = nil }
        } message: {
            Text(store.notice ?? "")
        }
    }

    private func colorScheme(for pref: AppearancePreference) -> ColorScheme? {
        switch pref {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            ProjectsListView()
                .tabItem { Label("Logements", systemImage: "house") }
            LibraryView()
                .tabItem { Label("Meubles", systemImage: "sofa") }
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape") }
        }
    }
}

/// Écran de lancement SwiftUI (prend le relais de l'écran système pendant le chargement des données).
struct LaunchView: View {
    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            VStack(spacing: 16) {
                AppGlyph()
                    .frame(width: 96, height: 96)
                Text("Aménagement")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                ProgressView()
                    .padding(.top, 8)
            }
        }
    }
}

/// Logo vectoriel : une pièce vue de dessus avec sa porte et un lit.
struct AppGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height)
            let wall = s * 0.07
            let room = CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.76, height: s * 0.76)
            var walls = Path(roundedRect: room.insetBy(dx: -wall / 2, dy: -wall / 2), cornerRadius: s * 0.04)
            walls.addRect(room.insetBy(dx: wall / 2, dy: wall / 2))
            ctx.fill(walls, with: .color(.primary), style: FillStyle(eoFill: true))
            // Porte
            let doorW = s * 0.24
            let gap = CGRect(x: room.minX + s * 0.1, y: room.maxY - wall, width: doorW, height: wall * 2)
            ctx.blendMode = .clear
            ctx.fill(Path(gap), with: .color(.black))
            ctx.blendMode = .normal
            var leaf = Path()
            leaf.move(to: CGPoint(x: gap.minX, y: room.maxY - wall / 2))
            leaf.addLine(to: CGPoint(x: gap.minX, y: room.maxY - wall / 2 - doorW))
            leaf.addArc(center: CGPoint(x: gap.minX, y: room.maxY - wall / 2), radius: doorW,
                        startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            ctx.stroke(leaf, with: .color(.primary), lineWidth: s * 0.02)
            // Lit
            let bed = CGRect(x: room.maxX - s * 0.36, y: room.minY + s * 0.06, width: s * 0.27, height: s * 0.38)
            ctx.fill(Path(roundedRect: bed, cornerRadius: s * 0.02), with: .color(.accentColor))
            let pillow = CGRect(x: bed.minX + s * 0.03, y: bed.minY + s * 0.03, width: bed.width - s * 0.06, height: s * 0.07)
            ctx.fill(Path(roundedRect: pillow, cornerRadius: s * 0.015), with: .color(.white.opacity(0.9)))
        }
        .accessibilityHidden(true)
    }
}
