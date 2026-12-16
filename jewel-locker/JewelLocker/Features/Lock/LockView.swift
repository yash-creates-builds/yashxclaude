import SwiftUI
import JewelCore
import VaultSecurity

/// The closed locker. Face ID / Touch ID, falling back to the phone passcode.
struct LockView: View {
    let controller: LockController

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                IllustrationView(illustration: .lock)
                    .frame(width: 130, height: 130)
                    .accessibilityHidden(true)
                Text(verbatim: Brand.appName)
                    .font(JLFont.serif(40, .regular, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Your locker is closed.")
                    .font(.body)
                    .foregroundStyle(.inkSoft)
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.sindoor)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Metrics.gutter)
                }
                Spacer()
                Button {
                    Task { await controller.unlock() }
                } label: {
                    Label("Open locker", systemImage: AppLock.availableBiometry.symbol)
                }
                .buttonStyle(.sindoor(.large))
                .disabled(controller.isAuthenticating)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 30)
            }
        }
        .sensoryFeedback(.error, trigger: controller.lastOutcome == .failed)
    }

    private var message: LocalizedStringKey? {
        switch controller.lastOutcome {
        case .failed: "Couldn't confirm it's you. Please try again."
        case .lockedOut: "Face ID is locked. Use your phone passcode."
        default: nil
        }
    }
}
