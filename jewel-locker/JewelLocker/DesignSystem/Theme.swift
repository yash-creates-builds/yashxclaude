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
    /// Hairline dividers and borders (decoration only).
    static var goldHairline: Color { Color("GoldHairline") }
    /// Edges of text fields and unselected chips — darker than the hairline so controls are visible (≥ 3:1).
    static var fieldBorder: Color { Color("FieldBorder") }
    /// Text and icons on a solid Sindoor background (white in light mode, near-black in dark mode).
    static var onSindoor: Color { Color("OnSindoor") }
}

extension Color {
    /// Very light blue studio backdrop — the same for every jewellery tile.
    static let tileSky = Color("TileSky")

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

/// Price-change colours, based on the brand's chart reference but darkened (light mode) and
/// brightened (dark mode) so they pass 4.5:1 contrast on the page and the tiles.
extension Color {
    static let rateUp = Color("RateUp")
    static let rateDown = Color("RateDown")
}
