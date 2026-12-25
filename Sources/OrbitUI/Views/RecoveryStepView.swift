import OrbitDomain
import SwiftUI

/// Una pregunta, lo que hay que decidir y, al pie, siempre a la vista, qué hacer con ello.
struct RecoveryStepView: View {
    @Bindable var viewModel: RecoveryViewModel
    let step: RecoveryStep

    private var scan: CleanScanViewModel { viewModel.scan }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if scan.isDryRunEnabled { simulationNotice }
                suggestion
                content
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if step == .personalFiles, let insights = scan.insights {
                    PersonalFileFeedbackBar(viewModel: insights)
                } else {
                    RecoveryCleanupFeedbackBar(scan: scan)
                }
                RecoveryStepBar(viewModel: viewModel, step: step)
            }
        }
        .confirmationDialog("¿Borrar para siempre lo marcado?", isPresented: $viewModel.isConfirmingTrashStep) {
            Button("Borrar para siempre", role: .destructive) {
                Task { await viewModel.clean(step, permanentDeletionConfirmed: true) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Vas a borrar \(OrbitByteFormatter.string(fromBytes: viewModel.selectedBytes(in: step))) de la Papelera. No se puede deshacer.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: step.symbolName)
                .font(.system(size: 26))
                .foregroundStyle(OrbitTheme.orbitGradient)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                if let index = viewModel.steps.firstIndex(of: step) {
                    Text("Paso \(index + 1) de \(viewModel.steps.count) · \(step.title)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(step.question)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(step.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(OrbitByteFormatter.string(fromBytes: viewModel.bytes(in: step)))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("de \(OrbitByteFormatter.string(fromBytes: viewModel.recoverableAtStart)) encontrados")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
        }
    }

    private var simulationNotice: some View {
        HStack(spacing: 10) {
            FeedbackNoticeView(message: String(localized: "Estás en modo simulación. No se moverá ningún archivo."), isWarning: true)
            Button("Desactivar") { scan.isDryRunEnabled = false }
                .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private var suggestion: some View {
        let pending = viewModel.unselectedSuggestions(in: step)
        if !pending.isEmpty {
            let bytes = OrbitByteFormatter.string(fromBytes: pending.reduce(0) { $0 + $1.allocatedBytes })
            HStack(spacing: 12) {
                Image(systemName: "lightbulb").foregroundStyle(OrbitTheme.accentCyan)
                Text(step == .projects
                    ? "Sin cambios desde hace más de 30 días: \(OrbitCountFormatter.string(pending.count, "carpeta", "carpetas")) (\(bytes))."
                    : "Las apps vuelven a crear \(bytes) de esta lista.")
                    .font(.callout)
                Spacer()
                Button("Marcar") { viewModel.selectSuggestions(in: step) }
                    .buttonStyle(.bordered)
            }
            .padding(12)
            .background(OrbitTheme.accentCyan.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.bytes(in: step) == 0 {
            Label("No queda nada en este paso.", systemImage: "checkmark.seal.fill")
                .font(.callout.weight(.medium))
                .foregroundStyle(OrbitTheme.safeGreen)
        } else if step == .personalFiles, let insights = scan.insights {
            PersonalFilesListView(
                viewModel: insights, files: viewModel.personalFiles, canTrash: !scan.isDryRunEnabled,
                onTrashed: { await viewModel.addToTotals($0) }
            )
        } else {
            LazyVStack(spacing: 8) {
                ForEach(viewModel.items(in: step)) { item in
                    CleanupItemRowView(
                        item: item,
                        isClosingApp: scan.closingItemID == item.id,
                        onToggle: { scan.toggleItem(item.id) },
                        onCloseRunningApp: { Task { await scan.closeRunningAppAndSelect(item.id) } }
                    )
                }
            }
        }
    }
}
