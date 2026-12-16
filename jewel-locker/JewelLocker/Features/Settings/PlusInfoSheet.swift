import SwiftUI
import EntitlementService

/// Shown only if the free-tier limit is switched on (it is off in v1). No purchase screen in v1.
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
        "This is part of Locker Plus, which isn't available yet. Everything you can see in the app is free."
    }
}
