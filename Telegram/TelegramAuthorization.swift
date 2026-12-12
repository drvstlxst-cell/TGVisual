import Foundation
import TGVisualCore

/// Authorization is always driven by TDLib updates. The UI never advances the flow
/// locally, so a wrong code or password cannot be mistaken for a successful login.
public enum TelegramAuthorization {
    public static func nextStep(
        from state: TelegramAuthorizationState
    ) -> AuthorizationStep {
        switch state {
        case .waitPhoneNumber, .closed:
            return .phoneNumber
        case .waitCode:
            return .code
        case .waitPassword:
            return .password
        case .waitTdlibParameters:
            return .configuring
        case .waitRegistration:
            return .registrationUnsupported
        case .ready:
            return .complete
        case .loggingOut:
            return .loggingOut
        case .unavailable(let message):
            return .unavailable(message)
        case .error(let message):
            return .failed(message)
        case .unknown:
            return .configuring
        }
    }

    public static func redactedPhone(_ phone: String) -> String {
        let digits = phone.filter(\.isNumber)
        guard digits.count > 4 else { return "••••" }
        return String(digits.prefix(2)) + String(repeating: "•", count: max(3, digits.count - 4)) + String(digits.suffix(2))
    }
}

public enum AuthorizationStep: Equatable, Sendable {
    case configuring
    case phoneNumber
    case code
    case password
    case registrationUnsupported
    case complete
    case loggingOut
    case unavailable(String)
    case failed(String)
}
