import SwiftUI
import PlanCore

/// Options d'affichage du plan (éditeur, vignettes, export).
struct PlanDrawOptions {
    var gridStep: Double?
    var showRoomDimensions = true
    var showFurnitureLabels = true
    var showOpeningSwings = true
    var showScaleBar = true
    var scaleBarInset = CGPoint(x: 16, y: 16)
    /// Barre d'échelle en haut (éditeur, pour ne pas passer sous les panneaux) ou en bas (export).
    var scaleBarAtTop = false
    var showIssues = true
    var lineScale: Double = 1
}

/// Poignées de manipulation (coordonnées écran).
struct SelectionHandles: Equatable {
    var anchor: CGPoint
    var rotate: CGPoint
    var resize: CGPoint?
}

/// Instantané complet de ce qu'il faut dessiner. Construit dans `body` (donc observé),
/// puis consommé par le `Canvas`. Toutes les géométries sont en cm et converties via `viewport`.
struct PlanDrawing {
    var room: Room
    var furniture: [PlacedFurniture]
    var viewport: Viewport
    var options: PlanDrawOptions
    var unit: LengthUnit
    var theme: PlanTheme
    var selection: Set<UUID> = []
    var severityByItem: [UUID: IssueSeverity] = [:]
    var issueMarkers: [PlanIssue] = []
    var measurementLines: [DimensionLine] = []
    var guides: [SnapGuide] = []
    var marquee: Rect2?
    var handles: SelectionHandles?
    var liveAngle: Double?

    // MARK: Conversions

    private func s(_ p: Vec2) -> CGPoint { viewport.toScreen(p).cgPoint }
    private var scale: Double { viewport.scale }

    private func polygonPath(_ pts: [Vec2]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: s(first))
        for p in pts.dropFirst() { path.addLine(to: s(p)) }
        path.closeSubpath()
        return path
    }

    private var outlineWidth: CGFloat { CGFloat(min(1.8, max(0.7, scale * 0.9)) * options.lineScale) }

    // MARK: - Dessin

    func draw(in ctx: inout GraphicsContext, size: CGSize) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.background))
        let roomPath = polygonPath(room.outline)

        drawFloor(&ctx, roomPath: roomPath)
        if let step = options.gridStep { drawGrid(&ctx, roomPath: roomPath, step: step, size: size) }
        drawWalls(&ctx, roomPath: roomPath)
        drawOpenings(&ctx)
        drawFurniture(&ctx)
        if options.showRoomDimensions { drawRoomDimensions(&ctx) }
        drawIssueMarkers(&ctx)
        drawMeasurements(&ctx)
        drawGuides(&ctx)
        drawSelection(&ctx)
        drawMarquee(&ctx)
        if options.showScaleBar { drawScaleBar(&ctx, size: size) }
    }

    // MARK: Sol et grille

    private func drawFloor(_ ctx: inout GraphicsContext, roomPath: Path) {
        let floor = theme.floorColor(for: room)
        ctx.fill(roomPath, with: .color(floor.color))
        let patternColor = floor.darker(0.07).color
        var pattern = Path()
        let b = room.bounds
        switch room.floorStyle {
        case .wood:
            let step = 14.0
            guard step * scale >= 5 else { return }
            var y = b.minY + step
            var row = 0
            while y < b.maxY {
                pattern.move(to: s(Vec2(b.minX, y))); pattern.addLine(to: s(Vec2(b.maxX, y)))
                // Joints de lames décalés.
                var x = b.minX + (row % 2 == 0 ? 60 : 120)
                while x < b.maxX {
                    pattern.move(to: s(Vec2(x, y - step))); pattern.addLine(to: s(Vec2(x, y)))
                    x += 120
                }
                y += step
                row += 1
            }
        case .tiles:
            let step = 30.0
            guard step * scale >= 5 else { return }
            var x = b.minX + step
            while x < b.maxX { pattern.move(to: s(Vec2(x, b.minY))); pattern.addLine(to: s(Vec2(x, b.maxY))); x += step }
            var y = b.minY + step
            while y < b.maxY { pattern.move(to: s(Vec2(b.minX, y))); pattern.addLine(to: s(Vec2(b.maxX, y))); y += step }
        case .plain, .concrete, .carpet:
            return
        }
        ctx.drawLayer { layer in
            layer.clip(to: roomPath)
            layer.stroke(pattern, with: .color(patternColor), lineWidth: 0.5)
        }
    }

    private func drawGrid(_ ctx: inout GraphicsContext, roomPath: Path, step: Double, size: CGSize) {
        let candidates = [1.0, 5, 10, 25, 50, 100, 500]
        guard let spacing = candidates.first(where: { $0 >= step && $0 * scale >= 7 }) else { return }
        let visible = viewport.visibleWorldRect(screenSize: Size2(size))
        let b = room.bounds
        let minX = max(b.minX, visible.minX), maxX = min(b.maxX, visible.maxX)
        let minY = max(b.minY, visible.minY), maxY = min(b.maxY, visible.maxY)
        guard minX < maxX, minY < maxY else { return }
        var minor = Path(), major = Path()
        let showMajor = 100 * scale >= 20
        var x = (minX / spacing).rounded(.up) * spacing
        while x <= maxX {
            let isMajor = showMajor && abs((x / 100).rounded() * 100 - x) < 1e-6
            var p = isMajor ? major : minor
            p.move(to: s(Vec2(x, minY))); p.addLine(to: s(Vec2(x, maxY)))
            if isMajor { major = p } else { minor = p }
            x += spacing
        }
        var y = (minY / spacing).rounded(.up) * spacing
        while y <= maxY {
            let isMajor = showMajor && abs((y / 100).rounded() * 100 - y) < 1e-6
            var p = isMajor ? major : minor
            p.move(to: s(Vec2(minX, y))); p.addLine(to: s(Vec2(maxX, y)))
            if isMajor { major = p } else { minor = p }
            y += spacing
        }
        ctx.drawLayer { layer in
            layer.clip(to: roomPath)
            layer.stroke(minor, with: .color(theme.gridMinor), lineWidth: 0.5)
            layer.stroke(major, with: .color(theme.gridMajor), lineWidth: 0.8)
        }
    }

    // MARK: Murs

    /// Contour extérieur des murs (décalage en onglet de chaque sommet vers l'extérieur).
    private func outerOutline() -> [Vec2] {
        let pts = room.outline
        let walls = room.walls
        guard pts.count >= 3, walls.count == pts.count else { return pts }
        let t = room.wallThickness
        return pts.indices.map { i in
            let prev = walls[(i - 1 + walls.count) % walls.count]
            let next = walls[i]
            let n1 = -prev.inwardNormal, n2 = -next.inwardNormal
            let denom = 1 + n1.dot(n2)
            guard denom > 1e-6 else { return pts[i] + n1 * t }
            return pts[i] + (n1 + n2) * (t / denom)
        }
    }

    private func drawWalls(_ ctx: inout GraphicsContext, roomPath: Path) {
        var wallPath = polygonPath(outerOutline())
        wallPath.addPath(roomPath)
        ctx.fill(wallPath, with: .color(theme.wall), style: FillStyle(eoFill: true))
        ctx.stroke(wallPath, with: .color(theme.wallEdge), lineWidth: max(0.6, outlineWidth * 0.6))
    }

    // MARK: Ouvertures

    private func drawOpenings(_ ctx: inout GraphicsContext) {
        let t = room.wallThickness
        let floor = theme.floorColor(for: room).color
        for og in room.openings.compactMap({ OpeningGeometry(opening: $0, room: room) }) {
            let out = -og.inward
            let gap = [og.start, og.end, og.end + out * t, og.start + out * t]
            let lw = outlineWidth
            switch og.opening.kind {
            case .door:
                ctx.fill(polygonPath(gap), with: .color(floor))
                // Battant et arc d'ouverture.
                var leaf = Path()
                leaf.move(to: s(og.hingePoint)); leaf.addLine(to: s(og.openLeafEnd))
                ctx.stroke(leaf, with: .color(theme.ink), lineWidth: lw * 1.6)
                if options.showOpeningSwings {
                    var arc = Path()
                    let sector = og.swingSector
                    arc.move(to: s(sector[1]))
                    for p in sector.dropFirst(2) { arc.addLine(to: s(p)) }
                    ctx.stroke(arc, with: .color(theme.ink.opacity(0.7)), style: StrokeStyle(lineWidth: lw * 0.6, dash: [4, 3]))
                }
                drawJambs(&ctx, og, t)
            case .window, .bayWindow:
                ctx.fill(polygonPath(gap), with: .color(theme.background))
                ctx.fill(polygonPath(gap), with: .color(theme.glass.opacity(0.55)))
                var lines = Path()
                for f in [0.0, 0.5, 1.0] {
                    lines.move(to: s(og.start + out * (t * f))); lines.addLine(to: s(og.end + out * (t * f)))
                }
                ctx.stroke(lines, with: .color(theme.ink), lineWidth: lw * 0.7)
                if og.opening.kind == .bayWindow {
                    // Deux vantaux coulissants qui se chevauchent.
                    let mid = (og.start + og.end) / 2
                    let d = og.direction * (og.opening.width * 0.06)
                    var panels = Path()
                    panels.move(to: s(og.start + out * (t * 0.33))); panels.addLine(to: s(mid + d + out * (t * 0.33)))
                    panels.move(to: s(mid - d + out * (t * 0.67))); panels.addLine(to: s(og.end + out * (t * 0.67)))
                    ctx.stroke(panels, with: .color(theme.ink), lineWidth: lw * 1.3)
                }
                drawJambs(&ctx, og, t)
            case .radiator:
                let body = og.bodyPolygon
                ctx.fill(polygonPath(body), with: .color(Color(white: 0.86)))
                var fins = Path()
                var o = 5.0
                while o < og.opening.width - 2 {
                    let a = og.start + og.direction * o
                    fins.move(to: s(a)); fins.addLine(to: s(a + og.inward * og.opening.depth))
                    o += 5
                }
                ctx.stroke(fins, with: .color(Color(white: 0.55)), lineWidth: 0.5)
                ctx.stroke(polygonPath(body), with: .color(theme.ink), lineWidth: lw * 0.8)
            case .fixedElement:
                let body = polygonPath(og.bodyPolygon)
                ctx.fill(body, with: .color(theme.wall.opacity(0.35)))
                var hatch = Path()
                let len = og.opening.width + og.opening.depth
                var k = -og.opening.depth
                while k < og.opening.width {
                    let a = og.start + og.direction * k
                    hatch.move(to: s(a)); hatch.addLine(to: s(a + (og.direction + og.inward) * len))
                    k += 8
                }
                ctx.drawLayer { layer in
                    layer.clip(to: body)
                    layer.stroke(hatch, with: .color(theme.wall.opacity(0.6)), lineWidth: 0.6)
                }
                ctx.stroke(body, with: .color(theme.wallEdge), lineWidth: lw * 0.9)
            }
            if options.showFurnitureLabels, og.opening.width * scale > 46, let name = og.opening.name, !name.isEmpty {
                drawLabel(&ctx, name, at: s(og.center + og.inward * (og.opening.depth + 12)), size: 9, weight: .medium)
            }
        }
    }

    private func drawJambs(_ ctx: inout GraphicsContext, _ og: OpeningGeometry, _ t: Double) {
        var jambs = Path()
        let out = -og.inward
        jambs.move(to: s(og.start)); jambs.addLine(to: s(og.start + out * t))
        jambs.move(to: s(og.end)); jambs.addLine(to: s(og.end + out * t))
        ctx.stroke(jambs, with: .color(theme.wallEdge), lineWidth: outlineWidth)
    }

    // MARK: Meubles

    private func drawFurniture(_ ctx: inout GraphicsContext) {
        for f in furniture {
            let center = s(f.center)
            let transform = CGAffineTransform(translationX: center.x, y: center.y)
                .rotated(by: CGFloat(AngleMath.radians(fromDegrees: f.rotation)))
                .scaledBy(x: CGFloat(scale), y: CGFloat(scale))
            let base = f.color
            let ink = base.darker(0.62).color
            let primitives = FurnitureSymbolGeometry.primitives(symbol: f.symbol, shape: f.shape, size: f.size)
            for prim in primitives {
                let path = Self.path(for: prim.shape).applying(transform)
                if let fill = prim.fill {
                    ctx.fill(path, with: .color(Self.color(fill, base: base, ink: ink)))
                }
                if let stroke = prim.stroke {
                    let width: CGFloat
                    switch prim.weight {
                    case .outline: width = outlineWidth
                    case .detail: width = outlineWidth * 0.65
                    case .hairline: width = max(0.35, outlineWidth * 0.4)
                    }
                    let style = prim.dashed ? StrokeStyle(lineWidth: width, lineCap: .round, dash: [max(2, 3 * width), max(1.5, 2 * width)])
                                            : StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
                    ctx.stroke(path, with: .color(Self.color(stroke, base: base, ink: ink)), style: style)
                }
            }

            // État de validation (discret : liseré coloré).
            if options.showIssues, let sev = severityByItem[f.id], sev > .info {
                let outline = polygonPath(f.footprint)
                let c = theme.color(for: sev)
                ctx.fill(outline, with: .color(c.opacity(sev == .error ? 0.16 : 0.08)))
                ctx.stroke(outline, with: .color(c), style: StrokeStyle(lineWidth: 1.8, dash: sev == .error ? [] : [5, 3]))
            }

            let screenW = f.size.width * scale, screenH = f.size.height * scale
            if f.isLocked, min(screenW, screenH) > 18 {
                let icon = ctx.resolve(Image(systemName: "lock.fill"))
                ctx.draw(icon, in: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
            } else if options.showFurnitureLabels, max(screenW, screenH) > 70, min(screenW, screenH) > 22, !f.isFloorCovering {
                drawLabel(&ctx, f.name, at: center, size: 10, weight: .medium, maxWidth: max(screenW, screenH) - 8)
            }
        }
    }

    static func path(for shape: DrawPrimitive.Shape) -> Path {
        var p = Path()
        switch shape {
        case .rect(let r, let radius):
            if radius > 0 {
                p.addRoundedRect(in: r.cgRect, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
            } else {
                p.addRect(r.cgRect)
            }
        case .ellipse(let r):
            p.addEllipse(in: r.cgRect)
        case .polygon(let pts, let closed):
            guard let first = pts.first else { return p }
            p.move(to: first.cgPoint)
            for q in pts.dropFirst() { p.addLine(to: q.cgPoint) }
            if closed { p.closeSubpath() }
        case .line(let a, let b):
            p.move(to: a.cgPoint); p.addLine(to: b.cgPoint)
        case .arc(let c, let r, let start, let end):
            p.addArc(center: c.cgPoint, radius: r, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        }
        return p
    }

    static func color(_ tone: DrawPrimitive.Tone, base: RGBAColor, ink: Color) -> Color {
        switch tone {
        case .base: return base.color
        case .shade: return base.darker(0.12).color
        case .deep: return base.darker(0.26).color
        case .light: return base.lighter(0.5).color
        case .white: return Color(red: 0.985, green: 0.985, blue: 0.98)
        case .glass: return Color(red: 0.80, green: 0.89, blue: 0.95)
        case .ink: return ink
        }
    }

    // MARK: Cotes de la pièce

    private func drawRoomDimensions(_ ctx: inout GraphicsContext) {
        guard room.isRectangle else { return }
        let b = room.bounds
        let offset = room.wallThickness + 22 / scale
        // Cote horizontale (au-dessus) et verticale (à gauche).
        drawDimension(&ctx, from: Vec2(b.minX, b.minY - offset), to: Vec2(b.maxX, b.minY - offset),
                      color: theme.dimension, text: LengthFormat.string(b.width, unit: unit), extensionTo: b.minY - room.wallThickness)
        drawDimension(&ctx, from: Vec2(b.minX - offset, b.minY), to: Vec2(b.minX - offset, b.maxY),
                      color: theme.dimension, text: LengthFormat.string(b.height, unit: unit), extensionTo: b.minX - room.wallThickness)
    }

    /// Ligne de cote avec traits de rappel, flèches obliques et valeur.
    private func drawDimension(_ ctx: inout GraphicsContext, from a: Vec2, to b: Vec2, color: Color, text: String,
                               extensionTo: Double? = nil, dashed: Bool = false) {
        let pa = s(a), pb = s(b)
        let dx = pb.x - pa.x, dy = pb.y - pa.y
        let len = sqrt(dx * dx + dy * dy)
        guard len > 4 else { return }
        let ux = dx / len, uy = dy / len
        let nx = -uy, ny = ux
        var path = Path()
        path.move(to: pa); path.addLine(to: pb)
        // Traits obliques (convention architecte).
        for p in [pa, pb] {
            path.move(to: CGPoint(x: p.x - (ux + nx) * 4, y: p.y - (uy + ny) * 4))
            path.addLine(to: CGPoint(x: p.x + (ux + nx) * 4, y: p.y + (uy + ny) * 4))
        }
        if let e = extensionTo {
            // Traits de rappel vers le mur.
            let horizontal = abs(a.y - b.y) < 1e-9
            for w in [a, b] {
                let target = horizontal ? Vec2(w.x, e) : Vec2(e, w.y)
                path.move(to: s(w)); path.addLine(to: s(target))
            }
        }
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 0.9, dash: dashed ? [3, 2] : []))
        guard len > 34 else { return }
        let mid = CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
        var angle = atan2(dy, dx)
        if angle > .pi / 2 || angle < -.pi / 2 { angle += .pi }
        if abs(abs(angle) - .pi / 2) < 0.01 { angle = -.pi / 2 }
        drawLabel(&ctx, text, at: mid, size: 10, weight: .semibold, color: color, rotation: angle)
    }

    // MARK: Mesures, repères, sélection

    private func drawMeasurements(_ ctx: inout GraphicsContext) {
        for line in measurementLines {
            let color: Color
            switch line.kind {
            case .wall: color = theme.accent
            case .furniture: color = Color.purple
            case .opening: color = Color.green
            case .size: color = theme.dimension
            }
            drawDimension(&ctx, from: line.start, to: line.end, color: color,
                          text: LengthFormat.string(line.length, unit: unit), dashed: line.kind != .wall)
        }
    }

    private func drawIssueMarkers(_ ctx: inout GraphicsContext) {
        for issue in issueMarkers {
            guard let m = issue.marker else { continue }
            drawDimension(&ctx, from: m.a, to: m.b, color: theme.color(for: issue.severity),
                          text: LengthFormat.string(m.length, unit: unit), dashed: true)
        }
    }

    private func drawGuides(_ ctx: inout GraphicsContext) {
        for g in guides {
            let a = s(g.segment.a), b = s(g.segment.b)
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max(sqrt(dx * dx + dy * dy), 1)
            let ext: CGFloat = 24
            var p = Path()
            p.move(to: CGPoint(x: a.x - dx / len * ext, y: a.y - dy / len * ext))
            p.addLine(to: CGPoint(x: b.x + dx / len * ext, y: b.y + dy / len * ext))
            ctx.stroke(p, with: .color(theme.guide), style: StrokeStyle(lineWidth: 1, dash: g.kind == .alignment ? [2, 3] : [6, 3]))
        }
    }

    private func drawSelection(_ ctx: inout GraphicsContext) {
        let selected = furniture.filter { selection.contains($0.id) }
        guard !selected.isEmpty else { return }
        for f in selected {
            let outline = polygonPath(f.footprint)
            ctx.fill(outline, with: .color(theme.accent.opacity(0.08)))
            ctx.stroke(outline, with: .color(theme.accent), lineWidth: 2)
        }
        let points = selected.flatMap(\.footprint)
        if let bounds = Rect2(enclosing: points) {
            if selected.count > 1 {
                ctx.stroke(Path(viewport.toScreen(bounds).cgRect.insetBy(dx: -6, dy: -6)),
                           with: .color(theme.accent.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            // Dimensions de la sélection sous l'élément.
            let text: String
            if selected.count == 1, let f = selected.first {
                text = LengthFormat.dimensions(f.size.width, f.size.height, unit: unit)
            } else {
                text = "\(selected.count) éléments · \(LengthFormat.dimensions(bounds.width, bounds.height, unit: unit))"
            }
            let below = s(Vec2(bounds.midX, bounds.maxY))
            drawLabel(&ctx, text, at: CGPoint(x: below.x, y: below.y + 16), size: 11, weight: .semibold, color: .white, background: theme.accent)
        }
        if let h = handles {
            var stem = Path()
            stem.move(to: h.anchor); stem.addLine(to: h.rotate)
            ctx.stroke(stem, with: .color(theme.accent), lineWidth: 1.5)
            let r: CGFloat = 13
            let circle = Path(ellipseIn: CGRect(x: h.rotate.x - r, y: h.rotate.y - r, width: 2 * r, height: 2 * r))
            ctx.fill(circle, with: .color(.white))
            ctx.stroke(circle, with: .color(theme.accent), lineWidth: 2)
            var icon = ctx.resolve(Image(systemName: "arrow.clockwise"))
            icon.shading = .color(theme.accent)
            ctx.draw(icon, in: CGRect(x: h.rotate.x - 7, y: h.rotate.y - 7, width: 14, height: 14))
            if let rz = h.resize {
                let sq = Path(roundedRect: CGRect(x: rz.x - 10, y: rz.y - 10, width: 20, height: 20), cornerRadius: 5)
                ctx.fill(sq, with: .color(theme.accent))
                ctx.stroke(sq, with: .color(.white), lineWidth: 2)
                var arrows = ctx.resolve(Image(systemName: "arrow.up.left.and.arrow.down.right"))
                arrows.shading = .color(.white)
                ctx.draw(arrows, in: CGRect(x: rz.x - 6, y: rz.y - 6, width: 12, height: 12))
            }
            if let angle = liveAngle {
                drawLabel(&ctx, LengthFormat.angle(angle), at: CGPoint(x: h.rotate.x, y: h.rotate.y - 26), size: 13, weight: .bold,
                          color: .white, background: theme.accent)
            }
        }
    }

    private func drawMarquee(_ ctx: inout GraphicsContext) {
        guard let m = marquee else { return }
        let r = Path(viewport.toScreen(m).cgRect)
        ctx.fill(r, with: .color(theme.accent.opacity(0.1)))
        ctx.stroke(r, with: .color(theme.accent), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
    }

    /// Barre d'échelle à longueur « ronde » (10 cm, 50 cm, 1 m, 2 m, 5 m…).
    private func drawScaleBar(_ ctx: inout GraphicsContext, size: CGSize) {
        let candidates = [10.0, 20, 50, 100, 200, 500, 1000, 2000]
        guard let length = candidates.first(where: { $0 * scale >= 50 }) else { return }
        let w = CGFloat(length * scale)
        let x = options.scaleBarInset.x
        let y = options.scaleBarAtTop ? options.scaleBarInset.y + 18 : size.height - options.scaleBarInset.y
        var p = Path()
        p.move(to: CGPoint(x: x, y: y - 5)); p.addLine(to: CGPoint(x: x, y: y))
        p.addLine(to: CGPoint(x: x + w, y: y)); p.addLine(to: CGPoint(x: x + w, y: y - 5))
        ctx.stroke(p, with: .color(theme.ink), lineWidth: 1.2)
        let label = length >= 100 ? "\(LengthFormat.string(length, unit: .meters))" : LengthFormat.string(length, unit: .centimeters)
        drawLabel(&ctx, label, at: CGPoint(x: x + w / 2, y: y - 12), size: 10, weight: .semibold, background: .clear)
    }

    // MARK: Étiquettes

    private func drawLabel(_ ctx: inout GraphicsContext, _ text: String, at point: CGPoint, size: CGFloat, weight: Font.Weight,
                           color: Color? = nil, background: Color? = nil, rotation: CGFloat = 0, maxWidth: CGFloat = 240) {
        let resolved = ctx.resolve(Text(text).font(.system(size: size, weight: weight, design: .rounded)).foregroundStyle(color ?? theme.labelText))
        let measured = resolved.measure(in: CGSize(width: maxWidth, height: 40))
        guard measured.width <= maxWidth else { return }
        let padX: CGFloat = 5, padY: CGFloat = 2
        ctx.drawLayer { layer in
            layer.translateBy(x: point.x, y: point.y)
            if rotation != 0 { layer.rotate(by: .radians(rotation)) }
            let rect = CGRect(x: -measured.width / 2 - padX, y: -measured.height / 2 - padY,
                              width: measured.width + 2 * padX, height: measured.height + 2 * padY)
            let bg = background ?? theme.labelBackground
            layer.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(bg))
            layer.draw(resolved, at: .zero, anchor: .center)
        }
    }
}

/// Vue de plan statique (vignettes, comparaison, export). Cadre automatiquement la pièce.
struct StaticPlanView: View {
    let room: Room
    let furniture: [PlacedFurniture]
    var unit: LengthUnit = .centimeters
    var options = PlanDrawOptions(showRoomDimensions: false, showFurnitureLabels: false, showOpeningSwings: true, showScaleBar: false)
    var theme: PlanTheme? = nil
    var padding: Double = 8
    var fixedScale: Double? = nil
    var severityByItem: [UUID: IssueSeverity] = [:]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { ctx, size in
            let world = room.bounds.insetBy(-room.wallThickness)
            var viewport = Viewport.fitting(world, in: Size2(size), padding: padding)
            if let fixedScale {
                viewport = Viewport(scale: fixedScale, offset: Vec2(size.width / 2, size.height / 2) - world.center * fixedScale)
            }
            let drawing = PlanDrawing(room: room, furniture: furniture, viewport: viewport, options: options, unit: unit,
                                      theme: theme ?? PlanTheme.make(for: scheme), severityByItem: severityByItem)
            drawing.draw(in: &ctx, size: size)
        }
    }
}
