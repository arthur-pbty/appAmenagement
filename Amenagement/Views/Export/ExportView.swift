import SwiftUI
import PlanCore

/// Options d'export d'un plan.
struct ExportOptions: Equatable {
    var showGrid = false
    var showAnnotations = true
    var showLabels = true
    var showIssues = false
}

/// Feuille imprimable : en-tête, plan à l'échelle, légende. Toujours en thème clair (papier).
struct PlanSheetView: View {
    let room: Room
    let furniture: [PlacedFurniture]
    let title: String
    let subtitle: String
    let unit: LengthUnit
    let options: ExportOptions
    let gridStep: Double?
    let issues: [PlanIssue]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 22, weight: .bold, design: .rounded))
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Color(white: 0.4))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(LengthFormat.dimensions(room.width, room.length, unit: unit)) · \(LengthFormat.area(room.area))")
                        .font(.system(size: 12, weight: .semibold))
                    Text(Date().formatted(date: .long, time: .omitted)).font(.system(size: 10)).foregroundStyle(Color(white: 0.45))
                }
            }
            Canvas { ctx, size in
                var o = PlanDrawOptions()
                o.gridStep = options.showGrid ? (gridStep ?? 10) : nil
                o.showRoomDimensions = options.showAnnotations
                o.showFurnitureLabels = options.showLabels
                o.showIssues = options.showIssues
                o.showScaleBar = true
                o.scaleBarInset = CGPoint(x: 8, y: 6)
                let world = room.bounds.insetBy(-(room.wallThickness + (options.showAnnotations ? 45 : 10)))
                let viewport = Viewport.fitting(world, in: Size2(size), padding: 12)
                var drawing = PlanDrawing(room: room, furniture: furniture, viewport: viewport, options: o, unit: unit,
                                          theme: PlanTheme.light, severityByItem: options.showIssues ? issues.severityByItem() : [:])
                if options.showAnnotations {
                    drawing.measurementLines = Self.annotationLines(room: room, furniture: furniture)
                }
                var white = PlanTheme.light
                white.background = .white
                drawing.theme = white
                drawing.draw(in: &ctx, size: size)
            }
            if options.showLabels && !furniture.isEmpty {
                legend
            }
        }
        .padding(28)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    /// Légende : liste des meubles avec leurs dimensions.
    private var legend: some View {
        let items = furniture.filter { !$0.isFloorCovering } + furniture.filter(\.isFloorCovering)
        let columns = [GridItem(.adaptive(minimum: 170), alignment: .leading)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
            ForEach(items) { f in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(f.color.color).frame(width: 10, height: 10)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.3), lineWidth: 0.5))
                    Text("\(f.name) — \(LengthFormat.dimensions(f.size.width, f.size.height, unit: unit))")
                        .font(.system(size: 9))
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(Color.black)
    }

    /// Cotes exportées : distance aux murs de chaque meuble lorsqu'elle est courte (≤ 1 m), sans surcharger.
    static func annotationLines(room: Room, furniture: [PlacedFurniture]) -> [DimensionLine] {
        var lines: [DimensionLine] = []
        for f in furniture where !f.isFloorCovering {
            let others = furniture.filter { $0.id != f.id }
            let result = MeasurementEngine.measure(selection: [f], others: others, room: room)
            lines += result.lines.filter { $0.kind == .wall && $0.length > 1 && $0.length <= 100 }
        }
        return lines
    }
}

/// Écran d'export : aperçu, options, génération PNG / PDF et partage natif.
struct ExportView: View {
    let room: Room
    let furniture: [PlacedFurniture]
    let layoutName: String
    let projectName: String
    let unit: LengthUnit
    let issues: [PlanIssue]

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var options = ExportOptions()
    @State private var shareItem: ShareItem?
    @State private var isWorking = false
    @State private var errorMessage: String?

    /// Format A4 paysage en points (842 × 595).
    static let pageSize = CGSize(width: 842, height: 595)

    private var sheet: PlanSheetView {
        PlanSheetView(room: room, furniture: furniture, title: room.name,
                      subtitle: "\(projectName) · \(layoutName)", unit: unit, options: options,
                      gridStep: store.settings.gridMode.step, issues: issues)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    sheet
                        .frame(width: Self.pageSize.width, height: Self.pageSize.height)
                        .scaleEffect(0.38, anchor: .topLeading)
                        .frame(width: Self.pageSize.width * 0.38, height: Self.pageSize.height * 0.38, alignment: .topLeading)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .accessibilityLabel("Aperçu du plan exporté")
                }
                Section("Contenu") {
                    Toggle("Cotes et dimensions", isOn: $options.showAnnotations)
                    Toggle("Noms et légende des meubles", isOn: $options.showLabels)
                    Toggle("Grille", isOn: $options.showGrid)
                    Toggle("Signaler les problèmes", isOn: $options.showIssues)
                }
                Section {
                    Button {
                        export(pdf: true)
                    } label: {
                        Label("Exporter en PDF (A4)", systemImage: "doc.richtext")
                    }
                    Button {
                        export(pdf: false)
                    } label: {
                        Label("Exporter en image PNG", systemImage: "photo")
                    }
                } footer: {
                    Text("Le plan est dessiné en vectoriel et cadré automatiquement ; la barre d'échelle permet de mesurer sur l'impression.")
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .disabled(isWorking)
            .overlay { if isWorking { ProgressView().controlSize(.large) } }
            .navigationTitle("Exporter le plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
        }
    }

    @MainActor
    private func export(pdf: Bool) {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let url = try PlanExporter.export(sheet.frame(width: Self.pageSize.width, height: Self.pageSize.height),
                                              size: Self.pageSize, fileName: "\(projectName) - \(room.name) - \(layoutName)", pdf: pdf)
            shareItem = ShareItem(url: url)
            Haptics.success()
        } catch {
            errorMessage = "L'export a échoué : \(error.localizedDescription)"
        }
    }
}

enum PlanExporter {
    enum ExportError: LocalizedError {
        case renderingFailed
        var errorDescription: String? { "Le rendu du plan n'a pas pu être généré." }
    }

    /// Rend une vue SwiftUI en PDF vectoriel ou en PNG haute définition dans un fichier temporaire.
    @MainActor
    static func export<V: View>(_ view: V, size: CGSize, fileName: String, pdf: Bool) throws -> URL {
        let safe = fileName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(safe).\(pdf ? "pdf" : "png")")
        try? FileManager.default.removeItem(at: url)

        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(size)
        if pdf {
            var success = false
            renderer.render { renderSize, draw in
                var box = CGRect(origin: .zero, size: renderSize)
                guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
                ctx.closePDF()
                success = true
            }
            guard success else { throw ExportError.renderingFailed }
        } else {
            renderer.scale = 3
            guard let data = renderer.uiImage?.pngData() else { throw ExportError.renderingFailed }
            try data.write(to: url, options: .atomic)
        }
        return url
    }
}
