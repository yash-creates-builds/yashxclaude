import SwiftUI

/// Hand-drawn single-colour line art (template SVG assets, tinted Sindoor).
enum Illustration: String, CaseIterable {
    case necklace = "IllusNecklace"
    case bangles = "IllusBangles"
    case ringBox = "IllusRingBox"
    case bill = "IllusBill"
    case magnifier = "IllusMagnifier"
    case lock = "IllusLock"
}

struct IllustrationView: View {
    let illustration: Illustration
    var color: Color = .sindoor

    var body: some View {
        Image(illustration.rawValue)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}
