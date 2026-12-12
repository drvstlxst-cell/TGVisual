import Foundation
import TGVisualCore

public enum VisualValue: Codable, Hashable, Sendable {
    case string(String)
    case integer(Int)
    case double(Double)
    case boolean(Bool)
    case null

    public var displayString: String {
        switch self {
        case .string(let value): value
        case .integer(let value): String(value)
        case .double(let value): String(format: "%.2f", value)
        case .boolean(let value): value ? "Yes" : "No"
        case .null: "—"
        }
    }

    public var jsonString: String {
        switch self {
        case .string(let value): value
        case .integer(let value): String(value)
        case .double(let value): String(value)
        case .boolean(let value): value ? "true" : "false"
        case .null: "null"
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .integer(let value) = self { return value }
        return nil
    }

    public var boolValue: Bool? {
        if case .boolean(let value) = self { return value }
        return nil
    }
}

public struct VisualOverride: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var entityType: VisualEntityType
    public var entityID: UUID
    public var field: String
    public var value: VisualValue
    public var sourceType: VisualSourceType
    public var createdAt: Date
    public var updatedAt: Date

    public var isDemo: Bool { false }

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        entityType: VisualEntityType,
        entityID: UUID,
        field: String,
        value: VisualValue,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.entityType = entityType
        self.entityID = entityID
        self.field = field
        self.value = value
        self.sourceType = .localOverride
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct VisualHistoryEntry: VisualEntity {
    public var id: UUID
    public var accountID: UUID
    public var operation: VisualOperation
    public var entityID: UUID
    public var beforeJSON: String?
    public var afterJSON: String?
    public var summary: String
    public var createdAt: Date
    public var updatedAt: Date
    public var sourceType: VisualSourceType

    public var entityType: VisualEntityType { .history }
    public var isDemo: Bool { false }

    /// The entity type that was edited. `entityType` identifies this history record
    /// itself, as required by `VisualEntity`.
    public var targetEntityType: VisualEntityType {
        get { target }
        set { target = newValue }
    }

    private var target: VisualEntityType

    public init(
        id: UUID = UUID(),
        accountID: UUID,
        operation: VisualOperation,
        entityType: VisualEntityType,
        entityID: UUID,
        beforeJSON: String? = nil,
        afterJSON: String? = nil,
        summary: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.accountID = accountID
        self.operation = operation
        self.target = entityType
        self.entityID = entityID
        self.beforeJSON = beforeJSON
        self.afterJSON = afterJSON
        self.summary = summary
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.sourceType = .localOverride
    }

    private enum CodingKeys: String, CodingKey {
        case id, accountID, operation, target, entityID, beforeJSON, afterJSON, summary,
             createdAt, updatedAt, sourceType
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(accountID, forKey: .accountID)
        try container.encode(operation, forKey: .operation)
        try container.encode(target, forKey: .target)
        try container.encode(entityID, forKey: .entityID)
        try container.encodeIfPresent(beforeJSON, forKey: .beforeJSON)
        try container.encodeIfPresent(afterJSON, forKey: .afterJSON)
        try container.encode(summary, forKey: .summary)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(sourceType, forKey: .sourceType)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        accountID = try container.decode(UUID.self, forKey: .accountID)
        operation = try container.decode(VisualOperation.self, forKey: .operation)
        target = try container.decode(VisualEntityType.self, forKey: .target)
        entityID = try container.decode(UUID.self, forKey: .entityID)
        beforeJSON = try container.decodeIfPresent(String.self, forKey: .beforeJSON)
        afterJSON = try container.decodeIfPresent(String.self, forKey: .afterJSON)
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        sourceType = try container.decodeIfPresent(VisualSourceType.self, forKey: .sourceType) ?? .localOverride
    }
}
