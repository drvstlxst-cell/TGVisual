import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine
import UniformTypeIdentifiers

struct DemoProfileEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var profile: DemoProfile
    @State private var avatarAsset: MediaAsset?
    @State private var showImporter = false
    @State private var errorMessage: String?
    @State private var isSaving = false
    private let isNew: Bool

    init(coordinator: AppCoordinator, profile: DemoProfile?) {
        self.coordinator = coordinator
        self.isNew = profile == nil
        let base = profile ?? DemoProfile(
            accountID: coordinator.container.activeAccount.id,
            displayName: "Avery Demo",
            username: "avery_demo",
            bio: "Demonstration profile"
        )
        _profile = State(initialValue: base)
        if let id = base.avatarMediaID {
            _avatarAsset = State(initialValue: try? coordinator.container.mediaAssets.asset(id: id))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                TGDisclosureBanner(
                    "This profile is fictional and exists only on this device. It is never sent to Telegram and cannot be made a real account.",
                    symbol: "person.crop.circle.badge.exclamationmark",
                    tint: themeManager.theme.warning
                )
                if let errorMessage {
                    TGErrorBanner(errorMessage)
                }
                HStack(spacing: TGSpace.md) {
                    if let assetID = profile.avatarMediaID {
                        LocalMediaView(mediaAssetID: assetID, fallbackSymbol: "person.crop.circle")
                            .frame(width: 76, height: 76)
                            .clipShape(Circle())
                    } else {
                        TGAvatar(initials: String(profile.displayName.prefix(2)), size: 76, seed: profile.id.uuidString, showsDemoRing: true)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        TGDemoBadge()
                        Button("Choose avatar") { showImporter = true }
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(themeManager.theme.accent)
                        if avatarAsset != nil {
                            Button("Remove avatar") {
                                avatarAsset = nil
                                profile.avatarMediaID = nil
                            }
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(themeManager.theme.danger)
                        }
                    }
                }
                TGInputField("Display name", text: $profile.displayName, prompt: "Avery Demo")
                TGInputField("Username", text: $profile.username, prompt: "avery_demo")
                TGInputField("Bio", text: $profile.bio, prompt: "Demonstration profile")
                Toggle("Visual Premium", isOn: $profile.showsPremium)
                    .tint(themeManager.theme.accent)
                Stepper("Level \(profile.level)", value: $profile.level, in: 1...999)
                    .tint(themeManager.theme.accent)
                TGInputField("Badge", text: $profile.badgeText, prompt: "DEMO")
                Text("The DEMO badge and watermark are mandatory and are not editable.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle(isNew ? "New demo profile" : "Edit demo profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isSaving ? "Saving…" : "Save") {
                    Task { await save() }
                }
                .disabled(isSaving)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            Task { await importAvatar(url) }
        }
    }

    private func importAvatar(_ url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let asset = try await coordinator.container.visualDataManager.importMedia(at: url)
            avatarAsset = asset
            profile.avatarMediaID = asset.id
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            profile.sourceType = .demoObject
            _ = try await coordinator.container.visualDataManager.saveDemoProfile(profile)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
