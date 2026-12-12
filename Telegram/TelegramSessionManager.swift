import Combine
import Foundation
import TGVisualCore

@MainActor
public final class TelegramSessionManager: ObservableObject {
    @Published public private(set) var state: TelegramAuthorizationState = .unknown
    @Published public private(set) var connection: TelegramConnectionState = .unknown
    @Published public private(set) var currentUser: TelegramUser?
    @Published public private(set) var isWorking = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var lastUpdate: TelegramUpdate?

    public let isTDLibLinked: Bool
    public var onAuthorized: ((TelegramUser) -> Void)?
    public var onSignedOut: (() -> Void)?

    private let manager: TDLibManager
    private let mediaManager: TelegramMediaManager
    private var eventTask: Task<Void, Never>?
    private var started = false

    public init(manager: TDLibManager) {
        self.manager = manager
        self.mediaManager = TelegramMediaManager(rpc: manager)
        self.isTDLibLinked = TDLibBuildInfo.isLinked
    }

    public var authorizationStep: AuthorizationStep {
        TelegramAuthorization.nextStep(from: state)
    }

    public func start(configuration: TDLibConfiguration) async {
        guard !started else { return }
        started = true
        listen()
        isWorking = true
        defer { isWorking = false }
        do {
            try await manager.start(configuration: configuration)
        } catch {
            started = false
            state = .unavailable(TelegramErrorMapper.map(error, operation: "TDLib initialization").localizedDescription)
            errorMessage = state.shortLabel
        }
    }

    public func submitPhoneNumber(_ phone: String) async {
        let manager = self.manager
        await perform {
            try await manager.submitPhoneNumber(phone)
        }
    }

    public func submitCode(_ code: String) async {
        let manager = self.manager
        await perform {
            try await manager.submitCode(code)
        }
    }

    public func submitPassword(_ password: String) async {
        let manager = self.manager
        await perform {
            try await manager.submitPassword(password)
        }
    }

    public func logout() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await manager.logout()
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    public func request(_ method: String, _ parameters: [String: TDLibValue] = [:]) async throws -> TDLibValue {
        try await manager.request(method, parameters)
    }

    public func downloadPhoto(fileID: Int32) async -> URL? {
        try? await mediaManager.download(fileID: fileID).url
    }

    public func downloadFile(fileID: Int32) async -> URL? {
        try? await mediaManager.download(fileID: fileID, timeout: 300).url
    }

    public func reset() async {
        eventTask?.cancel()
        eventTask = nil
        await manager.stop()
        started = false
        state = .closed
        connection = .unknown
        currentUser = nil
        errorMessage = nil
    }

    public func shutdown() async {
        await reset()
    }

    public func clearError() {
        errorMessage = nil
    }

    private func perform(_ operation: @escaping @Sendable () async throws -> Void) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await operation()
            errorMessage = nil
        } catch {
            errorMessage = TelegramErrorMapper.userMessage(for: error)
        }
    }

    private func listen() {
        guard eventTask == nil else { return }
        let manager = self.manager
        eventTask = Task { @MainActor [weak self] in
            for await event in manager.events {
                guard let self else { return }
                self.apply(event)
            }
        }
    }

    private func apply(_ event: TelegramEvent) {
        switch event {
        case .authorization(let newState):
            state = newState
            switch newState {
            case .ready(let user):
                currentUser = user
                onAuthorized?(user)
            case .closed:
                currentUser = nil
                onSignedOut?()
            case .error(let message), .unavailable(let message):
                errorMessage = message
            default:
                break
            }
        case .connection(let newState):
            connection = newState
        case .update(let update):
            lastUpdate = update
        case .error(let message):
            errorMessage = message
        }
    }
}
