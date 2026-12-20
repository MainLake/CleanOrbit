import Foundation
import Observation
import OrbitDomain

/// ViewModel para el Desinstalador Completo y Cazador de Huérfanos.
@MainActor
@Observable
public final class UninstallerViewModel {
    public private(set) var apps: [InstalledAppRecord] = []
    public private(set) var orphanedLeftovers: [OrphanedLeftover] = []
    public private(set) var isLoading = false
    public private(set) var feedbackMessage: String?
    /// Indica que la última acción no se completó del todo.
    public private(set) var feedbackIsWarning = false
    public var searchQuery = ""
    public let terminalTools: TerminalToolsViewModel?

    private let inventoryScanner: any AppInventoryScanner
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let runningAppsProvider: any RunningAppsProvider
    private let history: CleanupHistoryUseCase?
    private let onStorageChanged: @MainActor () async -> Void

    public init(
        inventoryScanner: any AppInventoryScanner,
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        runningAppsProvider: any RunningAppsProvider,
        terminalTools: TerminalToolsViewModel? = nil,
        history: CleanupHistoryUseCase? = nil,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.inventoryScanner = inventoryScanner
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.runningAppsProvider = runningAppsProvider
        self.terminalTools = terminalTools
        self.history = history
        self.onStorageChanged = onStorageChanged
    }

    public var filteredApps: [InstalledAppRecord] {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else { return apps }
        let q = searchQuery.lowercased()
        return apps.filter {
            $0.displayName.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
        }
    }

    public var selectedOrphansBytes: Int64 {
        orphanedLeftovers.filter(\.isSelected).reduce(0) { $0 + $1.allocatedBytes }
    }

    public func refreshInventory() async {
        guard !isLoading else { return }
        isLoading = true
        showFeedback(nil)
        let report = await inventoryScanner.scanInventory()
        apps = report.apps
        orphanedLeftovers = report.orphanedLeftovers
        isLoading = false
    }

    public func reloadIfLoaded() async {
        if !apps.isEmpty { await refreshInventory() }
        await terminalTools?.reloadIfLoaded()
    }

    public func closeAppGracefully(_ app: InstalledAppRecord) async {
        let closed = await runningAppsProvider.terminateGracefully(bundleIdentifier: app.bundleIdentifier)
        if closed {
            await refreshInventory()
            showFeedback(String(localized: "«\(app.displayName)» está cerrada. Ya puedes desinstalarla."))
        } else {
            showFeedback(String(localized: "No se pudo cerrar «\(app.displayName)». Revisa si tiene documentos sin guardar."), isWarning: true)
        }
    }

    public func toggleOrphan(_ id: UUID) {
        guard let idx = orphanedLeftovers.firstIndex(where: { $0.id == id }) else { return }
        orphanedLeftovers[idx].isSelected.toggle()
    }

    public func cleanSelectedOrphans() async {
        let chosen = orphanedLeftovers.filter(\.isSelected)
        let allowedURLs = chosen.map(\.url).filter { safetyValidator.validateAppDataRemoval(of: $0).isAllowed }
        guard !allowedURLs.isEmpty else { return }

        let result = await trashService.moveToTrash(urls: allowedURLs)
        let trashedSet = Set(result.trashedURLs.map { $0.standardizedFileURL.path })
        let freed = chosen.filter { trashedSet.contains($0.url.standardizedFileURL.path) }.reduce(Int64(0)) { $0 + $1.allocatedBytes }

        await recordOrphans(result.records, from: chosen)
        orphanedLeftovers.removeAll { trashedSet.contains($0.url.standardizedFileURL.path) }
        var message = String(localized: "En la Papelera: \(OrbitCountFormatter.string(result.trashedURLs.count, "elemento", "elementos")) (\(OrbitByteFormatter.string(fromBytes: freed))).")
        if let failure = result.failures.first {
            message += " " + String(localized: "Sin mover: \(OrbitCountFormatter.string(result.failures.count, "elemento", "elementos")). \(failure.humanReason)")
        }
        showFeedback(message, isWarning: !result.failures.isEmpty)
        await onStorageChanged()
    }

    public func uninstallAppCompletely(_ app: InstalledAppRecord) async {
        guard !app.isSystemOrProtected, !app.isCurrentlyRunning else { return }
        // El inventario puede ser antiguo: se comprueba otra vez justo antes de mover nada.
        guard runningAppsProvider.runningApplicationsByBundleID()[app.bundleIdentifier] == nil else {
            if let idx = apps.firstIndex(where: { $0.id == app.id }) {
                apps[idx] = app.withRunningState(true)
            }
            showFeedback(String(localized: "«\(app.displayName)» está abierta. Ciérrala antes de desinstalarla."), isWarning: true)
            return
        }
        guard safetyValidator.validateDeletion(of: app.bundleURL).isAllowed else {
            showFeedback(String(localized: "«\(app.displayName)» está protegida y no se puede desinstalar."), isWarning: true)
            return
        }

        // Primero la app: si no se puede mover, sus datos se quedan donde están.
        let bundleResult = await trashService.moveToTrash(urls: [app.bundleURL])
        guard !bundleResult.trashedURLs.isEmpty else {
            let reason = bundleResult.failures.first?.humanReason ?? String(localized: "No se encontró la aplicación.")
            showFeedback(String(localized: "No se desinstaló «\(app.displayName)» ni se borraron sus datos. \(reason)"), isWarning: true)
            return
        }

        let supportURLs = app.supportURLs.filter { safetyValidator.validateAppDataRemoval(of: $0).isAllowed }
        let supportResult = await trashService.moveToTrash(urls: supportURLs)
        let remaining = app.supportURLs.count - supportResult.trashedURLs.count

        await recordUninstall(of: app, records: bundleResult.records + supportResult.records)
        apps.removeAll { $0.id == app.id }
        showFeedback(
            remaining == 0
                ? String(localized: "«\(app.displayName)» y sus datos están en la Papelera (\(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes))). Puedes deshacerlo en Historial.")
                : String(localized: "«\(app.displayName)» está en la Papelera. Sin mover: \(OrbitCountFormatter.string(remaining, "carpeta", "carpetas"))."),
            isWarning: remaining > 0
        )
        await onStorageChanged()
    }

    private func recordOrphans(_ records: [TrashedItemRecord], from chosen: [OrphanedLeftover]) async {
        let items = records.map { record in
            let orphan = chosen.first { $0.url == record.originalURL }
            return CleanupHistoryItem(
                title: orphan?.suspectedAppName ?? record.originalURL.lastPathComponent,
                record: record, allocatedBytes: orphan?.allocatedBytes ?? 0
            )
        }
        await history?.record(title: String(localized: "Restos de apps borradas"), items: items)
    }

    private func recordUninstall(of app: InstalledAppRecord, records: [TrashedItemRecord]) async {
        let items = records.map { record in
            let isBundle = record.originalURL == app.bundleURL
            return CleanupHistoryItem(
                title: isBundle ? app.displayName : String(localized: "Datos de \(app.displayName)"),
                record: record,
                allocatedBytes: isBundle ? app.appBundleBytes : app.supportSizes[record.originalURL] ?? 0
            )
        }
        await history?.record(title: String(localized: "Desinstalación: \(app.displayName)"), items: items)
    }

    private func showFeedback(_ message: String?, isWarning: Bool = false) {
        feedbackMessage = message
        feedbackIsWarning = isWarning
    }
}
