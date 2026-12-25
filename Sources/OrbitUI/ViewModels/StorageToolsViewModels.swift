import Foundation
import Observation
import OrbitDomain

/// ViewModel para el mapa del disco con cancelación cooperativa.
@MainActor
@Observable
public final class SpaceMapViewModel {
    public private(set) var currentRootNode: SpaceNode? {
        didSet { refreshRemovals() }
    }
    /// Qué se puede quitar de la carpeta actual. Se calcula fuera del hilo principal.
    public private(set) var removals: [URL: ManualRemoval] = [:]
    public private(set) var breadcrumbs: [URL] = []
    public private(set) var isLoading = false
    public private(set) var statusBanner: String?
    /// Fracción analizada de la carpeta actual (0...1).
    public private(set) var loadProgress: Double = 0

    private let scanner: any SpaceMapScanner
    private let safetyValidator: any PathSafetyValidator
    private let trashService: any TrashService
    private let runningAppsProvider: (any RunningAppsProvider)?
    private let homeDirectory: URL
    private let history: CleanupHistoryUseCase?
    private let onStorageChanged: @MainActor () async -> Void
    private var navigationTask: Task<Void, Never>?
    private var navigationID = UUID()
    private var removalsTask: Task<Void, Never>?
    private var index = SpaceMapIndex()

    public init(
        scanner: any SpaceMapScanner,
        safetyValidator: any PathSafetyValidator,
        trashService: any TrashService,
        runningAppsProvider: (any RunningAppsProvider)? = nil,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        history: CleanupHistoryUseCase? = nil,
        onStorageChanged: @escaping @MainActor () async -> Void = {}
    ) {
        self.scanner = scanner
        self.safetyValidator = safetyValidator
        self.trashService = trashService
        self.runningAppsProvider = runningAppsProvider
        self.homeDirectory = homeDirectory
        self.history = history
        self.onStorageChanged = onStorageChanged
    }

    public func loadInitialHome() {
        guard currentRootNode == nil, !isLoading else { return }
        navigate(to: homeDirectory, resetBreadcrumbs: true)
    }

    public var canGoUp: Bool { breadcrumbs.count > 1 }

    public func goUp() {
        guard canGoUp else { return }
        navigate(to: breadcrumbs[breadcrumbs.count - 2])
    }

    /// Vuelve a medir solo la carpeta actual.
    public func remeasureCurrentFolder() {
        guard let current = breadcrumbs.last else { return }
        navigate(to: current, forceMeasure: true)
    }

    /// Una carpeta ya medida se abre al instante; las demás se miden una sola vez.
    public func navigate(to directoryURL: URL, resetBreadcrumbs: Bool = false, forceMeasure: Bool = false) {
        navigationTask?.cancel()
        statusBanner = nil
        let currentID = UUID()
        navigationID = currentID

        if resetBreadcrumbs {
            breadcrumbs = [directoryURL]
        } else if let existingIndex = breadcrumbs.firstIndex(of: directoryURL) {
            breadcrumbs = Array(breadcrumbs.prefix(through: existingIndex))
        } else {
            breadcrumbs.append(directoryURL)
        }

        if !forceMeasure, let known = index.node(at: directoryURL) {
            currentRootNode = known
            isLoading = false
            return
        }

        isLoading = true
        loadProgress = 0
        let activeScanner = scanner
        let onProgress: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor in self?.updateProgress(fraction, for: currentID) }
        }
        navigationTask = Task {
            let node = await activeScanner.scanDirectory(at: directoryURL, maxChildrenPerLevel: 40, onProgress: onProgress)
            guard !Task.isCancelled else { return }
            if let node {
                index.insert(node)
                currentRootNode = index.node(at: directoryURL) ?? node
            } else {
                currentRootNode = nil
                statusBanner = String(localized: "macOS bloqueó esta carpeta. Activa el Acceso total al disco para verla.")
            }
            isLoading = false
        }
    }

    /// Vuelve a medir la carpeta actual si ya se había abierto.
    public func reloadIfLoaded() {
        guard currentRootNode != nil else { return }
        index = SpaceMapIndex()
        remeasureCurrentFolder()
    }

    /// Ignora avisos tardíos de una carpeta que el usuario ya abandonó.
    private func updateProgress(_ fraction: Double, for id: UUID) {
        guard id == navigationID, isLoading else { return }
        loadProgress = max(loadProgress, fraction)
    }

    private func refreshRemovals() {
        removalsTask?.cancel()
        let urls = currentRootNode?.children.map(\.url) ?? []
        let validator = safetyValidator
        removalsTask = Task {
            let result = await Task.detached(priority: .userInitiated) {
                Dictionary(urls.map { ($0, validator.manualRemoval(of: $0)) }, uniquingKeysWith: { first, _ in first })
            }.value
            if !Task.isCancelled { removals = result }
        }
    }

    public func moveNodeToTrash(_ node: SpaceNode) async {
        let validator = safetyValidator
        let apps = runningAppsProvider
        let (removal, openApp) = await Task.detached {
            (validator.manualRemoval(of: node.url), apps?.runningAppName(using: node.url))
        }.value
        if case .blocked(let reason) = removal {
            statusBanner = reason
            return
        }
        if let openApp {
            statusBanner = openApp == CleanupItem.systemProcessName
                ? String(localized: "macOS lo está usando")
                : String(localized: "«\(openApp)» está abierta. Ciérrala y vuelve a intentarlo.")
            return
        }

        let result = await trashService.moveToTrash(urls: [node.url])
        if let record = result.records.first {
            let item = CleanupHistoryItem(title: node.name, record: record, allocatedBytes: node.allocatedBytes)
            await history?.record(title: String(localized: "Mapa del disco: \(node.name)"), items: [item])
            await onStorageChanged()
            index.remove(node.url)
            // Si mientras tanto se abrió otra carpeta, su medición ya está en marcha.
            if !isLoading, let currentURL = breadcrumbs.last, let updated = index.node(at: currentURL) {
                currentRootNode = updated
            }
            statusBanner = String(localized: "«\(node.name)» está en la Papelera (\(OrbitByteFormatter.string(fromBytes: node.allocatedBytes))). Puedes deshacerlo en Historial.")
        } else if let failure = result.failures.first {
            statusBanner = failure.humanReason
        } else {
            statusBanner = String(localized: "El archivo ya no está ahí.")
        }
    }
}
