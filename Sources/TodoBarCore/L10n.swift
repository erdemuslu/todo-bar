import Foundation

/// Localized copy for the core module. Keys are the English source strings;
/// `Resources/<lang>.lproj/Localizable.strings` carries translations.
enum L10n {
    private static let resourceBundle: Bundle = {
        let candidates = [Bundle.main.resourceURL, Bundle.main.bundleURL]
        for candidate in candidates {
            if let url = candidate?.appendingPathComponent("TodoBar_TodoBarCore.bundle"),
               let bundle = Bundle(url: url) {
                return bundle
            }
        }
        // Never fail an error path because a resource bundle is missing.
        return .main
    }()

    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: nil, bundle: resourceBundle, value: key, comment: "")
    }
}
