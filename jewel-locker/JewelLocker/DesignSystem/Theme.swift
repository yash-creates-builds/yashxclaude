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
    /// Pale sky blue (from the brand inspiration): calm, "all good" surfaces.
    static var sky: Color { Color("Sky") }
    /// Deeper blue for "all good" icons and text on paper (readable contrast).
    static var skyInk: Color { Color("SkyInk") }
}

extension Color {
    static let tiles: [Color] = [Color("TileBlush"), Color("TileSand"), Color("TileMist"), Color("TileRose")]

    /// Blush studio tile colour, rotating through the four tints.
    static func tile(_ index: Int) -> Color { tiles[((index % tiles.count) + tiles.count) % tiles.count] }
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
