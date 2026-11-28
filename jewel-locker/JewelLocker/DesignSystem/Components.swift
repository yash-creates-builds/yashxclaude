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
                    .textCase(.uppercase)
                    .tracking(2.2)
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
    let text: LocalizedStringKey
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(text)
                .font(JLFont.serif(13, .medium, italic: true, relativeTo: .caption))
                .textCase(.uppercase)
                .tracking(1.8)
                .foregroundStyle(.sindoor)
            Rectangle().fill(Color.goldHairline).frame(height: Metrics.hairline)
        }
    }
}

// MARK: - Buttons

/// Small solid Sindoor rectangle, 4pt corners, white text.
struct SindoorButtonStyle: ButtonStyle {
    enum Size { case small, regular, large }
    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(.white)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: size == .large ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.sindoor))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(Motion.standard, value: configuration.isPressed)
    }

    var font: Font {
        switch size {
        case .small: .system(.caption, weight: .medium)
        case .regular: .system(.subheadline, weight: .medium)
        case .large: .system(.body, weight: .semibold)
        }
    }

    var horizontalPadding: CGFloat { size == .small ? 12 : 18 }
    var verticalPadding: CGFloat { size == .small ? 6 : (size == .large ? 15 : 10) }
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
            .font(.system(.caption, weight: .medium))
            .foregroundStyle(outlined ? Color.sindoor : Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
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
                .foregroundStyle(isSelected ? Color.white : Color.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(isSelected ? Color.sindoor : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: Metrics.corner)
                    .stroke(isSelected ? Color.sindoor : Color.goldHairline, lineWidth: 0.75))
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

    var body: some View {
        Text(verbatim: text)
            .monospacedDigit()
            .contentTransition(.numericText())
            .accessibilityLabel(hideValues ? Text("Value hidden") : Text(verbatim: text))
    }

    var text: String {
        guard let amount else { return "₹ —" }
        if hideValues { return "₹ • • • •" }
        return style == .full ? IndianMoney.full(amount) : IndianMoney.compact(amount)
    }
}

// MARK: - Statement block

/// Full-width solid Sindoor panel with the white serif total — "like a statement".
struct StatementBlock<Footer: View>: View {
    let label: LocalizedStringKey
    let amount: Double?
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(JLFont.serif(14, .medium, italic: true, relativeTo: .caption))
                .textCase(.uppercase)
                .tracking(2)
                .foregroundStyle(.white.opacity(0.85))
            ValueText(amount: amount)
                .font(JLFont.value(52))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Rectangle().fill(.white.opacity(0.35)).frame(height: Metrics.hairline)
            footer()
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.sindoor)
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
