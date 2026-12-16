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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent
    @AppStorage(SettingsKey.hideValues) private var hideValues = false
    @State private var grouping: NetWorthViewModel.Grouping = .owner
    @State private var showManualRate = false
    @State private var range: ChartRange = .days

    enum ChartRange: String, CaseIterable, Identifiable {
        case days, months, years
        var id: String { rawValue }
    }

    struct ChartPoint: Identifiable {
        let date: Date
        let value: Double
        var id: Date { date }
    }

    private var model: NetWorthViewModel {
        NetWorthViewModel(items: items, rate24k: rates.rate24k, deductionPercent: deduction)
    }

    var body: some View {
        let model = model
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(label: "Value", title: "Your net worth")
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
                            resaleControl(model.summary)
                            breakdown(model)
                            HairlineDivider().padding(.horizontal, -Metrics.gutter)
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
            .screenTitle("Your net worth")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { withAnimation(Motion.standard) { hideValues.toggle() } } label: {
                        Image(systemName: hideValues ? "eye.slash" : "eye")
                            .font(.body.weight(.light))
                            .foregroundStyle(.sindoor)
                    }
                    .accessibilityLabel(hideValues ? Text("Show values") : Text("Hide values"))
                }
            }
            .sheet(isPresented: $showManualRate) { ManualRateSheet() }
        }
    }

    // MARK: Blocks

    /// Invested | Current worth, then gain or loss. Pieces without a bill count as ₹0 invested.
    private func statement(_ s: PortfolioSummary) -> some View {
        ValueCompare(leftLabel: "Invested", left: s.purchaseTotal,
                     rightLabel: "Current worth", right: s.totalValue,
                     profit: s.purchaseTotal > 0 ? s.totalValue - s.purchaseTotal : nil,
                     base: s.purchaseTotal)
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 22)
            .padding(.bottom, 8)
            .background(Color.tileSky)
            .overlay(alignment: .top) { HairlineDivider() }
            .overlay(alignment: .bottom) { HairlineDivider() }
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
            HStack(alignment: .firstTextBaseline) {
                Text("Likely resale").font(.subheadline).foregroundStyle(.ink)
                Spacer()
                ValueText(amount: s.resaleValue, style: .compact)
                    .font(JLFont.serif(18, .medium, relativeTo: .headline))
                    .foregroundStyle(.ink)
            }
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
                .accessibilityValue(Text(verbatim: PercentFormat.percent(deduction, decimals: 0)))
            Text("Most jewellers deduct 5–10% when buying back old gold. Change this to match yours.")
                .font(.caption)
                .foregroundStyle(.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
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

    private var chartPoints: [ChartPoint] {
        let calendar = Calendar.current
        func lastPer(_ component: Calendar.Component, keep: Int) -> [ChartPoint] {
            var byPeriod: [Date: ValueSnapshot] = [:]
            for snapshot in history {
                guard let start = calendar.dateInterval(of: component, for: snapshot.date)?.start else { continue }
                if let existing = byPeriod[start], existing.date > snapshot.date { continue }
                byPeriod[start] = snapshot
            }
            return byPeriod.values.sorted { $0.date < $1.date }.suffix(keep).map { ChartPoint(date: $0.date, value: $0.totalValue) }
        }
        switch range {
        case .days: return history.suffix(30).map { ChartPoint(date: $0.date, value: $0.totalValue) }
        case .months: return lastPer(.month, keep: 12)
        case .years: return lastPer(.year, keep: 5)
        }
    }

    private var axisFormat: Date.FormatStyle {
        switch range {
        case .days: .dateTime.day().month(.abbreviated)
        case .months: .dateTime.month(.abbreviated).year(.twoDigits)
        case .years: .dateTime.year()
        }
    }

    private var chart: some View {
        let points = chartPoints
        return VStack(alignment: .leading, spacing: 12) {
            MiniLabel(text: "Value over time")
            Picker("Period", selection: $range) {
                Text("Days").tag(ChartRange.days)
                Text("Months").tag(ChartRange.months)
                Text("Years").tag(ChartRange.years)
            }
            .pickerStyle(.segmented)

            if points.count >= 2, let first = points.first, let last = points.last {
                HStack(alignment: .firstTextBaseline) {
                    ProfitText(profit: last.value - first.value, base: first.value)
                    Spacer()
                    Text(verbatim: "\(Formatters.day(first.date)) – \(Formatters.day(last.date))")
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                }
                Chart(points) { point in
                    AreaMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(LinearGradient(colors: [Color.sindoor.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(Color.sindoor)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.monotone)
                        .accessibilityLabel(Text(verbatim: Formatters.day(point.date)))
                        .accessibilityValue(hideValues ? Text("Hidden") : Text(verbatim: IndianMoney.full(point.value)))
                }
                .accessibilityLabel(Text("Value over time"))
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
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
                        AxisValueLabel(format: axisFormat)
                    }
                }
                .frame(height: 180)
                .animation(reduceMotion ? nil : Motion.standard, value: range)
            } else {
                Text("We save your total once a day. Come back tomorrow to see the line grow.")
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
