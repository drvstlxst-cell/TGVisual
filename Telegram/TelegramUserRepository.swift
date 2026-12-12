import Foundation
import TGVisualCore

public actor TelegramUserRepository {
    private let rpc: any TDLibRequesting
    private var cache: [Int64: TelegramUser] = [:]

    public init(rpc: any TDLibRequesting) {
        self.rpc = rpc
    }

    public func me() async throws -> TelegramUser {
        let response = try await rpc.request("getMe", [:])
        guard let user = TelegramMapper.user(from: response) else {
            throw AppError.telegram("TDLib returned no profile.")
        }
        cache[user.id] = user
        return user
    }

    public func user(id: Int64) async throws -> TelegramUser {
        if let cached = cache[id] { return cached }
        let response = try await rpc.request("getUser", ["user_id": .integer(id)])
        guard let user = TelegramMapper.user(from: response) else {
            throw AppError.telegram("TDLib returned no user.")
        }
        cache[id] = user
        return user
    }

    public func fullInfo(id: Int64) async throws -> TelegramUser {
        var user = try await user(id: id)
        let response = try await rpc.request("getUserFullInfo", ["user_id": .integer(id)])
        if let bio = response["bio"]?.stringValue, !bio.isEmpty {
            user = TelegramUser(
                id: user.id,
                firstName: user.firstName,
                lastName: user.lastName,
                username: user.username,
                phoneNumber: user.phoneNumber,
                bio: bio,
                profilePhotoFileID: user.profilePhotoFileID,
                isPremium: user.isPremium
            )
        }
        if let photoID = response["profile_photo"]?["small"]?["id"]?.intValue {
            user = TelegramUser(
                id: user.id,
                firstName: user.firstName,
                lastName: user.lastName,
                username: user.username,
                phoneNumber: user.phoneNumber,
                bio: user.bio,
                profilePhotoFileID: Int32(photoID),
                isPremium: user.isPremium
            )
        }
        cache[user.id] = user
        return user
    }

    public func contacts() async throws -> [TelegramUser] {
        let response = try await rpc.request("getContacts", [:])
        let ids = response["user_ids"]?.arrayValue?.compactMap { $0.int64Value } ?? []
        var users: [TelegramUser] = []
        for id in ids {
            if let user = try? await user(id: id) {
                users.append(user)
            }
        }
        return users.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    public func cachedUsers() -> [TelegramUser] {
        cache.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    public func cache(_ user: TelegramUser) {
        cache[user.id] = user
    }
}
