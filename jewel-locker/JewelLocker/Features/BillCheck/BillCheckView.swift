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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    .offset(y: revealed || reduceMotion ? 0 : 10)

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
        .screenTitle("Bill check")
        .sheet(isPresented: $showEdit) {
            NavigationStack { ItemFormView(mode: .edit(item)) { _ in } }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.standard.delay(0.1)) { revealed = true }
        }
        // Remember the result for the locker tile — once per change, not on every redraw.
        .task(id: TaskKey(updated: item.updatedAt, rate: rates.rate24k)) { store(report) }
        .sensoryFeedback(report.askCount == 0 ? .success : .warning, trigger: revealed)
    }

    private func store(_ report: BillCheckReport) {
        let count: Int? = report.verdict == .notEnoughInfo ? nil : report.askCount
        if item.lastCheckAskCount != count {
            item.lastCheckAskCount = count
            modelContext.saveOrLog("storing the bill check result")
        }
    }

    private struct TaskKey: Equatable {
        var updated: Date
        var rate: Double?
    }

    @ViewBuilder
    private func verdictBlock(_ report: BillCheckReport) -> some View {
        switch report.verdict {
        case .looksFair:
            VerdictCard(illustration: .magnifier, title: Text("Looks fair"),
                        message: Text("The numbers on this bill add up and match what we'd expect."),
                        accent: false)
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

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            IllustrationView(illustration: illustration, color: accent ? .onSindoor : .sindoor)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                title
                    .font(JLFont.serif(28, .medium, relativeTo: .title))
                    .foregroundStyle(accent ? Color.onSindoor : Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                message
                    .font(.subheadline)
                    .foregroundStyle(accent ? Color.onSindoor.opacity(0.9) : Color.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Metrics.corner).fill(accent ? Color.sindoor : Color.paper))
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.goldHairline, lineWidth: accent ? 0 : Metrics.hairline))
        .accessibilityElement(children: .combine)
    }
}

struct CheckRow: View {
    let result: CheckResult

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.light))
                .accessibilityLabel(statusLabel)
                .foregroundStyle(result.status == .notChecked ? Color.inkSoft : Color.sindoor)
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

    /// Read first by VoiceOver, so the result is clear without seeing the icon.
    private var statusLabel: Text {
        switch result.status {
        case .fine: Text("OK")
        case .ask: Text("Worth asking")
        case .notChecked: Text("Not checked")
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
