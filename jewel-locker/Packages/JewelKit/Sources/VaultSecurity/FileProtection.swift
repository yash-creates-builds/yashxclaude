import Foundation

/// Applies iOS Data Protection to the app's storage folder and everything already in it.
///
/// Note: SwiftData + CloudKit sync needs the store to be readable in the background, so the app relies on the
/// system default (`completeUntilFirstUserAuthentication`) instead of calling this. Kept for callers that want
/// stronger protection for files they manage themselves.
public enum FileProtection {
    public struct Failure: Error, Sendable {
        public let path: String
        public let underlying: String
    }

    /// Protects Application Support and every existing file in it. Returns the paths that couldn't be protected
    /// (empty = success). Throws only if the folder itself can't be created.
    @discardableResult
    public static func protectApplicationSupport(
        _ level: FileProtectionType = .completeUnlessOpen
    ) throws -> [Failure] {
        #if os(iOS)
        let manager = FileManager.default
        guard let folder = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return [] }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var failures: [Failure] = []
        func protect(_ url: URL) {
            do {
                try manager.setAttributes([.protectionKey: level], ofItemAtPath: url.path)
            } catch {
                failures.append(Failure(path: url.path, underlying: String(describing: error)))
            }
        }
        protect(folder)
        if let enumerator = manager.enumerator(at: folder, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator { protect(url) }
        }
        return failures
        #else
        return []
        #endif
    }
}
