import SwiftUI
import SwiftData

struct RootView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKey.appLockEnabled) private var lockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(RatesStore.self) private var rates
    @State private var isLocked = false

    var body: some View {
        ZStack {
            Group {
                if onboardingDone {
                    MainTabView()
                } else {
                    OnboardingView()
                }
            }
            .transition(.opacity)

            if isLocked {
                LockView { isLocked = false }
                    .transition(.opacity)
                    .zIndex(2)
            } else if lockEnabled && scenePhase != .active {
                // Hides values in the app switcher.
                PrivacyCover().zIndex(1)
            }
        }
        .animation(Motion.standard, value: isLocked)
        .animation(Motion.standard, value: onboardingDone)
        .background(Color.paper.ignoresSafeArea())
        .task {
            if lockEnabled { isLocked = true }
            await rates.loadCached()
            await rates.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                if lockEnabled { isLocked = true }
            case .active:
                Task { await rates.refresh() }
            default:
                break
            }
        }
        .onChange(of: rates.snapshot) { _, snapshot in
            ValueHistory.recordToday(in: modelContext, rate24k: snapshot.rates?.perGram24k)
        }
    }
}

struct MainTabView: View {
    enum Tab: Hashable { case locker, netWorth, sell, settings }
    @State private var tab: Tab = .locker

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

/// Shown in the app switcher when the lock is on, so values aren't visible.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            IllustrationView(illustration: .lock)
                .frame(width: 110, height: 110)
        }
    }
}
