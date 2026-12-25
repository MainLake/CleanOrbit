import OrbitDomain
import SwiftUI

/// Pantalla de Limpieza rápida y Limpieza profunda.
public struct ScanDashboardView: View {
    @Bindable private var viewModel: CleanScanViewModel

    public init(viewModel: CleanScanViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollViewReader { scroll in
            content
                // El resultado sale arriba: se lleva allí a quien limpió desde el final de la lista.
                .onChange(of: viewModel.isCleaning) { _, isCleaning in
                    if !isCleaning { withAnimation { scroll.scrollTo(Self.topID, anchor: .top) } }
                }
        }
        .navigationTitle(viewModel.mode.title)
    }

    private static let topID = "top"

    private var content: some View {
        ScrollView {
            VStack(spacing: 24) {
                heroHeaderCard

                if let cleanupResult = viewModel.lastCleanupResult {
                    CleanupResultBannerView(
                        result: cleanupResult,
                        nameOfFailed: viewModel.displayName(of:),
                        isBusy: viewModel.isCleaning,
                        isConfirming: $viewModel.isAwaitingPendingTrashConfirmation,
                        onUndo: viewModel.canUndoLastCleanup ? { Task { await viewModel.undoLastCleanup() } } : nil,
                        onRequestEmpty: viewModel.requestEmptyPendingTrash,
                        onConfirmEmpty: { Task { await viewModel.emptyPendingTrashNow() } }
                    )
                }

                let unreadableAreas = viewModel.report?.unreadableAreas ?? []
                if !unreadableAreas.isEmpty && !viewModel.isScanning {
                    UnreadableAreasNoticeView(areas: unreadableAreas)
                }

                if !viewModel.groupedCategories.isEmpty {
                    categoriesSection
                } else if viewModel.report != nil && !viewModel.isScanning && unreadableAreas.isEmpty {
                    CleanSlateCardView()
                }

                if viewModel.report != nil, let insights = viewModel.insights {
                    StorageInsightsSectionView(
                        viewModel: insights, insights: viewModel.visibleInsights, canTrash: !viewModel.isDryRunEnabled
                    )
                }
            }
            .padding(24)
            .id(Self.topID)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                FeedbackBar(message: viewModel.undoMessage, isWarning: viewModel.undoIsWarning) { viewModel.undoMessage = nil }
                if let insights = viewModel.insights { PersonalFileFeedbackBar(viewModel: insights) }
                ScanCleanupBar(viewModel: viewModel)
            }
        }
        .confirmationDialog(
            "¿Borrar para siempre lo que está en la Papelera?",
            isPresented: $viewModel.isAwaitingPermanentDeletionConfirmation
        ) {
            Button("Borrar para siempre y limpiar", role: .destructive) {
                Task { await viewModel.performCleanup(permanentDeletionConfirmed: true) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            let trashItems = viewModel.selectedTrashItems
            let bytes = trashItems.reduce(Int64(0)) { $0 + $1.allocatedBytes }
            Text("Vas a borrar \(OrbitCountFormatter.string(trashItems.count, "elemento", "elementos")) de la Papelera (\(OrbitByteFormatter.string(fromBytes: bytes))). No se puede deshacer. Lo demás que marcaste irá a la Papelera.")
        }
    }

    private var heroHeaderCard: some View {
        HStack(spacing: 32) {
            OrbitalRingView(state: viewModel.ringState)
                .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.mode.title)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(viewModel.mode.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                statusDescription

                ScanActionButtonsView(viewModel: viewModel)
                    .fixedSize()
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(OrbitTheme.orbitGradient.opacity(0.28), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusDescription: some View {
        if viewModel.isScanning {
            Text(viewModel.currentRuleLabel)
                .font(.callout)
                .foregroundStyle(OrbitTheme.accentCyan)
        } else if let report = viewModel.report, !report.items.isEmpty {
            Text("Encontrados: **\(OrbitByteFormatter.string(fromBytes: report.totalDiscoveredBytes))** (\(OrbitCountFormatter.string(report.items.count, "elemento", "elementos"))). \(reviewHint)")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if viewModel.report == nil {
            Text("Viene marcado lo que las apps vuelven a crear. El resto lo eliges tú.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var reviewHint: String {
        let pending = viewModel.bytesAwaitingReview
        guard pending > 0 else { return String(localized: "Se enviarán a la Papelera.") }
        return String(localized: "Quedan \(OrbitByteFormatter.string(fromBytes: pending)) sin marcar.")
    }

    private var categoriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Lo que encontramos")
                    .font(.headline)
                Spacer()
                Button("Marcar solo lo seguro") {
                    viewModel.selectOnlySafeAuto()
                }
                .buttonStyle(.link)
                .font(.caption.weight(.semibold))
            }

            ForEach(viewModel.groupedCategories, id: \.category) { group in
                CleanupCategorySectionView(
                    category: group.category,
                    items: group.items,
                    totalBytes: group.totalBytes,
                    closingItemID: viewModel.closingItemID,
                    onToggleItem: { viewModel.toggleItem($0) },
                    onCloseRunningApp: { id in Task { await viewModel.closeRunningAppAndSelect(id) } },
                    onSetAllInCategory: { viewModel.setCategorySelection(group.category, isSelected: $0) }
                )
            }
        }
    }
}
