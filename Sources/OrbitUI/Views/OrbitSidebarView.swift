import Observation
import OrbitDomain
import SwiftUI

/// Secciones principales de navegación lateral (4 módulos claros sin saturación).
public enum OrbitSection: String, CaseIterable, Identifiable {
    case smartClean
    case deepClean
    case spaceMap
    case uninstaller

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smartClean: return "Smart Clean"
        case .deepClean: return "Limpieza Profunda"
        case .spaceMap: return "Space Map"
        case .uninstaller: return "Aplicaciones"
        }
    }

    public var subtitle: String {
        switch self {
        case .smartClean: return "Rápido y 100% seguro"
        case .deepClean: return "Datos del sistema"
        case .spaceMap: return "Mapa visual de disco"
        case .uninstaller: return "Desinstalador y restos"
        }
    }

    public var symbolName: String {
        switch self {
        case .smartClean: return "sparkles"
        case .deepClean: return "magnifyingglass.circle"
        case .spaceMap: return "square.grid.2x2.fill"
        case .uninstaller: return "square.stack.3d.up.slash"
        }
    }
}

/// Estado global ligero de barra lateral.
@MainActor
@Observable
public final class OrbitShellViewModel {
    public var selectedSection: OrbitSection = .smartClean
    public private(set) var diskOverview: DiskOverview?
    public private(set) var hasFullDiskAccess = true
    public var isPermissionBannerDismissed = false

    private let diskMetricsProvider: any DiskMetricsProvider

    public init(diskMetricsProvider: any DiskMetricsProvider) {
        self.diskMetricsProvider = diskMetricsProvider
    }

    public func refreshSystemStatus() async {
        hasFullDiskAccess = diskMetricsProvider.hasFullDiskAccess()
        if let metrics = try? await diskMetricsProvider.fetchStartupDiskOverview() {
            diskOverview = metrics
        }
    }
}

/// Barra lateral desacoplada con estado en vivo del almacenamiento APFS.
struct OrbitSidebarView: View {
    @Bindable var shellViewModel: OrbitShellViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(OrbitTheme.orbitGradient)
                        .frame(width: 32, height: 32)
                    Image(systemName: "sparkles")
                        .foregroundStyle(.white)
                        .font(.callout.weight(.bold))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("CleanOrbit")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text("Open Source macOS Care")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            List(OrbitSection.allCases, selection: $shellViewModel.selectedSection) { section in
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(section.title).font(.subheadline.weight(.medium))
                        Text(section.subtitle).font(.caption2).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: section.symbolName).foregroundStyle(OrbitTheme.accentCyan)
                }
                .padding(.vertical, 3)
                .tag(section)
            }
            .listStyle(.sidebar)

            if let overview = shellViewModel.diskOverview {
                DiskOverviewCardView(overview: overview)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
    }
}
