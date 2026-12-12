import Combine
import Foundation
import SwiftUI
import TGVisualCore
import TGVisualData
import TGVisualEngine

@MainActor
final class StarsEditorViewModel: ObservableObject {
    @Published private(set) var balance: VisualBalance?
    @Published private(set) var transactions: [VisualTransaction] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isWorking = false
    @Published private(set) var errorMessage: String?
    @Published var amountText = ""
    @Published var note = ""
    @Published var kind: TransactionKind = .credit

    private let container: DependencyContainer
    private var didLoad = false

    init(container: DependencyContainer) {
        self.container = container
    }

    var amount: Int? {
        Int(amountText.replacingOccurrences(of: " ", with: ""))
    }

    var canApply: Bool {
        guard let amount, amount > 0, amount <= 1_000_000_000 else { return false }
        if kind == .debit, (balance?.amount ?? 0) < amount { return false }
        return !isWorking
    }

    func loadIfNeeded() async {
        guard !didLoad else { return }
        didLoad = true
        await load()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            balance = try await container.visualDataManager.balance()
            transactions = try await container.visualDataManager.transactions()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func apply() async {
        guard let amount, canApply else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            balance = try await container.visualDataManager.applyTransaction(
                kind: kind,
                amount: amount,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            transactions = try await container.visualDataManager.transactions()
            amountText = ""
            note = ""
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ transaction: VisualTransaction) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await container.visualDataManager.deleteTransaction(id: transaction.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reset() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await container.visualDataManager.resetBalance()
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct StarsEditorView: View {
    @ObservedObject var coordinator: AppCoordinator
    @StateObject private var viewModel: StarsEditorViewModel
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showReset = false

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: StarsEditorViewModel(container: coordinator.container))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TGSpace.md) {
                balanceCard
                TGDisclosureBanner(
                    "This balance is a local visual demonstration. It cannot buy, send, receive, or withdraw anything. No Telegram API is called to change Stars.",
                    symbol: "sparkles",
                    tint: themeManager.theme.warning
                )
                if let error = viewModel.errorMessage {
                    TGErrorBanner(error)
                }
                editor
                history
                realStarsNote
            }
            .tgScreenPadding()
            .padding(.vertical, TGSpace.md)
        }
        .background(themeManager.theme.background.ignoresSafeArea())
        .navigationTitle("Stars Editor")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadIfNeeded() }
        .confirmationDialog("Reset demonstration balance?", isPresented: $showReset, titleVisibility: .visible) {
            Button("Reset balance and history", role: .destructive) {
                Task { await viewModel.reset() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every demonstration Stars transaction. It does not affect Telegram.")
        }
    }

    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                Text("DEMO STARS")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(themeManager.theme.warning)
                Spacer()
                TGDemoBadge()
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(viewModel.balance?.amount ?? 0)")
                    .font(.system(size: 46, weight: .black, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Image(systemName: "star.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(themeManager.theme.warning)
            }
            Text("Local demonstration balance · source: \(viewModel.balance?.sourceType.label ?? "DEMO")")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(themeManager.theme.textSecondary)
        }
        .padding(TGSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [themeManager.theme.card, themeManager.theme.accent.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(themeManager.theme.border, lineWidth: 1)
        )
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            TGSectionHeader("Test operation")
            TGCard {
                VStack(spacing: TGSpace.sm) {
                    Picker("Operation", selection: $viewModel.kind) {
                        Text("Credit").tag(TransactionKind.credit)
                        Text("Debit").tag(TransactionKind.debit)
                    }
                    .pickerStyle(.segmented)
                    HStack(spacing: TGSpace.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Amount")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                            TextField("0", text: $viewModel.amountText)
                                .keyboardType(.numberPad)
                                .font(.system(size: 16, design: .rounded))
                                .padding(.horizontal, TGSpace.sm)
                                .frame(minHeight: 46)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.secondaryBackground))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Note")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(themeManager.theme.textSecondary)
                            TextField("Demo note", text: $viewModel.note)
                                .font(.system(size: 14, design: .rounded))
                                .padding(.horizontal, TGSpace.sm)
                                .frame(minHeight: 46)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(themeManager.theme.secondaryBackground))
                        }
                    }
                    TGButton("Apply DEMO operation", systemImage: "plus.forwardslash.minus", isLoading: viewModel.isWorking) {
                        Task { await viewModel.apply() }
                    }
                    .disabled(!viewModel.canApply)
                    Text("Every operation appears in your local history with a DEMO marker and never touches Telegram.")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(themeManager.theme.textSecondary)
                }
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: TGSpace.sm) {
            HStack {
                TGSectionHeader("Demo history", subtitle: "\(viewModel.transactions.count) operations")
                if !viewModel.transactions.isEmpty {
                    Button("Reset") { showReset = true }
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(themeManager.theme.danger)
                }
            }
            if viewModel.transactions.isEmpty {
                TGEmptyState(
                    symbol: "clock.arrow.circlepath",
                    title: "No demo operations",
                    message: "Create a credit or debit above to preview the history."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.transactions) { transaction in
                        HStack(spacing: TGSpace.sm) {
                            Image(systemName: transaction.kind == .credit ? "arrow.down.left" : "arrow.up.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(transaction.kind == .credit ? themeManager.theme.success : themeManager.theme.danger)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill((transaction.kind == .credit ? themeManager.theme.success : themeManager.theme.danger).opacity(0.12)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(transaction.note.isEmpty ? "\(transaction.kind.label) · demonstration" : transaction.note)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textPrimary)
                                    .lineLimit(1)
                                Text(transaction.occurredAt.tgFullDescription)
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            Spacer()
                            Text("\(transaction.kind == .credit ? "+" : "−")\(transaction.amount)")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(transaction.kind == .credit ? themeManager.theme.success : themeManager.theme.danger)
                            Button(role: .destructive) {
                                Task { await viewModel.delete(transaction) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .foregroundStyle(themeManager.theme.textSecondary)
                            }
                            .accessibilityLabel("Delete demo transaction")
                        }
                        .padding(.horizontal, TGSpace.sm)
                        .padding(.vertical, 9)
                        if transaction.id != viewModel.transactions.last?.id {
                            Divider().overlay(themeManager.theme.border.opacity(0.5)).padding(.leading, 50)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(themeManager.theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(themeManager.theme.border.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private var realStarsNote: some View {
        TGCard {
            VStack(alignment: .leading, spacing: 6) {
                Label("Real Telegram Stars", systemImage: "info.circle")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(themeManager.theme.textPrimary)
                Text("This integration does not request or modify a real Stars balance. If a future TDLib version exposes read-only balance data, it will be shown as a separate source and will never be mixed with these DEMO values.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(themeManager.theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
