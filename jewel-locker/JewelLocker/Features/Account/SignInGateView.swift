import SwiftUI
import SwiftData
import AuthenticationServices

/// Shown once the first piece is saved: sign in with Apple so the locker is backed up (encrypted)
/// to the user's own iCloud and comes back on a new iPhone. Required to keep using the app.
struct SignInGateView: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var stage: Stage = .ask
    @State private var message: String?
    @State private var foundBackup: CloudBackup.Info?

    enum Stage { case ask, working, offerRestore, done }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SectionHeader(label: "Your account", title: "Keep your locker safe",
                                  subtitle: "Sign in with Apple to back up your locker to your own iCloud. If you change or lose your iPhone, it comes back.")
                        .padding(.top, 40)

                    VStack(alignment: .leading, spacing: 14) {
                        point("lock.icloud", "Backed up to your iCloud, encrypted — only your devices can open it")
                        point("person.crop.circle.badge.checkmark", "No password. We never see your email or your jewellery")
                        point("iphone.and.arrow.forward", "Restore everything on a new iPhone in one tap")
                    }
                    .hairlineCard()

                    IllustrationView(illustration: .lock)
                        .frame(width: 110, height: 110)
                        .frame(maxWidth: .infinity)

                    switch stage {
                    case .ask:
                        SignInWithAppleButton(.continue, onRequest: account.configure) { result in
                            if account.handle(result) { Task { await afterSignIn() } }
                            else if case .failure(let error) = result,
                                    (error as? ASAuthorizationError)?.code != .canceled {
                                message = String(localized: "Couldn't sign in. Please try again.")
                            }
                        }
                        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.corner))
                    case .working:
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Backing up your locker…").foregroundStyle(.ink)
                        }
                        .frame(maxWidth: .infinity)
                    case .offerRestore:
                        if let foundBackup {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("We found a backup from \(Formatters.day(foundBackup.date)) with \(foundBackup.itemCount) pieces.")
                                    .foregroundStyle(.ink)
                                Button("Bring those pieces back") { Task { await restore() } }
                                    .buttonStyle(.sindoor(.large))
                                Button("Not now") { Task { await backUpThenFinish() } }
                                    .buttonStyle(.outline(.large))
                            }
                        }
                    case .done:
                        EmptyView()
                    }

                    if let message {
                        Text(verbatim: message).font(.footnote).foregroundStyle(.sindoor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .pageStyle()
                .padding(.bottom, 40)
            }
        }
        .interactiveDismissDisabled()
    }

    private func point(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.sindoor)
                .frame(width: 26)
            Text(text).font(.body).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// After signing in: offer to bring back an older backup (new phone), otherwise back up now.
    private func afterSignIn() async {
        stage = .working
        if let backup = try? await CloudBackup.latest(), backup.itemCount > 0 {
            foundBackup = backup
            stage = .offerRestore
            return
        }
        await backUpThenFinish()
    }

    private func restore() async {
        stage = .working
        do {
            _ = try await CloudBackup.restore(into: modelContext)
        } catch {
            message = error.localizedDescription
        }
        await backUpThenFinish()
    }

    private func backUpThenFinish() async {
        stage = .working
        do {
            try await CloudBackup.backUp(context: modelContext)
        } catch {
            // Signed in is what matters here; the backup retries when the app goes to the background.
            message = error.localizedDescription
        }
        stage = .done
        if message == nil {
            dismiss()
        } else {
            // Show why the backup didn't happen for a moment, then carry on — signing in is what's required.
            try? await Task.sleep(for: .seconds(3))
            dismiss()
        }
    }
}
