import SwiftUI
import EntitlementService

/// Explains Locker Plus. No purchase screen in v1 (StoreKit comes in phase 2).
struct PlusInfoSheet: View {
    let feature: PlusFeature
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionHeader(label: "Locker Plus", title: title)
                    Text(message)
                        .font(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 12) {
                        bullet("Unlimited pieces")
                        bullet("Encrypted iCloud backup and restore")
                        bullet("Family Vault — share with family")
                        bullet("Unlimited proof PDFs and insurance reports")
                        bullet("Price alerts when your gold is worth more")
                    }
                    .hairlineCard()
                    Text("Right now everything in the app is free.")
                        .font(.footnote)
                        .foregroundStyle(.inkSoft)
                    Button("OK") { dismiss() }.buttonStyle(.sindoor(.large))
                }
                .pageStyle()
                .padding(.top, 8)
            }
            .background(Color.paper)
        }
        .presentationDetents([.medium, .large])
    }

    private var title: LocalizedStringKey {
        switch feature {
        case .unlimitedItems: "Room for every piece"
        case .iCloudBackup: "iCloud backup"
        case .familyVault: "Family Vault"
        case .unlimitedProofPDFs: "Unlimited proof PDFs"
        case .insuranceReport: "Insurance valuation report"
        case .priceAlerts: "Price alerts"
        }
    }

    private var message: LocalizedStringKey {
        switch feature {
        case .iCloudBackup, .familyVault, .priceAlerts:
            "This is coming soon. Until then, use the password-protected backup file in Settings."
        default:
            "This is part of Locker Plus."
        }
    }

    private func bullet(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkle").font(.system(size: 12, weight: .light)).foregroundStyle(.sindoor).padding(.top, 3)
            Text(text).font(.subheadline).foregroundStyle(.ink)
        }
    }
}
