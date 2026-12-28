import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import VaultSecurity
import JewelCore

/// Password-protected (AES-GCM) backup file the user can save to Files, AirDrop or email to themselves.
extension UTType {
    /// Declared in Info.plist (UTExportedTypeDeclarations), so Files and AirDrop open it with this app.
    static let jewelChiefBackup = UTType(exportedAs: "com.jewelchief.backup", conformingTo: .data)
}

struct BackupView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var password = ""
    @State private var confirm = ""
    @State private var exportURL: URL?
    @State private var showImporter = false
    @State private var importData: Data?
    @State private var importPassword = ""
    @State private var message: String?
    @State private var isError = false
    @State private var isWorking = false

    private var canExport: Bool { password.count >= 6 && password == confirm }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SectionHeader(label: "Backup", title: "Keep a safe copy",
                              subtitle: "Your locker is saved into one file, locked with a password you choose. Keep the password safe — without it the file can't be opened.")

                VStack(alignment: .leading, spacing: 16) {
                    MiniLabel(text: "Make a backup")
                    SecureField("Password (at least 6 characters)", text: $password)
                        .textContentType(.newPassword)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { HairlineDivider() }
                    SecureField("Type it again", text: $confirm)
                        .textContentType(.newPassword)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { HairlineDivider() }
                    Button("Create backup file") { Task { await makeBackup() } }
                        .buttonStyle(.sindoor(.large))
                        .disabled(!canExport || isWorking)
                        .opacity(canExport ? 1 : 0.5)
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Save or send the backup file", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.outline(.large))
                    }
                }

                VStack(alignment: .leading, spacing: 16) {
                    MiniLabel(text: "Restore")
                    Text("Pieces already in your locker are kept. Only missing pieces are added.")
                        .font(.caption)
                        .foregroundStyle(.inkSoft)
                    if importData == nil {
                        Button("Choose backup file") { showImporter = true }
                            .buttonStyle(.outline(.large))
                    } else {
                        SecureField("Backup password", text: $importPassword)
                            .padding(.vertical, 8)
                            .overlay(alignment: .bottom) { HairlineDivider() }
                        Button("Restore") { restore() }
                            .buttonStyle(.sindoor(.large))
                            .disabled(importPassword.isEmpty || isWorking)
                    }
                }

                if isWorking { ProgressView().frame(maxWidth: .infinity) }
                if let message {
                    Label {
                        Text(verbatim: message)
                    } icon: {
                        Image(systemName: isError ? "exclamationmark.triangle" : "checkmark.circle")
                    }
                        .font(.subheadline)
                        .foregroundStyle(isError ? Color.sindoor : Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .pageStyle()
            .padding(.vertical, 8)
        }
        .background(Color.paper)
        .navigationTitle("Backup file")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.jewelChiefBackup, .data]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let data = await Task.detached(priority: .userInitiated) { () -> Data? in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return try? Data(contentsOf: url)
                }.value
                importData = data
                if data == nil { show(String(localized: "Couldn't open that file."), error: true) }
            }
        }
        .onDisappear(perform: removeExportFile)
    }

    private func show(_ text: String, error: Bool) {
        message = text
        isError = error
    }

    /// The decrypted-then-encrypted file holds private data: don't leave it in the temp folder.
    private func removeExportFile() {
        if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
        exportURL = nil
    }

    @MainActor
    private func makeBackup() async {
        isWorking = true
        message = nil
        defer { isWorking = false }
        removeExportFile()
        do {
            // Reading the models happens here (main actor); encoding and encryption run in the background.
            let archive = try BackupArchive.make(from: modelContext)
            let pass = password
            let stamp = Date.now.formatted(.iso8601.year().month().day())
            let name = "\(Brand.appName.replacingOccurrences(of: " ", with: ""))-backup-\(stamp).jlbackup"
            let url = try await Task.detached(priority: .userInitiated) {
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                let sealed = try BackupCrypto.encrypt(try encoder.encode(archive), password: pass)
                let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appending(path: name)
                try sealed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                return url
            }.value
            exportURL = url
            password = ""
            confirm = ""
            show(String(localized: "Backup ready. Save it to Files or send it to yourself."), error: false)
        } catch {
            show(String(localized: "Couldn't create the backup. Please try again."), error: true)
        }
    }

    @MainActor
    private func restore() {
        guard let data = importData else { return }
        isWorking = true
        let pass = importPassword
        Task {
            defer { isWorking = false }
            do {
                let archive = try await Task.detached(priority: .userInitiated) {
                    let plain = try BackupCrypto.decrypt(data, password: pass)
                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .iso8601
                    return try decoder.decode(BackupArchive.self, from: plain)
                }.value
                let added = try archive.restore(into: modelContext)
                show(String(localized: "Restored \(added) pieces."), error: false)
                importData = nil
                importPassword = ""
            } catch BackupCrypto.CryptoError.wrongPasswordOrDamaged {
                show(String(localized: "Wrong password, or the file is damaged."), error: true)
            } catch BackupCrypto.CryptoError.notABackup {
                show(String(localized: "This isn't a backup file from this app."), error: true)
            } catch BackupArchive.ArchiveError.newerVersion {
                show(String(localized: "This backup was made by a newer version of the app. Please update the app first."), error: true)
            } catch {
                show(String(localized: "Couldn't restore this backup."), error: true)
            }
        }
    }
}
