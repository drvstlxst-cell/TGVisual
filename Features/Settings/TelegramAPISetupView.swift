import SwiftUI
import TGVisualConfig
import TGVisualCore
import TGVisualTelegram

struct TelegramAPISetupView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss

    @State private var apiID = ""
    @State private var apiHash = ""
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                Text("Telegram application credentials")
                    .font(.system(size: 24 * themeManager.fontScale, weight: .bold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)

                Text("Create an application at my.telegram.org/apps. The api_id and api_hash identify this client build. They are not your phone number or password and are stored in Keychain.")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                TGInputField("api_id", text: $apiID, prompt: "12345678")
                TGInputField("api_hash", text: $apiHash, prompt: "32-character hex hash", isSecure: true)

                if let errorMessage {
                    TGErrorBanner(errorMessage)
                }

                TGButton("Save and connect", systemImage: "paperplane.fill", isLoading: isSaving) {
                    isSaving = true
                    errorMessage = nil
                    do {
                        try coordinator.saveTelegramAPICredentials(apiID: apiID, apiHash: apiHash)
                        Task {
                            await coordinator.startTelegram()
                            isSaving = false
                            dismiss()
                        }
                    } catch {
                        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        isSaving = false
                    }
                }

                if !coordinator.container.hasTelegramCredentials {
                    Text("No credentials are stored yet. The local visual studio remains available.")
                        .font(.caption)
                        .foregroundStyle(themeManager.theme.textSecondary)
                }

                Spacer(minLength: TGSpace.xl)
            }
            .tgScreenPadding()
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(TGGradientBackground())
        .navigationTitle("Telegram API")
        .navigationBarTitleDisplayMode(.inline)
    }
}
