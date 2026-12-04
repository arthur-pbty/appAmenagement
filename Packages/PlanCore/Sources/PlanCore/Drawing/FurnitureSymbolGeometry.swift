import Foundation

/// Primitive vectorielle indépendante de la plateforme, en cm, dans le repère **local** du meuble
/// (origine au centre, X vers la droite, Y vers le bas ; l'avant du meuble est vers +Y).
/// Le moteur de rendu SwiftUI (Canvas / Core Graphics) la transforme en `Path` à n'importe quel zoom,
/// ce qui garantit une netteté parfaite et un rendu identique à l'écran et à l'export.
public struct DrawPrimitive: Hashable, Sendable {
    public enum Shape: Hashable, Sendable {
        case rect(Rect2, cornerRadius: Double)
        case ellipse(Rect2)
        case polygon([Vec2], closed: Bool)
        case line(Vec2, Vec2)
        /// Arc de cercle (angles en degrés, sens horaire à l'écran).
        case arc(center: Vec2, radius: Double, start: Double, end: Double)
    }

    /// Teintes relatives à la couleur du meuble (résolues par le moteur de rendu).
    public enum Tone: String, Hashable, Sendable {
        case base, shade, deep, light, white, glass, ink
    }

    public enum Weight: String, Hashable, Sendable {
        /// Contour principal.
        case outline
        /// Détails intérieurs.
        case detail
        /// Traits très fins (motifs, plis).
        case hairline
    }

    public var shape: Shape
    public var fill: Tone?
    public var stroke: Tone?
    public var weight: Weight
    public var dashed: Bool

    public init(_ shape: Shape, fill: Tone? = nil, stroke: Tone? = .ink, weight: Weight = .detail, dashed: Bool = false) {
        self.shape = shape
        self.fill = fill
        self.stroke = stroke
        self.weight = weight
        self.dashed = dashed
    }
}

/// Dessins vus du dessus de chaque type de meuble, proportionnels aux dimensions réelles.
public enum FurnitureSymbolGeometry {

    public static func primitives(symbol: FurnitureSymbol, shape: FurnitureShape, size: Size2) -> [DrawPrimitive] {
        let w = Swift.max(size.width, 1), h = Swift.max(size.height, 1)
        let b = Builder(w: w, h: h)

        if shape == .circle {
            return roundSymbol(symbol, b)
        }

        switch symbol {
        case .bedSingle: return bed(b, pillows: 1)
        case .bedDouble: return bed(b, pillows: 2)
        case .bedKing: return bed(b, pillows: 2)
        case .nightstand: return nightstand(b)
        case .wardrobe: return wardrobe(b, crossed: false)
        case .cupboard: return wardrobe(b, crossed: true)
        case .dresser: return dresser(b)
        case .sofa: return sofa(b, seats: w >= 190 ? 3 : (w >= 120 ? 2 : 1))
        case .armchair: return sofa(b, seats: 1)
        case .cornerSofa: return cornerSofa(b)
        case .tvUnit: return tvUnit(b)
        case .coffeeTable, .diningTable: return table(b)
        case .roundTable, .genericRound: return roundSymbol(symbol, b)
        case .bookcase, .shelf: return shelf(b)
        case .desk: return desk(b)
        case .officeChair: return officeChair(b)
        case .chair: return chair(b)
        case .monitor: return monitor(b)
        case .filingCabinet: return drawers(b, count: 3)
        case .fridge: return fridge(b)
        case .cooktop: return cooktop(b)
        case .kitchenCabinet: return kitchenCabinet(b)
        case .kitchenSink: return kitchenSink(b)
        case .kitchenIsland: return kitchenIsland(b)
        case .shower: return shower(b)
        case .bathtub: return bathtub(b)
        case .washbasin: return washbasin(b)
        case .vanity: return vanity(b)
        case .toilet: return toilet(b)
        case .washingMachine: return washingMachine(b)
        case .clothesRail: return clothesRail(b)
        case .plant: return roundSymbol(.plant, b)
        case .rug: return rug(b)
        case .roundRug: return roundSymbol(.roundRug, b)
        case .mirror: return mirror(b)
        case .decor: return decor(b)
        case .genericBox: return genericBox(b)
        }
    }

    // MARK: - Outils

    /// Aide au placement en coordonnées locales à partir du coin haut-gauche.
    struct Builder {
        let w: Double
        let h: Double
        var left: Double { -w / 2 }
        var top: Double { -h / 2 }
        var right: Double { w / 2 }
        var bottom: Double { h / 2 }
        var minSide: Double { Swift.min(w, h) }

        /// Rectangle depuis le coin haut-gauche du meuble.
        func r(_ x: Double, _ y: Double, _ rw: Double, _ rh: Double) -> Rect2 {
            Rect2(x: left + x, y: top + y, width: Swift.max(rw, 0.1), height: Swift.max(rh, 0.1))
        }

        func p(_ x: Double, _ y: Double) -> Vec2 { Vec2(left + x, top + y) }

        var full: Rect2 { r(0, 0, w, h) }

        func body(radius: Double = 1.5, fill: DrawPrimitive.Tone = .base) -> DrawPrimitive {
            DrawPrimitive(.rect(full, cornerRadius: Swift.min(radius, minSide / 4)), fill: fill, stroke: .ink, weight: .outline)
        }
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { Swift.min(hi, Swift.max(lo, v)) }

    // MARK: - Chambre

    static func bed(_ b: Builder, pillows: Int) -> [DrawPrimitive] {
        let w = b.w, h = b.h
        let head = clamp(h * 0.04, 3, 10)
        let inset = clamp(w * 0.02, 1.5, 4)
        let pillowH = clamp(h * 0.13, 10, 32)
        let gap = clamp(w * 0.04, 3, 8)
        var out: [DrawPrimitive] = [
            b.body(radius: 2, fill: .shade),
            DrawPrimitive(.rect(b.r(0, 0, w, head), cornerRadius: 1), fill: .deep, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(b.r(inset, head, w - 2 * inset, h - head - inset), cornerRadius: 3), fill: .light, stroke: .ink, weight: .hairline)
        ]
        let n = Swift.max(1, pillows)
        let pw = (w - 2 * inset - gap * Double(n + 1)) / Double(n)
        for i in 0..<n {
            let x = inset + gap + Double(i) * (pw + gap)
            out.append(DrawPrimitive(.rect(b.r(x, head + gap * 0.6, pw, pillowH), cornerRadius: clamp(pillowH * 0.3, 2, 8)),
                                     fill: .white, stroke: .ink, weight: .detail))
        }
        // Couette avec revers et coin replié.
        let duvetTop = head + gap * 0.6 + pillowH + clamp(h * 0.04, 4, 10)
        let duvet = b.r(inset, duvetTop, w - 2 * inset, h - duvetTop - inset)
        out.append(DrawPrimitive(.rect(duvet, cornerRadius: 3), fill: .base, stroke: .ink, weight: .detail))
        let fold = duvetTop + clamp(h * 0.07, 6, 16)
        out.append(DrawPrimitive(.line(b.p(inset, fold), b.p(w - inset, fold)), stroke: .ink, weight: .hairline))
        let corner = clamp(w * 0.18, 10, 35)
        out.append(DrawPrimitive(.polygon([b.p(w - inset - corner, h - inset), b.p(w - inset, h - inset - corner), b.p(w - inset - corner * 0.75, h - inset - corner * 0.75)], closed: true),
                                 fill: .light, stroke: .ink, weight: .hairline))
        return out
    }

    static func nightstand(_ b: Builder) -> [DrawPrimitive] {
        let d = b.minSide * 0.5
        return [
            b.body(radius: 2),
            DrawPrimitive(.line(b.p(2, b.h - 4), b.p(b.w - 2, b.h - 4)), stroke: .ink, weight: .hairline),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, -b.h * 0.05), size: Size2(width: d, height: d))), fill: .light, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, -b.h * 0.05), size: Size2(width: d * 0.3, height: d * 0.3))), fill: .shade, stroke: .ink, weight: .hairline)
        ]
    }

    static func wardrobe(_ b: Builder, crossed: Bool) -> [DrawPrimitive] {
        var out = [b.body(radius: 1)]
        let doors = Swift.max(1, Int((b.w / 50).rounded()))
        let front = clamp(b.h * 0.06, 2, 4)
        out.append(DrawPrimitive(.line(b.p(0, b.h - front), b.p(b.w, b.h - front)), stroke: .ink, weight: .detail))
        if doors > 1 {
            for i in 1..<doors {
                let x = b.w * Double(i) / Double(doors)
                out.append(DrawPrimitive(.line(b.p(x, b.h - front), b.p(x, b.h)), stroke: .ink, weight: .detail))
            }
        }
        if crossed {
            out.append(DrawPrimitive(.line(b.p(0, 0), b.p(b.w, b.h - front)), stroke: .ink, weight: .hairline))
            out.append(DrawPrimitive(.line(b.p(b.w, 0), b.p(0, b.h - front)), stroke: .ink, weight: .hairline))
        } else {
            // Tringle et cintres.
            let y = (b.h - front) / 2
            out.append(DrawPrimitive(.line(b.p(3, y), b.p(b.w - 3, y)), stroke: .ink, weight: .hairline, dashed: false))
            let count = Swift.max(2, Int((b.w - 10) / 7))
            let span = clamp((b.h - front) * 0.6, 8, 45)
            for i in 0..<count {
                let x = 5 + (b.w - 10) * Double(i) / Double(count - 1)
                out.append(DrawPrimitive(.line(b.p(x, y - span / 2), b.p(x, y + span / 2)), stroke: .shade, weight: .hairline))
            }
        }
        return out
    }

    static func dresser(_ b: Builder) -> [DrawPrimitive] {
        let front = clamp(b.h * 0.08, 2, 5)
        return [
            b.body(radius: 1.5),
            DrawPrimitive(.rect(b.r(3, 3, b.w - 6, b.h - front - 6), cornerRadius: 1), stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(b.p(0, b.h - front), b.p(b.w, b.h - front)), stroke: .ink, weight: .detail),
            DrawPrimitive(.line(b.p(b.w / 2, b.h - front), b.p(b.w / 2, b.h)), stroke: .ink, weight: .hairline)
        ]
    }

    static func drawers(_ b: Builder, count: Int) -> [DrawPrimitive] {
        let front = clamp(b.h * 0.08, 2, 5)
        return [
            b.body(radius: 1.5),
            DrawPrimitive(.line(b.p(0, b.h - front), b.p(b.w, b.h - front)), stroke: .ink, weight: .detail),
            DrawPrimitive(.line(b.p(b.w * 0.35, b.h - front / 2), b.p(b.w * 0.65, b.h - front / 2)), stroke: .ink, weight: .detail)
        ]
    }

    // MARK: - Salon

    static func sofa(_ b: Builder, seats: Int) -> [DrawPrimitive] {
        let back = clamp(b.h * 0.22, 8, 24)
        let arm = clamp(b.w * 0.1, 6, 20)
        var out: [DrawPrimitive] = [
            b.body(radius: 6, fill: .shade),
            DrawPrimitive(.rect(b.r(0, 0, b.w, back), cornerRadius: clamp(back / 2, 2, 8)), fill: .deep, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(b.r(0, 0, arm, b.h), cornerRadius: clamp(arm / 2, 2, 8)), fill: .deep, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(b.r(b.w - arm, 0, arm, b.h), cornerRadius: clamp(arm / 2, 2, 8)), fill: .deep, stroke: .ink, weight: .detail)
        ]
        let n = Swift.max(1, seats)
        let inner = b.w - 2 * arm
        let gap = 1.5
        let cw = (inner - gap * Double(n + 1)) / Double(n)
        for i in 0..<n {
            let x = arm + gap + Double(i) * (cw + gap)
            out.append(DrawPrimitive(.rect(b.r(x, back + gap, cw, b.h - back - 2 * gap), cornerRadius: 4), fill: .base, stroke: .ink, weight: .detail))
        }
        return out
    }

    static func cornerSofa(_ b: Builder) -> [DrawPrimitive] {
        let seatW = Swift.min(clamp(Swift.min(b.w, b.h) * 0.5, 60, 100), Swift.min(b.w, b.h) * 0.6) // profondeur d'assise, jamais hors emprise
        let back = clamp(seatW * 0.22, 10, 22)
        let arm = clamp(seatW * 0.18, 8, 18)
        let body: [Vec2] = [b.p(0, 0), b.p(b.w, 0), b.p(b.w, seatW), b.p(seatW, seatW), b.p(seatW, b.h), b.p(0, b.h)]
        var out: [DrawPrimitive] = [
            DrawPrimitive(.polygon(body, closed: true), fill: .shade, stroke: .ink, weight: .outline),
            // Dossiers (haut et gauche)
            DrawPrimitive(.rect(b.r(0, 0, b.w, back), cornerRadius: 4), fill: .deep, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(b.r(0, 0, back, b.h), cornerRadius: 4), fill: .deep, stroke: .ink, weight: .detail),
            // Accoudoirs (extrémités)
            DrawPrimitive(.rect(b.r(b.w - arm, 0, arm, seatW), cornerRadius: 4), fill: .deep, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(b.r(0, b.h - arm, seatW, arm), cornerRadius: 4), fill: .deep, stroke: .ink, weight: .detail)
        ]
        // Coussin d'angle + coussins horizontaux + verticaux.
        let g = 1.5
        let corner = b.r(back + g, back + g, seatW - back - 2 * g, seatW - back - 2 * g)
        out.append(DrawPrimitive(.rect(corner, cornerRadius: 4), fill: .base, stroke: .ink, weight: .detail))
        let hLen = b.w - arm - seatW
        let hCount = Swift.max(1, Int((hLen / 70).rounded()))
        let hw = (hLen - g * Double(hCount + 1)) / Double(hCount)
        for i in 0..<hCount {
            out.append(DrawPrimitive(.rect(b.r(seatW + g + Double(i) * (hw + g), back + g, hw, seatW - back - 2 * g), cornerRadius: 4),
                                     fill: .base, stroke: .ink, weight: .detail))
        }
        let vLen = b.h - arm - seatW
        let vCount = Swift.max(1, Int((vLen / 70).rounded()))
        let vh = (vLen - g * Double(vCount + 1)) / Double(vCount)
        for i in 0..<vCount {
            out.append(DrawPrimitive(.rect(b.r(back + g, seatW + g + Double(i) * (vh + g), seatW - back - 2 * g, vh), cornerRadius: 4),
                                     fill: .base, stroke: .ink, weight: .detail))
        }
        return out
    }

    static func tvUnit(_ b: Builder) -> [DrawPrimitive] {
        let tvW = b.w * 0.72, tvD = clamp(b.h * 0.12, 2, 6)
        return [
            b.body(radius: 1.5),
            DrawPrimitive(.line(b.p(0, b.h - 3), b.p(b.w, b.h - 3)), stroke: .ink, weight: .hairline),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, -b.h * 0.12), size: Size2(width: tvW * 0.28, height: b.h * 0.3))), fill: .shade, stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(Rect2(center: Vec2(0, -b.h * 0.26), size: Size2(width: tvW, height: tvD)), cornerRadius: 1), fill: .ink, stroke: .ink, weight: .detail)
        ]
    }

    static func table(_ b: Builder) -> [DrawPrimitive] {
        let inset = clamp(b.minSide * 0.06, 2, 5)
        return [
            b.body(radius: 3),
            DrawPrimitive(.rect(b.full.insetBy(inset), cornerRadius: 2), stroke: .ink, weight: .hairline)
        ]
    }

    static func shelf(_ b: Builder) -> [DrawPrimitive] {
        var out = [b.body(radius: 1)]
        let n = Swift.max(1, Int((b.w / 40).rounded()))
        for i in 1..<Swift.max(n, 1) where n > 1 {
            let x = b.w * Double(i) / Double(n)
            out.append(DrawPrimitive(.line(b.p(x, 0), b.p(x, b.h)), stroke: .ink, weight: .detail))
        }
        // Livres le long du fond.
        let bookD = b.h * 0.55
        var x = 2.0
        var k = 0
        while x < b.w - 4 {
            let bw = [3.0, 2.5, 4.0, 3.0, 2.0][k % 5]
            if x + bw > b.w - 2 { break }
            out.append(DrawPrimitive(.rect(b.r(x, 2, bw, bookD - Double(k % 3) * 2), cornerRadius: 0.3), fill: k % 2 == 0 ? .shade : .light, stroke: nil, weight: .hairline))
            x += bw + 0.6
            k += 1
        }
        return out
    }

    // MARK: - Bureau

    static func desk(_ b: Builder) -> [DrawPrimitive] {
        let mw = clamp(b.w * 0.4, 20, 62), md = clamp(b.h * 0.05, 2, 4)
        let kw = clamp(b.w * 0.3, 15, 45), kd = clamp(b.h * 0.18, 6, 15)
        let my = b.top + clamp(b.h * 0.14, 5, 12)
        let ky = b.top + b.h * 0.58
        return [
            b.body(radius: 1.5),
            DrawPrimitive(.rect(Rect2(center: Vec2(0, my + md + 3), size: Size2(width: mw * 0.3, height: 5)), cornerRadius: 1), fill: .shade, stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(Rect2(center: Vec2(0, my), size: Size2(width: mw, height: md)), cornerRadius: 0.8), fill: .ink, stroke: .ink, weight: .detail),
            DrawPrimitive(.rect(Rect2(center: Vec2(0, ky), size: Size2(width: kw, height: kd)), cornerRadius: 1), fill: .light, stroke: .ink, weight: .hairline),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(kw / 2 + 8, ky), size: Size2(width: 6, height: 10))), fill: .light, stroke: .ink, weight: .hairline)
        ]
    }

    static func officeChair(_ b: Builder) -> [DrawPrimitive] {
        let seat = b.full.insetBy(b.minSide * 0.16)
        let backH = clamp(b.h * 0.18, 5, 14)
        var out: [DrawPrimitive] = [
            DrawPrimitive(.ellipse(b.full), fill: nil, stroke: .ink, weight: .hairline, dashed: true)
        ]
        // Piètement en étoile (5 branches).
        for i in 0..<5 {
            let a = AngleMath.radians(fromDegrees: -90 + Double(i) * 72)
            let end = Vec2(cos(a) * b.w * 0.46, sin(a) * b.h * 0.46)
            out.append(DrawPrimitive(.line(.zero, end), stroke: .shade, weight: .detail))
        }
        out.append(DrawPrimitive(.rect(seat, cornerRadius: seat.width * 0.25), fill: .base, stroke: .ink, weight: .outline))
        out.append(DrawPrimitive(.rect(Rect2(x: seat.minX, y: b.top + b.h * 0.08, width: seat.width, height: backH), cornerRadius: backH / 2), fill: .deep, stroke: .ink, weight: .detail))
        return out
    }

    static func chair(_ b: Builder) -> [DrawPrimitive] {
        let backH = clamp(b.h * 0.16, 3, 10)
        return [
            DrawPrimitive(.rect(b.r(b.w * 0.04, backH * 0.6, b.w * 0.92, b.h - backH * 0.6), cornerRadius: clamp(b.minSide * 0.12, 1, 6)), fill: .base, stroke: .ink, weight: .outline),
            DrawPrimitive(.rect(b.r(0, 0, b.w, backH), cornerRadius: backH / 2), fill: .deep, stroke: .ink, weight: .outline)
        ]
    }

    static func monitor(_ b: Builder) -> [DrawPrimitive] {
        let screenD = clamp(b.h * 0.2, 1.5, 4)
        return [
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, b.h * 0.1), size: Size2(width: b.w * 0.35, height: b.h * 0.6))), fill: .light, stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(b.r(0, b.h * 0.15, b.w, screenD), cornerRadius: 0.8), fill: .ink, stroke: .ink, weight: .outline)
        ]
    }

    // MARK: - Cuisine

    static func fridge(_ b: Builder) -> [DrawPrimitive] {
        let front = clamp(b.h * 0.07, 2, 5)
        return [
            b.body(radius: 2, fill: .light),
            DrawPrimitive(.rect(b.full.insetBy(3), cornerRadius: 1.5), stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(b.p(0, b.h - front), b.p(b.w, b.h - front)), stroke: .ink, weight: .detail),
            DrawPrimitive(.line(b.p(b.w - 8, b.h - front / 2), b.p(b.w - 4, b.h - front / 2)), stroke: .ink, weight: .detail)
        ]
    }

    static func cooktop(_ b: Builder) -> [DrawPrimitive] {
        var out: [DrawPrimitive] = [b.body(radius: 1.5, fill: .light)]
        let zone = b.full.insetBy(clamp(b.minSide * 0.08, 2, 6))
        out.append(DrawPrimitive(.rect(zone, cornerRadius: 2), fill: .ink, stroke: .ink, weight: .hairline))
        let r1 = Swift.min(zone.width, zone.height) * 0.22
        let centers = [Vec2(zone.minX + zone.width * 0.28, zone.minY + zone.height * 0.28),
                       Vec2(zone.minX + zone.width * 0.72, zone.minY + zone.height * 0.28),
                       Vec2(zone.minX + zone.width * 0.28, zone.minY + zone.height * 0.72),
                       Vec2(zone.minX + zone.width * 0.72, zone.minY + zone.height * 0.72)]
        for (i, c) in centers.enumerated() {
            let r = i % 3 == 0 ? r1 : r1 * 0.78
            out.append(DrawPrimitive(.ellipse(Rect2(center: c, size: Size2(width: 2 * r, height: 2 * r))), stroke: .light, weight: .detail))
            out.append(DrawPrimitive(.ellipse(Rect2(center: c, size: Size2(width: r, height: r))), stroke: .light, weight: .hairline))
        }
        return out
    }

    static func kitchenCabinet(_ b: Builder) -> [DrawPrimitive] {
        let front = clamp(b.h * 0.06, 2, 4)
        var out = [b.body(radius: 1),
                   DrawPrimitive(.rect(b.full.insetBy(2), cornerRadius: 1), stroke: .ink, weight: .hairline),
                   DrawPrimitive(.line(b.p(0, b.h - front), b.p(b.w, b.h - front)), stroke: .ink, weight: .detail)]
        let doors = Swift.max(1, Int((b.w / 50).rounded()))
        if doors > 1 {
            for i in 1..<doors {
                let x = b.w * Double(i) / Double(doors)
                out.append(DrawPrimitive(.line(b.p(x, b.h - front), b.p(x, b.h)), stroke: .ink, weight: .hairline))
            }
        }
        return out
    }

    static func kitchenSink(_ b: Builder) -> [DrawPrimitive] {
        let basinW = clamp(b.w * 0.42, 20, 60), basinH = b.h * 0.62
        let basin = b.r(b.w * 0.08, (b.h - basinH) / 2 + 2, basinW, basinH)
        var out: [DrawPrimitive] = [
            b.body(radius: 1.5, fill: .light),
            DrawPrimitive(.rect(basin, cornerRadius: 5), fill: .white, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: basin.center, size: Size2(width: 4, height: 4))), fill: .shade, stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(Vec2(basin.midX, b.top + 2), Vec2(basin.midX, basin.minY + basinH * 0.2)), stroke: .ink, weight: .detail)
        ]
        // Égouttoir : rainures.
        let dx0 = basin.maxX + 6, dx1 = b.right - 4
        if dx1 - dx0 > 10 {
            var y = basin.minY + 4
            while y < basin.maxY - 2 {
                out.append(DrawPrimitive(.line(Vec2(dx0, y), Vec2(dx1, y)), stroke: .shade, weight: .hairline))
                y += 5
            }
        }
        return out
    }

    static func kitchenIsland(_ b: Builder) -> [DrawPrimitive] {
        let overhang = clamp(b.h * 0.25, 10, 30)
        return [
            b.body(radius: 2),
            DrawPrimitive(.rect(b.full.insetBy(3), cornerRadius: 1.5), stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(b.p(3, b.h - overhang), b.p(b.w - 3, b.h - overhang)), stroke: .ink, weight: .detail, dashed: true)
        ]
    }

    // MARK: - Salle de bain

    static func shower(_ b: Builder) -> [DrawPrimitive] {
        let inner = b.full.insetBy(clamp(b.minSide * 0.05, 2, 5))
        return [
            b.body(radius: 2, fill: .white),
            DrawPrimitive(.rect(inner, cornerRadius: 2), fill: .light, stroke: .ink, weight: .detail),
            DrawPrimitive(.line(Vec2(inner.minX, inner.minY), Vec2(inner.maxX, inner.maxY)), stroke: .shade, weight: .hairline),
            DrawPrimitive(.line(Vec2(inner.maxX, inner.minY), Vec2(inner.minX, inner.maxY)), stroke: .shade, weight: .hairline),
            DrawPrimitive(.ellipse(Rect2(center: .zero, size: Size2(width: 6, height: 6))), fill: .white, stroke: .ink, weight: .detail)
        ]
    }

    static func bathtub(_ b: Builder) -> [DrawPrimitive] {
        let inset = clamp(b.minSide * 0.1, 4, 9)
        let basin = b.full.insetBy(inset)
        return [
            b.body(radius: 5, fill: .white),
            DrawPrimitive(.rect(basin, cornerRadius: Swift.min(basin.width, basin.height) * 0.45), fill: .light, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(basin.minX + basin.height * 0.3, 0), size: Size2(width: 5, height: 5))), fill: .white, stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(Vec2(b.left + inset * 0.3, 0), Vec2(basin.minX + 3, 0)), stroke: .ink, weight: .detail)
        ]
    }

    static func washbasin(_ b: Builder) -> [DrawPrimitive] {
        let basin = Rect2(center: Vec2(0, b.h * 0.08), size: Size2(width: b.w * 0.72, height: b.h * 0.62))
        return [
            b.body(radius: clamp(b.minSide * 0.2, 2, 10), fill: .white),
            DrawPrimitive(.ellipse(basin), fill: .light, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: basin.center, size: Size2(width: 3.5, height: 3.5))), fill: .shade, stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(Vec2(0, b.top + 2), Vec2(0, basin.minY + 3)), stroke: .ink, weight: .detail)
        ]
    }

    static func vanity(_ b: Builder) -> [DrawPrimitive] {
        let bw = clamp(b.w * 0.55, 30, 60)
        let basin = Rect2(center: Vec2(0, b.h * 0.06), size: Size2(width: bw, height: b.h * 0.6))
        return [
            b.body(radius: 1.5),
            DrawPrimitive(.line(b.p(0, b.h - 3), b.p(b.w, b.h - 3)), stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(basin, cornerRadius: Swift.min(basin.height, basin.width) * 0.4), fill: .white, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: basin.center, size: Size2(width: 3.5, height: 3.5))), fill: .shade, stroke: .ink, weight: .hairline),
            DrawPrimitive(.line(Vec2(0, b.top + 2), Vec2(0, basin.minY + 2)), stroke: .ink, weight: .detail)
        ]
    }

    static func toilet(_ b: Builder) -> [DrawPrimitive] {
        let tankH = b.h * 0.28
        let bowl = b.r(b.w * 0.08, tankH - 2, b.w * 0.84, b.h - tankH + 2)
        return [
            DrawPrimitive(.ellipse(bowl), fill: .white, stroke: .ink, weight: .outline),
            DrawPrimitive(.ellipse(bowl.insetBy(Swift.min(bowl.width, bowl.height) * 0.16)), fill: .light, stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(b.r(0, 0, b.w, tankH), cornerRadius: 2.5), fill: .white, stroke: .ink, weight: .outline)
        ]
    }

    static func washingMachine(_ b: Builder) -> [DrawPrimitive] {
        let d = b.minSide * 0.62
        return [
            b.body(radius: 2, fill: .white),
            DrawPrimitive(.line(b.p(2, b.h * 0.16), b.p(b.w - 2, b.h * 0.16)), stroke: .ink, weight: .hairline),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, b.h * 0.08), size: Size2(width: d, height: d))), fill: .light, stroke: .ink, weight: .detail),
            DrawPrimitive(.ellipse(Rect2(center: Vec2(0, b.h * 0.08), size: Size2(width: d * 0.65, height: d * 0.65))), fill: .glass, stroke: .ink, weight: .hairline)
        ]
    }

    // MARK: - Rangement / divers

    static func clothesRail(_ b: Builder) -> [DrawPrimitive] {
        var out: [DrawPrimitive] = [
            DrawPrimitive(.rect(b.full, cornerRadius: 1), fill: nil, stroke: .ink, weight: .detail, dashed: true),
            DrawPrimitive(.line(b.p(0, b.h / 2), b.p(b.w, b.h / 2)), stroke: .ink, weight: .outline)
        ]
        let count = Swift.max(2, Int((b.w - 8) / 5))
        let span = b.h * 0.8
        for i in 0..<count {
            let x = 4 + (b.w - 8) * Double(i) / Double(count - 1)
            out.append(DrawPrimitive(.line(b.p(x, (b.h - span) / 2), b.p(x, (b.h + span) / 2)), stroke: .shade, weight: .hairline))
        }
        return out
    }

    static func rug(_ b: Builder) -> [DrawPrimitive] {
        var out: [DrawPrimitive] = [
            DrawPrimitive(.rect(b.full, cornerRadius: 1), fill: .light, stroke: .shade, weight: .detail),
            DrawPrimitive(.rect(b.full.insetBy(clamp(b.minSide * 0.07, 3, 12)), cornerRadius: 1), stroke: .shade, weight: .hairline, dashed: true)
        ]
        // Franges sur les petits côtés.
        let fringe = 3.0
        let shortIsHorizontal = b.w <= b.h
        if shortIsHorizontal {
            var x = 2.0
            while x <= b.w - 2 {
                out.append(DrawPrimitive(.line(b.p(x, 0), b.p(x, fringe)), stroke: .shade, weight: .hairline))
                out.append(DrawPrimitive(.line(b.p(x, b.h), b.p(x, b.h - fringe)), stroke: .shade, weight: .hairline))
                x += 4
            }
        } else {
            var y = 2.0
            while y <= b.h - 2 {
                out.append(DrawPrimitive(.line(b.p(0, y), b.p(fringe, y)), stroke: .shade, weight: .hairline))
                out.append(DrawPrimitive(.line(b.p(b.w, y), b.p(b.w - fringe, y)), stroke: .shade, weight: .hairline))
                y += 4
            }
        }
        return out
    }

    static func mirror(_ b: Builder) -> [DrawPrimitive] {
        let glass = b.r(1.5, b.h * 0.15, b.w - 3, clamp(b.h * 0.2, 1.5, 4))
        return [
            DrawPrimitive(.polygon([b.p(b.w * 0.2, b.h * 0.3), b.p(b.w * 0.8, b.h * 0.3), b.p(b.w * 0.5, b.h)], closed: true), fill: .light, stroke: .ink, weight: .hairline),
            DrawPrimitive(.rect(glass, cornerRadius: 0.8), fill: .glass, stroke: .ink, weight: .outline)
        ]
    }

    static func decor(_ b: Builder) -> [DrawPrimitive] {
        let c = b.minSide * 0.32
        return [
            b.body(radius: 2),
            DrawPrimitive(.polygon([Vec2(0, -c), Vec2(c, 0), Vec2(0, c), Vec2(-c, 0)], closed: true), fill: .light, stroke: .ink, weight: .hairline)
        ]
    }

    static func genericBox(_ b: Builder) -> [DrawPrimitive] {
        [
            b.body(radius: 1.5),
            DrawPrimitive(.rect(b.full.insetBy(clamp(b.minSide * 0.08, 2, 6)), cornerRadius: 1), stroke: .ink, weight: .hairline)
        ]
    }

    // MARK: - Formes rondes

    static func roundSymbol(_ symbol: FurnitureSymbol, _ b: Builder) -> [DrawPrimitive] {
        let full = b.full
        switch symbol {
        case .plant:
            var out: [DrawPrimitive] = []
            let leaves = 9
            for i in 0..<leaves {
                let angle = Double(i) * 360 / Double(leaves) + (i % 2 == 0 ? 0 : 12)
                let len = (i % 2 == 0 ? 0.5 : 0.42)
                out.append(DrawPrimitive(.polygon(leaf(length: b.w * len, width: b.w * 0.16, angle: angle, scaleY: b.h / b.w), closed: true),
                                         fill: i % 2 == 0 ? .base : .shade, stroke: .ink, weight: .hairline))
            }
            out.append(DrawPrimitive(.ellipse(Rect2(center: .zero, size: Size2(width: b.w * 0.3, height: b.h * 0.3))), fill: .deep, stroke: .ink, weight: .hairline))
            return out
        case .roundRug:
            return [
                DrawPrimitive(.ellipse(full), fill: .light, stroke: .shade, weight: .detail),
                DrawPrimitive(.ellipse(full.insetBy(clamp(b.minSide * 0.08, 3, 12))), stroke: .shade, weight: .hairline, dashed: true)
            ]
        case .officeChair:
            return officeChair(b)
        default:
            return [
                DrawPrimitive(.ellipse(full), fill: .base, stroke: .ink, weight: .outline),
                DrawPrimitive(.ellipse(full.insetBy(clamp(b.minSide * 0.06, 2, 6))), stroke: .ink, weight: .hairline)
            ]
        }
    }

    /// Feuille : polygone en amande partant du centre, orientée selon `angle`.
    static func leaf(length: Double, width: Double, angle: Double, scaleY: Double) -> [Vec2] {
        let steps = 8
        var pts: [Vec2] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            pts.append(Vec2(t * length, sin(t * .pi) * width / 2))
        }
        for i in stride(from: steps - 1, through: 1, by: -1) {
            let t = Double(i) / Double(steps)
            pts.append(Vec2(t * length, -sin(t * .pi) * width / 2))
        }
        return pts.map { p in
            let r = p.rotated(degrees: angle)
            return Vec2(r.x, r.y * scaleY)
        }
    }
}
