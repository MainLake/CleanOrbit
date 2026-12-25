import Foundation
import Observation
import OrbitDomain

/// ViewModel del historial de limpiezas.
@MainActor
@Observable
public final class CleanupHistoryViewModel {
    public private(set) var entries: [CleanupHistoryEntry] = []
    public private(set) var restorableIDs: Set<UUID> = []
    public private(set) var hasLoaded = false
    public private(set) var isRestoring = false
    public private(set) var feedbackMessage: String?
    public private(set) var feedbackIsWarning = false

    private let history: CleanupHistoryUseCase
    private let onRestored: @MainActor ([CleanupHistoryItem]) async -> Void

    public init(
        history: CleanupHistoryUseCase,
        onRestored: @escaping @MainActor ([CleanupHistoryItem]) async -> Void = { _ in }
    ) {
        self.history = history
        self.onRestored = onRestored
    }

    /// Vuelve a mirar la Papelera: el usuario pudo vaciarla desde Finder.
    public func refresh() async {
        entries = await history.entries()
        restorableIDs = await history.restorableItemIDs()
        hasLoaded = true
    }

    public func restorableItems(in entry: CleanupHistoryEntry) -> [CleanupHistoryItem] {
        entry.items.filter { !$0.isRestored && restorableIDs.contains($0.id) }
    }

    public func dismissFeedback() { feedbackMessage = nil }

    public func undo(_ entry: CleanupHistoryEntry) async {
        await restore(Set(restorableItems(in: entry).map(\.id)), from: entry)
    }

    public func restore(_ itemIDs: Set<UUID>, from entry: CleanupHistoryEntry) async {
        guard !itemIDs.isEmpty, !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }

        let result = await history.undo(entryID: entry.id, itemIDs: itemIDs)
        feedbackMessage = result.summary
        feedbackIsWarning = !result.failures.isEmpty
        await refresh()
        if !result.restored.isEmpty { await onRestored(result.restored) }
    }
}
