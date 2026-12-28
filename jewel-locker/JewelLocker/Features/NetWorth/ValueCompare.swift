import SwiftUI
import JewelCore

/// Two amounts side by side with a thin divider (stacked at very large text sizes),
/// then the gain or loss in green (▲) or red (▼) with ₹ and %.
/// Used on the Vault screen (Invested | Current worth) and on each piece (Worth today | You paid).
struct ValueCompare: View {
    let leftLabel: LocalizedStringKey
    let left: Double?
    let rightLabel: LocalizedStringKey
    let right: Double?
    var rightNote: LocalizedStringKey?
    /// Positive = gain. nil hides the gain/loss line.
    var profit: Double?
    /// What the % is measured against (the money invested).
    var base: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        column(leftLabel, left, note: nil)
                        HairlineDivider()
                        column(rightLabel, right, note: rightNote)
                    }
                } else {
                    HStack(alignment: .top, spacing: 14) {
                        column(leftLabel, left, note: nil)
                        Rectangle().fill(Color.goldHairline).frame(width: Metrics.hairline)
                        column(rightLabel, right, note: rightNote)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 12)
            if let profit {
                HairlineDivider()
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        label(profit >= 0 ? "Gain" : "Loss")
                        Spacer()
                        ProfitText(profit: profit, base: base)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        label(profit >= 0 ? "Gain" : "Loss")
                        ProfitText(profit: profit, base: base)
                    }
                }
                .padding(.vertical, 10)
            }
        }
    }

    private func column(_ title: LocalizedStringKey, _ amount: Double?, note: LocalizedStringKey?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            label(title)
            if let amount {
                ValueText(amount: amount)
                    .font(JLFont.serif(27, .regular, relativeTo: .title))
                    .foregroundStyle(.ink)
                    .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.7)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            } else {
                Text(verbatim: "—").font(JLFont.serif(27, .regular, relativeTo: .title)).foregroundStyle(.inkSoft)
            }
            if let note {
                Text(note).font(.caption).foregroundStyle(.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func label(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(JLFont.serif(14, .medium, italic: true, relativeTo: .footnote))
            .catalogueCase(tracking: 1.6)
            .foregroundStyle(.sindoor)
    }
}

/// "▲ ₹1,53,295 (+89.6%)" in green, or "▼ ₹2,945 (−18.9%)" in red.
struct ProfitText: View {
    let profit: Double
    var base: Double?
    @AppStorage(SettingsKey.hideValues) private var hideValues = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: up ? "▲" : "▼").font(.footnote)
            ValueText(amount: abs(profit)).font(JLFont.serif(20, .medium, relativeTo: .title3))
            if let base, base > 0, !hideValues {
                Text(verbatim: "(\(up ? "+" : "−")\(PercentFormat.percent(abs(profit) / base * 100)))")
                    .font(.subheadline.weight(.medium))
            }
        }
        .foregroundStyle(up ? Color.rateUp : Color.rateDown)
        // Spoken as "Gain of 1.53 lakh rupees, 89.6 percent" — not "black up-pointing triangle".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: Text {
        if hideValues { return up ? Text("Gain, value hidden") : Text("Loss, value hidden") }
        let amount = IndianMoney.spoken(abs(profit))
        let percent = base.flatMap { $0 > 0 ? PercentFormat.percent(abs(profit) / $0 * 100) : nil }
        switch (up, percent) {
        case (true, let p?): return Text("Gain of \(amount), \(p)")
        case (false, let p?): return Text("Loss of \(amount), \(p)")
        case (true, nil): return Text("Gain of \(amount)")
        case (false, nil): return Text("Loss of \(amount)")
        }
    }

    private var up: Bool { profit >= 0 }
}
