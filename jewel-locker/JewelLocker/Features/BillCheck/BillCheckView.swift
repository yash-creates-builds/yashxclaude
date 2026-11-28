import SwiftUI
import SwiftData
import JewelCore
import BillChecker

/// "Looks fair" or "2 things to ask your jeweller" — understandable in under 10 seconds.
/// Tone is never accusing: we suggest questions, we don't claim fraud.
struct BillCheckView: View {
    @Bindable var item: JewelItem
    @Environment(RatesStore.self) private var rates
    @Environment(\.modelContext) private var modelContext
    @State private var showEdit = false
    @State private var revealed = false

    private var report: BillCheckReport {
        BillChecker().check(item.billFacts, market: rates.marketReference)
    }

    var body: some View {
        let report = report
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionHeader(label: "Bill check", title: nil)
                verdictBlock(report)
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 10)

                VStack(spacing: 0) {
                    ForEach(report.ordered) { result in
                        CheckRow(result: result)
                        HairlineDivider()
                    }
                }
                .opacity(revealed ? 1 : 0)

                if report.results.contains(where: { $0.status == .notChecked }) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add more numbers from the bill to check everything.")
                            .font(.subheadline)
                            .foregroundStyle(.ink)
                        Button("Add bill details") { showEdit = true }
                            .buttonStyle(.outline(.small))
                    }
                    .hairlineCard()
                }

                Text("These are friendly checks, not accusations. Bills differ between shops — when in doubt, ask your jeweller to explain.")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .pageStyle()
            .padding(.bottom, 40)
        }
        .background(Color.paper)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEdit) {
            NavigationStack { ItemFormView(mode: .edit(item)) { _ in } }
        }
        .onAppear {
            withAnimation(Motion.standard.delay(0.1)) { revealed = true }
            store(report)
        }
        .onChange(of: item.updatedAt) { _, _ in store(self.report) }
        .sensoryFeedback(report.askCount == 0 ? .success : .warning, trigger: revealed)
    }

    private func store(_ report: BillCheckReport) {
        let count: Int? = report.verdict == .notEnoughInfo ? nil : report.askCount
        if item.lastCheckAskCount != count {
            item.lastCheckAskCount = count
            try? modelContext.save()
        }
    }

    @ViewBuilder
    private func verdictBlock(_ report: BillCheckReport) -> some View {
        switch report.verdict {
        case .looksFair:
            VerdictCard(illustration: .magnifier, title: Text("Looks fair"),
                        message: Text("The numbers on this bill add up and match what we'd expect."),
                        accent: false, calm: true)
        case .thingsToAsk(let count):
            VerdictCard(illustration: .magnifier,
                        title: count == 1 ? Text("1 thing to ask your jeweller") : Text("\(count) things to ask your jeweller"),
                        message: Text("Nothing here means something is wrong — just questions worth asking."),
                        accent: true)
        case .notEnoughInfo:
            VerdictCard(illustration: .bill, title: Text("Not enough details yet"),
                        message: Text("Add the weight, rate and total from the bill and we'll check it."),
                        accent: false)
        }
    }
}

struct VerdictCard: View {
    let illustration: Illustration
    let title: Text
    let message: Text
    var accent: Bool
    /// Blue "all good" style.
    var calm = false

    private var fill: Color { accent ? .sindoor : (calm ? .sky : .paper) }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            IllustrationView(illustration: illustration, color: accent ? .white : .sindoor)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                title
                    .font(JLFont.serif(28, .medium, relativeTo: .title))
                    .foregroundStyle(accent ? Color.white : Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                message
                    .font(.subheadline)
                    .foregroundStyle(accent ? Color.white.opacity(0.9) : (calm ? Color.ink : Color.inkSoft))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner)
            .stroke(Color.goldHairline, lineWidth: accent || calm ? 0 : Metrics.hairline))
        .accessibilityElement(children: .combine)
    }
}

struct CheckRow: View {
    let result: CheckResult

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(iconColor)
                .frame(width: 26)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(BillCheckText.title(result.kind))
                    .font(JLFont.serif(20, .medium, relativeTo: .headline))
                    .foregroundStyle(.ink)
                Text(verbatim: BillCheckText.message(result.detail))
                    .font(.subheadline)
                    .foregroundStyle(result.status == .notChecked ? Color.inkSoft : Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if result.status == .ask, let question = BillCheckText.question(result.detail) {
                    Text(verbatim: "“\(question)”")
                        .font(JLFont.serif(17, .regular, italic: true, relativeTo: .body))
                        .foregroundStyle(.sindoor)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    /// Blue tick = all good, Sindoor = ask, grey = not checked.
    private var iconColor: Color {
        switch result.status {
        case .fine: .skyInk
        case .ask: .sindoor
        case .notChecked: .inkSoft
        }
    }

    private var symbol: String {
        switch result.status {
        case .fine: "checkmark.circle"
        case .ask: "questionmark.circle"
        case .notChecked: "circle.dashed"
        }
    }
}
