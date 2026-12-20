import Foundation

/// Concordancia de número en los textos: "1 elemento", "2 elementos".
public enum OrbitCountFormatter {
    public static func string(_ count: Int, _ singular: LocalizedStringResource, _ plural: LocalizedStringResource) -> String {
        "\(count) \(String(localized: usesSingular(count) ? singular : plural))"
    }

    /// En francés y en portugués de Brasil, el cero también va en singular.
    private static func usesSingular(_ count: Int) -> Bool {
        let language = Bundle.main.preferredLocalizations.first ?? "es"
        return count == 1 || (count == 0 && (language.hasPrefix("fr") || language.hasPrefix("pt")))
    }
}
