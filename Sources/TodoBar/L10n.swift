import Foundation

/// Localized copy for the app module. Keys are the English source strings;
/// `Resources/<lang>.lproj/Localizable.strings` carries translations.
enum L10n {
    private static let resourceBundle: Bundle = {
        let candidates = [Bundle.main.resourceURL, Bundle.main.bundleURL]
        for candidate in candidates {
            if let url = candidate?.appendingPathComponent("TodoBar_TodoBar.bundle"),
               let bundle = Bundle(url: url) {
                return bundle
            }
        }
        // A missing/foreign bundle must never take the popover down. English
        // keys are the fallback.
        return .main
    }()

    static func string(_ key: String, _ arguments: CVarArg...) -> String {
        let format = NSLocalizedString(
            key,
            tableName: nil,
            bundle: resourceBundle,
            value: key,
            comment: ""
        )
        guard !arguments.isEmpty else { return format }
        return String(format: format, arguments: arguments)
    }
}
