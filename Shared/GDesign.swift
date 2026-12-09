import SwiftUI

/// Shared G Design primitives. Retain the approved blue palette and invariant danger red.
enum GDesign {
    static let accent = Color(red: 0.34, green: 0.68, blue: 0.96)
    static let danger = Color(red: 229.0 / 255, green: 45.0 / 255, blue: 80.0 / 255)
    static let background = Color(red: 0.035, green: 0.055, blue: 0.085)
    static let card = Color(red: 0.075, green: 0.115, blue: 0.17)
    static let widgetBackground = Color(red: 0.06, green: 0.11, blue: 0.18)
    static let ringingAccent = Color(red: 0.47, green: 0.74, blue: 0.94)
    static let cardRadius: CGFloat = 22
    static let headerRadius: CGFloat = 24
    static let controlSize: CGFloat = 44
    static let editorSurface = LinearGradient(
        colors: [Color(red: 0.13, green: 0.21, blue: 0.29), Color(red: 0.055, green: 0.095, blue: 0.15)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let ringingSurface = RadialGradient(
        colors: [Color(red: 0.16, green: 0.28, blue: 0.38), Color(red: 0.03, green: 0.05, blue: 0.08)],
        center: .top, startRadius: 0, endRadius: 600
    )
}
struct GStableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
