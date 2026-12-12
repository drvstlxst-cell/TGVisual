import TGVisualConfig
import Combine
import CoreGraphics
import Foundation

public protocol ThemeStore: Sendable {
    func selectedThemeID() async throws -> String?
    func saveSelectedThemeID(_ id: String) async throws
    func customThemes() async throws -> [AppTheme]
    func upsertCustomTheme(_ theme: AppTheme) async throws
    func deleteCustomTheme(id: String) async throws
}

public actor InMemoryThemeStore: ThemeStore {
    private var selectedID: String?
    private var customs: [AppTheme] = []

    public init(selectedID: String? = nil) {
        self.selectedID = selectedID
    }

    public func selectedThemeID() async throws -> String? { selectedID }
    public func saveSelectedThemeID(_ id: String) async throws { selectedID = id }
    public func customThemes() async throws -> [AppTheme] { customs }
    public func upsertCustomTheme(_ theme: AppTheme) async throws {
        if let index = customs.firstIndex(where: { $0.id == theme.id }) {
            customs[index] = theme
        } else {
            customs.append(theme)
        }
    }
    public func deleteCustomTheme(id: String) async throws {
        customs.removeAll { $0.id == id }
        if selectedID == id { selectedID = nil }
    }
}

@MainActor
public final class ThemeManager: ObservableObject {
    @Published public private(set) var theme: AppTheme
    @Published public private(set) var customThemes: [AppTheme] = []
    @Published public private(set) var isLoading = false
    @Published public private(set) var lastError: String?

    private let store: any ThemeStore

    public init(store: any ThemeStore, initialTheme: AppTheme = .darkPurple) {
        self.store = store
        self.theme = initialTheme
    }

    public var allThemes: [AppTheme] {
        AppTheme.builtIns + customThemes
    }

    public var isReducedMotion: Bool {
        !theme.animationsEnabled
    }

    public var fontScale: CGFloat {
        CGFloat(theme.fontScale)
    }

    public func bootstrap() async {
        isLoading = true
        defer { isLoading = false }
        do {
            customThemes = try await store.customThemes()
            if let selected = try await store.selectedThemeID(),
               let match = allThemes.first(where: { $0.id == selected }) {
                theme = match
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func select(_ newTheme: AppTheme) {
        guard let valid = try? newTheme.validated() else {
            lastError = "The selected theme is invalid."
            return
        }
        theme = valid
        lastError = nil
        Task { [store] in
            do { try await store.saveSelectedThemeID(valid.id) }
            catch { AppLogger.shared.error(.ui, error, context: "Persisting theme selection") }
        }
    }

    public func select(id: String) {
        guard let match = allThemes.first(where: { $0.id == id }) else { return }
        select(match)
    }

    @discardableResult
    public func saveCustomTheme(_ candidate: AppTheme) async -> Bool {
        do {
            var theme = try candidate.validated()
            theme.isBuiltIn = false
            theme.updatedAt = Date()
            if theme.id.isEmpty || AppTheme.builtIns.contains(where: { $0.id == theme.id }) {
                theme.id = ThemeConfiguration.customThemeIDPrefix + UUID().uuidString.lowercased()
                theme.createdAt = Date()
            }
            let existing = customThemes.contains(where: { $0.id == theme.id })
            if !existing, customThemes.count >= ThemeConfiguration.maximumCustomThemes {
                lastError = "You can keep at most \(ThemeConfiguration.maximumCustomThemes) custom themes."
                return false
            }
            try await store.upsertCustomTheme(theme)
            if let index = customThemes.firstIndex(where: { $0.id == theme.id }) {
                customThemes[index] = theme
            } else {
                customThemes.append(theme)
            }
            select(theme)
            lastError = nil
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    public func deleteCustomTheme(id: String) async {
        guard !AppTheme.builtIns.contains(where: { $0.id == id }) else { return }
        do {
            try await store.deleteCustomTheme(id: id)
            customThemes.removeAll { $0.id == id }
            if theme.id == id {
                theme = AppTheme.darkPurple
                try await store.saveSelectedThemeID(theme.id)
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func resetToDefault() {
        select(AppTheme.darkPurple)
    }

    public func duplicateCurrentTheme(name: String) -> AppTheme {
        var copy = theme
        copy.id = ThemeConfiguration.customThemeIDPrefix + UUID().uuidString.lowercased()
        copy.name = name
        copy.isBuiltIn = false
        copy.createdAt = Date()
        copy.updatedAt = Date()
        return copy
    }
}
