import SwiftUI
import PlanCore

/// Couleurs du plan. Le plan reste un « dessin d'architecte » : palette sobre, contrastes nets.
struct PlanTheme {
    var background: Color
    var exterior: Color
    var wall: Color
    var wallEdge: Color
    var gridMinor: Color
    var gridMajor: Color
    var ink: Color
    var dimension: Color
    var accent: Color
    var guide: Color
    var error: Color
    var warning: Color
    var info: Color
    var labelText: Color
    var labelBackground: Color
    var glass: Color
    var floorDarkening: Double

    static func make(for scheme: ColorScheme) -> PlanTheme {
        scheme == .dark ? .dark : .light
    }

    static let light = PlanTheme(
        background: Color(red: 0.955, green: 0.955, blue: 0.96),
        exterior: Color(red: 0.955, green: 0.955, blue: 0.96),
        wall: Color(red: 0.20, green: 0.21, blue: 0.23),
        wallEdge: Color(red: 0.10, green: 0.10, blue: 0.12),
        gridMinor: Color.black.opacity(0.06),
        gridMajor: Color.black.opacity(0.14),
        ink: Color(red: 0.16, green: 0.17, blue: 0.19),
        dimension: Color(red: 0.25, green: 0.33, blue: 0.45),
        accent: Color(red: 0.0, green: 0.48, blue: 1.0),
        guide: Color(red: 0.93, green: 0.22, blue: 0.55),
        error: Color(red: 0.90, green: 0.20, blue: 0.20),
        warning: Color(red: 0.95, green: 0.58, blue: 0.05),
        info: Color(red: 0.35, green: 0.55, blue: 0.85),
        labelText: Color(red: 0.12, green: 0.13, blue: 0.15),
        labelBackground: Color.white.opacity(0.92),
        glass: Color(red: 0.75, green: 0.87, blue: 0.95),
        floorDarkening: 0
    )

    static let dark = PlanTheme(
        background: Color(red: 0.07, green: 0.075, blue: 0.085),
        exterior: Color(red: 0.07, green: 0.075, blue: 0.085),
        wall: Color(red: 0.80, green: 0.81, blue: 0.83),
        wallEdge: Color(red: 0.92, green: 0.92, blue: 0.94),
        gridMinor: Color.white.opacity(0.06),
        gridMajor: Color.white.opacity(0.13),
        ink: Color(red: 0.88, green: 0.89, blue: 0.91),
        dimension: Color(red: 0.62, green: 0.72, blue: 0.86),
        accent: Color(red: 0.04, green: 0.52, blue: 1.0),
        guide: Color(red: 1.0, green: 0.35, blue: 0.65),
        error: Color(red: 1.0, green: 0.35, blue: 0.33),
        warning: Color(red: 1.0, green: 0.68, blue: 0.15),
        info: Color(red: 0.45, green: 0.65, blue: 0.95),
        labelText: Color(red: 0.94, green: 0.94, blue: 0.96),
        labelBackground: Color(red: 0.16, green: 0.17, blue: 0.19).opacity(0.94),
        glass: Color(red: 0.30, green: 0.45, blue: 0.58),
        floorDarkening: 0.62
    )

    func floorColor(for room: Room) -> RGBAColor {
        let base = room.floorColor ?? room.floorStyle.defaultColor
        return floorDarkening > 0 ? base.mixed(with: RGBAColor(red: 0.08, green: 0.085, blue: 0.095), floorDarkening) : base
    }

    func color(for severity: IssueSeverity) -> Color {
        switch severity {
        case .error: return error
        case .warning: return warning
        case .info: return info
        }
    }
}
