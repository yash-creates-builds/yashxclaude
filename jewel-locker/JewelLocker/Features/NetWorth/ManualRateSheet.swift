import SwiftUI
import JewelCore

/// "My jeweller's rate today" — overrides the live rate for the rest of the day.
struct ManualRateSheet: View {
    @Environment(RatesStore.self) private var rates
    @Environment(\.dismiss) private var dismiss
    @State private var purity: Purity = .k22
    @State private var text = ""
    @FocusState private var focused: Bool

    private var value: Double? { NumberParsing.double(from: text).flatMap { $0 > 100 ? $0 : nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SectionHeader(label: "Gold rate", title: "My jeweller's rate today",
                                  subtitle: "Enter the rate per gram your jeweller quotes. We use it for today only.")
                    FlowLayout(spacing: 8) {
                        ForEach([Purity.k24, .k22, .k18]) { p in
                            Chip(title: p.rawValue, isSelected: purity == p) { purity = p }
                        }
                    }
                    FormField(label: "Rate per gram", text: $text, unit: "₹/gm", keyboard: .decimalPad)
                        .focused($focused)
                    if let r = rates.snapshot.rates, rates.snapshot.source != .manual {
                        Text("Current \(purity.rawValue) rate: \(IndianMoney.full(r.displayRate(for: purity)))/gm")
                            .font(.footnote)
                            .foregroundStyle(.inkSoft)
                    }
                    Text("Tip: some jewellers quote per 10 grams. Divide that number by 10.")
                        .font(.caption)
                        .foregroundStyle(.inkSoft)

                    Button("Use this rate today") {
                        guard let value else { return }
                        Task {
                            await rates.setManual(value, purity: purity)
                            dismiss()
                        }
                    }
                    .buttonStyle(.sindoor(.large))
                    .disabled(value == nil)
                    .opacity(value == nil ? 0.5 : 1)

                    if rates.manual != nil {
                        Button("Go back to the live rate") {
                            Task {
                                await rates.clearManual()
                                dismiss()
                            }
                        }
                        .buttonStyle(.outline(.large))
                    }
                }
                .pageStyle()
                .padding(.top, 8)
            }
            .background(Color.paper)
            .screenTitle("Gold rate")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                if let manual = rates.manual {
                    purity = manual.enteredPurity
                    // Keep paise (e.g. 7,412.50) — rounding would change the person's own number.
                    text = manual.enteredRate.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
                }
                focused = true
            }
        }
        .presentationDetents([.medium, .large])
    }
}
