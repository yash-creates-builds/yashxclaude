import SwiftUI
import SwiftData
import AuthenticationServices

/// Settings → Your account: who is signed in, the iCloud backup, sign out and delete account.
struct AccountSection: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(SettingsKey.lastCloudBackup) private var lastBackup: Double = 0
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @Query private var items: [JewelItem]
    @State private var working = false
    @State private var message: String?
    @State private var confirmDelete = false
    @State private var confirmSignOut = false

    var body: some View {
        Section(header: SettingsHeader(text: "Your account")) {
            if account.isSignedIn {
                VStack(alignment: .leading, spacing: 4) {
                    SettingsLabel(title: "Signed in with Apple", symbol: "apple.logo")
                    if let name = account.firstName {
                        Text(verbatim: name).font(.caption).foregroundStyle(.inkSoft)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    SettingsLabel(title: "iCloud backup (encrypted)", symbol: "lock.icloud")
                    (lastBackup > 0 ? Text("Last backup: \(Formatters.relative(Date(timeIntervalSince1970: lastBackup)))") : Text("Not backed up yet"))
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                }
                Button { run { try await CloudBackup.backUp(context: modelContext); return String(localized: "Backed up.") } } label: {
                    SettingsLabel(title: "Back up now", symbol: "icloud.and.arrow.up")
                }
                Button {
                    run {
                        let added = try await CloudBackup.restore(into: modelContext)
                        return String(localized: "Restored \(added) pieces.")
                    }
                } label: {
                    SettingsLabel(title: "Restore from iCloud", symbol: "icloud.and.arrow.down")
                }
                Button { confirmSignOut = true } label: {
                    SettingsLabel(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right")
                }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Delete account", systemImage: "trash").foregroundStyle(.sindoor)
                }
            } else {
                Text("Sign in to back up your locker to iCloud, or to bring back a locker from another iPhone.")
                    .font(.caption)
                    .foregroundStyle(.inkSoft)
                SignInWithAppleButton(.signIn, onRequest: account.configure) { result in
                    if account.handle(result) {
                        run {
                            let added = try await CloudBackup.restore(into: modelContext)
                            return String(localized: "Restored \(added) pieces.")
                        }
                    }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 46)
            }
            if working { ProgressView() }
            if let message {
                Text(verbatim: message).font(.caption).foregroundStyle(.sindoor)
            }
        }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { account.signOut() }
        } message: {
            Text("Your locker stays on this iPhone. You'll be asked to sign in again to keep using it.")
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account and locker", role: .destructive) { Task { await deleteAccount() } }
        } message: {
            Text("This deletes your iCloud backup and everything in your locker on this iPhone. It can't be undone.")
        }
    }

    private func run(_ action: @escaping () async throws -> String) {
        working = true
        message = nil
        Task {
            do { message = try await action() } catch { message = error.localizedDescription }
            working = false
        }
    }

    /// Apple requires in-app account deletion: remove the iCloud backup, the key, the sign-in, and the local locker.
    private func deleteAccount() async {
        working = true
        await CloudBackup.deleteEverything()
        try? modelContext.delete(model: BillPage.self)
        try? modelContext.delete(model: JewelItem.self)
        try? modelContext.delete(model: FamilyMember.self)
        try? modelContext.delete(model: ValueSnapshot.self)
        try? modelContext.save()
        account.signOut()
        working = false
        onboardingDone = false
    }
}
