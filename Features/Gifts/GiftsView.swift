import SwiftUI
import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class GiftsViewModel: ObservableObject {
    @Published private(set) var gifts: [VisualGift] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published var searchText = ""
    @Published var rarity: GiftRarity?

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
    }

    var filtered: [VisualGift] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return gifts.filter { gift in
            (rarity == nil || gift.rarity == rarity)
                && (query.isEmpty
                    || gift.title.localizedCaseInsensitiveContains(query)
                    || gift.collection.localizedCaseInsensitiveContains(query))
        }
    }

    var totalDemoValue: Int {
        gifts.reduce(0) { $0 + $1.demoValue * max(1, $1.quantity) }
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            gifts = try await container.visualDataManager.gifts()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ gift: VisualGift) async {
        do {
            try await container.visualDataManager.deleteGift(gift)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@MainActor
final class GiftEditorViewModel: ObservableObject {
    @Published var gift: VisualGift
    @Published private(set) var mediaAsset: MediaAsset?
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    @Published private(set) var didSave = false

    private let container: DependencyContainer
    let isNew: Bool

    init(container: DependencyContainer, gift: VisualGift?) {
        self.container = container
        self.isNew = gift == nil
        self.gift = gift ?? VisualGift(
            accountID: container.activeAccount.id,
            title: "",
            collection: "Studio Samples",
            rarity: .common,
            demoValue: 0,
            quantity: 1,
            sortOrder: 0
        )
        if let id = self.gift.mediaAssetID {
            self.mediaAsset = try? container.mediaAssets.asset(id: id)
        }
    }

    var mediaURL: URL? {
        guard let mediaAsset else { return nil }
        return try? container.mediaStorage.url(for: mediaAsset)
    }

    func importMedia(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let asset = try await container.visualDataManager.importMedia(at: url)
            mediaAsset = asset
            gift.mediaAssetID = asset.id
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeMedia() {
        mediaAsset = nil
        gift.mediaAssetID = nil
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            gift.sourceType = .demoObject
            _ = try await container.visualDataManager.saveGift(gift)
            didSave = true
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func delete() async -> Bool {
        do {
            try await container.visualDataManager.deleteGift(gift)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct GiftsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: GiftsViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var appState: AppState
    @State private var editingGift: VisualGift?
    @State private var showingNewEditor = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: GiftsViewModel(container: coordinator.container))
    }

    private let columns = [
        GridItem(.flexible(), spacing: TGSpace.sm),
        GridItem(.flexible(), spacing: TGSpace.sm)
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: TGSpace.md) {
                header
                TGSearchField(text: $viewModel.searchText, prompt: "Search gifts and collections")
                rarityFilters
                TGDisclosureBanner(
                    "Every gift in this gallery is a local demonstration object. It is not a Telegram gift, does not exist on your account, and has no monetary value.",
                    symbol: "gift.fill",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error) { Task { await viewModel.load() } }
                }
                if viewModel.isLoading && viewModel.gifts.isEmpty {
                    TGLoadingState("Loading local gifts…")
                } else if viewModel.filtered.isEmpty {
                    TGEmptyState(
                        symbol: "gift",
                        title: "No demonstration gifts",
                        message: "Create a card, import an image or animation, and keep it clearly marked DEMO.",
                        actionTitle: "Create gift"
                    ) {
                        showingNewEditor = true
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: TGSpace.sm) {
                        ForEach(viewModel.filtered) { gift in
                            Button {
                                editingGift = gift
                            } label: {
                                GiftCard(gift: gift)
                            }
                            .buttonStyle(TGPressButtonStyle())
                            .contextMenu {
                                Button {
                                    editingGift = gift
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    Task { await viewModel.delete(gift) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .tgScreenPadding()
            .padding(.top, TGSpace.sm)
            .padding(.bottom, TGSpace.xxl)
        }
        .tgHideScrollBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadIfNeeded() }
        .refreshable { await viewModel.load() }
        .sheet(item: $editingGift, onDismiss: { Task { await viewModel.load() } }) { gift in
            NavigationStack {
                GiftEditorView(coordinator: coordinator, gift: gift)
            }
            .environmentObject(themeManager)
            .environmentObject(appState)
            .environmentObject(coordinator.container)
        }
        .sheet(isPresented: $showingNewEditor, onDismiss: { Task { await viewModel.load() } }) {
            NavigationStack {
                GiftEditorView(coordinator: coordinator, gift: nil)
            }
            .environmentObject(themeManager)
            .environmentObject(appState)
            .environmentObject(coordinator.container)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Gifts")
                    .font(.system(size: 32 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text("\(viewModel.gifts.count) local cards · \(viewModel.totalDemoValue) demo value")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Spacer()
            Button {
                showingNewEditor = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(themeManager.theme.buttonText)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(themeManager.theme.button))
            }
            .accessibilityLabel("Create demonstration gift")
        }
    }

    private var rarityFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: TGSpace.xs) {
                filterChip(nil, label: "All")
                ForEach(GiftRarity.allCases) { rarity in
                    filterChip(rarity, label: rarity.label)
                }
            }
        }
    }

    private func filterChip(_ rarity: GiftRarity?, label: String) -> some View {
        Button {
            viewModel.rarity = rarity
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .foregroundStyle(viewModel.rarity == rarity ? themeManager.theme.buttonText : themeManager.theme.textSecondary)
                .background(Capsule().fill(viewModel.rarity == rarity ? themeManager.theme.button : themeManager.theme.card))
        }
        .buttonStyle(.plain)
    }
}

struct GiftCard: View {
    let gift: VisualGift
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                LocalMediaView(mediaAssetID: gift.mediaAssetID, fallbackSymbol: "gift.fill")
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                TGDemoBadge(compact: true)
                    .padding(8)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(gift.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                    .lineLimit(1)
                Text(gift.collection)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .lineLimit(1)
                HStack {
                    Text(gift.rarity.label)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(rarityColor)
                    Spacer()
                    Text("\(gift.demoValue) ★")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
            .padding(10)
        }
        .background(themeManager.theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(themeManager.theme.border.opacity(0.7), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("DEMO gift \(gift.title), \(gift.rarity.label), \(gift.demoValue) demonstration stars")
    }

    private var rarityColor: Color {
        switch gift.rarity {
        case .common: themeManager.theme.textSecondary
        case .uncommon: themeManager.theme.success
        case .rare: Color(hex: "#6CA8FF")
        case .epic: Color(hex: "#C28CFF")
        case .legendary: themeManager.theme.warning
        case .unique: themeManager.theme.danger
        }
    }
}
