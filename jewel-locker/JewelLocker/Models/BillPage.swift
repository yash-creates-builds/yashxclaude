import Foundation
import SwiftData

extension SchemaV1 {
    /// One scanned page of a bill (original image, kept as proof).
    @Model
    final class BillPage {
        var uuid: UUID = UUID()
        @Attribute(.externalStorage) var imageData: Data = Data()
        var order: Int = 0
        var item: JewelItem?

        init(imageData: Data, order: Int) {
            self.imageData = imageData
            self.order = order
        }
    }
}
