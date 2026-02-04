import SwiftUI

struct MatrixTheme {
    var background: Color = Color.black
    var glow: Color = Color(red: 0.2, green: 1.0, blue: 0.3)
    var dim: Color = Color(red: 0.05, green: 0.25, blue: 0.08)
    var fontName: String = "Menlo"

    static let `default` = MatrixTheme()
}
