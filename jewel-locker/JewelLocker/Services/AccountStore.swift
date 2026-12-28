import Foundation
import Observation
import AuthenticationServices
import VaultSecurity

/// Optional Sign in with Apple. Nothing in the app needs it (iCloud sync uses the iPhone's own
/// iCloud account). We keep only Apple's anonymous user ID (in the Keychain) and the first name Apple
/// shares the first time, to greet the person. No email, no password, no server.
@Observable
@MainActor
final class AccountStore {
    private static let userKey = "appleUserID"
    private static let nameKey = "account.firstName"

    private(set) var userID: String?
    private(set) var firstName: String?

    var isSignedIn: Bool { userID != nil }

    init() {
        userID = Keychain.string(for: Self.userKey)
        firstName = UserDefaults.standard.string(forKey: Self.nameKey)
    }

    func configure(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName]
    }

    /// Returns true when the person is now signed in.
    @discardableResult
    func handle(_ result: Result<ASAuthorization, Error>) -> Bool {
        guard case .success(let authorization) = result,
              let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return false }
        try? Keychain.set(credential.user, for: Self.userKey)
        userID = credential.user
        if let given = credential.fullName?.givenName, !given.isEmpty {
            firstName = given
            UserDefaults.standard.set(given, forKey: Self.nameKey)
        }
        return true
    }

    /// If the person stopped using Sign in with Apple for this app (Settings → Apple ID), sign out here too.
    func refreshCredentialState() async {
        guard let userID else { return }
        let state: ASAuthorizationAppleIDProvider.CredentialState? = await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, error in
                continuation.resume(returning: error == nil ? state : nil)
            }
        }
        // Only an explicit "revoked" signs out — a lookup error (e.g. offline) must not.
        if state == .revoked { signOut() }
    }

    func signOut() {
        try? Keychain.delete(Self.userKey)
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
        userID = nil
        firstName = nil
    }
}
