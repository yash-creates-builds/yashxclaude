#if canImport(LocalAuthentication)
import Foundation
import LocalAuthentication

/// Face ID / Touch ID lock, with the phone passcode as fallback (important for elders).
public enum AppLock {
    public enum Biometry: Sendable { case faceID, touchID, opticID, passcodeOnly, unavailable }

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

    public static var canLock: Bool { availableBiometry != .unavailable }

    /// Returns true when the person is verified (Face ID, Touch ID or passcode).
    public static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = nil
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
#endif
