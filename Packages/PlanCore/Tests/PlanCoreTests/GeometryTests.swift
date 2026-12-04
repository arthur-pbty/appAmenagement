import XCTest
@testable import PlanCore

final class GeometryTests: XCTestCase {

    // MARK: Conversion cm ⇄ points

    func testCentimetersToPointsConversion() {
        let vp = Viewport(scale: 2.5, offset: .zero)
        XCTAssertEqual(vp.toScreen(length: 400), 1000, accuracy: 1e-9)
        XCTAssertEqual(vp.toWorld(length: 1000), 400, accuracy: 1e-9)
    }

    func testWorldScreenRoundTrip() {
        let vp = Viewport(scale: 1.7, offset: Vec2(33, -12))
        for p in [Vec2(0, 0), Vec2(400, 350), Vec2(-20.5, 123.25)] {
            let back = vp.toWorld(vp.toScreen(p))
            XCTAssertTrue(back.isApproximatelyEqual(to: p, tolerance: 1e-9), "\(p) -> \(back)")
        }
    }

    func testRoomKeepsPhysicalSizeAtAnyZoom() {
        // Une pièce de 400 × 350 cm garde exactement ses proportions à l'écran.
        let room = Rect2(x: 0, y: 0, width: 400, height: 350)
        for scale in [0.1, 0.73, 1, 2.2, 15] {
            let vp = Viewport(scale: scale, offset: Vec2(10, 20))
            let s = vp.toScreen(room)
            XCTAssertEqual(s.width / scale, 400, accuracy: 1e-9)
            XCTAssertEqual(s.height / scale, 350, accuracy: 1e-9)
            XCTAssertEqual(s.width / s.height, 400.0 / 350.0, accuracy: 1e-12)
        }
    }

    func testZoomKeepsAnchorFixed() {
        var vp = Viewport(scale: 1, offset: Vec2(50, 80))
        let anchor = Vec2(200, 300)
        let worldUnderFinger = vp.toWorld(anchor)
        for factor in [1.3, 0.5, 2.0, 0.77, 1.01] {
            vp = vp.zoomed(by: factor, anchor: anchor)
            XCTAssertTrue(vp.toWorld(anchor).isApproximatelyEqual(to: worldUnderFinger, tolerance: 1e-9))
        }
    }

    func testZoomIsClamped() {
        let vp = Viewport(scale: 1).zoomed(by: 10_000, anchor: .zero)
        XCTAssertEqual(vp.scale, Viewport.maxScale)
        let vp2 = Viewport(scale: 1).zoomed(by: 0.000_01, anchor: .zero)
        XCTAssertEqual(vp2.scale, Viewport.minScale)
    }

    func testPanTranslatesScreenOnly() {
        let vp = Viewport(scale: 2, offset: .zero).panned(by: Vec2(10, -5))
        XCTAssertTrue(vp.toScreen(Vec2(0, 0)).isApproximatelyEqual(to: Vec2(10, -5)))
        XCTAssertEqual(vp.scale, 2)
    }

    func testFittingCentersRoom() {
        let world = Rect2(x: 0, y: 0, width: 400, height: 350)
        let vp = Viewport.fitting(world, in: Size2(width: 390, height: 700), padding: 20)
        let s = vp.toScreen(world)
        XCTAssertEqual(s.midX, 195, accuracy: 1e-9)
        XCTAssertEqual(s.midY, 350, accuracy: 1e-9)
        XCTAssertEqual(s.width, 350, accuracy: 1e-9) // limitée par la largeur
        XCTAssertLessThanOrEqual(s.height, 660)
    }

    // MARK: Rotation

    func testRotatedBoundingSize() {
        let size = Size2(width: 140, height: 70)
        let r0 = OrientedBox.rotatedBoundingSize(size, rotation: 0)
        XCTAssertEqual(r0.width, 140, accuracy: 1e-9); XCTAssertEqual(r0.height, 70, accuracy: 1e-9)
        let r90 = OrientedBox.rotatedBoundingSize(size, rotation: 90)
        XCTAssertEqual(r90.width, 70, accuracy: 1e-9); XCTAssertEqual(r90.height, 140, accuracy: 1e-9)
        let r45 = OrientedBox.rotatedBoundingSize(size, rotation: 45)
        let expected = (140 + 70) * sqrt(0.5)
        XCTAssertEqual(r45.width, expected, accuracy: 1e-9); XCTAssertEqual(r45.height, expected, accuracy: 1e-9)
        let r30 = OrientedBox.rotatedBoundingSize(size, rotation: 30)
        XCTAssertEqual(r30.width, 140 * cos(.pi / 6) + 70 * 0.5, accuracy: 1e-9)
        XCTAssertEqual(r30.height, 140 * 0.5 + 70 * cos(.pi / 6), accuracy: 1e-9)
    }

    func testRotatedCornersPreserveDimensions() {
        let box = OrientedBox(center: Vec2(100, 100), size: Size2(width: 140, height: 70), rotation: 33)
        let c = box.corners
        XCTAssertEqual(c[0].distance(to: c[1]), 140, accuracy: 1e-9)
        XCTAssertEqual(c[1].distance(to: c[2]), 70, accuracy: 1e-9)
        XCTAssertEqual(PolygonGeometry.area(c), 140 * 70, accuracy: 1e-6)
    }

    func testAngleNormalizationAndSnap() {
        XCTAssertEqual(AngleMath.normalize(370), 10, accuracy: 1e-9)
        XCTAssertEqual(AngleMath.normalize(-90), 270, accuracy: 1e-9)
        XCTAssertEqual(AngleMath.normalize(360), 0)
        XCTAssertEqual(AngleMath.snap(44, step: 15), 45)
        XCTAssertEqual(AngleMath.snap(359, step: 90), 0)
        XCTAssertEqual(AngleMath.difference(10, 350), 20, accuracy: 1e-9)
        XCTAssertEqual(AngleMath.difference(350, 10), -20, accuracy: 1e-9)
    }

    func testRepeatedRotationsReturnToOrigin() {
        var angle = 0.0
        for _ in 0..<360 { angle = AngleMath.normalize(angle + 1) }
        XCTAssertEqual(angle, 0, accuracy: 1e-6)
        var quarter = 0.0
        for _ in 0..<1000 { quarter = AngleMath.normalize(quarter + 90) }
        XCTAssertEqual(quarter, 0)
    }

    func testPointRotationAroundPivot() {
        let p = Vec2(10, 0).rotated(degrees: 90, around: .zero)
        XCTAssertTrue(p.isApproximatelyEqual(to: Vec2(0, 10), tolerance: 1e-9)) // Y vers le bas : sens horaire
    }

    // MARK: Polygones

    func testOverlapDetection() {
        let a = OrientedBox(center: Vec2(50, 50), size: Size2(width: 100, height: 100)).corners
        let b = OrientedBox(center: Vec2(140, 50), size: Size2(width: 100, height: 100)).corners
        let c = OrientedBox(center: Vec2(150, 50), size: Size2(width: 100, height: 100)).corners // contact bord à bord
        let d = OrientedBox(center: Vec2(200, 50), size: Size2(width: 50, height: 50)).corners
        XCTAssertTrue(PolygonGeometry.convexOverlap(a, b))
        XCTAssertFalse(PolygonGeometry.convexOverlap(a, c), "Un simple contact n'est pas un chevauchement")
        XCTAssertFalse(PolygonGeometry.convexOverlap(a, d))
    }

    func testRotatedOverlapDetection() {
        // Deux carrés dont les AABB se recouvrent mais pas les formes réelles (cas piège).
        let a = OrientedBox(center: Vec2(0, 0), size: Size2(width: 100, height: 100), rotation: 45).corners
        let b = OrientedBox(center: Vec2(75, 75), size: Size2(width: 40, height: 40), rotation: 45).corners
        XCTAssertTrue(Rect2(enclosing: a)!.intersects(Rect2(enclosing: b)!))
        XCTAssertFalse(PolygonGeometry.convexOverlap(a, b))
        let c = OrientedBox(center: Vec2(40, 40), size: Size2(width: 40, height: 40), rotation: 45).corners
        XCTAssertTrue(PolygonGeometry.convexOverlap(a, c))
    }

    func testPointInPolygonAndLShape() {
        let l: [Vec2] = [Vec2(0, 0), Vec2(300, 0), Vec2(300, 100), Vec2(100, 100), Vec2(100, 300), Vec2(0, 300)]
        XCTAssertTrue(PolygonGeometry.contains(l, point: Vec2(50, 250)))
        XCTAssertFalse(PolygonGeometry.contains(l, point: Vec2(200, 200)))
        XCTAssertTrue(PolygonGeometry.contains(l, point: Vec2(300, 50)), "Bord inclus")
        // Un rectangle à cheval sur l'angle rentrant n'est pas contenu.
        let r = Rect2(x: 80, y: 80, width: 50, height: 50).corners
        XCTAssertFalse(PolygonGeometry.polygon(r, isInside: l))
        XCTAssertTrue(PolygonGeometry.polygon(Rect2(x: 10, y: 10, width: 50, height: 250).corners, isInside: l))
        XCTAssertEqual(PolygonGeometry.area(l), 300 * 100 + 100 * 200, accuracy: 1e-9)
    }

    func testPolygonDistance() {
        let a = Rect2(x: 0, y: 0, width: 100, height: 50).corners
        let b = Rect2(x: 130, y: 10, width: 20, height: 20).corners
        XCTAssertEqual(PolygonGeometry.distance(a, b), 30, accuracy: 1e-9)
        let c = Rect2(x: 50, y: 10, width: 20, height: 20).corners
        XCTAssertEqual(PolygonGeometry.distance(a, c), 0)
    }

    func testCircleApproximationNeverUnderestimates() {
        let poly = PolygonGeometry.circle(center: .zero, radius: 50)
        for p in poly { XCTAssertGreaterThanOrEqual(p.length, 50 - 1e-9) }
        // Le milieu de chaque côté est exactement sur le cercle (polygone circonscrit).
        let mid = (poly[0] + poly[1]) / 2
        XCTAssertEqual(mid.length, 50, accuracy: 1e-9)
    }

    // MARK: Unités

    func testLengthFormatting() {
        XCTAssertEqual(LengthFormat.string(140, unit: .centimeters), "140 cm")
        XCTAssertEqual(LengthFormat.string(72.5, unit: .centimeters), "72,5 cm")
        XCTAssertEqual(LengthFormat.string(140, unit: .meters), "1,40 m")
        XCTAssertEqual(LengthFormat.dimensions(140, 70, unit: .centimeters), "140 × 70 cm")
        XCTAssertEqual(LengthFormat.angle(90), "90°")
        XCTAssertEqual(LengthFormat.angle(12.5), "12,5°")
    }

    func testLengthParsing() {
        XCTAssertEqual(LengthFormat.parse("1,4", unit: .meters)!, 140, accuracy: 1e-9)
        XCTAssertEqual(LengthFormat.parse("140", unit: .centimeters), 140)
        XCTAssertEqual(LengthFormat.parse(" 2.35 m", unit: .centimeters)!, 235, accuracy: 1e-9)
        XCTAssertEqual(LengthFormat.parse("85cm", unit: .meters), 85)
        XCTAssertNil(LengthFormat.parse("abc", unit: .centimeters))
    }
}
