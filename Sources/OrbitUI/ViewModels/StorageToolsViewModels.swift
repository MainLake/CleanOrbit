import Foundation
import Observation
import OrbitDomain

/// ViewModel para el explorador visual Space Map con cancelación cooperativa.
@MainActor
@Observable
public final class SpaceMapViewModel {
    public private(set) var currentRootNode: SpaceNode?
    public private(set) var breadcrumbs: [URL] = []
    public private(set) var isLoading = false
    public private(set) var statusBanner: String?

    private let scanner: any SpaceMapScanner
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let homeDirectory: URL
    private let onStorageChanged: @MainActor () async -> Void
    private var navigationTask: Task<Void, Never>?

    public init(
        scanner: any SpaceMapScanner,
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.scanner = scanner
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.homeDirectory = homeDirectory
        self.onStorageChanged = onStorageChanged
    }

    public func loadInitialHome() {
        guard currentRootNode == nil, !isLoading else { return }
        navigate(to: homeDirectory, resetBreadcrumbs: true)
    }

    public func navigate(to directoryURL: URL, resetBreadcrumbs: Bool = false) {
        navigationTask?.cancel()
        isLoading = true
        statusBanner = nil

        if resetBreadcrumbs {
            breadcrumbs = [directoryURL]
        } else if let existingIndex = breadcrumbs.firstIndex(of: directoryURL) {
            breadcrumbs = Array(breadcrumbs.prefix(through: existingIndex))
        } else {
            breadcrumbs.append(directoryURL)
        }

        let activeScanner = scanner
        navigationTask = Task {
            let node = await activeScanner.scanDirectory(at: directoryURL, maxChildrenPerLevel: 16, maxDepth: 1)
            guard !Task.isCancelled else { return }
            currentRootNode = node
            isLoading = false
        }
    }

    public func moveNodeToTrash(_ node: SpaceNode) async {
        switch safetyValidator.validateDeletion(of: node.url) {
        case .blocked(let reason):
            statusBanner = "Protegido: \(reason)."
            return
        case .allowed:
            break
        }

        let result = await trashService.moveToTrash(urls: [node.url])
        if !result.trashedURLs.isEmpty {
            statusBanner = "'\(node.name)' se movió a la Papelera (\(OrbitByteFormatter.string(fromBytes: node.allocatedBytes)))."
            await onStorageChanged()
            if let currentURL = breadcrumbs.last {
                navigate(to: currentURL)
            }
        } else if let failure = result.failures.first {
            statusBanner = failure.humanReason
        }
    }
}

/// ViewModel para el Desinstalador Completo y Cazador de Huérfanos.
@MainActor
@Observable
public final class UninstallerViewModel {
    public private(set) var apps: [InstalledAppRecord] = []
    public private(set) var orphanedLeftovers: [OrphanedLeftover] = []
    public private(set) var isLoading = false
    public private(set) var feedbackMessage: String?
    public var searchQuery = ""

    private let inventoryScanner: any AppInventoryScanner
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let runningAppsProvider: any RunningAppsProvider
    private let onStorageChanged: @MainActor () async -> Void

    public init(
        inventoryScanner: any AppInventoryScanner,
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        runningAppsProvider: any RunningAppsProvider,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.inventoryScanner = inventoryScanner
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.runningAppsProvider = runningAppsProvider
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
        feedbackMessage = nil
        let report = await inventoryScanner.scanInventory()
        apps = report.apps
        orphanedLeftovers = report.orphanedLeftovers
        isLoading = false
    }

    public func closeAppGracefully(_ app: InstalledAppRecord) async {
        let closed = await runningAppsProvider.terminateGracefully(bundleIdentifier: app.bundleIdentifier)
        if closed {
            await refreshInventory()
            feedbackMessage = "'\(app.displayName)' se cerró correctamente. Ya puedes desinstalarla."
        } else {
            feedbackMessage = "No se pudo cerrar '\(app.displayName)'. Revisa si tiene documentos sin guardar."
        }
    }

    public func toggleOrphan(_ id: UUID) {
        guard let idx = orphanedLeftovers.firstIndex(where: { $0.id == id }) else { return }
        orphanedLeftovers[idx].isSelected.toggle()
    }

    public func cleanSelectedOrphans() async {
        let chosen = orphanedLeftovers.filter(\.isSelected)
        let allowedURLs = chosen.map(\.url).filter { safetyValidator.validateDeletion(of: $0).isAllowed }
        guard !allowedURLs.isEmpty else { return }

        let result = await trashService.moveToTrash(urls: allowedURLs)
        let trashedSet = Set(result.trashedURLs.map { $0.standardizedFileURL.path })
        let freed = chosen.filter { trashedSet.contains($0.url.standardizedFileURL.path) }.reduce(Int64(0)) { $0 + $1.allocatedBytes }

        orphanedLeftovers.removeAll { trashedSet.contains($0.url.standardizedFileURL.path) }
        feedbackMessage = "Se enviaron \(result.trashedURLs.count) residuos huérfanos a la Papelera (\(OrbitByteFormatter.string(fromBytes: freed)))."
        await onStorageChanged()
    }

    public func uninstallAppCompletely(_ app: InstalledAppRecord) async {
        guard !app.isSystemOrProtected, !app.isCurrentlyRunning else { return }
        let safeURLs = ([app.bundleURL] + app.supportURLs).filter { safetyValidator.validateDeletion(of: $0).isAllowed }
        let result = await trashService.moveToTrash(urls: safeURLs)

        if result.trashedURLs.contains(where: { $0.standardizedFileURL.path == app.bundleURL.standardizedFileURL.path }) {
            apps.removeAll { $0.id == app.id }
            feedbackMessage = "'\(app.displayName)' y sus archivos ocultos se movieron a la Papelera (\(OrbitByteFormatter.string(fromBytes: app.totalFootprintBytes)))."
            await onStorageChanged()
        } else if let firstError = result.failures.first {
            feedbackMessage = firstError.humanReason
        }
    }
}
