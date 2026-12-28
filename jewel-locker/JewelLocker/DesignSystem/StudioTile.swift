import SwiftUI
import UIKit

/// Square light-blue "studio" tile. Shows the cut-out jewellery centred with a soft drop shadow,
/// the original photo if no cut-out exists, or a line illustration when there is no photo.
struct StudioTile: View {
    var cutout: UIImage?
    var photo: UIImage?
    var tileIndex: Int
    var placeholder: Illustration
    var shimmer = false

    var body: some View {
        ZStack {
            Color.tile(tileIndex)
            if let cutout {
                Image(uiImage: cutout)
                    .resizable()
                    .scaledToFit()
                    .padding(22)
                    .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 8)
                    .shimmer(active: shimmer)
            } else if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .shimmer(active: shimmer)
            } else {
                // Margin scales with the tile, so small thumbnails (Sell list) still show the drawing.
                GeometryReader { geo in
                    IllustrationView(illustration: placeholder, color: Color.sindoor.opacity(0.55))
                        .padding(min(geo.size.width, geo.size.height) * 0.16)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .accessibilityHidden(true)
    }
}

/// A bill photo shown as a slightly rotated paper card with a hairline gold border.
struct BillPaperCard: View {
    let image: UIImage
    var rotation: Double = -2.2
    var label: Text = Text("Bill photo")

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .padding(8)
            .background(Color.white)
            .overlay(Rectangle().stroke(Color.goldHairline, lineWidth: 0.75))
            .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 4)
            .rotationEffect(.degrees(rotation))
            .padding(10)
            .accessibilityLabel(label)
    }
}
