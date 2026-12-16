import SwiftUI
import JewelCore
import ValuationEngine

/// The weight card on the add / edit form:
/// a big net-weight number (3 decimals, e.g. 1.050 gms), what that weighs in rupees today,
/// gross and stone weights below, and a live check that gross − stones = net.
struct WeightCard: View {
    @Binding var net: String
    @Binding var gross: String
    @Binding var stone: String
    var scannedNet = false
    var scannedGross = false
    var scannedStone = false
    var purity: Purity
    var rate24k: Double?
    var showError = false

    private enum Field { case net, gross, stone }
    @FocusState private var focus: Field?

    private var netValue: Double? { NumberParsing.double(from: net) }
    private var grossValue: Double? { NumberParsing.double(from: gross) }
    private var stoneValue: Double { NumberParsing.double(from: stone) ?? 0 }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Net gold weight")
                    .font(JLFont.serif(12, .medium, italic: true, relativeTo: .caption))
                    .textCase(.uppercase)
                    .tracking(1.6)
                    .foregroundStyle(.sindoor)
                Spacer()
                if scannedNet { FromBillTag() }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField("0.000", text: $net)
                    .keyboardType(.decimalPad)
                    .focused($focus, equals: .net)
                    .multilineTextAlignment(.center)
                    .font(JLFont.serif(52, .light, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                    .fixedSize()
                    .accessibilityLabel(Text("Net gold weight in grams"))
                Text(verbatim: WeightFormat.unit(netValue ?? 0))
                    .font(JLFont.serif(22, .regular, relativeTo: .title3))
                    .foregroundStyle(.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) {
                Rectangle().fill(showError ? Color.rateDown : Color.sindoor).frame(height: 1)
            }

            if showError && netValue == nil {
                Text("Please enter the gold weight in grams.")
                    .font(.caption)
                    .foregroundStyle(Color.rateDown)
            } else if let netValue, netValue > 0, let rate24k {
                Text("≈ \(IndianMoney.full(ValuationEngine.value(netWeight: netValue, purity: purity, rate24k: rate24k))) at today's rate")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.ink)
            }

            HStack(spacing: 10) {
                smallField("Gross", text: $gross, field: .gross, scanned: scannedGross)
                smallField("Stones", text: $stone, field: .stone, scanned: scannedStone)
            }

            if let check = checkLine {
                Text(verbatim: check.text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(check.ok ? Color.rateUp : Color.rateDown)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(Color.paper))
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.goldHairline, lineWidth: 0.75))
        .onChange(of: focus) { old, _ in tidy(old) }
    }

    private func smallField(_ title: LocalizedStringKey, text: Binding<String>, field: Field, scanned: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.inkSoft)
                if scanned { FromBillTag() }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("0.000", text: text)
                    .keyboardType(.decimalPad)
                    .focused($focus, equals: field)
                    .font(JLFont.serif(24, .regular, relativeTo: .title2))
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                Text(verbatim: WeightFormat.unit(NumberParsing.double(from: text.wrappedValue) ?? 0))
                    .font(JLFont.serif(14, .regular, relativeTo: .footnote))
                    .foregroundStyle(.inkSoft)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.goldHairline, lineWidth: Metrics.hairline))
    }

    /// "✓ 1.050 − 0.000 stones = 1.050 gms net" or a red warning when the numbers don't add up.
    private var checkLine: (text: String, ok: Bool)? {
        guard let netValue, netValue > 0, let grossValue, grossValue > 0 else { return nil }
        let f = WeightFormat.threeDecimals
        let difference = grossValue - stoneValue
        if abs(difference - netValue) <= 0.02 {
            return (String(localized: "✓ \(f(grossValue)) − \(f(stoneValue)) stones = \(f(netValue)) \(WeightFormat.unit(netValue)) net"), true)
        }
        return (String(localized: "! \(f(grossValue)) − \(f(stoneValue)) = \(f(difference)) \(WeightFormat.unit(difference)), but net says \(f(netValue)) \(WeightFormat.unit(netValue))"), false)
    }

    /// When a field loses focus, tidy it to 3 decimals: "1.05" → "1.050".
    private func tidy(_ field: Field?) {
        guard let field else { return }
        let binding: Binding<String> = switch field {
        case .net: $net
        case .gross: $gross
        case .stone: $stone
        }
        if let value = NumberParsing.double(from: binding.wrappedValue) {
            binding.wrappedValue = WeightFormat.threeDecimals(value)
        }
    }
}

/// Small "▣ from bill" mark next to a field that was read from the scanned bill.
struct FromBillTag: View {
    var body: some View {
        Label("from bill", systemImage: "doc.text.viewfinder")
            .labelStyle(.titleAndIcon)
            .font(.caption2)
            .foregroundStyle(.sindoor)
    }
}
