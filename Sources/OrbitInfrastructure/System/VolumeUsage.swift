import Darwin
import Foundation

/// Espacio usado por un volumen concreto. `statfs` no sirve: en APFS varios volúmenes comparten el mismo disco.
enum VolumeUsage {
    static func usedBytes(atMountPoint path: String) -> Int64? {
        var request = attrlist()
        request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        request.volattr = attrgroup_t(0x8000_0000) /* ATTR_VOL_INFO */ | attrgroup_t(ATTR_VOL_SPACEUSED)

        // Respuesta: 4 bytes de longitud y 8 con el espacio usado.
        var response = [UInt8](repeating: 0, count: 32)
        guard getattrlist(path, &request, &response, response.count, 0) == 0 else { return nil }
        return response.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: Int64.self) }
    }
}
