/// Versión con formato semver, como `0.2.0` o `v0.2.0-beta.1`. Ignora los metadatos de compilación (`+…`).
public struct AppVersion: Hashable, Comparable, Sendable, CustomStringConvertible {
    private enum Identifier: Hashable {
        case number(Int)
        case text(String)
    }

    private let core: [Int]
    private let preRelease: [Identifier]
    /// Sin el prefijo `v` ni los metadatos de compilación.
    public let description: String

    public var isPreRelease: Bool { !preRelease.isEmpty }

    /// `nil` si la etiqueta no es una versión.
    public init?(_ tag: String) {
        let unprefixed = tag.hasPrefix("v") ? tag.dropFirst() : tag[...]
        let text = unprefixed.prefix { $0 != "+" }
        let parts = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let numbers = parts.first?.split(separator: ".", omittingEmptySubsequences: false) else { return nil }

        let core = numbers.compactMap(Self.number)
        guard numbers.count == 3, core.count == 3 else { return nil }

        var preRelease: [Identifier] = []
        if parts.count == 2 {
            for piece in parts[1].split(separator: ".", omittingEmptySubsequences: false) {
                guard let identifier = Self.identifier(piece) else { return nil }
                preRelease.append(identifier)
            }
        }
        self.core = core
        self.preRelease = preRelease
        description = String(text)
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.core != rhs.core { return lhs.core.lexicographicallyPrecedes(rhs.core) }
        // Una preliminar va antes que la versión final del mismo número.
        if lhs.preRelease.isEmpty || rhs.preRelease.isEmpty {
            return !lhs.preRelease.isEmpty && rhs.preRelease.isEmpty
        }
        return lhs.preRelease.lexicographicallyPrecedes(rhs.preRelease) { left, right in
            switch (left, right) {
            case let (.number(a), .number(b)): return a < b
            case let (.text(a), .text(b)): return a < b
            case (.number, .text): return true
            case (.text, .number): return false
            }
        }
    }

    private static func isDigits(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func number(_ text: Substring) -> Int? {
        guard isDigits(text), text == "0" || !text.hasPrefix("0") else { return nil }
        return Int(text)
    }

    private static func identifier(_ text: Substring) -> Identifier? {
        if isDigits(text) { return number(text).map(Identifier.number) }
        let isValid = !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return isValid ? .text(String(text)) : nil
    }
}
