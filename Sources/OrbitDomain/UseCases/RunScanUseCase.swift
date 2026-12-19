import Foundation

/// Eventos en tiempo real durante el escaneo para actualizar la interfaz sin bloquearla.
public enum ScanProgressEvent: Sendable, Equatable {
    case started(totalRules: Int)
    case ruleFinished(ruleName: String, completedRules: Int, totalRules: Int, discoveredBytesSoFar: Int64)
    case finished(ScanReport)
}

/// Caso de uso: Ejecuta las reglas de escaneo de forma concurrente, valida seguridad y cruza apps abiertas.
public struct RunScanUseCase: Sendable {
    private let rules: [any ScannerRule]
    private let safetyValidator: any PathSafetyValidator
    private let runningAppsProvider: any RunningAppsProvider
    private let homeDirectory: URL
    private let minimumReportableBytes: Int64

    public init(
        rules: [any ScannerRule],
        safetyValidator: any PathSafetyValidator,
        runningAppsProvider: any RunningAppsProvider,
        homeDirectory: URL,
        minimumReportableBytes: Int64 = 64 * 1024
    ) {
        self.rules = rules
        self.safetyValidator = safetyValidator
        self.runningAppsProvider = runningAppsProvider
        self.homeDirectory = homeDirectory
        self.minimumReportableBytes = minimumReportableBytes
    }

    public func executeStream(mode: ScanMode) -> AsyncStream<ScanProgressEvent> {
        let applicableRules = rules.filter { $0.supportedModes.contains(mode) }
        let validator = safetyValidator
        let appsProvider = runningAppsProvider
        let context = ScanContext(
            homeDirectory: homeDirectory,
            mode: mode,
            minimumReportableBytes: minimumReportableBytes
        )

        return AsyncStream { continuation in
            let worker = Task {
                let startTime = Date()
                let totalRules = applicableRules.count
                continuation.yield(.started(totalRules: totalRules))

                let runningApps = appsProvider.runningApplicationsByBundleID()
                var collectedItems: [CleanupItem] = []
                var completedCount = 0

                await withTaskGroup(of: (String, [CleanupItem]).self) { group in
                    for rule in applicableRules {
                        group.addTask {
                            if Task.isCancelled { return (rule.displayName, []) }
                            let found = await rule.scan(context: context)
                            return (rule.displayName, found)
                        }
                    }

                    for await (ruleName, rawItems) in group {
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }

                        let validatedItems = Self.sanitize(
                            items: rawItems,
                            validator: validator,
                            runningApps: runningApps
                        )
                        collectedItems.append(contentsOf: validatedItems)
                        completedCount += 1

                        let currentTotal = collectedItems.reduce(0) { $0 + $1.allocatedBytes }
                        continuation.yield(
                            .ruleFinished(
                                ruleName: ruleName,
                                completedRules: completedCount,
                                totalRules: totalRules,
                                discoveredBytesSoFar: currentTotal
                            )
                        )
                    }
                }

                // Deduplicar por ruta estandarizada y ordenar de mayor a menor ahorro.
                let deduplicated = Self.deduplicateAndSort(collectedItems)
                let duration = Date().timeIntervalSince(startTime)
                let report = ScanReport(
                    mode: mode,
                    scannedAt: Date(),
                    durationSeconds: duration,
                    items: deduplicated
                )
                continuation.yield(.finished(report))
                continuation.finish()
            }

            continuation.onTermination = { _ in
                worker.cancel()
            }
        }
    }

    private static func sanitize(
        items: [CleanupItem],
        validator: any PathSafetyValidator,
        runningApps: [String: String]
    ) -> [CleanupItem] {
        items.compactMap { item in
            guard item.allocatedBytes > 0 else { return nil }
            // Defensa en profundidad: jamás exponer una ruta bloqueada por el guardián.
            guard validator.validateDeletion(of: item.url).isAllowed else {
                return nil
            }

            if let bundleID = item.associatedBundleIdentifier,
               let activeName = runningApps[bundleID] {
                return item.withRunningApp(name: activeName)
            }
            return item
        }
    }

    private static func deduplicateAndSort(_ items: [CleanupItem]) -> [CleanupItem] {
        var seenPaths = Set<String>()
        var unique: [CleanupItem] = []

        for item in items.sorted(by: { $0.allocatedBytes > $1.allocatedBytes }) {
            let standardized = item.url.standardizedFileURL.path
            if seenPaths.insert(standardized).inserted {
                unique.append(item)
            }
        }
        return unique
    }
}
