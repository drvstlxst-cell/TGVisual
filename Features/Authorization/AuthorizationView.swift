import SwiftUI
import TGVisualCore
import TGVisualTelegram

struct AuthorizationView: View {
    @ObservedObject var coordinator: AppCoordinator
    @EnvironmentObject private var session: TelegramSessionManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: ThemeManager

    @State private var phone = ""
    @State private var code = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case phone, code, password
    }

    var body: some View {
        ZStack {
            TGGradientBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: TGSpace.lg) {
                    header
                    statusCard
                    form
                    if let error = session.errorMessage ?? appState.banner {
                        TGErrorBanner(error) {
                            session.clearError()
                            appState.clearBanner()
                        }
                    }
                    footer
                }
                .tgScreenPadding()
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.vertical, TGSpace.xl)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if case .waitPhoneNumber = session.state { focusedField = .phone }
            if case .waitCode = session.state { focusedField = .code }
            if case .waitPassword = session.state { focusedField = .password }
        }
        .onChange(of: session.state) { newState in
            switch newState {
            case .waitPhoneNumber, .closed:
                focusedField = .phone
            case .waitCode:
                focusedField = .code
            case .waitPassword:
                focusedField = .password
            default:
                focusedField = nil
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(themeManager.theme.accent)
                Text("Telegram authorization")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(themeManager.theme.textSecondary)
                Spacer()
                TGPill(session.connection.label)
            }
            Text(headline)
                .font(.system(size: 30 * themeManager.fontScale, weight: .bold, design: .rounded))
                .foregroundStyle(themeManager.theme.textPrimary)
            Text(subheadline)
                .font(.system(size: 15 * themeManager.fontScale, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headline: String {
        switch session.authorizationStep {
        case .phoneNumber: "Enter your number"
        case .code: "Check your Telegram"
        case .password: "Two-step verification"
        case .registrationUnsupported: "Registration is not supported"
        case .unavailable: "Telegram is unavailable"
        case .failed: "Authorization failed"
        case .complete: "Connected"
        case .configuring, .loggingOut: "Connecting to Telegram"
        }
    }

    private var subheadline: String {
        switch session.authorizationStep {
        case .phoneNumber:
            "Use the international format. TG VISUAL sends the number directly to Telegram through TDLib."
        case .code:
            if case .waitCode(let info) = session.state, !info.phoneNumber.isEmpty {
                "Enter the code Telegram sent to \(TelegramAuthorization.redactedPhone(info.phoneNumber))."
            } else {
                "Enter the code Telegram sent to your account."
            }
        case .password:
            "Your account has a cloud password. It is handled in memory and never stored by TG VISUAL."
        case .registrationUnsupported:
            "TDLib requires account registration before this client can continue. Create the account in an official Telegram app, then sign in here."
        case .unavailable(let message):
            message
        case .failed(let message):
            message
        case .complete:
            "Your Telegram session is ready."
        case .configuring, .loggingOut:
            "TDLib is establishing a secure session with Telegram."
        }
    }

    @ViewBuilder
    private var statusCard: some View {
        if session.isWorking || session.authorizationStep == .configuring || session.authorizationStep == .loggingOut {
            TGCard {
                HStack(spacing: TGSpace.sm) {
                    ProgressView().tint(themeManager.theme.accent)
                    Text(session.authorizationStep == .loggingOut ? "Signing out…" : "Talking to Telegram…")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var form: some View {
        switch session.authorizationStep {
        case .phoneNumber:
            VStack(spacing: TGSpace.sm) {
                fieldLabel("Phone number")
                TextField("+1 555 010 1000", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .focused($focusedField, equals: .phone)
                    .submitLabel(.continue)
                    .onSubmit(sendPhone)
                    .modifier(TGFieldChrome())
                TGButton("Send code", systemImage: "arrow.right", isLoading: session.isWorking) {
                    sendPhone()
                }
                .disabled(phone.filter(\.isNumber).count < 7)
            }
        case .code:
            VStack(spacing: TGSpace.sm) {
                fieldLabel("Verification code")
                TextField("12345", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .focused($focusedField, equals: .code)
                    .modifier(TGFieldChrome())
                if case .waitCode(let info) = session.state, info.isViaApp {
                    Text("Telegram may show this code inside the official app or send it by SMS.")
                        .font(.caption)
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
                TGButton("Verify code", systemImage: "checkmark.shield", isLoading: session.isWorking) {
                    Task { await session.submitCode(code) }
                }
                .disabled(code.count < 3)
                Button("Use a different number") {
                    Task { await coordinator.signOut() }
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(themeManager.theme.accent)
            }
        case .password:
            VStack(spacing: TGSpace.sm) {
                fieldLabel("Cloud password")
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
                    .modifier(TGFieldChrome())
                TGButton("Unlock account", systemImage: "key.fill", isLoading: session.isWorking) {
                    Task { await session.submitPassword(password) }
                }
                .disabled(password.isEmpty)
            }
        case .registrationUnsupported:
            TGCard {
                VStack(alignment: .leading, spacing: TGSpace.sm) {
                    Label("Registration requires accepting Telegram's terms inside an official client.", systemImage: "person.badge.plus")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Text("TG VISUAL deliberately does not automate registration or terms acceptance.")
                        .font(.caption)
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
            TGButton("Use local studio", systemImage: "sparkles", variant: .secondary) {
                coordinator.enterLocalMode()
            }
        case .unavailable(_), .failed(_):
            TGButton("Continue in local mode", systemImage: "sparkles", variant: .secondary) {
                coordinator.enterLocalMode(reason: session.errorMessage)
            } 
            TGButton("Try again", systemImage: "arrow.clockwise") {
                Task { await coordinator.startTelegram() }
            }
        case .complete:
            TGLoadingState("Loading your Telegram account…")
        case .configuring, .loggingOut:
            EmptyView()
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            Divider().overlay(themeManager.theme.border)
            Button {
                coordinator.enterLocalMode(reason: "Local mode. Telegram is not connected; every demo object is marked DEMO.")
            } label: {
                Label("Skip Telegram and open the local visual studio", systemImage: "sparkles")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Text("TG VISUAL never asks for your Telegram password outside this screen and never logs verification codes.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .padding(.top, TGSpace.sm)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(themeManager.theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sendPhone() {
        Task { await session.submitPhoneNumber(phone) }
    }
}

private struct TGFieldChrome: ViewModifier {
    @EnvironmentObject private var themeManager: ThemeManager

    func body(content: Content) -> some View {
        content
            .font(.system(size: 18 * themeManager.fontScale, weight: .medium, design: .rounded))
            .foregroundStyle(themeManager.theme.textPrimary)
            .padding(.horizontal, TGSpace.md)
            .frame(minHeight: 54)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(themeManager.theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(themeManager.theme.border, lineWidth: 1)
            )
    }
}
