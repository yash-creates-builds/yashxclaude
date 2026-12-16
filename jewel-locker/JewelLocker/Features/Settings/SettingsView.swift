import SwiftUI
import SwiftData
import JewelCore
import ValuationEngine
import EntitlementService
import VaultSecurity

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(RatesStore.self) private var rates
    @AppStorage(SettingsKey.appLockEnabled) private var lockEnabled = false
    @AppStorage(SettingsKey.hideValues) private var hideValues = false
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent
    @State private var showManualRate = false
    @State private var plusFeature: PlusFeature?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SectionHeader(label: "Settings", title: "Your locker")
                        .listRowBackground(Color.paper)
                        .listRowSeparator(.hidden)
                }

                AccountSection()

                Section(header: SettingsHeader(text: "Privacy")) {
                    if AppLock.canLock {
                        Toggle(isOn: Binding(get: { lockEnabled }, set: { setLock($0) })) {
                            SettingsLabel(title: "Lock with Face ID", symbol: "faceid")
                        }
                    }
                    Toggle(isOn: $hideValues.animation(Motion.standard)) {
                        SettingsLabel(title: "Hide values", symbol: "eye.slash")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        SettingsLabel(title: "Everything stays on this phone", symbol: "iphone")
                        Text("No account, no cloud, no tracking. Photos and bills are stored with iOS data protection.")
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }

                Section(header: SettingsHeader(text: "Gold rate")) {
                    Button { showManualRate = true } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            SettingsLabel(title: "My jeweller's rate today", symbol: "pencil.line")
                            Text(verbatim: Formatters.rateSourceLine(rates.snapshot))
                                .font(.caption)
                                .foregroundStyle(.inkSoft)
                        }
                    }
                    Button {
                        Task { await rates.refresh(force: true) }
                    } label: {
                        HStack {
                            SettingsLabel(title: "Refresh live rate", symbol: "arrow.clockwise")
                            Spacer()
                            if rates.isRefreshing { ProgressView() }
                        }
                    }
                    if rates.snapshot.warnings.contains(.notConfigured) {
                        Text("Live rates are not set up in this build. Enter your jeweller's rate instead.")
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            SettingsLabel(title: "Resale deduction", symbol: "percent")
                            Spacer()
                            Text(verbatim: PercentFormat.percent(deduction, decimals: 0)).foregroundStyle(.sindoor)
                        }
                        Slider(value: $deduction, in: 0...20, step: 1).tint(.sindoor)
                    }
                }

                Section(header: SettingsHeader(text: "Family")) {
                    NavigationLink { FamilyMembersView() } label: {
                        SettingsLabel(title: "Family members", symbol: "person.2")
                    }
                    PlusRow(title: "Family Vault — share with family", symbol: "person.2.badge.key",
                            feature: .familyVault, gate: app.gate) { plusFeature = .familyVault }
                }

                Section(header: SettingsHeader(text: "Backup")) {
                    NavigationLink { BackupView() } label: {
                        SettingsLabel(title: "Backup file (password protected)", symbol: "lock.doc")
                    }
                    PlusRow(title: "iCloud backup", symbol: "icloud", feature: .iCloudBackup, gate: app.gate) {
                        plusFeature = .iCloudBackup
                    }
                    PlusRow(title: "Price alerts", symbol: "bell", feature: .priceAlerts, gate: app.gate) {
                        plusFeature = .priceAlerts
                    }
                }

                Section(header: SettingsHeader(text: "Language")) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            SettingsLabel(title: "English · हिन्दी · ગુજરાતી", symbol: "character.bubble")
                            Text("Change the app language in iPhone Settings → \(Brand.appName) → Language.")
                                .font(.caption)
                                .foregroundStyle(.inkSoft)
                        }
                    }
                }

                Section(header: SettingsHeader(text: "About")) {
                    HStack {
                        SettingsLabel(title: "Locker Plus", symbol: "sparkle")
                        Spacer()
                        (app.gate.isPlus ? Text("Free for everyone right now") : Text("Free plan"))
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                    }
                    Text("Values are estimates for gold only. Diamonds and stones are not valued. This app does not buy, sell or lend.")
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                    Text(verbatim: "\(Brand.appName) \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.paper)
            .tint(.sindoor)
            .foregroundStyle(.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .sheet(isPresented: $showManualRate) { ManualRateSheet() }
            .sheet(item: $plusFeature) { feature in PlusInfoSheet(feature: feature) }
        }
    }

    private func setLock(_ on: Bool) {
        Task {
            // Confirm it's really the owner before turning the lock on or off.
            if await AppLock.authenticate(reason: String(localized: "Confirm to change the app lock")) {
                lockEnabled = on
            }
        }
    }
}

struct SettingsHeader: View {
    let text: LocalizedStringKey
    var body: some View {
        Text(text)
            .font(JLFont.serif(13, .medium, italic: true, relativeTo: .caption))
            .tracking(1.8)
            .foregroundStyle(.sindoor)
    }
}

struct SettingsLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    var body: some View {
        Label {
            Text(title).foregroundStyle(.ink)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(.sindoor)
        }
    }
}

/// A Plus feature row. In v1 everything is unlocked, but iCloud / sharing / alerts are "coming soon".
struct PlusRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let feature: PlusFeature
    let gate: FeatureGate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                SettingsLabel(title: title, symbol: symbol)
                Spacer()
                (gate.isUnlocked(feature) ? Text("Coming soon") : Text("Plus"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.sindoor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: Metrics.corner).stroke(Color.sindoor, lineWidth: 0.5))
            }
        }
    }
}
