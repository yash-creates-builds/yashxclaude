import SwiftUI
import UIKit

/// Cormorant Garamond for headings & names (fallback: New York), SF Pro for body & numbers.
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
        if UIFont(name: name, size: size) != nil {
            let font = Font.custom(name, size: size, relativeTo: style)
            // Noto files are variable fonts with a single PostScript name — ask for the weight.
            return script == .latin ? font : font.weight(swiftUIWeight(weight))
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
        case .latin:
            switch (weight, italic) {
            case (.light, false): return "CormorantGaramond-Light"
            case (.light, true): return "CormorantGaramond-LightItalic"
            case (.regular, false): return "CormorantGaramond-Regular"
            case (.regular, true): return "CormorantGaramond-Italic"
            case (.medium, false): return "CormorantGaramond-Medium"
            case (.medium, true): return "CormorantGaramond-MediumItalic"
            case (.semibold, false): return "CormorantGaramond-SemiBold"
            case (.semibold, true): return "CormorantGaramond-MediumItalic"
            }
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
