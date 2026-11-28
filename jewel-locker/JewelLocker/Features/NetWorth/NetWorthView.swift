import SwiftUI
import SwiftData
import Charts
import JewelCore
import ValuationEngine

/// One glance: what the family's jewellery is worth today.
struct NetWorthView: View {
    @Environment(RatesStore.self) private var rates
    @Query private var items: [JewelItem]
    @Query(sort: \ValueSnapshot.date) private var history: [ValueSnapshot]
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent
    @AppStorage(SettingsKey.hideValues) private var hideValues = false
    @State private var grouping: NetWorthViewModel.Grouping = .owner
    @State private var showManualRate = false

    private var model: NetWorthViewModel {
        NetWorthViewModel(items: items, rate24k: rates.rate24k, deductionPercent: deduction)
    }

    var body: some View {
        let model = model
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(label: "Net worth", title: "Your family's gold today")
                        .pageStyle()
                        .padding(.top, 8)
                        .padding(.bottom, 22)

                    if items.isEmpty {
                        EmptyStateView(illustration: .bangles, title: "Nothing to value yet",
                                       message: "Add your first piece in the Locker tab to see its value here.")
                    } else if !rates.hasRate {
                        noRate.pageStyle()
                    } else {
                        statement(model.summary)
                        VStack(alignment: .leading, spacing: 28) {
                            RateStrip()
                            resaleControl(model.summary)
                            gainBlock(model.summary)
                            breakdown(model)
                            chart
                            Text("Values are gold only (net weight × purity × today's 24K rate). Diamonds, stones and making charges are not included.")
                                .font(.caption)
                                .foregroundStyle(.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .pageStyle()
                        .padding(.top, 24)
                    }
                }
                .padding(.bottom, 40)
            }
            .background(Color.paper)
            .refreshable { await rates.refresh(force: true) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { withAnimation(Motion.standard) { hideValues.toggle() } } label: {
                        Image(systemName: hideValues ? "eye.slash" : "eye")
                            .font(.system(size: 17, weight: .light))
                            .foregroundStyle(.sindoor)
                    }
                    .accessibilityLabel(hideValues ? Text("Show values") : Text("Hide values"))
                }
            }
            .sheet(isPresented: $showManualRate) { ManualRateSheet() }
        }
    }

    // MARK: Blocks

    private func statement(_ s: PortfolioSummary) -> some View {
        StatementBlock(label: "Total gold value", amount: s.totalValue) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Likely resale")
                    ValueText(amount: s.resaleValue, style: .compact)
                    Text(verbatim: "(−\(PercentFormat.percent(s.deductionPercent, decimals: 0)))")
                }
                Text("\(s.itemCount) pieces · \(WeightFormat.grams(s.totalNetWeight)) gold · \(WeightFormat.grams(s.fineGoldWeight)) pure")
                    .font(.caption)
                    .opacity(0.85)
            }
        }
    }

    private var noRate: some View {
        VStack(alignment: .leading, spacing: 14) {
            IllustrationView(illustration: .magnifier).frame(width: 90, height: 90)
            Text("We need today's gold rate")
                .font(JLFont.serif(26, .regular, relativeTo: .title2))
                .foregroundStyle(.ink)
            Text("No live rate is available. Ask your jeweller for today's 22K rate and enter it — it stays for today.")
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Enter my jeweller's rate") { showManualRate = true }
                .buttonStyle(.sindoor)
        }
        .hairlineCard(padding: 20)
    }

    private func resaleControl(_ s: PortfolioSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MiniLabel(text: "If you sell")
            HStack {
                Text("Jeweller's deduction")
                    .font(.subheadline)
                    .foregroundStyle(.ink)
                Spacer()
                Text(verbatim: PercentFormat.percent(deduction, decimals: 0))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.sindoor)
                    .monospacedDigit()
            }
            Slider(value: $deduction, in: 0...20, step: 1)
                .tint(.sindoor)
                .accessibilityLabel(Text("Jeweller's deduction"))
            Text("Most jewellers deduct 5–10% when buying back old gold. Change this to match yours.")
                .font(.caption)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func gainBlock(_ s: PortfolioSummary) -> some View {
        if let gain = s.gain {
            VStack(alignment: .leading, spacing: 10) {
                MiniLabel(text: "Compared with what you paid")
                HStack(alignment: .firstTextBaseline) {
                    Text("Paid for \(s.pricedItemCount) billed pieces")
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                    Spacer()
                    ValueText(amount: s.purchaseTotal).font(.subheadline)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("Their gold value today")
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                    Spacer()
                    ValueText(amount: s.valueOfPricedItems).font(.subheadline)
                }
                GainLine(gain: gain, base: s.purchaseTotal)
                Text("What you paid includes making charges and GST, so new pieces often show less than you paid.")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func breakdown(_ model: NetWorthViewModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MiniLabel(text: "Breakdown")
            Picker("Group by", selection: $grouping) {
                Text("Owner").tag(NetWorthViewModel.Grouping.owner)
                Text("Type").tag(NetWorthViewModel.Grouping.type)
                Text("Purity").tag(NetWorthViewModel.Grouping.purity)
            }
            .pickerStyle(.segmented)

            ForEach(model.slices(for: grouping)) { slice in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: slice.label)
                            .font(JLFont.serif(19, .medium, relativeTo: .headline))
                            .foregroundStyle(.ink)
                        Text(verbatim: "· \(slice.count)")
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                        Spacer()
                        ValueText(amount: slice.value, style: .compact)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.sindoor)
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.goldHairline.opacity(0.35)).frame(height: 1)
                            Rectangle().fill(Color.sindoor).frame(width: geometry.size.width * slice.share, height: 3)
                        }
                    }
                    .frame(height: 3)
                }
                .animation(Motion.standard, value: grouping)
            }
        }
    }

    @ViewBuilder
    private var chart: some View {
        VStack(alignment: .leading, spacing: 12) {
            MiniLabel(text: "Value over time")
            if history.count >= 2 {
                Chart(history) { point in
                    AreaMark(x: .value("Date", point.date), y: .value("Value", point.totalValue))
                        .foregroundStyle(LinearGradient(colors: [Color.sindoor.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.totalValue))
                        .foregroundStyle(Color.sindoor)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.monotone)
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.goldHairline.opacity(0.5))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(verbatim: hideValues ? "•" : IndianMoney.compact(amount))
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 180)
            } else {
                Text("We save your total once a day. Come back tomorrow to see the line grow.")
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
