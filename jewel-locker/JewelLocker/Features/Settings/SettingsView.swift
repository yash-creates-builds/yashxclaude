import SwiftUI
import SwiftData
import JewelCore
import ValuationEngine
import EntitlementService
import VaultSecurity

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(RatesStore.self) private var rates
    @Environment(LockController.self) private var lock
    @AppStorage(SettingsKey.appLockEnabled) private var lockEnabled = false
    @AppStorage(SettingsKey.hideValues) private var hideValues = false
    @AppStorage(SettingsKey.deductionPercent) private var deduction = ValuationEngine.defaultDeductionPercent
    @State private var showManualRate = false

    var body: some View {
        NavigationStack {
            List {
                Section(header: SettingsHeader(text: "Privacy")) {
                    if AppLock.canLock {
                        Toggle(isOn: Binding(get: { lockEnabled }, set: { on in Task { _ = await lock.setEnabled(on) } })) {
                            VStack(alignment: .leading, spacing: 4) {
                                SettingsLabel(title: AppLock.availableBiometry.unlockLabel, symbol: AppLock.availableBiometry.symbol)
                                Text("Locks when you leave the app for more than a minute.")
                                    .font(.caption)
                                    .foregroundStyle(.inkSoft)
                            }
                        }
                    }
                    Toggle(isOn: $hideValues.animation(Motion.standard)) {
                        SettingsLabel(title: "Hide values", symbol: "eye.slash")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        SettingsLabel(title: "No tracking, no ads", symbol: "hand.raised")
                        Text("Your pieces are stored on this iPhone and, if iCloud sync is on, in your own iCloud. We never see them.")
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }

                AccountSection()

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
                        Slider(value: $deduction, in: 0...20, step: 1) {
                            Text("Resale deduction")
                        }
                        .tint(.sindoor)
                        .accessibilityValue(Text(verbatim: PercentFormat.percent(deduction, decimals: 0)))
                        Text("What a jeweller usually keeps when buying back old gold.")
                            .font(.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }

                Section(header: SettingsHeader(text: "Family")) {
                    NavigationLink { FamilyMembersView() } label: {
                        SettingsLabel(title: "Family members", symbol: "person.2")
                    }
                }

                Section(header: SettingsHeader(text: "Backup file")) {
                    NavigationLink { BackupView() } label: {
                        SettingsLabel(title: "Backup file (password protected)", symbol: "lock.doc")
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
                    Link(destination: Brand.privacyPolicyURL) {
                        SettingsLabel(title: "Privacy policy", symbol: "doc.text")
                    }
                    Link(destination: Brand.supportURL) {
                        SettingsLabel(title: "Help and support", symbol: "questionmark.circle")
                    }
                    Text("Values are estimates for gold only, using an indicative market rate. Diamonds and stones are not valued. This is not a certified valuation, and this app does not buy, sell or lend.")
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
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Color.paper, for: .navigationBar)
            .sheet(isPresented: $showManualRate) { ManualRateSheet() }
        }
    }
}

struct SettingsHeader: View {
    let text: LocalizedStringKey
    var body: some View {
        Text(text)
            .font(JLFont.serif(15, .medium, italic: true, relativeTo: .footnote))
            .tracking(JLFont.script == .latin ? 1.2 : 0)
            .foregroundStyle(.sindoor)
            .accessibilityAddTraits(.isHeader)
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
                .font(.callout.weight(.light))
                .foregroundStyle(.sindoor)
        }
    }
}
