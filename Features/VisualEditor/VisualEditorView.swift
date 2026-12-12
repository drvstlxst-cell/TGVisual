import Combine
import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class VisualHistoryViewModel: ObservableObject {
    @Published private(set) var entries: [VisualHistoryEntry] = []
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    private let container: DependencyContainer

    init(container: DependencyContainer) {
        self.container = container
    }

    func load() async {
        let history = await container.visualDataManager.history
        entries = (try? await history.entries(limit: 30)) ?? []
        canUndo = await history.canUndo
        canRedo = await history.canRedo
    }

    func undo() async {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await container.visualDataManager.history.undo()
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func redo() async {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await container.visualDataManager.history.redo()
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clear() async {
        do {
            try await container.visualDataManager.history.clear()
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct VisualEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var historyViewModel: VisualHistoryViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var showReset = false
    @State private var showNewGift = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _historyViewModel = StateObject(wrappedValue: VisualHistoryViewModel(container: coordinator.container))
    }

    private let columns = [
        GridItem(.flexible(), spacing: TGSpace.sm),
        GridItem(.flexible(), spacing: TGSpace.sm)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGDisclosureBanner(
                    "Visual Editor modifies only the local display layer. It never sends profile, gift, Stars, Premium or level changes to Telegram.",
                    symbol: "paintbrush.pointed.fill",
                    tint: themeManager.theme.accent
                )
                LazyVGrid(columns: columns, spacing: TGSpace.sm) {
                    NavigationLink {
                        ProfileEditorView(coordinator: coordinator)
                    } label: {
                        tool("Profile", detail: "Name, bio, avatar", symbol: "person.crop.circle.badge.pencil", tint: themeManager.theme.accent)
                    }
                    .buttonStyle(TGPressButtonStyle())

                    Button { showNewGift = true } label: {
                        tool("Gift Editor", detail: "Cards and demo value", symbol: "gift.fill", tint: themeManager.theme.warning)
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        StarsEditorView(coordinator: coordinator)
                    } label: {
                        tool("Stars", detail: "Demo balance", symbol: "sparkles", tint: themeManager.theme.warning)
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        ThemeGalleryView(coordinator: coordinator)
                    } label: {
                        tool("Themes", detail: "Appearance engine", symbol: "paintpalette.fill", tint: Color(hex: "#7DB7FF"))
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        PresetsView(coordinator: coordinator)
                    } label: {
                        tool("Presets", detail: "Reusable visual sets", symbol: "square.stack.3d.up.fill", tint: themeManager.theme.success)
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        DemoStudioView(coordinator: coordinator)
                    } label: {
                        tool("Demo Studio", detail: "Fictional scenes", symbol: "rectangle.on.rectangle.angled", tint: themeManager.theme.danger)
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        MessageArchiveView(coordinator: coordinator)
                    } label: {
                        tool("Archive", detail: "Locally saved messages", symbol: "archivebox.fill", tint: Color(hex: "#C99A32"))
                    }
                    .buttonStyle(TGPressButtonStyle())

                    NavigationLink {
                        BackupView(coordinator: coordinator)
                    } label: {
                        tool("Backup", detail: "Export and restore", symbol: "externaldrive.fill", tint: Color(hex: "#86C5A6"))
                    }
                    .buttonStyle(TGPressButtonStyle())
                }
                history
                dangerZone
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Visual Editor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .task { await historyViewModel.load() }
        .sheet(isPresented: $showNewGift) {
            NavigationStack {
                GiftEditorView(coordinator: coordinator, gift: nil)
            }
            .environmentObject(themeManager)
            .environmentObject(coordinator.container)
        }
        .confirmationDialog("Reset all visual overrides?", isPresented: $showReset, titleVisibility: .visible) {
            Button("Reset visual data", role: .destructive) {
                Task {
                    try? await coordinator.container.visualDataManager.repository.resetVisualData()
                    await coordinator.container.visualDataManager.refreshAfterExternalReset()
                    await historyViewModel.load()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Profiles, gifts, demo Stars, badges, levels and visual history are removed. Telegram data and the message archive are untouched.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Visual Studio")
                    .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Spacer()
                TGPill("LOCAL")
            }
            Text("A separate layer for everything Telegram does not know about.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private func tool(_ title: String, detail: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(Circle().fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text(detail)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TGSpace.sm)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(themeManager.theme.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                TGSectionHeader("History", subtitle: "Undo and redo local edits")
                Button("Clear") {
                    Task { await historyViewModel.clear() }
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
            }
            if let error = historyViewModel.errorMessage {
                TGErrorBanner(error)
            }
            HStack(spacing: TGSpace.sm) {
                Button {
                    Task { await historyViewModel.undo() }
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TGSecondaryCompactStyle(theme: themeManager.theme))
                .disabled(!historyViewModel.canUndo)
                Button {
                    Task { await historyViewModel.redo() }
                } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TGSecondaryCompactStyle(theme: themeManager.theme))
                .disabled(!historyViewModel.canRedo)
            }
            if historyViewModel.entries.isEmpty {
                Text("No local visual edits yet.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(historyViewModel.entries.prefix(8)) { entry in
                        HStack(spacing: TGSpace.sm) {
                            Image(systemName: entry.operation == .create ? "plus" : entry.operation == .delete ? "trash" : "pencil")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(themeManager.theme.accent)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
                            Text(entry.summary.isEmpty ? entry.operation.rawValue : entry.summary)
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(themeManager.theme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(entry.createdAt.tgRelativeDescription)
                                .font(.system(size: 9, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                        }
                        .padding(.horizontal, TGSpace.sm)
                        .padding(.vertical, 7)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(themeManager.theme.card))
            }
        }
    }

    private var dangerZone: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Danger zone")
            TGButton("Reset visual data", systemImage: "arrow.counterclockwise", variant: .destructive) {
                showReset = true
            }
            Text("This cannot be undone. It removes only local visual data.")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .padding(.top, TGSpace.sm)
    }
}

private struct TGSecondaryCompactStyle: ButtonStyle {
    let theme: AppTheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(theme.textPrimary)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(theme.card))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
