import SwiftUI
import JewelCore

// MARK: - Section header (catalogue heading)

/// Small italic Sindoor label + full-width 0.5pt Sindoor rule, then a large serif title.
struct SectionHeader: View {
    let label: LocalizedStringKey
    var title: LocalizedStringKey?
    var subtitle: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label)
                    .font(JLFont.label)
                    .catalogueCase(tracking: 2.2)
                    .foregroundStyle(.sindoor)
                Rectangle()
                    .fill(Color.sindoor)
                    .frame(height: Metrics.hairline)
            }
            if let title {
                Text(title)
                    .font(JLFont.serif(38, .regular, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Smaller in-page label with a hairline, used between blocks.
struct MiniLabel: View {
    private let text: Text

    init(text: LocalizedStringKey) { self.text = Text(text) }
    /// For user data such as a family member's name (never looked up as a translation key).
    init(verbatim: String) { self.text = Text(verbatim: verbatim) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            text
                .font(JLFont.serif(14, .medium, italic: true, relativeTo: .footnote))
                .textCase(JLFont.script == .latin ? .uppercase : nil)
                .tracking(JLFont.script == .latin ? 1.8 : 0)
                .foregroundStyle(.sindoor)
            Rectangle().fill(Color.goldHairline).frame(height: Metrics.hairline)
        }
    }
}

// MARK: - Buttons

/// Small solid Sindoor rectangle, 4pt corners, white text (near-black in dark mode, for contrast).
/// Every size is at least 44 pt tall to tap, even when it looks smaller.
struct SindoorButtonStyle: ButtonStyle {
    enum Size { case small, regular, large }
    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(.onSindoor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.sindoor))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Motion.standard, value: configuration.isPressed)
    }

    var font: Font {
        switch size {
        case .small: .system(.footnote, weight: .medium)
        case .regular: .system(.subheadline, weight: .medium)
        case .large: .system(.body, weight: .semibold)
        }
    }

    var horizontalPadding: CGFloat { size == .small ? 12 : 18 }
    var verticalPadding: CGFloat { size == .small ? 8 : (size == .large ? 15 : 11) }
}

/// Secondary: thin Sindoor outline.
struct OutlineButtonStyle: ButtonStyle {
    var size: SindoorButtonStyle.Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        let base = SindoorButtonStyle(size: size)
        configuration.label
            .font(base.font)
            .foregroundStyle(.sindoor)
            .padding(.horizontal, base.horizontalPadding)
            .padding(.vertical, base.verticalPadding)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.paper.opacity(0.001)))
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.sindoor, lineWidth: 0.75))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == SindoorButtonStyle {
    static var sindoor: SindoorButtonStyle { SindoorButtonStyle() }
    static func sindoor(_ size: SindoorButtonStyle.Size) -> SindoorButtonStyle { SindoorButtonStyle(size: size) }
}

extension ButtonStyle where Self == OutlineButtonStyle {
    static var outline: OutlineButtonStyle { OutlineButtonStyle() }
    static func outline(_ size: SindoorButtonStyle.Size) -> OutlineButtonStyle { OutlineButtonStyle(size: size) }
}

/// Non-interactive label that looks like the small Sindoor button (used inside NavigationLinks).
struct SindoorTag: View {
    let title: LocalizedStringKey
    var outlined = false
    var body: some View {
        Text(title)
            .font(.system(.footnote, weight: .medium))
            .foregroundStyle(outlined ? Color.sindoor : Color.onSindoor)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(outlined ? Color.clear : Color.sindoor))
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.sindoor, lineWidth: outlined ? 0.75 : 0))
    }
}

// MARK: - Cards & chips

/// No heavy shadow — just a hairline gold border.
struct HairlineCard: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.paper))
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.goldHairline, lineWidth: Metrics.hairline))
    }
}

extension View {
    /// Gives the screen a real navigation title (used for the back button and VoiceOver) while the
    /// page keeps its catalogue-style heading in the content instead of a second title in the bar.
    func screenTitle(_ title: LocalizedStringKey) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: "").accessibilityHidden(true)
                }
            }
            .toolbarBackground(Color.paper, for: .navigationBar)
    }

    /// Same, for user data such as a person's or a piece's name.
    func screenTitle(verbatim title: String) -> some View {
        self
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: "").accessibilityHidden(true)
                }
            }
            .toolbarBackground(Color.paper, for: .navigationBar)
    }

    func hairlineCard(padding: CGFloat = 16) -> some View { modifier(HairlineCard(padding: padding)) }

    /// Standard page background + side gutters.
    func pageStyle() -> some View {
        self.padding(.horizontal, Metrics.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Chip: View {
    let title: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(.subheadline, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.onSindoor : Color.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(isSelected ? Color.sindoor : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: Metrics.corner)
                    .stroke(isSelected ? Color.sindoor : Color.fieldBorder, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct HairlineDivider: View {
    var body: some View { Rectangle().fill(Color.goldHairline).frame(height: Metrics.hairline) }
}

// MARK: - Money

/// Shows a rupee amount, or "₹ • • • •" when the user has turned on "Hide values".
struct ValueText: View {
    enum Style { case full, compact }
    let amount: Double?
    var style: Style = .full
    @AppStorage(SettingsKey.hideValues) private var hideValues = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(verbatim: text)
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText())
            .accessibilityLabel(accessibilityText)
    }

    /// "1.25 lakh rupees" instead of "rupee one point two five L".
    private var accessibilityText: Text {
        if hideValues { return Text("Value hidden") }
        guard let amount else { return Text("No value yet") }
        return Text(verbatim: IndianMoney.spoken(amount))
    }

    var text: String {
        guard let amount else { return "₹ —" }
        if hideValues { return "₹ • • • •" }
        return style == .full ? IndianMoney.full(amount) : IndianMoney.compact(amount)
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let illustration: Illustration
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 18) {
            IllustrationView(illustration: illustration)
                .frame(width: 140, height: 140)
                .padding(.top, 24)
            Text(title)
                .font(JLFont.serif(28, .regular, relativeTo: .title))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.sindoor(.large))
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.gutter)
    }
}

// MARK: - Small info row

struct InfoRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.inkSoft)
            Spacer(minLength: 12)
            Text(verbatim: value)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .padding(.vertical, 6)
    }
}
