import Combine
import Foundation
import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class MessageArchiveViewModel: ObservableObject {
    @Published private(set) var messages: [ArchivedMessage] = []
    @Published private(set) var senders: [String] = []
    @Published private(set) var settings = ArchiveSettings()
    @Published private(set) var byteSize = 0
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    enum DateFilter: String, CaseIterable, Identifiable {
        case all, week, month, year
        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: "Any date"
            case .week: "Last 7 days"
            case .month: "Last 30 days"
            case .year: "Last year"
            }
        }
        var fromDate: Date? {
            switch self {
            case .all: nil
            case .week: Date().addingTimeInterval(-7 * 86_400)
            case .month: Date().addingTimeInterval(-30 * 86_400)
            case .year: Date().addingTimeInterval(-365 * 86_400)
            }
        }
    }

    @Published var searchText = ""
    @Published var senderFilter: String?
    @Published var kindFilter: AttachmentKind?
    @Published var dateFilter: DateFilter = .all
    @Published private(set) var exportURL: URL?

    private let container: DependencyContainer

    init(container: DependencyContainer) {
        self.container = container
    }

    var accountID: UUID {
        container.activeAccount.id
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            settings = try container.settings.archiveSettings()
            senders = try container.archiveRepository.distinctSenders(accountID: accountID)
            messages = try container.archiveRepository.messages(
                accountID: accountID,
                filter: ArchiveFilter(
                    searchText: searchText,
                    senderName: senderFilter,
                    fromDate: dateFilter.fromDate,
                    attachmentKind: kindFilter
                )
            )
            byteSize = try container.archiveRepository.byteSize(accountID: accountID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ message: ArchivedMessage) async {
        do {
            try container.archiveRepository.delete(id: message.id, accountID: accountID)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteAll() async {
        do {
            try container.archiveRepository.deleteAll(accountID: accountID)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveSettings(_ newSettings: ArchiveSettings) async {
        do {
            try container.settings.setArchiveSettings(newSettings)
            _ = try await container.archiveService.enforce(settings: newSettings, accountID: accountID)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func export() async {
        do {
            let payload = ArchiveExportDocument(
                exportedAt: Date(),
                messages: messages
            )
            let json = try JSONCoding.encode(payload, prettyPrinted: true)
            var entries: [BackupArchiveEntry] = [
                BackupArchiveEntry(
                    path: "README.txt",
                    data: Data("TG VISUAL local archive export. This file is not a Telegram backup and is not proof of ownership. Secret or protected content is never included.\n".utf8)
                ),
                BackupArchiveEntry(path: "archive.json", data: json)
            ]
            for message in messages {
                guard let assetID = message.mediaAssetID,
                      let asset = try? container.mediaAssets.asset(id: assetID),
                      let fileURL = try? container.mediaStorage.url(for: asset),
                      let fileData = try? Data(contentsOf: fileURL) else { continue }
                entries.append(BackupArchiveEntry(path: "media/\(asset.relativePath)", data: fileData))
            }
            let data = try BackupArchiveCodec.encode(entries: entries, password: nil)
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TGVisualArchive", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let filename = "TGVisual-archive-\(Int(Date().timeIntervalSince1970)).tgvarchive"
            let url = directory.appendingPathComponent(filename)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
            exportURL = url
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ArchiveExportDocument: Codable, Sendable {
    let exportedAt: Date
    let messages: [ArchivedMessage]
}

struct MessageArchiveView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: MessageArchiveViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showingSettingsSheet = false
    @State private var showDeleteAll = false
    @State private var showShare = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: MessageArchiveViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGDisclosureBanner(
                    "Archive only messages you explicitly save and Telegram permits to be saved. Secret chats, protected content and self-destructing messages are rejected.",
                    symbol: "archivebox.fill",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) { Task { await viewModel.load() } }
                }
                filters
                if viewModel.isLoading {
                    TGLoadingState("Opening local archive…")
                } else if viewModel.messages.isEmpty {
                    TGEmptyState(
                        symbol: "archivebox",
                        title: "Archive is empty",
                        message: "Open a real Telegram chat and choose “Archive loaded messages”. Only permitted messages are stored locally."
                    )
                } else {
                    messageList
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Message Archive")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        Task { await viewModel.export() }
                    } label: {
                        Label("Export archive", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showingSettingsSheet = true
                    } label: {
                        Label("Archive settings", systemImage: "gearshape")
                    }
                    Button(role: .destructive) {
                        showDeleteAll = true
                    } label: {
                        Label("Delete all archived data", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task { await viewModel.load() }
        .onChange(of: viewModel.exportURL) { url in
            if url != nil { showShare = true }
        }
        .sheet(isPresented: $showingSettingsSheet) {
            ArchiveSettingsView(settings: viewModel.settings) { newSettings in
                Task { await viewModel.saveSettings(newSettings) }
            }
            .environmentObject(themeManager)
        }
        .sheet(isPresented: $showShare) {
            if let url = viewModel.exportURL {
                ShareSheet(items: [url])
            }
        }
        .confirmationDialog("Delete all archived messages?", isPresented: $showDeleteAll, titleVisibility: .visible) {
            Button("Delete archive", role: .destructive) {
                Task { await viewModel.deleteAll() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes only the local message archive. Telegram messages are untouched.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Archive")
                    .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Spacer()
                TGPill("LOCAL")
            }
            Text("\(viewModel.messages.count) messages · \(ByteFormatting.string(viewModel.byteSize))")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var filters: some View {
        VStack(spacing: TGSpace.sm) {
            TGSearchField(text: $viewModel.searchText, prompt: "Search archived text")
                .onSubmit { Task { await viewModel.load() } }
            HStack(spacing: TGSpace.xs) {
                Menu {
                    Button("All senders") { viewModel.senderFilter = nil; Task { await viewModel.load() } }
                    ForEach(viewModel.senders, id: \.self) { sender in
                        Button(sender) { viewModel.senderFilter = sender; Task { await viewModel.load() } }
                    }
                } label: {
                    filterLabel(viewModel.senderFilter ?? "All senders")
                }
                Menu {
                    Button("All types") { viewModel.kindFilter = nil; Task { await viewModel.load() } }
                    ForEach(AttachmentKind.allCases) { kind in
                        Button(kind.label) { viewModel.kindFilter = kind; Task { await viewModel.load() } }
                    }
                } label: {
                    filterLabel(viewModel.kindFilter?.label ?? "All types")
                }
                Menu {
                    ForEach(MessageArchiveViewModel.DateFilter.allCases) { date in
                        Button(date.label) { viewModel.dateFilter = date; Task { await viewModel.load() } }
                    }
                } label: {
                    filterLabel(viewModel.dateFilter.label)
                }
                Button {
                    Task { await viewModel.load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(themeManager.theme.card))
                }
            }
        }
    }

    private func filterLabel(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .bold))
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .foregroundStyle(themeManager.theme.textSecondary)
        .padding(.horizontal, 11)
        .frame(height: 34)
        .background(Capsule().fill(themeManager.theme.card))
    }

    private var messageList: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.messages) { message in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(message.senderName)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(themeManager.theme.accent)
                        Text("·")
                            .foregroundStyle(themeManager.theme.textSecondary)
                        Text(message.chatTitle)
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                            .lineLimit(1)
                        Spacer()
                        Text(message.sentAt.tgRelativeDescription)
                            .font(.system(size: 9, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                    }
                    Text(message.text.isEmpty ? "[\(message.attachmentKind.label)]" : message.text)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(themeManager.theme.textPrimary)
                        .lineLimit(5)
                    HStack {
                        if message.attachmentKind != .none {
                            Label(message.attachmentKind.label, systemImage: "paperclip")
                                .font(.system(size: 9, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            Task { await viewModel.delete(message) }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, TGSpace.sm)
                .padding(.vertical, 10)
                if message.id != viewModel.messages.last?.id {
                    Divider().overlay(themeManager.theme.border.opacity(0.5))
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
    }
}

struct ArchiveSettingsView: View {
    @State private var settings: ArchiveSettings
    let onSave: (ArchiveSettings) -> Void
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss

    init(settings: ArchiveSettings, onSave: @escaping (ArchiveSettings) -> Void) {
        _settings = State(initialValue: settings)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Retention") {
                    Toggle("Archive enabled", isOn: $settings.isEnabled)
                    Picker("Keep messages for", selection: $settings.retentionDays) {
                        Text("Forever").tag(0)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                        Text("365 days").tag(365)
                        Text("3 years").tag(1_095)
                    }
                    Picker("Size limit", selection: $settings.maxBytes) {
                        Text("50 MB").tag(50 * 1_024 * 1_024)
                        Text("250 MB").tag(250 * 1_024 * 1_024)
                        Text("512 MB").tag(512 * 1_024 * 1_024)
                        Text("1 GB").tag(1_024 * 1_024 * 1_024)
                    }
                }
                Section {
                    Text("Changing retention or the size limit immediately removes the oldest local archive entries that exceed it. This never deletes Telegram messages.")
                        .font(.caption)
                }
            }
            .scrollContentBackground(.hidden)
            .background(themeManager.theme.background)
            .navigationTitle("Archive settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onSave(settings)
                        dismiss()
                    }
                }
            }
            .onAppear {
                settings.retentionDays = min(max(settings.retentionDays, 0), 3_650)
            }
        }
    }
}
