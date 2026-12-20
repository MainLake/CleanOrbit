import Foundation

/// Identificador técnico de una app (ej. `com.fabricante.MiAplicacion.helper`) separado en segmentos.
struct AppIdentifier {
    private static let domains: Set<String> = [
        "com", "org", "io", "net", "app", "dev", "me", "co", "us", "edu", "gov", "info", "xyz", "tech", "cloud"
    ]

    /// Segmentos finales que describen la plataforma o una pieza de la app, no su nombre (en minúsculas).
    private static let genericSegments: Set<String> = [
        "mac", "macos", "macosx", "macsys", "osx", "darwin", "ios", "x64", "arm64", "universal",
        "desktop", "desktopclient", "app", "application", "client", "electron", "native", "ipn", "setapp",
        "helper", "shipit", "updater", "launcher", "agent", "daemon", "service", "renderer", "gpu", "plugin", "extension",
        "default", "main", "prod", "production", "release", "stable", "beta",
        "cache", "caches", "imagecache"
    ]

    let segments: [String]

    /// Devuelve `nil` si el nombre no tiene forma de identificador, como «Slack» o «GitHub Desktop».
    init?(_ rawName: String) {
        let segments = rawName.split(separator: ".").map(String.init)
        guard segments.count >= 2, let first = segments.first?.lowercased() else { return nil }

        let isCountryDomain = first.count == 2 && first.allSatisfy { $0.isASCII && $0.isLetter }
        if !Self.domains.contains(first) && !isCountryDomain {
            // Dominios poco comunes («company.thebrowser.Browser»), sin confundirlos con versiones («Editor 2.1.0»).
            guard segments.count >= 3,
                  !rawName.contains(" "),
                  segments.allSatisfy({ $0.first?.isLetter == true }) else { return nil }
        }
        self.segments = segments
    }

    var isFromApple: Bool {
        segments[0].lowercased() == "com" && segments[1].lowercased() == "apple"
    }

    /// El identificador completo y sus versiones sin los segmentos del final, de más a menos concreto.
    /// Nunca baja de dos segmentos.
    var candidates: [String] {
        (2...segments.count).reversed().map { segments.prefix($0).joined(separator: ".") }
    }

    /// El último segmento con sentido para una persona. Si todos son genéricos, el del fabricante.
    var meaningfulSegment: String {
        let meaningful = segments.dropFirst().last { !Self.isGeneric($0) } ?? segments[1]
        return Self.withoutStoreSuffix(meaningful)
    }

    private static func isGeneric(_ segment: String) -> Bool {
        genericSegments.contains(withoutStoreSuffix(segment).lowercased()) || isGeneratedCode(segment)
    }

    /// Las apps de Setapp añaden «-setapp» a su identificador.
    private static func withoutStoreSuffix(_ segment: String) -> String {
        segment.lowercased().hasSuffix("-setapp") ? String(segment.dropLast("-setapp".count)) : segment
    }

    /// Números y códigos como «230313mzl4w4u92», que no dicen nada a nadie.
    private static func isGeneratedCode(_ segment: String) -> Bool {
        segment.allSatisfy(\.isNumber)
            || (segment.first?.isNumber == true && segment.filter(\.isNumber).count >= 4)
    }
}
