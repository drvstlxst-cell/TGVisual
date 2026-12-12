import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

struct DemoChatPreviewView: View {
    let chat: DemoChat
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var container: DependencyContainer
    @State private var messages: [DemoMessage] = []
    @State private var errorMessage: String?
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var isExporting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                HStack {
                    Text("DEMO PREVIEW")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(themeManager.theme.warning)
                    TGDemoBadge()
                    Spacer()
                    Text("\(messages.count) messages")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
                TGDisclosureBanner(
                    "This conversation is fictional. The exported PNG contains a permanent DEMO watermark and is not evidence of a Telegram chat, payment, or ownership.",
                    symbol: "exclamationmark.triangle.fill",
                    tint: themeManager.theme.warning
                )
                if let errorMessage {
                    TGErrorBanner(errorMessage)
                }
                DemoCanvas(chat: chat, messages: messages)
                    .frame(maxWidth: 390)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(themeManager.theme.border, lineWidth: 1)
                    )
                    .frame(maxWidth: .infinity)
                HStack(spacing: TGSpace.sm) {
                    NavigationLink {
                        DemoChatEditorView(chat: chat, coordinator: coordinator)
                    } label: {
                        Label("Edit scene", systemImage: "pencil")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: TGSize.minimumTapTarget)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.card))
                            .foregroundStyle(themeManager.theme.textPrimary)
                    }
                    Button {
                        export()
                    } label: {
                        HStack {
                            if isExporting {
                                ProgressView().tint(themeManager.theme.buttonText)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                            }
                            Text("Export PNG")
                        }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: TGSize.minimumTapTarget)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.button))
                        .foregroundStyle(themeManager.theme.buttonText)
                    }
                    .disabled(isExporting)
                }
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task { await load() }
        }
        .sheet(isPresented: $showShare) {
            if let shareURL {
                ShareSheet(items: [shareURL])
            }
        }
    }

    private func load() async {
        do {
            messages = try await coordinator.container.visualDataManager.demoMessages(chatID: chat.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func export() {
        isExporting = true
        defer { isExporting = false }
        do {
            let canvas = DemoCanvas(chat: chat, messages: messages)
                .environmentObject(themeManager)
                .environmentObject(container)
            let url = try PreviewRenderer().writeTemporaryPNG(
                content: canvas,
                size: CGSize(width: 390, height: 760)
            )
            shareURL = url
            showShare = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DemoCanvas: View {
    let chat: DemoChat
    let messages: [DemoMessage]
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: TGSpace.sm) {
                TGAvatar(
                    initials: String(chat.title.prefix(2)),
                    size: 38,
                    seed: chat.id.uuidString,
                    showsDemoRing: true
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(themeManager.theme.textPrimary)
                    Text("DEMO CONVERSATION")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: "#D64545"))
                }
                Spacer()
                TGDemoBadge()
            }
            .padding(.horizontal, TGSpace.sm)
            .padding(.vertical, 10)
            .background(themeManager.theme.card)

            ScrollView {
                VStack(spacing: 7) {
                    Text("This is a local demonstration. No Telegram account is involved.")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 6)
                    ForEach(messages.prefix(8)) { message in
                        HStack {
                            if message.isOutgoing { Spacer(minLength: 38) }
                            VStack(alignment: .leading, spacing: 4) {
                                if !message.isOutgoing {
                                    Text(message.senderName)
                                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                                        .foregroundStyle(themeManager.theme.accent)
                                }
                                if let mediaID = message.attachmentMediaID {
                                    LocalMediaView(mediaAssetID: mediaID, fallbackSymbol: "photo")
                                        .frame(height: 110)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                } else if message.attachmentKind != .none {
                                    Label(message.attachmentKind.label, systemImage: "paperclip")
                                        .font(.system(size: 10, design: .rounded))
                                        .foregroundStyle(themeManager.theme.textSecondary)
                                }
                                if !message.text.isEmpty {
                                    Text(message.text)
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(themeManager.theme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(message.sentAt.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 8, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(message.isOutgoing ? themeManager.theme.messageOutgoing : themeManager.theme.messageIncoming)
                            )
                            if !message.isOutgoing { Spacer(minLength: 38) }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .background(themeManager.theme.background)

            HStack {
                Text("DEMO · TG VISUAL")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: "#C93030")))
                Spacer()
            }
            .padding(10)
            .background(themeManager.theme.card)
        }
        .background(themeManager.theme.background)
        .environment(\.colorScheme, .dark)
    }
}
