import Foundation
import SwiftData

/// The saved-data layout, version 1.
///
/// Every model lives inside a `VersionedSchema` so future releases can migrate saved data safely
/// (add `SchemaV2` + a `MigrationStage` to `LockerMigrationPlan`; never edit V1 once shipped).
///
/// The models follow Apple's rules for iCloud (CloudKit) sync: no unique constraints, every stored
/// property has a default value or is optional, and every relationship is optional with an inverse.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [JewelItem.self, FamilyMember.self, BillPage.self, ValueSnapshot.self]
    }
}

typealias JewelItem = SchemaV1.JewelItem
typealias FamilyMember = SchemaV1.FamilyMember
typealias BillPage = SchemaV1.BillPage
typealias ValueSnapshot = SchemaV1.ValueSnapshot

enum LockerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
