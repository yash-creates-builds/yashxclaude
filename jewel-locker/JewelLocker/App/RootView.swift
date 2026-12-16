import SwiftUI
import SwiftData

struct RootView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKey.appLockEnabled) private var lockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(RatesStore.self) private var rates
    @Environment(AccountStore.self) private var account
    @Query private var items: [JewelItem]
    @State private var isLocked = false
    @State private var showSignIn = false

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
            await account.refreshCredentialState()
            requireSignInIfNeeded(delay: false)
            await rates.loadCached()
            await rates.refresh()
        }
        // Login is required once the first piece is saved (a short pause lets the add sheet close first).
        .onChange(of: items.isEmpty) { _, _ in requireSignInIfNeeded(delay: true) }
        .onChange(of: account.isSignedIn) { _, signedIn in
            if !signedIn { requireSignInIfNeeded(delay: false) }
        }
        .fullScreenCover(isPresented: $showSignIn) {
            SignInGateView()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                if lockEnabled { isLocked = true }
                backUpInBackground()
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

    private func requireSignInIfNeeded(delay: Bool) {
        guard onboardingDone, !items.isEmpty, !account.isSignedIn, !showSignIn else { return }
        Task {
            if delay { try? await Task.sleep(for: .seconds(1.2)) }
            if !items.isEmpty && !account.isSignedIn { showSignIn = true }
        }
    }

    /// Keeps the iCloud backup current: runs when the app goes to the background.
    private func backUpInBackground() {
        guard account.isSignedIn, !items.isEmpty else { return }
        let app = UIApplication.shared
        let handle = BackgroundTaskHandle()
        handle.id = app.beginBackgroundTask { app.endBackgroundTask(handle.id) }
        Task { @MainActor in
            _ = try? await CloudBackup.backUp(context: modelContext)
            app.endBackgroundTask(handle.id)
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

/// Holds the background task ID so both the expiry handler and the finished backup can end it.
final class BackgroundTaskHandle: @unchecked Sendable {
    var id: UIBackgroundTaskIdentifier = .invalid
}
