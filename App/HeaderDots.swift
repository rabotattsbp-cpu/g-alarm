import SwiftUI

/// Static, original dot pattern. No continuous animation or GPU timer at night.
struct HeaderDots: View {
    var body: some View {
        Canvas { context, size in
            for row in 0..<7 {
                for col in 0..<18 {
                    let x = size.width * (0.50 + Double(col) * 0.031)
                    let y = size.height * (0.60 + Double(row) * 0.07 + 0.07 * sin(Double(col) * 0.35))
                    let tint = col % 7 == 0 ? Color(red: 0.25, green: 0.70, blue: 0.69) : Color(red: 0.35, green: 0.68, blue: 0.97)
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(tint.opacity(0.08 + Double(col) * 0.012)))
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
