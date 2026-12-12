import Foundation
import TGVisualCore

#if TDLIB_AVAILABLE && canImport(CTDLib)
import CTDLib
#endif

/// Thin actor around TDLib's C JSON interface.
///
/// TDLib is optional at compile time so the UI, database, and visual engine can be
/// built and reviewed before a multi-hour iOS TDLib build is attached. When it is not
/// linked, every network method throws `AppError.unavailable`; it never fabricates a
/// Telegram response or a successful login.
public actor TDLibClient {
    public nonisolated let updates: AsyncStream<TelegramUpdate>
    private let updateContinuation: AsyncStream<TelegramUpdate>.Continuation

    #if TDLIB_AVAILABLE && canImport(CTDLib)
    private var clientID: Int32 = 0
    private var isRunning = false
    private var receiverTask: Task<Void, Never>?
    private var pending: [String: CheckedContinuation<TDLibValue, Error>] = [:]
    #endif

    public init() {
        let pair = AsyncStream<TelegramUpdate>.makeStream(bufferingPolicy: .bufferingNewest(512))
        self.updates = pair.stream
        self.updateContinuation = pair.continuation
    }

    public var isLinked: Bool { TDLibBuildInfo.isLinked }

    public func start(configuration: TDLibConfiguration) async throws {
        guard TDLibBuildInfo.isLinked else {
            throw AppError.unavailable(TDLibBuildInfo.statusMessage)
        }
        #if TDLIB_AVAILABLE && canImport(CTDLib)
        guard !isRunning else { return }
        try FileManager.default.createDirectory(at: configuration.databaseDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: configuration.filesDirectory, withIntermediateDirectories: true)

        clientID = td_create_client_id()
        isRunning = true
        startReceiver()
        try sendRaw([
            "@type": .string("setTdlibParameters"),
            "use_test_dc": .bool(configuration.useTestDC),
            "database_directory": .string(configuration.databaseDirectory.path),
            "files_directory": .string(configuration.filesDirectory.path),
            "database_encryption_key": .string(configuration.databaseEncryptionKey),
            "use_file_database": .bool(true),
            "use_chat_info_database": .bool(true),
            "use_message_database": .bool(true),
            "use_secret_chats": .bool(true),
            "api_id": .integer(Int64(configuration.credentials.apiID)),
            "api_hash": .string(configuration.credentials.apiHash),
            "system_language_code": .string(configuration.systemLanguageCode),
            "device_model": .string(configuration.deviceModel),
            "system_version": .string(configuration.systemVersion),
            "application_version": .string(configuration.applicationVersion),
            "enable_storage_optimizer": .bool(true),
            "ignore_file_names": .bool(false)
        ])
        #endif
    }

    public func request(
        _ method: String,
        _ parameters: [String: TDLibValue] = [:],
        timeout: TimeInterval
    ) async throws -> TDLibValue {
        guard TDLibBuildInfo.isLinked else {
            throw AppError.unavailable(TDLibBuildInfo.statusMessage)
        }
        #if TDLIB_AVAILABLE && canImport(CTDLib)
        guard isRunning, clientID != 0 else {
            throw AppError.telegram("TDLib is not started.")
        }
        let extra = UUID().uuidString
        var payload = parameters
        payload["@type"] = .string(method)
        payload["@extra"] = .string(extra)
        let encoded = try TDLibJSON.encode(payload)

        return try await withCheckedThrowingContinuation { continuation in
            pending[extra] = continuation
            sendRawUnchecked(encoded)
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(timeout, 1) * 1_000_000_000))
                await self?.timeout(extra)
            }
        }
        #else
        throw AppError.unavailable(TDLibBuildInfo.statusMessage)
        #endif
    }

    public func request(
        _ method: String,
        _ parameters: [String: TDLibValue] = [:]
    ) async throws -> TDLibValue {
        try await request(method, parameters, timeout: 30)
    }

    public func execute(_ method: String, _ parameters: [String: TDLibValue] = [:]) async throws -> TDLibValue {
        guard TDLibBuildInfo.isLinked else {
            throw AppError.unavailable(TDLibBuildInfo.statusMessage)
        }
        #if TDLIB_AVAILABLE && canImport(CTDLib)
        var payload = parameters
        payload["@type"] = .string(method)
        let encoded = try TDLibJSON.encode(payload)
        guard let pointer = encoded.withCString({ td_execute($0) }) else {
            return .object(["@type": .string("ok")])
        }
        return try TDLibJSON.decode(String(cString: pointer))
        #else
        throw AppError.unavailable(TDLibBuildInfo.statusMessage)
        #endif
    }

    public func shutdown() async {
        #if TDLIB_AVAILABLE && canImport(CTDLib)
        guard isRunning else { return }
        try? sendRaw(["@type": .string("close")])
        isRunning = false
        receiverTask?.cancel()
        receiverTask = nil
        for continuation in pending.values {
            continuation.resume(throwing: AppError.cancelled)
        }
        pending.removeAll()
        #endif
        updateContinuation.finish()
    }

    // MARK: - Private

    #if TDLIB_AVAILABLE && canImport(CTDLib)
    private func startReceiver() {
        receiverTask = Task.detached(priority: .userInitiated) { [weak self] in
            while !Task.isCancelled {
                var line: String?
                autoreleasepool {
                    if let pointer = td_receive(1.0) {
                        line = String(cString: pointer)
                    }
                }
                guard let line else { continue }
                await self?.handle(line)
            }
        }
    }

    private func handle(_ line: String) {
        guard let value = try? TDLibJSON.decode(line), let object = value.objectValue else {
            return
        }
        if let extra = object["@extra"]?.stringValue, let continuation = pending.removeValue(forKey: extra) {
            if object["@type"]?.stringValue == "error" {
                continuation.resume(throwing: TelegramError(
                    code: object["code"]?.intValue ?? 0,
                    message: object["message"]?.stringValue ?? "TDLib request failed."
                ))
            } else {
                continuation.resume(returning: value)
            }
            return
        }
        guard let type = object["@type"]?.stringValue else { return }
        updateContinuation.yield(TelegramUpdate(type: type, value: value))
    }

    private func timeout(_ extra: String) {
        guard let continuation = pending.removeValue(forKey: extra) else { return }
        continuation.resume(throwing: AppError.telegram("TDLib did not answer within the timeout."))
    }

    private func sendRaw(_ object: [String: TDLibValue]) throws {
        let encoded = try TDLibJSON.encode(object)
        sendRawUnchecked(encoded)
    }

    private func sendRawUnchecked(_ encoded: String) {
        guard clientID != 0 else { return }
        encoded.withCString { td_send(clientID, $0) }
    }
    #else
    private func handle(_ line: String) {}
    #endif
}
