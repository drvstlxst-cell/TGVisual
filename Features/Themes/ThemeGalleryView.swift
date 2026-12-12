import Combine
import Foundation
import SwiftUI
import TGVisualConfig
import TGVisualCore

@MainActor
final class ThemeGalleryViewModel: ObservableObject {
    @Published var editingTheme: AppTheme?
    @Published var isCreating = false
    @Published var errorMessage: String?
    let themeManager: ThemeManager

    init(themeManager: ThemeManager) {
        self.themeManager = themeManager
    }

    func createCustom() {
        var copy = themeManager.duplicateCurrentTheme(name: "Custom theme")
        copy.id = ThemeConfiguration.customThemeIDPrefix + UUID().uuidString.lowercased()
        editingTheme = copy
        isCreating = true
    }

    func edit(_ theme: AppTheme) {
        if theme.isBuiltIn {
            var copy = theme
            copy.id = ThemeConfiguration.customThemeIDPrefix + UUID().uuidString.lowercased()
            copy.name = "\(theme.name) copy"
            copy.isBuiltIn = false
            copy.createdAt = Date()
            copy.updatedAt = Date()
            editingTheme = copy
        } else {
            editingTheme = theme
        }
        isCreating = false
    }

    func delete(_ theme: AppTheme) async {
        guard !theme.isBuiltIn else { return }
        await themeManager.deleteCustomTheme(id: theme.id)
    }
}

struct ThemeGalleryView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: ThemeGalleryViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: ThemeGalleryViewModel(themeManager: coordinator.themeManager))
    }

    private let columns = [
        GridItem(.flexible(), spacing: TGSpace.sm),
        GridItem(.flexible(), spacing: TGSpace.sm)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Themes")
                            .font(.system(size: 28 * themeManager.fontScale, weight: .bold, design: .rounded))
                            .foregroundStyle(themeManager.theme.textPrimary)
                        Text("Applied across the app without restarting.")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(themeManager.theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        viewModel.createCustom()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(themeManager.theme.buttonText)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(themeManager.theme.button))
                    }
                    .accessibilityLabel("Create custom theme")
                }
                if let error = viewModel.errorMessage ?? themeManager.lastError {
                    TGErrorBanner(error)
                }
                LazyVGrid(columns: columns, spacing: TGSpace.sm) {
                    ForEach(themeManager.allThemes) { theme in
                        Button {
                            themeManager.select(theme)
                        } label: {
                            ThemeCard(theme: theme, selected: theme.id == themeManager.theme.id)
                        }
                        .buttonStyle(TGPressButtonStyle())
                        .contextMenu {
                            Button {
                                viewModel.edit(theme)
                            } label: {
                                Label(theme.isBuiltIn ? "Duplicate and edit" : "Edit", systemImage: "pencil")
                            }
                            if !theme.isBuiltIn {
                                Button(role: .destructive) {
                                    Task { await viewModel.delete(theme) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                TGDisclosureBanner(
                    "Themes are local visual settings. Custom themes are stored in the encrypted-capable local database and can be included in a backup.",
                    symbol: "paintpalette"
                )
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $viewModel.editingTheme, onDismiss: {}) { theme in
            NavigationStack {
                ThemeEditorView(theme: theme, manager: themeManager)
            }
            .environmentObject(themeManager)
        }
    }
}

struct ThemeCard: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.background)
                    .frame(height: 92)
                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 5).fill(theme.card).frame(width: 74, height: 14)
                    RoundedRectangle(cornerRadius: 5).fill(theme.messageOutgoing).frame(width: 58, height: 18)
                    RoundedRectangle(cornerRadius: 5).fill(theme.messageIncoming).frame(width: 80, height: 14)
                }
                .padding(9)
                HStack(spacing: 4) {
                    Circle().fill(theme.accent).frame(width: 10, height: 10)
                    Circle().fill(theme.button).frame(width: 10, height: 10)
                    Circle().fill(theme.warning).frame(width: 10, height: 10)
                }
                .padding(9)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            HStack {
                Text(theme.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.accent)
                        .font(.system(size: 13))
                }
            }
            Text(theme.isBuiltIn ? "Built-in" : "Custom")
                .font(.system(size: 9, design: .rounded))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.secondaryBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(selected ? theme.accent : theme.border, lineWidth: selected ? 2 : 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(theme.name) theme\(selected ? ", selected" : "")")
    }
}

@MainActor
final class ThemeEditorViewModel: ObservableObject {
    @Published var theme: AppTheme
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    private let manager: ThemeManager

    init(theme: AppTheme, manager: ThemeManager) {
        self.theme = theme
        self.manager = manager
    }

    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = await manager.saveCustomTheme(theme)
            if !saved {
                errorMessage = manager.lastError
            }
            return saved
        }
    }
}

struct ThemeEditorView: View {
    @StateObject private var viewModel: ThemeEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss

    init(theme: AppTheme, manager: ThemeManager) {
        _viewModel = StateObject(wrappedValue: ThemeEditorViewModel(theme: theme, manager: manager))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                preview
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                TGInputField("Theme name", text: $viewModel.theme.name, prompt: "Custom theme")
                colors
                geometry
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Theme Editor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    Task {
                        if await viewModel.save() { dismiss() }
                    }
                }
                .disabled(viewModel.isSaving)
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preview")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(viewModel.theme.textSecondary)
            ZStack {
                viewModel.theme.background
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Circle().fill(viewModel.theme.accent).frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            RoundedRectangle(cornerRadius: 3).fill(viewModel.theme.textPrimary).frame(width: 90, height: 7)
                            RoundedRectangle(cornerRadius: 3).fill(viewModel.theme.textSecondary).frame(width: 60, height: 5)
                        }
                        Spacer()
                    }
                    HStack {
                        Text("Hello, visual layer")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(viewModel.theme.textPrimary)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(viewModel.theme.messageIncoming))
                        Spacer()
                    }
                    HStack {
                        Spacer()
                        Text("Local only")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(viewModel.theme.textPrimary)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(viewModel.theme.messageOutgoing))
                    }
                    HStack {
                        Text("Button")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(viewModel.theme.buttonText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(viewModel.theme.button))
                        Spacer()
                    }
                }
                .padding(12)
            }
            .frame(height: 150)
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(viewModel.theme.cornerRadius), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CGFloat(viewModel.theme.cornerRadius), style: .continuous).stroke(viewModel.theme.border, lineWidth: 1))
        }
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Colors")
            ForEach(ThemeColorKey.allCases) { key in
                ColorPicker(key.label, selection: colorBinding(key), supportsOpacity: false)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                    .padding(.horizontal, TGSpace.sm)
                    .frame(minHeight: 42)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(themeManager.theme.card))
            }
        }
    }

    private var geometry: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Shape and motion")
            slider("Corner radius", value: $viewModel.theme.cornerRadius, range: 4...30, suffix: "pt")
            slider("Font scale", value: $viewModel.theme.fontScale, range: 0.85...1.35, suffix: "×")
            slider("Surface opacity", value: $viewModel.theme.surfaceOpacity, range: 0.35...1, suffix: "")
            Toggle("Animations", isOn: $viewModel.theme.animationsEnabled)
                .tint(themeManager.theme.accent)
                .font(.system(size: 12, design: .rounded))
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue) + suffix)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(themeManager.theme.textSecondary)
            }
            Slider(value: value, in: range)
                .tint(themeManager.theme.accent)
        }
    }

    private func colorBinding(_ key: ThemeColorKey) -> Binding<Color> {
        Binding(
            get: { Color(hex: viewModel.theme.colors.value(for: key)) },
            set: { viewModel.theme.colors.set(key, to: $0.tgHex) }
        )
    }
}
