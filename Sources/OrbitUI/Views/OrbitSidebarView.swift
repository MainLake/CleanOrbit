import Observation
import OrbitDomain
import SwiftUI

/// Secciones principales de navegación lateral (módulos claros, sin saturación).
public enum OrbitSection: String, CaseIterable, Identifiable {
    case recovery
    case smartClean
    case deepClean
    case spaceMap
    case uninstaller
    case history

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .recovery: return String(localized: "Recupera espacio")
        case .smartClean: return String(localized: "Limpieza rápida")
        case .deepClean: return String(localized: "Limpieza profunda")
        case .spaceMap: return String(localized: "Mapa del disco")
        case .uninstaller: return String(localized: "Aplicaciones")
        case .history: return String(localized: "Historial")
        }
    }

    public var subtitle: String {
        switch self {
        case .recovery: return String(localized: "Paso a paso")
        case .smartClean: return String(localized: "Temporales y Papelera")
        case .deepClean: return String(localized: "Navegadores, descargas, código")
        case .spaceMap: return String(localized: "Qué ocupa cada carpeta")
        case .uninstaller: return String(localized: "Desinstalar y borrar restos")
        case .history: return String(localized: "Deshacer limpiezas")
        }
    }

    public var symbolName: String {
        switch self {
        case .recovery: return "wand.and.stars"
        case .smartClean: return "sparkles"
        case .deepClean: return "magnifyingglass.circle"
        case .spaceMap: return "square.grid.2x2.fill"
        case .uninstaller: return "square.stack.3d.up.slash"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

/// Estado global ligero de barra lateral.
@MainActor
@Observable
public final class OrbitShellViewModel {
    public var selectedSection: OrbitSection = .recovery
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
    @Environment(UpdateNoticeViewModel.self) private var updateNotice: UpdateNoticeViewModel?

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
                    HStack {
                        Text("CleanOrbit")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                        Spacer(minLength: 0)
                        SettingsLink {
                            Image(systemName: "gearshape").iconHitArea(24)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Ajustes")
                        .accessibilityLabel("Ajustes")
                    }
                    Text("Limpiador de almacenamiento")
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
                    SidebarIcon(symbolName: section.symbolName)
                }
                .padding(.vertical, 3)
                .tag(section)
            }
            .listStyle(.sidebar)

            if let updateNotice, let update = updateNotice.update {
                UpdateNoticeView(update: update, onDismiss: updateNotice.dismiss)
                    .padding(.horizontal, 12)
                    .padding(.bottom, shellViewModel.diskOverview == nil ? 12 : 0)
            }

            if let overview = shellViewModel.diskOverview {
                DiskOverviewCardView(overview: overview)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
    }
}

/// Icono que se lee tanto en una fila normal como en la seleccionada.
private struct SidebarIcon: View {
    let symbolName: String
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Image(systemName: symbolName)
            .foregroundStyle(prominence == .increased ? Color.white : OrbitTheme.accentCyan)
    }
}
