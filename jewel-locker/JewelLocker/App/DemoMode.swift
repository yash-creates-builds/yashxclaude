import Foundation
import SwiftData
import JewelCore
import ValuationEngine

/// App Store screenshot mode. Only in Debug builds, and only when launched with `-JCDemo`:
/// opens an in-memory locker filled with sample family jewellery and jumps to the screen named
/// by `-JCScreen` (locker, person, item, billcheck, value, sell). Never touches the real locker.
enum DemoMode {
    #if DEBUG
    static let isOn = ProcessInfo.processInfo.arguments.contains("-JCDemo")
    #else
    static let isOn = false
    #endif

    static var screen: String { UserDefaults.standard.string(forKey: "JCScreen") ?? "locker" }

    static var initialTab: MainTabView.Tab {
        guard isOn else { return .locker }
        switch screen {
        case "value": return .netWorth
        case "sell": return .sell
        case "settings": return .settings
        default: return .locker
        }
    }

    /// The routes to open on the Locker tab for the chosen screen.
    @MainActor
    static func lockerPath(items: [JewelItem], members: [FamilyMember]) -> [LockerRoute] {
        guard isOn else { return [] }
        let necklace = items.first { $0.type == .necklace }
        let wife = members.first { $0.relation == .wife }
        switch screen {
        case "person": return wife.map { [.person(.member($0.persistentModelID))] } ?? []
        case "item": return necklace.map { [.item($0.persistentModelID)] } ?? []
        case "billcheck": return necklace.map { [.billCheck($0.persistentModelID)] } ?? []
        default: return []
        }
    }

    @MainActor
    static func openStore() -> Result<ModelContainer, Error> {
        do {
            let container = try LockerStore.makeContainer(inMemory: true)
            seed(container.mainContext)
            return .success(container)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Sample data (made up; no real people or shops)

    @MainActor
    private static func seed(_ context: ModelContext) {
        let me = FamilyMember(name: Relation.me.defaultName, relation: .me, sortOrder: 0)
        let mom = FamilyMember(name: Relation.mother.defaultName, relation: .mother, sortOrder: 1)
        let wife = FamilyMember(name: Relation.wife.defaultName, relation: .wife, sortOrder: 2)
        let daughter = FamilyMember(name: Relation.daughter.defaultName, relation: .daughter, sortOrder: 3)
        [me, mom, wife, daughter].forEach(context.insert)

        struct Bill { var date: String; var rate: Double; var making: Double; var jeweller: String; var huid: String; var number: String }
        func add(_ name: String, _ type: JewelleryType, _ purity: Purity, _ grams: Double,
                 owner: FamilyMember, bill: Bill? = nil, notes: String = "") {
            let item = JewelItem(name: name, type: type, purity: purity, netWeight: grams)
            item.owner = owner
            item.notes = notes
            if let bill {
                let gold = (grams * bill.rate).rounded()
                let making = (gold * bill.making / 100).rounded()
                let gst = ((gold + making) * 0.03).rounded()
                item.hasBill = true
                item.purchaseDate = ISO8601DateFormatter().date(from: bill.date + "T11:00:00+05:30")
                item.billRatePerGram = bill.rate
                item.billRateSource = .printedOnItem
                item.goldValue = gold
                item.makingCharges = making
                item.makingPercent = bill.making
                item.gstAmount = gst
                item.purchasePrice = gold + making + gst
                item.jeweller = bill.jeweller
                item.huid = bill.huid
                item.billNumber = bill.number
                item.billCustomerName = owner.name
                item.grossWeight = grams
            }
            context.insert(item)
        }

        add("Bridal necklace", .necklace, .k22, 38.6, owner: wife,
            bill: Bill(date: "2019-11-08", rate: 3390, making: 12, jeweller: "Sample Jewellers", huid: "AB12CD", number: "SJ-1184"))
        add("Mangalsutra", .mangalsutra, .k22, 14.2, owner: wife,
            bill: Bill(date: "2021-04-22", rate: 4600, making: 14, jeweller: "Sample Jewellers", huid: "KX45PQ", number: "SJ-2290"))
        add("Gold bangles (pair)", .bangle, .k22, 24.2, owner: mom, notes: "From Nani. No bill.")
        add("Jhumka earrings", .earrings, .k22, 8.4, owner: daughter,
            bill: Bill(date: "2022-10-21", rate: 4850, making: 15, jeweller: "Demo Gold House", huid: "TR78LM", number: "DG-0457"))
        add("Ring", .ring, .k18, 3.2, owner: daughter)
        add("Gold chain", .chain, .k22, 12.5, owner: me,
            bill: Bill(date: "2024-03-09", rate: 6100, making: 10, jeweller: "Demo Gold House", huid: "QW23ER", number: "DG-1612"))
        add("Gold coin 10 g", .coin, .k24, 10, owner: me,
            bill: Bill(date: "2023-11-10", rate: 6150, making: 2, jeweller: "Sample Jewellers", huid: "ZX90CV", number: "SJ-3301"))

        // A year of value history so the chart has a shape (sample 24K rates).
        try? context.save()
        let items = (try? context.fetch(FetchDescriptor<JewelItem>())) ?? []
        let inputs = items.map(\.valuationInput)
        let calendar = Calendar(identifier: .gregorian)
        let monthly: [Double] = [10400, 10650, 10900, 10800, 11300, 11550, 11450, 11900, 12200, 12100, 12500, 12800]
        for (i, rate) in monthly.enumerated() {
            guard let date = calendar.date(byAdding: .month, value: i - monthly.count, to: .now) else { continue }
            let total = ValuationEngine.summarize(inputs, rate24k: rate).totalValue
            context.insert(ValueSnapshot(dayKey: ValueSnapshot.key(for: date), date: date,
                                         totalValue: total, rate24k: rate, itemCount: items.count))
        }
        try? context.save()
    }
}
