import Foundation
import Observation
import OrbitDomain

/// ViewModel de "También ocupa espacio": explica y, si el usuario lo confirma, envía un archivo suyo a la Papelera.
@MainActor
@Observable
public final class StorageInsightsViewModel {
    public private(set) var insights: [StorageInsight] = []
    public private(set) var isLoading = false
    public private(set) var isBusy = false
    public private(set) var feedbackMessage: String?
    public private(set) var feedbackIsWarning = false
    /// Archivo a la espera de que el usuario confirme.
    public var pendingConfirmation: StorageInsight?

    private let provider: any StorageInsightsProvider
    private let trashFile: TrashPersonalFileUseCase
    private let onStorageChanged: @MainActor () async -> Void
    private var loadTask: Task<Void, Never>?
    private var trashedInsights: [UUID: StorageInsight] = [:]
    private var lastEntryID: UUID?

    public init(
        provider: any StorageInsightsProvider,
        trashFile: TrashPersonalFileUseCase,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.provider = provider
        self.trashFile = trashFile
        self.onStorageChanged = onStorageChanged
    }

    public var canUndo: Bool { lastEntryID != nil }

    public func load() {
        loadTask?.cancel()
        insights = []
        trashedInsights = [:]
        showFeedback(nil)
        isLoading = true
        loadTask = Task {
            let found = await provider.findInsights()
            guard !Task.isCancelled else { return }
            insights = found
            isLoading = false
        }
    }

    func waitUntilLoaded() async {
        while isLoading, let task = loadTask { await task.value }
    }

    public func cancelLoading() {
        loadTask?.cancel()
        isLoading = false
    }

    /// La vista debe pedir antes confirmación mediante `pendingConfirmation`.
    /// Devuelve la entrada del historial, si se movió.
    @discardableResult
    public func moveToTrash(_ insight: StorageInsight) async -> UUID? {
        guard !isBusy else { return nil }
        isBusy = true
        defer { isBusy = false }

        switch await trashFile.execute(insight) {
        case .failed(let reason):
            showFeedback(String(localized: "No se movió «\(insight.title)». \(reason)"), isWarning: true)
            return nil
        case .trashed(let item, let entryID):
            trashedInsights[item.id] = insight
            insights.removeAll { $0.id == insight.id }
            let size = OrbitByteFormatter.string(fromBytes: insight.allocatedBytes)
            showFeedback(String(localized: "«\(insight.title)» está en la Papelera. Al vaciarla se liberan \(size)."))
            lastEntryID = entryID
            await onStorageChanged()
            return entryID
        }
    }

    public func undoLast() async {
        guard let entryID = lastEntryID, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let result = await trashFile.undo(entryID: entryID)
        applyRestored(result.restored)
        showFeedback(result.summary, isWarning: !result.failures.isEmpty)
        if !result.restored.isEmpty { await onStorageChanged() }
    }

    public func dismissFeedback() { showFeedback(nil) }

    /// Vuelve a mostrar lo que se devolvió, también si se deshizo desde Historial.
    public func applyRestored(_ restored: [CleanupHistoryItem]) {
        let returning = restored.compactMap { trashedInsights.removeValue(forKey: $0.id) }
        guard !returning.isEmpty else { return }
        insights = (insights + returning).sorted { $0.allocatedBytes > $1.allocatedBytes }
        showFeedback(nil)
    }

    private func showFeedback(_ message: String?, isWarning: Bool = false) {
        feedbackMessage = message
        feedbackIsWarning = isWarning
        lastEntryID = nil
    }
}
