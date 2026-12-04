import SwiftUI
import PlanCore

/// Champ de saisie d'une longueur. La valeur liée est toujours en cm ; l'affichage suit l'unité choisie.
struct LengthField: View {
    let title: String
    @Binding var centimeters: Double
    let unit: LengthUnit
    var range: ClosedRange<Double> = 1...5_000

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focused)
                    .monospacedDigit()
                    .onChange(of: text) { _, newValue in
                        if let v = LengthFormat.parse(newValue, unit: unit), range.contains(v) {
                            centimeters = v
                        }
                    }
                Text(unit.symbol)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 140)
        }
        .onAppear { text = LengthFormat.string(centimeters, unit: unit, includeSymbol: false) }
        .onChange(of: centimeters) { _, newValue in
            if !focused { text = LengthFormat.string(newValue, unit: unit, includeSymbol: false) }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused { text = LengthFormat.string(centimeters, unit: unit, includeSymbol: false) }
        }
        .onChange(of: unit) { _, newUnit in
            text = LengthFormat.string(centimeters, unit: newUnit, includeSymbol: false)
        }
    }
}

/// Champ de longueur facultatif (hauteur sous plafond, hauteur de meuble…).
struct OptionalLengthField: View {
    let title: String
    @Binding var centimeters: Double?
    let unit: LengthUnit
    var defaultValue: Double = 100

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { centimeters != nil },
            set: { centimeters = $0 ? (centimeters ?? defaultValue) : nil }
        ))
        if centimeters != nil {
            LengthField(title: "Valeur", centimeters: Binding(
                get: { centimeters ?? defaultValue },
                set: { centimeters = $0 }
            ), unit: unit)
        }
    }
}

/// Vignette vectorielle d'un meuble vu de dessus, à l'échelle dans son cadre.
struct FurnitureThumbnail: View {
    let symbol: FurnitureSymbol
    let shape: FurnitureShape
    let size: Size2
    let color: RGBAColor
    var rotation: Double = 0

    var body: some View {
        Canvas { ctx, canvas in
            let bounding = OrientedBox.rotatedBoundingSize(size, rotation: rotation)
            let s = min(canvas.width / max(bounding.width, 1), canvas.height / max(bounding.height, 1)) * 0.9
            let transform = CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)
                .rotated(by: AngleMath.radians(fromDegrees: rotation))
                .scaledBy(x: s, y: s)
            let ink = color.darker(0.62).color
            let lw = max(0.6, min(1.4, s * 1.2))
            for prim in FurnitureSymbolGeometry.primitives(symbol: symbol, shape: shape, size: size) {
                let path = PlanDrawing.path(for: prim.shape).applying(transform)
                if let fill = prim.fill { ctx.fill(path, with: .color(PlanDrawing.color(fill, base: color, ink: ink))) }
                if let stroke = prim.stroke {
                    let w: CGFloat = prim.weight == .outline ? lw : (prim.weight == .detail ? lw * 0.65 : max(0.3, lw * 0.4))
                    ctx.stroke(path, with: .color(PlanDrawing.color(stroke, base: color, ink: ink)),
                               style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: prim.dashed ? [3, 2] : []))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension FurnitureThumbnail {
    init(definition: FurnitureDefinition) {
        self.init(symbol: definition.symbol, shape: definition.shape, size: definition.size, color: definition.color)
    }
}

/// Sélecteur de couleur : pastilles rapides + nuancier système.
struct ColorSwatchPicker: View {
    @Binding var color: RGBAColor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Palette.swatches, id: \.self) { swatch in
                        Button {
                            color = swatch
                        } label: {
                            Circle()
                                .fill(swatch.color)
                                .frame(width: 30, height: 30)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
                                .overlay {
                                    if swatch == color {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(swatch.luminance > 0.6 ? Color.black : Color.white)
                                    }
                                }
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Couleur \(swatch.hexString)")
                    }
                }
            }
            ColorPicker("Autre couleur", selection: Binding(
                get: { color.color },
                set: { color = RGBAColor($0) }
            ), supportsOpacity: false)
        }
    }
}

/// Pastille de gravité.
struct SeverityIcon: View {
    let severity: IssueSeverity

    var body: some View {
        Image(systemName: symbol)
            .foregroundStyle(color)
            .accessibilityLabel(severity.label)
    }

    private var symbol: String {
        switch severity {
        case .error: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var color: Color {
        switch severity {
        case .error: return .red
        case .warning: return .orange
        case .info: return .blue
        }
    }
}

/// Bouton circulaire flottant utilisé dans l'éditeur (cible tactile ≥ 44 pt).
struct FloatingIconButton: View {
    let systemImage: String
    let label: String
    var isActive = false
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(role == .destructive ? Color.red : (isActive ? Color.white : Color.primary))
                .background(isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.regularMaterial), in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
