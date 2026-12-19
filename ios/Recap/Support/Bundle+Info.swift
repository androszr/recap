import Foundation

extension Bundle {
    /// The name shown under the icon, from the built Info.plist (never a literal).
    var displayName: String {
        let display = infoString("CFBundleDisplayName")
        return display.isEmpty ? infoString("CFBundleName") : display
    }

    /// An Info.plist string value, `""` when missing or not a string.
    func infoString(_ key: String) -> String {
        (object(forInfoDictionaryKey: key) as? String) ?? ""
    }
}
