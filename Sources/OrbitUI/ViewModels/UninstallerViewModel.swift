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
    public internal(set) var feedbackMessage: String?
    /// Indica que la última acción no se completó del todo.
    public internal(set) var feedbackIsWarning = false
    /// Lo último enviado a la Papelera desde aquí, mientras se pueda deshacer con el aviso a la vista.
    var lastEntryID: UUID?
    public internal(set) var isUndoing = false
    public var searchQuery = ""
    public let terminalTools: TerminalToolsViewModel?

    private let inventoryScanner: any AppInventoryScanner
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let runningAppsProvider: any RunningAppsProvider
    let history: CleanupHistoryUseCase?
    let onStorageChanged: @MainActor () async -> Void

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

    public var selectedOrphansCount: Int {
        orphanedLeftovers.filter(\.isSelected).count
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
        guard !chosen.isEmpty else { return }
        var allowedURLs: [URL] = []
        var failures: [TrashItemFailure] = []
        for url in chosen.map(\.url) {
            switch safetyValidator.validateAppDataRemoval(of: url) {
            case .allowed: allowedURLs.append(url)
            case .blocked(let reason): failures.append(TrashItemFailure(url: url, humanReason: reason))
            }
        }

        let result = await trashService.moveToTrash(urls: allowedURLs)
        failures += result.failures
        let trashedSet = Set(result.trashedURLs.map { $0.standardizedFileURL.path })
        let items = chosen.historyItems(for: result.records)

        let entryID = await history?.record(title: String(localized: "Restos de apps borradas"), items: items)
        orphanedLeftovers.removeAll { trashedSet.contains($0.url.standardizedFileURL.path) }
        let freed = items.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        var message = String(localized: "En la Papelera: \(OrbitCountFormatter.string(items.count, "elemento", "elementos")) (\(OrbitByteFormatter.string(fromBytes: freed))).")
        if let failure = failures.first {
            message += " " + String(localized: "Sin mover: \(OrbitCountFormatter.string(failures.count, "elemento", "elementos")). \(failure.humanReason)")
        }
        showFeedback(message, isWarning: !failures.isEmpty)
        lastEntryID = entryID
        await onStorageChanged()
    }

    /// Con `removingData` en falso solo se mueve la app; sus carpetas de datos no se tocan.
    public func uninstall(_ app: InstalledAppRecord, removingData: Bool) async {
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

        var records = bundleResult.records
        if removingData {
            let supportURLs = app.supportURLs.filter { safetyValidator.validateAppDataRemoval(of: $0).isAllowed }
            if !supportURLs.isEmpty { records += await trashService.moveToTrash(urls: supportURLs).records }
        }
        let items = app.historyItems(for: records)
        let remaining = app.supportURLs.count - (records.count - bundleResult.records.count)

        let entryID = await history?.record(title: String(localized: "Desinstalación: \(app.displayName)"), items: items)
        apps.removeAll { $0.id == app.id }
        let movedBytes = items.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        showFeedback(
            uninstallMessage(for: app, removingData: removingData, movedBytes: movedBytes, remaining: remaining),
            isWarning: removingData && remaining > 0
        )
        lastEntryID = entryID
        // La búsqueda que la encontró ya no tiene resultados: se vuelve a la lista completa.
        if filteredApps.isEmpty { searchQuery = "" }
        await onStorageChanged()
    }

    private func uninstallMessage(for app: InstalledAppRecord, removingData: Bool, movedBytes: Int64, remaining: Int) -> String {
        let size = OrbitByteFormatter.string(fromBytes: movedBytes)
        if app.supportURLs.isEmpty {
            return String(localized: "«\(app.displayName)» está en la Papelera (\(size)). Puedes deshacerlo en Historial.")
        }
        if !removingData {
            return String(localized: "«\(app.displayName)» está en la Papelera (\(size)). Sus datos siguen en tu Mac. Puedes deshacerlo en Historial.")
        }
        if remaining > 0 {
            return String(localized: "«\(app.displayName)» está en la Papelera. Sin mover: \(OrbitCountFormatter.string(remaining, "carpeta", "carpetas")).")
        }
        return String(localized: "«\(app.displayName)» y sus datos están en la Papelera (\(size)). Puedes deshacerlo en Historial.")
    }
}
