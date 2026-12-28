import SwiftUI
import SwiftData
import CloudKit
import AuthenticationServices

/// Settings → iCloud and account: iCloud sync status, optional Sign in with Apple, delete all data.
struct AccountSection: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(SettingsKey.iCloudSync) private var syncOn = true
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @State private var iCloudStatus: CKAccountStatus?
    @State private var syncChanged = false
    @State private var confirmDelete = false
    @State private var confirmSignOut = false
    @State private var errorMessage: LocalizedStringKey?

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { syncOn }, set: { syncOn = $0; syncChanged = true })) {
                VStack(alignment: .leading, spacing: 4) {
                    SettingsLabel(title: "Sync with iCloud", symbol: "icloud")
                    statusText.font(.caption).foregroundStyle(.inkSoft)
                }
            }
            if syncChanged {
                Text("Close and reopen the app to apply this change.")
                    .font(.caption)
                    .foregroundStyle(.sindoor)
            }
        } header: {
            SettingsHeader(text: "iCloud")
        } footer: {
            Text("Your pieces, photos and bills are kept in your own iCloud, so they come back on a new iPhone. Only your Apple ID can see them — not us.")
        }
        .task {
            guard LockerStore.cloudKitAvailableInThisBuild else { return }
            iCloudStatus = try? await CKContainer(identifier: LockerStore.cloudContainerID).accountStatus()
        }

        Section {
            if account.isSignedIn {
                VStack(alignment: .leading, spacing: 4) {
                    SettingsLabel(title: "Signed in with Apple", symbol: "apple.logo")
                    if let name = account.firstName {
                        Text(verbatim: name).font(.caption).foregroundStyle(.inkSoft)
                    }
                }
                Button { confirmSignOut = true } label: {
                    SettingsLabel(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right")
                }
            } else {
                SignInWithAppleButton(.signIn, onRequest: account.configure) { result in
                    account.handle(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(minHeight: 46)
            }
        } header: {
            SettingsHeader(text: "Account (optional)")
        } footer: {
            Text("Signing in is optional and only shows your name in the app. Everything works without it.")
        }

        Section {
            Button(role: .destructive) { confirmDelete = true } label: {
                Label(account.isSignedIn ? "Delete account and all data" : "Delete all my data", systemImage: "trash")
                    .foregroundStyle(.sindoor)
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.sindoor)
            }
        }
        .confirmationDialog("Delete everything?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) { deleteEverything() }
        } message: {
            Text("This deletes every piece, photo and bill on this iPhone and, if iCloud sync is on, from your iCloud and your other devices. It can't be undone.")
        }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { account.signOut() }
        } message: {
            Text("Your locker stays as it is.")
        }
    }

    private var statusText: Text {
        guard syncOn else { return Text("Off — kept only on this iPhone") }
        switch iCloudStatus {
        case .available: return Text("On")
        case .noAccount: return Text("Sign in to iCloud in iPhone Settings to sync")
        case .restricted: return Text("iCloud is restricted on this iPhone")
        case .temporarilyUnavailable: return Text("iCloud is temporarily unavailable")
        default: return Text("Checking iCloud…")
        }
    }

    /// Apple requires an in-app way to delete the account and its data.
    private func deleteEverything() {
        do {
            // One by one (not a batch delete) so the deletions also reach iCloud.
            try modelContext.fetch(FetchDescriptor<BillPage>()).forEach(modelContext.delete)
            try modelContext.fetch(FetchDescriptor<JewelItem>()).forEach(modelContext.delete)
            try modelContext.fetch(FetchDescriptor<FamilyMember>()).forEach(modelContext.delete)
            try modelContext.fetch(FetchDescriptor<ValueSnapshot>()).forEach(modelContext.delete)
            try modelContext.save()
        } catch {
            errorMessage = "Couldn't delete everything. Please try again."
            return
        }
        account.signOut()
        for key in [SettingsKey.hideValues, SettingsKey.proofExportCount, SettingsKey.deductionPercent] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        ImageCache.shared.removeAll()
        onboardingDone = false
    }
}
