import SwiftUI
import SwiftData
import CoreData

struct RootView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(RatesStore.self) private var rates
    @Environment(AccountStore.self) private var account
    @Environment(LockController.self) private var lock

    var body: some View {
        Group {
            if onboardingDone {
                MainTabView()
            } else {
                OnboardingView()
            }
        }
        .transition(.opacity)
        .animation(Motion.standard, value: onboardingDone)
        .background(Color.paper.ignoresSafeArea())
        .task {
            if DemoMode.isOn {
                rates.useDemoRate()
                ValueHistory.recordToday(in: modelContext, rate24k: rates.rate24k)
                return
            }
            lock.validate()
            await account.refreshCredentialState()
            await rates.loadCached()
            SyncCleanup.mergeDuplicateMembers(in: modelContext)
            await rates.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            lock.scenePhaseChanged(to: phase)
            if phase == .active, !DemoMode.isOn { Task { await rates.refresh() } }
        }
        .onChange(of: rates.snapshot) { _, snapshot in
            ValueHistory.recordToday(in: modelContext, rate24k: snapshot.rates?.perGram24k)
        }
        // Keep today's chart point current when pieces are added, edited or deleted.
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            ValueHistory.recordToday(in: modelContext, rate24k: rates.rate24k)
        }
        // Changes arriving from the user's other iPhone through iCloud.
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
            SyncCleanup.mergeDuplicateMembers(in: modelContext)
        }
    }
}

struct MainTabView: View {
    enum Tab: Hashable { case locker, netWorth, sell, settings }
    @State private var tab: Tab = DemoMode.initialTab

    var body: some View {
        TabView(selection: $tab) {
            LockerView()
                .tabItem { Label("Locker", systemImage: "square.grid.2x2") }
                .tag(Tab.locker)
            NetWorthView()
                .tabItem { Label("Value", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(Tab.netWorth)
            SellHelperView()
                .tabItem { Label("Sell", systemImage: "arrow.left.arrow.right") }
                .tag(Tab.sell)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .sensoryFeedback(.selection, trigger: tab)
    }
}
