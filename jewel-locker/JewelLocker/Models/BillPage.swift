import Foundation
import SwiftData

/// One scanned page of a bill (original image, kept as proof).
@Model
final class BillPage {
    @Attribute(.unique) var uuid: UUID
    @Attribute(.externalStorage) var imageData: Data
    var order: Int
    var item: JewelItem?

    init(imageData: Data, order: Int) {
        uuid = UUID()
        self.imageData = imageData
        self.order = order
    }
}
