import SwiftUI

// MARK: - Colours (Color assets with dark-mode variants, see Assets.xcassets)

/// Defined on ShapeStyle (Self == Color) so both `Color.sindoor` and `.foregroundStyle(.sindoor)` work.
extension ShapeStyle where Self == Color {
    /// Warm off-white page.
    static var paper: Color { Color("Paper") }
    /// Deep warm brown-black text.
    static var ink: Color { Color("Ink") }
    /// Secondary "grey note" text.
    static var inkSoft: Color { Color("InkSoft") }
    /// The single bold accent: buttons, headings, icons.
    static var sindoor: Color { Color("Sindoor") }
    /// Hairline dividers and borders.
    static var goldHairline: Color { Color("GoldHairline") }
}

extension Color {
    /// Pale sky-blue studio backdrop for every jewellery tile (from the brand inspiration).
    static let tileSky = Color("TileSky")

    /// Kept as a function so tiles can get variants later; today every tile uses the same sky blue.
    static func tile(_ index: Int) -> Color { tileSky }
}

enum Metrics {
    static let gutter: CGFloat = 20
    static let corner: CGFloat = 4
    static let hairline: CGFloat = 0.5
    static let gridSpacing: CGFloat = 16
}

enum Motion {
    /// Gentle 0.3s ease-out used for slides and fades.
    static let standard = Animation.easeOut(duration: 0.3)
}
