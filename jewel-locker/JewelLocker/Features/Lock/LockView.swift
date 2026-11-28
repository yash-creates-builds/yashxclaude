import SwiftUI
import JewelCore
import VaultSecurity

/// Face ID gate. Falls back to the phone passcode automatically.
struct LockView: View {
    var onUnlock: () -> Void
    @State private var failed = false
    @State private var isAuthenticating = false

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                IllustrationView(illustration: .lock)
                    .frame(width: 130, height: 130)
                Text(verbatim: Brand.appName)
                    .font(JLFont.serif(40, .regular, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                Text("Your locker is closed.")
                    .font(.body)
                    .foregroundStyle(.inkSoft)
                if failed {
                    Text("Couldn't confirm it's you. Please try again.")
                        .font(.footnote)
                        .foregroundStyle(.sindoor)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                Button {
                    Task { await unlock() }
                } label: {
                    Label("Open locker", systemImage: "faceid")
                }
                .buttonStyle(.sindoor(.large))
                .disabled(isAuthenticating)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 30)
            }
        }
        .task { await unlock() }
        .sensoryFeedback(.error, trigger: failed)
    }

    private func unlock() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        let ok = await AppLock.authenticate(reason: String(localized: "Open your jewellery locker"))
        isAuthenticating = false
        if ok {
            onUnlock()
        } else {
            failed = true
        }
    }
}
