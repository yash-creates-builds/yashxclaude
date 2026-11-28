import Foundation

/// Applies iOS Data Protection to the app's storage folder, so the database and photos
/// are encrypted by the system while the phone is locked.
public enum FileProtection {
    public static func protectApplicationSupport() {
        #if os(iOS)
        let manager = FileManager.default
        guard let folder = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try? manager.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: folder.path)
        #endif
    }
}
