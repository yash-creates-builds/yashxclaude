import Foundation

/// The product name lives in ONE place: `APP_DISPLAY_NAME` in `project.yml`
/// (it becomes the bundle display name). Code reads it from here.
/// To rename the app, change `APP_DISPLAY_NAME` (and `fallbackName` below for tests / PDFs).
public enum Brand {
    public static let fallbackName = "Jewel Locker"

    public static var appName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? fallbackName
    }
}
