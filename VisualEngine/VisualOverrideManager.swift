import Foundation
import TGVisualCore
import TGVisualData

/// Field-level display overrides, separate from full visual objects. Overrides are
/// keyed by a stable local UUID, so a real Telegram object can have display changes
/// without a single TDLib field being mutated.
public actor VisualOverrideManager {
    private let repository: VisualRepository
    private let history: VisualHistoryManager

    public init(repository: VisualRepository, history: VisualHistoryManager) {
        self.repository = repository
        self.history = history
    }

    public func all(entityType: VisualEntityType? = nil, entityID: UUID? = nil) async throws -> [VisualOverride] {
        try await repository.overrides(entityType: entityType, entityID: entityID)
    }

    @discardableResult
    public func set(
        entityType: VisualEntityType,
        entityID: UUID,
        field: String,
        value: VisualValue
    ) async throws -> VisualOverride {
        let field = try InputValidation.required(field, field: "Override field", maxLength: 64)
        let existing = try await repository.overrides(entityType: entityType, entityID: entityID)
            .first(where: { $0.field == field })
        let accountID = await repository.accountID
        let override = VisualOverride(
            accountID: accountID,
            entityType: entityType,
            entityID: entityID,
            field: field,
            value: value,
            createdAt: existing?.createdAt ?? Date()
        )
        let before = existing.flatMap { try? JSONCoding.string($0) }
        let saved = try await repository.setOverride(override)
        try await history.record(
            operation: existing == nil ? .create : .update,
            entityType: .override,
            entityID: saved.id,
            beforeJSON: before,
            afterJSON: try? JSONCoding.string(saved),
            summary: "\(entityType.rawValue).\(field) display override"
        )
        return saved
    }

    public func remove(_ override: VisualOverride) async throws {
        let before = try? JSONCoding.string(override)
        try await repository.removeOverride(id: override.id)
        try await history.record(
            operation: .delete,
            entityType: .override,
            entityID: override.id,
            beforeJSON: before,
            afterJSON: nil,
            summary: "Display override removed"
        )
    }

    public func reset(entityType: VisualEntityType? = nil, entityID: UUID? = nil) async throws {
        if let entityType, let entityID {
            try await repository.removeOverrides(entityType: entityType, entityID: entityID)
        } else {
            try await repository.clearOverrides()
        }
    }

    public func effectiveValue<T: Sendable>(
        for field: String,
        entityType: VisualEntityType,
        entityID: UUID,
        realValue: T,
        convert: @Sendable (VisualValue) -> T?
    ) async throws -> SourcedValue<T> {
        let match = try await repository.overrides(entityType: entityType, entityID: entityID)
            .first(where: { $0.field == field })
        if let match, let converted = convert(match.value) {
            return SourcedValue(converted, source: .localOverride)
        }
        return SourcedValue(realValue, source: .realTelegram)
    }
}
