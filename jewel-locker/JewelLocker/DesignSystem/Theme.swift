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

/// Price-change colours (from the brand's chart reference). Same in light and dark mode.
extension Color {
    static let rateUp = Color(red: 0x40 / 255, green: 0x90 / 255, blue: 0x4F / 255)    // #40904F
    static let rateDown = Color(red: 0xD9 / 255, green: 0x38 / 255, blue: 0x32 / 255)  // #D93832
}
