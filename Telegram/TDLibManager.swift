import Foundation
import TGVisualCore

public actor TDLibManager {
    public nonisolated let events: AsyncStream<TelegramEvent>
    private let eventContinuation: AsyncStream<TelegramEvent>.Continuation

    public private(set) var authorizationState: TelegramAuthorizationState = .unknown
    public private(set) var connectionState: TelegramConnectionState = .unknown
    public private(set) var currentUser: TelegramUser?
    public private(set) var isStarted = false

    private var client: TDLibClient
    private var needsNewClient = false
    private let updateHandler = TDLibUpdateHandler()
    private var observerTask: Task<Void, Never>?
    private var configuration: TDLibConfiguration?

    public init(client: TDLibClient = TDLibClient()) {
        let pair = AsyncStream<TelegramEvent>.makeStream(bufferingPolicy: .bufferingNewest(1_024))
        self.events = pair.stream
        self.eventContinuation = pair.continuation
        self.client = client
    }

    public func start(configuration: TDLibConfiguration) async throws {
        if isStarted { return }
        if needsNewClient {
            client = TDLibClient()
            needsNewClient = false
        }
        self.configuration = configuration
        do {
            try await client.start(configuration: configuration)
        } catch {
            await client.shutdown()
            authorizationState = .unavailable(error.localizedDescription)
            eventContinuation.yield(.authorization(authorizationState))
            needsNewClient = true
            throw error
        }
        isStarted = true
        startObserver()
        do {
            let response = try await client.request("getAuthorizationState", [:])
            if let state = TelegramAuthorizationStateParser.parse(response) {
                await apply(state)
            }
        } catch {
            AppLogger.shared.error(.auth, error, context: "getAuthorizationState")
        }
    }

    public func submitPhoneNumber(_ raw: String) async throws {
        guard let phone = InputValidation.phoneNumber(raw) else {
            throw ValidationError.invalidPhone
        }
        _ = try await client.request("setAuthenticationPhoneNumber", [
            "phone_number": .string(phone),
            "settings": .object([
                "@type": .string("phoneNumberAuthenticationSettings"),
                "allow_flash_call": .bool(false),
                "allow_missed_call": .bool(false),
                "is_current_phone_number": .bool(false),
                "has_unknown_phone_number": .bool(false),
                "allow_sms_retriever_api": .bool(false),
                "firebase_authentication_settings": .null,
                "authentication_tokens": .array([])
            ])
        ])
    }

    public func submitCode(_ code: String) async throws {
        let code = try InputValidation.required(code, field: "Verification code", maxLength: 16)
        _ = try await client.request("checkAuthenticationCode", ["code": .string(code)])
    }

    public func submitPassword(_ password: String) async throws {
        guard !password.isEmpty else { throw ValidationError.emptyField("Two-step password") }
        _ = try await client.request("checkAuthenticationPassword", ["password": .string(password)])
    }

    public func logout() async throws {
        authorizationState = .loggingOut
        eventContinuation.yield(.authorization(.loggingOut))
        _ = try await client.request("logOut", [:])
    }

    public func request(_ method: String, _ parameters: [String: TDLibValue] = [:]) async throws -> TDLibValue {
        try await client.request(method, parameters)
    }

    public func stop() async {
        observerTask?.cancel()
        observerTask = nil
        await client.shutdown()
        isStarted = false
        needsNewClient = true
        connectionState = .unknown
    }

    // MARK: - Private

    private func startObserver() {
        guard observerTask == nil else { return }
        let client = self.client
        observerTask = Task { [weak self] in
            for await update in client.updates {
                await self?.process(update)
            }
        }
    }

    private func process(_ update: TelegramUpdate) async {
        guard let event = updateHandler.classify(update) else { return }
        switch event {
        case .authorization(let state):
            await apply(state)
        case .connection(let state):
            connectionState = state
            eventContinuation.yield(.connection(state))
        case .update:
            eventContinuation.yield(event)
        case .error(let message):
            eventContinuation.yield(.error(message))
        }
    }

    private func apply(_ state: TelegramAuthorizationState) async {
        if case .ready = state {
            do {
                let response = try await client.request("getMe", [:])
                guard let user = TelegramMapper.user(from: response) else {
                    throw AppError.telegram("TDLib did not return a user profile.")
                }
                currentUser = user
                authorizationState = .ready(user)
                eventContinuation.yield(.authorization(.ready(user)))
                return
            } catch {
                authorizationState = .error(error.localizedDescription)
                eventContinuation.yield(.authorization(authorizationState))
                return
            }
        }
        if case .closed = state {
            currentUser = nil
        }
        authorizationState = state
        eventContinuation.yield(.authorization(state))
    }
}

enum TelegramAuthorizationStateParser {
    static func parse(_ value: TDLibValue) -> TelegramAuthorizationState? {
        if let type = value.typeName(), type.hasPrefix("authorizationState") {
            return TelegramMapper.authorizationState(from: .object(["authorization_state": value]))
        }
        if let state = value["authorization_state"] {
            return TelegramMapper.authorizationState(from: .object(["authorization_state": state]))
        }
        return nil
    }
}
