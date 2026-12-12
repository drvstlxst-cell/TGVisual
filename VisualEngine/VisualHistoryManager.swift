import Foundation
import TGVisualCore
import TGVisualData

/// Persistent audit trail plus an in-memory undo/redo stack for visual objects.
/// Telegram is never called from this type.
public actor VisualHistoryManager {
    private let repository: VisualRepository
    private var undoStack: [VisualHistoryEntry] = []
    private var redoStack: [VisualHistoryEntry] = []
    private var isBootstrapped = false

    public init(repository: VisualRepository) {
        self.repository = repository
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public func bootstrap() async throws {
        guard !isBootstrapped else { return }
        isBootstrapped = true
        let entries = try await repository.history(limit: 100)
        undoStack = Array(entries
            .filter { $0.operation != .undo && $0.operation != .redo && $0.operation != .reset }
            .reversed())
    }

    public func record(
        operation: VisualOperation,
        entityType: VisualEntityType,
        entityID: UUID,
        beforeJSON: String?,
        afterJSON: String?,
        summary: String
    ) async throws {
        let accountID = await repository.accountID
        let entry = VisualHistoryEntry(
            accountID: accountID,
            operation: operation,
            entityType: entityType,
            entityID: entityID,
            beforeJSON: beforeJSON,
            afterJSON: afterJSON,
            summary: summary
        )
        let stored = try await repository.recordHistory(entry)
        undoStack.append(stored)
        redoStack.removeAll()
        if undoStack.count > 200 {
            undoStack.removeFirst(undoStack.count - 200)
        }
    }

    @discardableResult
    public func undo() async throws -> Bool {
        guard let entry = undoStack.popLast() else { return false }
        try await apply(snapshot: entry.beforeJSON, entityType: entry.targetEntityType, entityID: entry.entityID, deleting: entry.beforeJSON == nil)
        redoStack.append(entry)
        try await audit(.undo, entry: entry)
        return true
    }

    @discardableResult
    public func redo() async throws -> Bool {
        guard let entry = redoStack.popLast() else { return false }
        try await apply(snapshot: entry.afterJSON, entityType: entry.targetEntityType, entityID: entry.entityID, deleting: entry.afterJSON == nil)
        undoStack.append(entry)
        try await audit(.redo, entry: entry)
        return true
    }

    public func clear() async throws {
        undoStack.removeAll()
        redoStack.removeAll()
        try await repository.clearHistory()
    }

    /// Called after a database reset or backup restore clears the visual tables
    /// without going through this manager. It prevents undoing into deleted data.
    public func resetAfterExternalReset() {
        undoStack.removeAll()
        redoStack.removeAll()
        isBootstrapped = true
    }

    public func entries(limit: Int = 100) async throws -> [VisualHistoryEntry] {
        try await repository.history(limit: limit)
    }

    private func audit(_ operation: VisualOperation, entry: VisualHistoryEntry) async throws {
        let accountID = await repository.accountID
        let audit = VisualHistoryEntry(
            accountID: accountID,
            operation: operation,
            entityType: entry.targetEntityType,
            entityID: entry.entityID,
            beforeJSON: entry.beforeJSON,
            afterJSON: entry.afterJSON,
            summary: "\(operation.rawValue.capitalized): \(entry.summary)"
        )
        _ = try await repository.recordHistory(audit)
    }

    private func apply(
        snapshot: String?,
        entityType: VisualEntityType,
        entityID: UUID,
        deleting: Bool
    ) async throws {
        if deleting || snapshot == nil {
            try await delete(entityType: entityType, entityID: entityID)
            return
        }
        guard let snapshot else { return }
        switch entityType {
        case .profile:
            let value = try JSONCoding.decodeString(VisualProfile.self, from: snapshot)
            _ = try await repository.saveProfile(value)
        case .gift:
            let value = try JSONCoding.decodeString(VisualGift.self, from: snapshot)
            _ = try await repository.saveGift(value)
        case .badge:
            let value = try JSONCoding.decodeString(VisualBadge.self, from: snapshot)
            _ = try await repository.saveBadge(value)
        case .level:
            let value = try JSONCoding.decodeString(VisualLevel.self, from: snapshot)
            _ = try await repository.saveLevel(value)
        case .override:
            let value = try JSONCoding.decodeString(VisualOverride.self, from: snapshot)
            _ = try await repository.setOverride(value)
        case .balance:
            let value = try JSONCoding.decodeString(VisualBalance.self, from: snapshot)
            _ = try await repository.saveBalance(value)
        default:
            throw AppError.unavailable("Undo is not available for \(entityType.rawValue) objects.")
        }
    }

    private func delete(entityType: VisualEntityType, entityID: UUID) async throws {
        switch entityType {
        case .profile:
            try await repository.deleteProfile()
        case .gift:
            try await repository.deleteGift(id: entityID)
        case .badge:
            try await repository.deleteBadge(id: entityID)
        case .level:
            try await repository.deleteLevel()
        case .override:
            try await repository.removeOverride(id: entityID)
        default:
            throw AppError.unavailable("Deleting \(entityType.rawValue) objects from history is not supported.")
        }
    }
}
