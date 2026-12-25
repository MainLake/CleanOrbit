import OrbitDomain
import SwiftUI

/// Cierre del recorrido: antes y después, lo que falta por liberar y lo que queda, con su motivo.
struct RecoverySummaryView: View {
    @Bindable var viewModel: RecoveryViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(viewModel.cleanedBytes > 0
                    ? "Limpiaste \(OrbitByteFormatter.string(fromBytes: viewModel.cleanedBytes))"
                    : "Revisión terminada")
                    .font(.system(size: 26, weight: .bold, design: .rounded))

                beforeAndAfter
                if !viewModel.pendingTrash.isEmpty { pendingTrashCard }
                if let message = viewModel.purgeFailureMessage {
                    FeedbackNoticeView(message: message, isWarning: true)
                }
                let unreadableAreas = viewModel.scan.report?.unreadableAreas ?? []
                if !unreadableAreas.isEmpty { UnreadableAreasNoticeView(areas: unreadableAreas) }
                remainingSection
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .task { await viewModel.refreshTotals() }
        .confirmationDialog("¿Borrar para siempre lo que limpiaste?", isPresented: $viewModel.isConfirmingPurge) {
            Button("Borrar para siempre", role: .destructive) { Task { await viewModel.purgePendingTrash() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            let count = OrbitCountFormatter.string(viewModel.pendingTrash.count, "elemento", "elementos")
            Text("\(count) (\(OrbitByteFormatter.string(fromBytes: viewModel.pendingTrashBytes))). No se puede deshacer. El resto de tu Papelera no se toca.")
        }
    }

    /// Fija abajo, como en los demás pasos: con la lista larga quedaba fuera de la ventana.
    private var bottomBar: some View {
        HStack(spacing: 12) {
            if !viewModel.steps.isEmpty { Button("Atrás") { viewModel.goBack() } }
            // A la izquierda: un doble clic en «Ver resultado» no debe reiniciar la guía.
            Button("Analizar de nuevo") { Task { await viewModel.start() } }
            Spacer()
        }
        .controlSize(.large)
        .disabled(viewModel.isBusy)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private var beforeAndAfter: some View {
        if let before = viewModel.freeBytesBefore, let now = viewModel.freeBytesNow {
            HStack(spacing: 24) {
                figure("Tenías libres", before, .secondary)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                figure("Tienes libres", now, now >= before ? OrbitTheme.safeGreen : .primary)
                if !viewModel.pendingTrash.isEmpty {
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    figure("Al vaciar la Papelera", now + viewModel.pendingTrashBytes, OrbitTheme.accentCyan)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func figure(_ label: LocalizedStringKey, _ bytes: Int64, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(OrbitByteFormatter.string(fromBytes: bytes))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    private var pendingTrashCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Quedan \(OrbitByteFormatter.string(fromBytes: viewModel.pendingTrashBytes)) en la Papelera")
                    .font(.callout.weight(.semibold))
                Text("Antes de vaciarla, comprueba que tus apps funcionan. Hasta entonces puedes devolverlos desde Historial.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Liberar…") { viewModel.isConfirmingPurge = true }
                .buttonStyle(.borderedProminent)
                .tint(OrbitTheme.accentIndigo)
                .disabled(viewModel.isBusy)
        }
        .padding(16)
        .background(OrbitTheme.accentIndigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var remainingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lo que sigue ocupando espacio").font(.headline)
            ForEach(viewModel.remaining, id: \.title) { entry in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).font(.callout)
                        Text(entry.reason).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(OrbitByteFormatter.string(fromBytes: entry.bytes))
                        .font(.system(.callout, design: .rounded, weight: .medium))
                }
                Divider()
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
