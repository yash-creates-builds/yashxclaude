import SwiftUI
import UIKit

/// Lora for headings & names (fallback: New York), SF Pro for body & numbers.
/// In Hindi / Gujarati the serif switches to Noto Serif Devanagari / Gujarati.
enum JLFont {
    enum Weight { case light, regular, medium, semibold }

    enum Script { case latin, devanagari, gujarati }

    static var script: Script {
        switch Bundle.main.preferredLocalizations.first ?? "en" {
        case "hi": .devanagari
        case "gu": .gujarati
        default: .latin
        }
    }

    static func serif(_ size: CGFloat, _ weight: Weight = .regular, italic: Bool = false,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        let name = postScriptName(weight: weight, italic: italic)
        // Sizes in the app were tuned for a narrow display face; Lora is wider, so scale it a touch.
        let scaled = script == .latin ? (size * 0.86).rounded() : size
        if UIFont(name: name, size: scaled) != nil {
            // All bundled serif files are variable fonts with one PostScript name — ask for the weight.
            return Font.custom(name, size: scaled, relativeTo: style).weight(swiftUIWeight(weight))
        }
        var fallback = Font.system(style, design: .serif).weight(swiftUIWeight(weight))
        if italic { fallback = fallback.italic() }
        return fallback
    }

    /// Small italic catalogue label ("MY LOCKER").
    static var label: Font { serif(14, .medium, italic: true, relativeTo: .caption) }

    /// Big statement numbers — light serif.
    static func value(_ size: CGFloat) -> Font { serif(size, .light, relativeTo: .largeTitle) }

    static func body(_ style: Font.TextStyle = .body) -> Font { .system(style) }

    static func postScriptName(weight: Weight, italic: Bool) -> String {
        switch script {
        case .devanagari: return "NotoSerifDevanagari-Regular"
        case .gujarati: return "NotoSerifGujarati-Regular"
        case .latin: return italic ? "Lora-Italic" : "Lora-Regular"
        }
    }

    static func swiftUIWeight(_ weight: Weight) -> Font.Weight {
        switch weight {
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        }
    }

    /// UIKit font for the PDF (same family choice as the app).
    static func pdfSerifName(italic: Bool) -> String {
        postScriptName(weight: .medium, italic: italic)
    }
}
