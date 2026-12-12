import Combine
import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class PresetsViewModel: ObservableObject {
    @Published private(set) var presets: [Preset] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?
    @Published var newName = ""
    @Published var kind: PresetKind = .fullVisual

    private let container: DependencyContainer

    init(container: DependencyContainer) {
        self.container = container
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            presets = try await container.presetService.list()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func create() async {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await container.presetService.create(name: newName, kind: kind)
            newName = ""
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func apply(_ preset: Preset) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await container.presetService.apply(preset)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ preset: Preset) async {
        do {
            try await container.presetService.delete(id: preset.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct PresetsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: PresetsViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var applyCandidate: Preset?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: PresetsViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGDisclosureBanner(
                    "Presets capture local visual settings only. Applying one rewrites local profiles, gifts, levels and demo Stars presentation — never Telegram data.",
                    symbol: "square.stack.3d.up.fill"
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                createCard
                list
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Presets")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .confirmationDialog("Apply this preset?", isPresented: Binding(
            get: { applyCandidate != nil },
            set: { if !$0 { applyCandidate = nil } }
        ), titleVisibility: .visible) {
            Button("Apply locally") {
                if let preset = applyCandidate {
                    Task { await viewModel.apply(preset) }
                }
                applyCandidate = nil
            }
            Button("Cancel", role: .cancel) { applyCandidate = nil }
        } message: {
            Text("Existing local gifts and decorations may be replaced. Telegram is not changed.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Presets")
                .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
            Text("Save a visual setup and reapply it later.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var createCard: some View {
        TGCard {
            VStack(alignment: .leading, spacing: TGSpace.sm) {
                TGSectionHeader("Create from current visuals")
                TGInputField("Preset name", text: $viewModel.newName, prompt: "My visual set")
                Picker("Contents", selection: $viewModel.kind) {
                    ForEach(PresetKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                TGButton("Save preset", systemImage: "square.stack.3d.up", isLoading: viewModel.isWorking) {
                    Task { await viewModel.create() }
                }
                .disabled(viewModel.newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Saved presets", subtitle: "\(viewModel.presets.count) local presets")
            if viewModel.isLoading {
                TGLoadingState()
            } else if viewModel.presets.isEmpty {
                TGEmptyState(
                    symbol: "square.stack.3d.up",
                    title: "No presets",
                    message: "Create a preset to snapshot the current local profile, gifts and Stars."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.presets) { preset in
                        HStack(spacing: TGSpace.sm) {
                            Image(systemName: icon(for: preset.kind))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(themeManager.theme.accent)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(themeManager.theme.accent.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textPrimary)
                                Text("\(preset.kind.label) · \(preset.updatedAt.tgRelativeDescription)")
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            Spacer()
                            Button("Apply") { applyCandidate = preset }
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(themeManager.theme.accent)
                            Button(role: .destructive) {
                                Task { await viewModel.delete(preset) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                        }
                        .padding(.horizontal, TGSpace.sm)
                        .padding(.vertical, 9)
                        if preset.id != viewModel.presets.last?.id {
                            Divider().overlay(themeManager.theme.border.opacity(0.5)).padding(.leading, 50)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private func icon(for kind: PresetKind) -> String {
        switch kind {
        case .visualProfile: "person.crop.circle"
        case .giftCollection: "gift"
        case .starsBalance: "sparkles"
        case .fullVisual: "square.stack.3d.up"
        }
    }
}
