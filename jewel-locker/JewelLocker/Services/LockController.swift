import SwiftUI
import Observation
import VaultSecurity

/// Owns the app lock: when to lock, unlocking, and the privacy cover in the app switcher.
///
/// The lock and cover are drawn in their own window above everything (sheets and full-screen covers
/// included), so values never show behind a presented screen or in the app switcher.
@Observable
@MainActor
final class LockController {
    /// Leave the app for less than this and it stays open (no Face ID every time you check a message).
    static let gracePeriod: TimeInterval = 60

    private(set) var isLocked: Bool
    private(set) var showsCover = false
    private(set) var lastOutcome: AppLock.Outcome?
    private(set) var isAuthenticating = false
    private var backgroundedAt: Date?
    private var window: UIWindow?

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.appLockEnabled) }

    init() {
        // Locked from the very first frame on a cold launch, so nothing flashes before the lock.
        isLocked = UserDefaults.standard.bool(forKey: SettingsKey.appLockEnabled)
    }

    /// If the phone no longer has a passcode, the lock can't work: turn it off instead of locking the owner out.
    func validate() {
        if isEnabled && !AppLock.canLock {
            UserDefaults.standard.set(false, forKey: SettingsKey.appLockEnabled)
            isLocked = false
        }
        updateWindow()
    }

    func scenePhaseChanged(to phase: ScenePhase) {
        switch phase {
        case .background:
            if backgroundedAt == nil { backgroundedAt = .now }
            showsCover = isEnabled
        case .inactive:
            showsCover = isEnabled
        case .active:
            validate()
            if isEnabled, let since = backgroundedAt, Date.now.timeIntervalSince(since) >= Self.gracePeriod {
                isLocked = true
            }
            backgroundedAt = nil
            showsCover = false
            if isLocked { Task { await unlock() } }
        @unknown default:
            break
        }
        updateWindow()
    }

    /// Only called while the app is active (Face ID can't run in the background).
    func unlock() async {
        guard isLocked, !isAuthenticating, UIApplication.shared.applicationState == .active else { return }
        isAuthenticating = true
        let outcome = await AppLock.authenticate(reason: String(localized: "Open your jewellery locker"))
        isAuthenticating = false
        lastOutcome = outcome
        switch outcome {
        case .success:
            isLocked = false
        case .passcodeNotSet, .unavailable:
            validate()
        default:
            break
        }
        updateWindow()
    }

    /// Turning the lock on or off always asks the owner first.
    func setEnabled(_ on: Bool) async -> Bool {
        guard AppLock.canLock else { return false }
        let outcome = await AppLock.authenticate(reason: String(localized: "Confirm to change the app lock"))
        guard outcome == .success else { return false }
        UserDefaults.standard.set(on, forKey: SettingsKey.appLockEnabled)
        if !on { isLocked = false }
        updateWindow()
        return true
    }

    // MARK: Overlay window

    private func updateWindow() {
        let visible = isLocked || showsCover
        if visible && window == nil {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState != .unattached }) else { return }
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            let host = UIHostingController(rootView: LockOverlay(controller: self))
            host.view.backgroundColor = .clear
            window.rootViewController = host
            self.window = window
        }
        window?.isHidden = !visible
        if visible { window?.makeKeyAndVisible() }
    }
}

/// What the overlay window shows: the lock screen, or a plain cover in the app switcher.
private struct LockOverlay: View {
    let controller: LockController

    var body: some View {
        Group {
            if controller.isLocked {
                LockView(controller: controller)
            } else {
                PrivacyCover()
            }
        }
        .tint(.sindoor)
    }
}

/// Shown in the app switcher when the lock is on, so values aren't visible.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            IllustrationView(illustration: .lock)
                .frame(width: 110, height: 110)
                .accessibilityHidden(true)
        }
    }
}

extension AppLock.Biometry {
    /// "Face ID", "Touch ID" or "passcode" — the words on the lock screen and in Settings.
    var unlockLabel: LocalizedStringKey {
        switch self {
        case .faceID: "Lock with Face ID"
        case .touchID: "Lock with Touch ID"
        case .opticID: "Lock with Optic ID"
        case .passcodeOnly, .unavailable: "Lock with passcode"
        }
    }

    var symbol: String {
        switch self {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        case .passcodeOnly, .unavailable: "lock"
        }
    }
}
