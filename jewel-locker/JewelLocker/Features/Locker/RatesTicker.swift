import SwiftUI
import JewelCore
import GoldRateService

/// "Today's rates" — a slow ticker between two hairlines:
/// | GOLD 22K ₹11,569 /gm ▲ ₹42 | GOLD 24K … | SILVER 999 … |
/// Green ▲ when the price went up since the previous published rate, red ▼ when it went down.
/// Tap it to enter "My jeweller's rate today".
struct RatesTicker: View {
    @Environment(RatesStore.self) private var rates
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showManual = false
    @State private var rowWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    struct Entry: Identifiable {
        let metal: LocalizedStringKey
        let grade: String
        let price: Double
        let change: Double?
        var id: String { grade }
    }

    private var entries: [Entry] {
        guard let r = rates.snapshot.rates else { return [] }
        let p = rates.snapshot.previous
        func change(_ now: Double, _ before: Double?) -> Double? { before.map { now - $0 } }
        var list: [Entry] = [
            Entry(metal: "Gold", grade: "22K", price: r.displayRate(for: .k22), change: change(r.displayRate(for: .k22), p?.displayRate(for: .k22))),
            Entry(metal: "Gold", grade: "24K", price: r.perGram24k, change: change(r.perGram24k, p?.perGram24k)),
            Entry(metal: "Gold", grade: "18K", price: r.displayRate(for: .k18), change: change(r.displayRate(for: .k18), p?.displayRate(for: .k18))),
        ]
        if let silver = r.perGramSilver999 {
            list.append(Entry(metal: "Silver", grade: "999", price: silver, change: change(silver, p?.perGramSilver999)))
            list.append(Entry(metal: "Silver", grade: "925", price: silver * 0.925,
                              change: p?.perGramSilver999.map { silver * 0.925 - $0 * 0.925 }))
        }
        return list
    }

    private var sourceLine: String {
        guard let r = rates.snapshot.rates else { return "" }
        if rates.snapshot.source == .manual { return String(localized: "Your jeweller · today") }
        if let name = r.sourceName {
            let session: String = switch r.session ?? "" {
            case "PM": String(localized: "closing")
            case "AM": String(localized: "opening")
            default: ""
            }
            return [name, Formatters.day(r.updatedAt), session].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return Formatters.rateSourceLine(rates.snapshot)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today's rates")
                    .font(JLFont.serif(12, .medium, italic: true, relativeTo: .caption))
                    .catalogueCase(tracking: 1.8)
                    .foregroundStyle(.sindoor)
                Spacer()
                if rates.isRefreshing { ProgressView().controlSize(.mini) }
                if !sourceLine.isEmpty {
                    HStack(spacing: 5) {
                        Circle().fill(Color.sindoor).frame(width: 6, height: 6)
                        Text(verbatim: sourceLine)
                    }
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                }
            }

            Button { showManual = true } label: {
                Group {
                    if entries.isEmpty {
                        HStack {
                            Text("Add today's gold rate to see values").font(.subheadline).foregroundStyle(.ink)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.light)).foregroundStyle(.inkSoft)
                        }
                        .padding(.horizontal, Metrics.gutter)
                    } else if isStatic {
                        // Reduce Motion, VoiceOver or very large text: a still, wrapping list.
                        FlowLayout(spacing: 6) { cells }
                            .padding(.horizontal, Metrics.gutter - 12)
                    } else {
                        marquee
                    }
                }
                .padding(.vertical, 8)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .overlay(alignment: .top) { HairlineDivider() }
                .overlay(alignment: .bottom) { HairlineDivider() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, -Metrics.gutter) // full width, edge to edge
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
            .accessibilityHint(Text("Opens My jeweller's rate today"))

            if rates.snapshot.warnings.contains(.offline) || rates.snapshot.warnings.contains(.stale) {
                Label("Offline — showing your last saved rate. Values may be out of date.", systemImage: "wifi.slash")
                    .font(.caption)
                    .foregroundStyle(.sindoor)
            }
        }
        .sheet(isPresented: $showManual) { ManualRateSheet() }
    }

    private var isStatic: Bool { reduceMotion || voiceOver || typeSize.isAccessibilitySize }

    private var accessibilitySummary: Text {
        guard !entries.isEmpty else { return Text("Add today's gold rate to see values") }
        let parts = entries.map { entry -> String in
            var line = "\(entry.grade) \(IndianMoney.spoken(entry.price))"
            if let change = entry.change, abs(change) >= 0.005 {
                line += ", " + (change >= 0 ? String(localized: "up \(IndianMoney.spoken(abs(change)))")
                                            : String(localized: "down \(IndianMoney.spoken(abs(change)))"))
            }
            return line
        }
        return Text("Today's rates per gram: \(parts.joined(separator: "; "))")
    }

    /// Two copies of the row side by side, sliding left forever; when the first copy has gone, it starts again.
    private var marquee: some View {
        HStack(spacing: 0) {
            row.background(GeometryReader { geometry in
                Color.clear
                    .onAppear { rowWidth = geometry.size.width; start() }
                    .onChange(of: geometry.size.width) { _, width in rowWidth = width; start() }
            })
            row.accessibilityHidden(true) // the second copy is only for the loop
        }
        .fixedSize()
        .offset(x: offset)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .onChange(of: rates.snapshot) { _, _ in start() }
        .onDisappear { stop() }
    }

    /// Starts (or restarts) the slow loop. Stops when the ticker leaves the screen.
    private func start() {
        guard rowWidth > 0, !isStatic else { return }
        stop()
        Task { @MainActor in
            withAnimation(.linear(duration: Double(rowWidth) / 22).repeatForever(autoreverses: false)) {
                offset = -rowWidth
            }
        }
    }

    private func stop() {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { offset = 0 }
    }

    private var row: some View {
        HStack(spacing: 0) { cells }.fixedSize()
    }

    @ViewBuilder private var cells: some View {
        ForEach(entries) { entry in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(entry.metal).font(.caption.weight(.medium)).catalogueCase(tracking: 0.6).foregroundStyle(.inkSoft)
                Text(verbatim: entry.grade).font(.caption.weight(.semibold)).foregroundStyle(.ink)
                (Text(verbatim: price(entry.price)).font(JLFont.serif(15, .medium, relativeTo: .subheadline))
                    + Text(" /gm").font(.caption2).foregroundColor(Color.inkSoft))
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                if let change = entry.change, abs(change) >= 0.005 {
                    Text(verbatim: "\(change >= 0 ? "▲" : "▼") \(price(abs(change)))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(change >= 0 ? Color.rateUp : Color.rateDown)
                }
            }
            .padding(.horizontal, 12)
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.goldHairline).frame(width: 0.75, height: 14)
            }
        }
    }

    private func price(_ value: Double) -> String {
        IndianMoney.full(value, paise: value < 1000 && value != value.rounded())
    }
}
