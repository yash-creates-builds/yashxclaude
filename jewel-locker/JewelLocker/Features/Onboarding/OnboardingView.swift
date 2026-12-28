import SwiftUI
import SwiftData
import JewelCore
import VaultSecurity

/// Three calm pages: the journey strip → whose jewellery → privacy. Minimal typing (tap chips).
struct OnboardingView: View {
    @AppStorage(SettingsKey.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKey.appLockEnabled) private var lockEnabled = false
    @Environment(\.modelContext) private var modelContext
    @Environment(LockController.self) private var lock
    @State private var page = 0
    @State private var owners: Set<Relation> = [.me]

    private let ownerChoices: [Relation] = [.me, .mother, .wife, .husband, .daughter, .son, .grandmother, .motherInLaw, .sister, .daughterInLaw]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcome.tag(0)
                whose.tag(1)
                privacy.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(Motion.standard, value: page)

            pageDots.padding(.bottom, 14)

            HStack(spacing: 12) {
                if page > 0 {
                    Button("Back") { page -= 1 }
                        .buttonStyle(.outline(.large))
                        .frame(maxWidth: 120)
                }
                Button {
                    if page < 2 { page += 1 } else { finish() }
                } label: {
                    page < 2 ? Text("Continue") : Text("Open my locker")
                }
                .buttonStyle(.sindoor(.large))
                .accessibilityHint(Text("Page \(page + 1) of 3"))
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 24)
        }
        .background(Color.paper.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: page)
    }

    // MARK: Pages

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                SectionHeader(label: "Welcome", title: nil)
                    .pageStyle()
                    .padding(.top, 40)
                Text(verbatim: Brand.appName)
                    .font(JLFont.serif(52, .light, relativeTo: .largeTitle))
                    .foregroundStyle(.ink)
                    .pageStyle()
                Text("Store, check and value all your family's jewellery — in one private, beautiful vault.")
                    .font(JLFont.serif(22, .regular, italic: true, relativeTo: .title3))
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .pageStyle()

                MiniLabel(text: "How it works").pageStyle()
                JourneyStrip()
            }
        }
    }

    private var whose: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionHeader(label: "Family", title: "Whose jewellery is it?",
                              subtitle: "Tap everyone whose jewellery you look after. You can change names later.")
                    .padding(.top, 40)
                FlowLayout(spacing: 10) {
                    ForEach(ownerChoices) { relation in
                        Chip(title: relation.defaultName, isSelected: owners.contains(relation)) {
                            if owners.contains(relation) { owners.remove(relation) } else { owners.insert(relation) }
                        }
                    }
                }
                IllustrationView(illustration: .bangles)
                    .frame(width: 150, height: 120)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
            .pageStyle()
        }
    }

    private var privacy: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionHeader(label: "Privacy", title: "Yours alone",
                              subtitle: "No sign-up needed. Your pieces stay on this iPhone and, if you use iCloud, in your own iCloud so they come back on a new phone. We never see them.")
                    .padding(.top, 40)
                VStack(alignment: .leading, spacing: 14) {
                    privacyPoint("lock", "Lock the app with Face ID, Touch ID or your passcode")
                    privacyPoint("eye.slash", "Hide values with one tap when others are around")
                    privacyPoint("icloud", "Syncs through your own iCloud — you can turn this off in Settings")
                    privacyPoint("hand.raised", "No ads, no tracking")
                }
                .hairlineCard()

                if AppLock.canLock {
                    // Turning the lock on asks for Face ID / passcode first, so nobody locks themselves out by mistake.
                    Toggle(isOn: Binding(get: { lockEnabled }, set: { on in Task { _ = await lock.setEnabled(on) } })) {
                        Text(AppLock.availableBiometry.unlockLabel)
                            .font(.body)
                            .foregroundStyle(.ink)
                    }
                    .tint(.sindoor)
                    .hairlineCard()
                }
                IllustrationView(illustration: .lock)
                    .frame(width: 110, height: 110)
                    .frame(maxWidth: .infinity)
            }
            .pageStyle()
        }
    }

    private func privacyPoint(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3.weight(.light))
                .foregroundStyle(.sindoor)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
                .font(.body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index == page ? Color.sindoor : Color.goldHairline)
                    .frame(width: index == page ? 22 : 8, height: 3)
            }
        }
        .animation(Motion.standard, value: page)
        .accessibilityHidden(true)
    }

    private func finish() {
        let existing = (try? modelContext.fetchCount(FetchDescriptor<FamilyMember>())) ?? 0
        if existing == 0 {
            let chosen = ownerChoices.filter(owners.contains)
            for (index, relation) in (chosen.isEmpty ? [.me] : chosen).enumerated() {
                modelContext.insert(FamilyMember(name: relation.defaultName, relation: relation, sortOrder: index))
            }
            modelContext.saveOrLog("creating family members")
        }
        onboardingDone = true
    }
}

/// Simple wrapping layout for chips (iOS 16+ Layout).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
