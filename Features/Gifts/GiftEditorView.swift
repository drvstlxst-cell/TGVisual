import SwiftUI
import TGVisualCore
import TGVisualData
import UniformTypeIdentifiers

struct GiftEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: GiftEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var showImporter = false
    @State private var showDeleteConfirm = false

    init(coordinator: AppCoordinator, gift: VisualGift?) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: GiftEditorViewModel(container: coordinator.container, gift: gift))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                preview
                TGDisclosureBanner(
                    "This is a demonstration gift editor. Saving does not create a real Telegram gift, transfer value, or contact Telegram.",
                    symbol: "exclamationmark.triangle.fill",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                details
                appearance
                if !viewModel.isNew {
                    deleteButton
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle(viewModel.isNew ? "New demo gift" : "Edit demo gift")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(viewModel.isSaving ? "Saving…" : "Save") {
                    Task {
                        if await viewModel.save() { dismiss() }
                    }
                }
                .disabled(viewModel.isSaving || viewModel.gift.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.image, .movie],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await viewModel.importMedia(from: url) }
            case .failure(let error):
                viewModel.errorMessage = error.localizedDescription
            }
        }
        .confirmationDialog("Delete this demo gift?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    if await viewModel.delete() { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: TGSpace.xs) {
            HStack {
                Text("Preview")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                Spacer()
                TGDemoBadge()
            }
            ZStack(alignment: .topTrailing) {
                LocalMediaView(
                    mediaAssetID: viewModel.gift.mediaAssetID,
                    fallbackSymbol: "gift.fill"
                )
                .frame(height: 210)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                TGDemoBadge().padding(10)
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.gift.title.isEmpty ? "Untitled demo gift" : viewModel.gift.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textPrimary)
                    Text("\(viewModel.gift.collection) · \(viewModel.gift.rarity.label)")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
                Spacer()
                Text("\(viewModel.gift.demoValue) ★")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.warning)
            }
            .padding(.top, 4)
            Text("Demonstration value only — not Telegram Stars and not a payment.")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Details")
            TGInputField("Title", text: $viewModel.gift.title, prompt: "Demo gift")
            TGInputField("Description", text: $viewModel.gift.description, prompt: "What this demonstration card shows")
            TGInputField("Collection", text: $viewModel.gift.collection, prompt: "Studio Samples")
            HStack {
                Text("Rarity")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                Spacer()
                Picker("Rarity", selection: $viewModel.gift.rarity) {
                    ForEach(GiftRarity.allCases) { rarity in
                        Text(rarity.label).tag(rarity)
                    }
                }
                .pickerStyle(.menu)
                .tint(themeManager.theme.accent)
            }
            .padding(.horizontal, TGSpace.sm)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
            HStack(spacing: TGSpace.sm) {
                numericField("Demo value", value: $viewModel.gift.demoValue)
                numericField("Quantity", value: $viewModel.gift.quantity)
            }
            numericField("Sort order", value: $viewModel.gift.sortOrder)
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Media", subtitle: "PNG, JPEG, WebP, GIF, HEIC, MP4/MOV")
            HStack(spacing: TGSpace.sm) {
                Button {
                    showImporter = true
                } label: {
                    Label("Import image or video", systemImage: "photo.badge.plus")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: TGSize.minimumTapTarget)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                }
                .foregroundStyle(themeManager.theme.accent)
                if viewModel.mediaAsset != nil {
                    Button(role: .destructive) {
                        viewModel.removeMedia()
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: TGSize.minimumTapTarget, height: TGSize.minimumTapTarget)
                            .background(Circle().fill(themeManager.theme.danger.opacity(0.15)))
                    }
                    .foregroundStyle(themeManager.theme.danger)
                }
            }
            if let asset = viewModel.mediaAsset {
                TGInfoRow("File size", value: ByteFormatting.string(asset.byteSize), monospaced: true)
                TGInfoRow("Type", value: asset.kind.label)
                TGInfoRow("Checksum", value: String(asset.sha256.prefix(16)) + "…", monospaced: true)
            }
            Text("Imported files are size-limited, signature-checked, and stored only in the app's local media directory.")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
    }

    private var deleteButton: some View {
        TGButton("Delete demo gift", systemImage: "trash", variant: .destructive) {
            showDeleteConfirm = true
        }
        .padding(.top, TGSpace.sm)
    }

    private func numericField(_ label: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .font(.system(size: 15, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
                .padding(.horizontal, TGSpace.sm)
                .frame(minHeight: 46)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
        }
    }
}
