import Combine
import Foundation
import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class BackupViewModel: ObservableObject {
    @Published var includeArchive = true
    @Published var password = ""
    @Published private(set) var isWorking = false
    @Published private(set) var status: String?
    @Published var errorMessage: String?
    @Published private(set) var shareURL: URL?
    @Published private(set) var pendingBackupData: Data?

    private let container: DependencyContainer
    private let coordinator: AppCoordinator

    init(container: DependencyContainer, coordinator: AppCoordinator) {
        self.container = container
        self.coordinator = coordinator
    }

    func createBackup() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let data = try await container.backupService.createBackup(
                password: password.isEmpty ? nil : password,
                includeArchive: includeArchive
            )
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualBackups", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("TGVisual-\(Int(Date().timeIntervalSince1970)).tgvbackup")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            shareURL = url
            status = "Backup created (\(ByteFormatting.string(data.count)))."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func exportSettings() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let data = try await container.backupService.exportSettings()
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualBackups", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("TGVisual-settings-\(Int(Date().timeIntervalSince1970)).tgvsettings")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            shareURL = url
            status = "Settings exported (\(ByteFormatting.string(data.count)))."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func prepareRestore(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard data.count <= BackupService.maximumImportBytes else {
                throw AppError.backup("The selected backup is too large.")
            }
            pendingBackupData = data
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restorePending() async {
        guard let data = pendingBackupData else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let report = try await container.backupService.restoreBackup(data, password: password.isEmpty ? nil : password)
            pendingBackupData = nil
            await coordinator.container.visualDataManager.refreshAfterExternalReset()
            await coordinator.themeManager.bootstrap()
            status = "Restored \(report.restoredGifts) gifts, \(report.restoredDemoChats) demo chats, \(report.restoredArchiveMessages) archived messages and \(report.restoredMedia) media files."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importSettings(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        isWorking = true
        defer { isWorking = false }
        do {
            let data = try Data(contentsOf: url)
            try await container.backupService.importSettings(data)
            await coordinator.themeManager.bootstrap()
            status = "Settings imported."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearShare() {
        shareURL = nil
    }

    func cancelRestore() {
        pendingBackupData = nil
    }
}

struct BackupView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: BackupViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showBackupImporter = false
    @State private var showSettingsImporter = false
    @State private var showShare = false
    @State private var showRestoreConfirm = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: BackupViewModel(container: coordinator.container, coordinator: coordinator))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGDisclosureBanner(
                    "Backups never include Telegram authorization keys, session secrets, phone numbers, or Keychain data. Media files are stored as separate entries with SHA-256 checksums.",
                    symbol: "lock.doc.fill",
                    tint: themeManager.theme.success
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                if let status = viewModel.status {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(themeManager.theme.success)
                        .padding(TGSpace.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.success.opacity(0.1)))
                }
                exportCard
                importCard
                settingsCard
                TGDisclosureBanner(
                    "A full restore replaces local visual data, demo scenes and, if included, the message archive. Telegram itself is never modified.",
                    symbol: "arrow.triangle.2.circlepath",
                    tint: themeManager.theme.warning
                )
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                viewModel.prepareRestore(from: url)
                showRestoreConfirm = true
            } else if case .failure(let error) = result {
                viewModel.errorMessage = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $showSettingsImporter, allowedContentTypes: [.json, .data], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await viewModel.importSettings(from: url) }
            } else if case .failure(let error) = result {
                viewModel.errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showShare, onDismiss: { viewModel.clearShare() }) {
            if let url = viewModel.shareURL {
                ShareSheet(items: [url])
            }
        }
        .onChange(of: viewModel.shareURL) { url in
            showShare = url != nil
        }
        .confirmationDialog("Restore this backup?", isPresented: $showRestoreConfirm, titleVisibility: .visible) {
            Button("Restore locally", role: .destructive) {
                Task { await viewModel.restorePending() }
            }
            Button("Cancel", role: .cancel) { viewModel.cancelRestore() }
        } message: {
            Text("Existing local visual data may be replaced. This does not affect Telegram.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Backup & Restore")
                .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
            Text("Portable JSON + media, with optional AES-GCM encryption.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var exportCard: some View {
        TGCard {
            VStack(alignment: .leading, spacing: TGSpace.sm) {
                TGSectionHeader("Create backup")
                Toggle("Include message archive", isOn: $viewModel.includeArchive)
                    .tint(themeManager.theme.accent)
                    .font(.system(size: 13, design: .rounded))
                TGInputField("Passphrase (optional)", text: $viewModel.password, prompt: "Encrypt this backup", isSecure: true)
                Text("If set, the passphrase is required to restore. It is never stored in the archive or Keychain.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                TGButton(viewModel.password.isEmpty ? "Create backup" : "Create encrypted backup", systemImage: "externaldrive.badge.plus", isLoading: viewModel.isWorking) {
                    Task { await viewModel.createBackup() }
                }
            }
        }
    }

    private var importCard: some View {
        TGCard {
            VStack(alignment: .leading, spacing: TGSpace.sm) {
                TGSectionHeader("Restore")
                Text("Select a .tgvbackup produced by TG VISUAL. The manifest and every checksum are verified before anything is written.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                TGButton("Choose backup file", systemImage: "folder", variant: .secondary) {
                    showBackupImporter = true
                }
                if viewModel.pendingBackupData != nil {
                    Text("A backup is ready to restore.")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.warning)
                }
            }
        }
    }

    private var settingsCard: some View {
        TGCard {
            VStack(alignment: .leading, spacing: TGSpace.sm) {
                TGSectionHeader("Settings only", subtitle: "Themes and presets, no personal data")
                HStack(spacing: TGSpace.sm) {
                    TGButton("Export", systemImage: "square.and.arrow.up", variant: .secondary) {
                        Task { await viewModel.exportSettings() }
                    }
                    TGButton("Import", systemImage: "square.and.arrow.down", variant: .secondary) {
                        showSettingsImporter = true
                    }
                }
            }
        }
    }
}
