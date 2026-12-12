import Combine
import Foundation
import TGVisualCore
import TGVisualData
import TGVisualTelegram

public enum AppPhase: Equatable, Sendable {
    case launching
    case onboarding
    case authorization
    case ready
    case localMode
    case failed(String)
}

public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case chats
    case contacts
    case gifts
    case profile
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .chats: "Chats"
        case .contacts: "Contacts"
        case .gifts: "Gifts"
        case .profile: "Profile"
        case .settings: "Settings"
        }
    }

    public var symbol: String {
        switch self {
        case .chats: "bubble.left.and.bubble.right"
        case .contacts: "person.2"
        case .gifts: "gift"
        case .profile: "person.crop.circle"
        case .settings: "gearshape"
        }
    }
}

@MainActor
public final class AppState: ObservableObject {
    @Published public private(set) var phase: AppPhase = .launching
    @Published public var selectedTab: AppTab = .chats
    @Published public private(set) var isLocalMode = false
    @Published public var banner: String?
    @Published public private(set) var launchMessage = "Preparing local visual engine…"

    public init() {}

    public var isReady: Bool {
        phase == .ready || phase == .localMode
    }

    public func showLaunch(_ message: String) {
        launchMessage = message
        phase = .launching
    }

    public func showOnboarding() {
        phase = .onboarding
        isLocalMode = false
    }

    public func showAuthorization() {
        phase = .authorization
        isLocalMode = false
    }

    public func showReady() {
        phase = .ready
        isLocalMode = false
        banner = nil
    }

    public func showLocalMode(reason: String? = nil) {
        phase = .localMode
        isLocalMode = true
        banner = reason
    }

    public func showFailure(_ message: String) {
        phase = .failed(message)
        banner = message
    }

    public func clearBanner() {
        banner = nil
    }
}
