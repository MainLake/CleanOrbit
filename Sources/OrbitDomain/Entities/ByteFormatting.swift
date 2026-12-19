import Foundation

/// Formateador unificado y consistente de tamaños de almacenamiento para humanos.
public enum OrbitByteFormatter {
    public static func string(fromBytes bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }
}
