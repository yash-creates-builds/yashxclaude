import SwiftUI
import SwiftData

@main
struct JewelLockerApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var environment = AppEnvironment()
    @State private var store: Result<ModelContainer, Error>

    init() {
        #if DEBUG
        LockerStore.initializeCloudKitSchemaIfRequested()
        #endif
        _store = State(initialValue: DemoMode.isOn ? DemoMode.openStore() : LockerStore.open())
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView()
                    .environment(environment)
                    .environment(environment.rates)
                    .environment(environment.account)
                    .environment(environment.lock)
                    .tint(.sindoor)
                    .modelContainer(container)
            case .failure(let error):
                DatabaseErrorView(error: error) { store = LockerStore.open() }
                    .tint(.sindoor)
            }
        }
    }
}

/// CloudKit sync needs the app to accept silent pushes (Background Modes → Remote notifications).
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }
}

/// Shown instead of crashing when the database can't be opened.
struct DatabaseErrorView: View {
    let error: Error
    var retry: () -> Void
    @State private var confirmReset = false
    @State private var resetFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionHeader(label: "Something went wrong", title: "We couldn't open your locker",
                              subtitle: "Your data has not been deleted. Please try again. If it keeps happening, contact us from the App Store page.")
                Button("Try again", action: retry).buttonStyle(.sindoor(.large))
                Button("Start a fresh locker…") { confirmReset = true }
                    .buttonStyle(.outline(.large))
                if resetFailed {
                    Text("That didn't work either. Please contact us.").font(.footnote).foregroundStyle(.sindoor)
                }
                Text(verbatim: error.localizedDescription)
                    .font(.caption.monospaced())
                    .foregroundStyle(.inkSoft)
                    .textSelection(.enabled)
            }
            .pageStyle()
            .padding(.top, 40)
        }
        .background(Color.paper.ignoresSafeArea())
        .confirmationDialog("Start a fresh locker?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Start fresh", role: .destructive) {
                do { try LockerStore.moveStoreAside(); retry() } catch { resetFailed = true }
            }
        } message: {
            Text("The old data is kept in a separate folder on this iPhone, not deleted. If iCloud sync was on, your pieces come back from iCloud.")
        }
    }
}
