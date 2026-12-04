import Foundation

/// Rectangle aligné sur les axes (AABB), en centimètres.
public struct Rect2: Hashable, Codable, Sendable {
    public var minX: Double
    public var minY: Double
    public var maxX: Double
    public var maxY: Double

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = Swift.min(minX, maxX)
        self.minY = Swift.min(minY, maxY)
        self.maxX = Swift.max(minX, maxX)
        self.maxY = Swift.max(minY, maxY)
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.init(minX: x, minY: y, maxX: x + width, maxY: y + height)
    }

    public init(center: Vec2, size: Size2) {
        self.init(minX: center.x - size.width / 2, minY: center.y - size.height / 2,
                  maxX: center.x + size.width / 2, maxY: center.y + size.height / 2)
    }

    /// Plus petit rectangle englobant une liste de points.
    public init?(enclosing points: [Vec2]) {
        guard let first = points.first else { return nil }
        var r = Rect2(minX: first.x, minY: first.y, maxX: first.x, maxY: first.y)
        for p in points.dropFirst() {
            r.minX = Swift.min(r.minX, p.x); r.maxX = Swift.max(r.maxX, p.x)
            r.minY = Swift.min(r.minY, p.y); r.maxY = Swift.max(r.maxY, p.y)
        }
        self = r
    }

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }
    public var size: Size2 { Size2(width: width, height: height) }
    public var center: Vec2 { Vec2((minX + maxX) / 2, (minY + maxY) / 2) }
    public var midX: Double { (minX + maxX) / 2 }
    public var midY: Double { (minY + maxY) / 2 }

    public var corners: [Vec2] {
        [Vec2(minX, minY), Vec2(maxX, minY), Vec2(maxX, maxY), Vec2(minX, maxY)]
    }

    public func contains(_ p: Vec2, tolerance: Double = 0) -> Bool {
        p.x >= minX - tolerance && p.x <= maxX + tolerance &&
        p.y >= minY - tolerance && p.y <= maxY + tolerance
    }

    public func intersects(_ o: Rect2) -> Bool {
        minX < o.maxX && o.minX < maxX && minY < o.maxY && o.minY < maxY
    }

    public func union(_ o: Rect2) -> Rect2 {
        Rect2(minX: Swift.min(minX, o.minX), minY: Swift.min(minY, o.minY),
              maxX: Swift.max(maxX, o.maxX), maxY: Swift.max(maxY, o.maxY))
    }

    public func insetBy(_ d: Double) -> Rect2 {
        Rect2(minX: minX + d, minY: minY + d, maxX: maxX - d, maxY: maxY - d)
    }

    public func offsetBy(_ v: Vec2) -> Rect2 {
        Rect2(minX: minX + v.x, minY: minY + v.y, maxX: maxX + v.x, maxY: maxY + v.y)
    }
}
