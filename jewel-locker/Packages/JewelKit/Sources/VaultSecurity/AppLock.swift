#if canImport(LocalAuthentication)
import Foundation
import LocalAuthentication

/// Face ID / Touch ID lock, with the phone passcode as fallback (important for elders).
public enum AppLock {
    public enum Biometry: Sendable { case faceID, touchID, opticID, passcodeOnly, unavailable }

    /// What happened when we asked the person to unlock.
    public enum Outcome: Sendable, Equatable {
        /// Verified by Face ID, Touch ID, Optic ID or passcode.
        case success
        /// The person (or the system, e.g. an incoming call / app switch) cancelled. Offer to try again quietly.
        case cancelled
        /// Not recognised.
        case failed
        /// Biometrics locked out after too many attempts — the passcode is needed.
        case lockedOut
        /// No device passcode is set, so the app can't be locked.
        case passcodeNotSet
        /// The device can't authenticate at all (no biometrics, no passcode, or restricted).
        case unavailable
    }

    public static var availableBiometry: Biometry {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            switch context.biometryType {
            case .faceID: return .faceID
            case .touchID: return .touchID
            case .opticID: return .opticID
            default: return .passcodeOnly
            }
        }
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) ? .passcodeOnly : .unavailable
    }

    /// True when the device can verify its owner (biometrics or passcode), so offering an app lock makes sense.
    public static var canLock: Bool { availableBiometry != .unavailable }

    public static func authenticate(reason: String) async -> Outcome {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return outcome(for: error)
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .success : .failed
        } catch {
            return outcome(for: error as NSError)
        }
    }

    static func outcome(for error: NSError?) -> Outcome {
        guard let error, error.domain == LAError.errorDomain else { return .unavailable }
        switch LAError.Code(rawValue: error.code) {
        case .userCancel?, .systemCancel?, .appCancel?, .userFallback?:
            return .cancelled
        case .authenticationFailed?:
            return .failed
        case .biometryLockout?:
            return .lockedOut
        case .passcodeNotSet?:
            return .passcodeNotSet
        case .biometryNotAvailable?, .biometryNotEnrolled?, .notInteractive?, .invalidContext?:
            return .unavailable
        default:
            return .failed
        }
    }
}
#endif
