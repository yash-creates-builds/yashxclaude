import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import VaultSecurity
import JewelCore

/// Password-protected (AES-GCM) backup file the user can save to Files, AirDrop or email to themselves.
struct BackupView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var password = ""
    @State private var confirm = ""
    @State private var exportURL: URL?
    @State private var showImporter = false
    @State private var importData: Data?
    @State private var importPassword = ""
    @State private var message: String?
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
                    Text(verbatim: message)
                        .font(.subheadline)
                        .foregroundStyle(.sindoor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .pageStyle()
            .padding(.vertical, 8)
        }
        .background(Color.paper)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            importData = try? Data(contentsOf: url)
            if importData == nil { message = String(localized: "Couldn't open that file.") }
        }
    }

    @MainActor
    private func makeBackup() async {
        isWorking = true
        message = nil
        defer { isWorking = false }
        do {
            let archive = try BackupArchive.make(from: modelContext)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let plain = try encoder.encode(archive)
            let pass = password
            // Key derivation is deliberately slow — keep it off the main thread.
            let sealed = try await Task.detached(priority: .userInitiated) {
                try BackupCrypto.encrypt(plain, password: pass)
            }.value
            let stamp = Date.now.formatted(.iso8601.year().month().day())
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(Brand.appName.replacingOccurrences(of: " ", with: ""))-backup-\(stamp).jlbackup")
            try sealed.write(to: url, options: [.atomic, .completeFileProtection])
            exportURL = url
            password = ""
            confirm = ""
            message = String(localized: "Backup ready. Save it to Files or send it to yourself.")
        } catch {
            message = String(localized: "Couldn't create the backup. Please try again.")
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
                let plain = try await Task.detached(priority: .userInitiated) {
                    try BackupCrypto.decrypt(data, password: pass)
                }.value
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                let archive = try decoder.decode(BackupArchive.self, from: plain)
                let added = try archive.restore(into: modelContext)
                message = String(localized: "Restored \(added) pieces.")
                importData = nil
                importPassword = ""
            } catch BackupCrypto.CryptoError.wrongPasswordOrDamaged {
                message = String(localized: "Wrong password, or the file is damaged.")
            } catch BackupCrypto.CryptoError.notABackup {
                message = String(localized: "This isn't a backup file from this app.")
            } catch {
                message = String(localized: "Couldn't restore this backup.")
            }
        }
    }
}
