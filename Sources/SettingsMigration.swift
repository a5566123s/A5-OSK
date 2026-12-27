import Foundation

extension UserDefaults {
    // Run before registering defaults, so saved values take precedence.
    func importVikeySettings(from domain: String = "local.vikey.keyboard") {
        guard !bool(forKey: "migratedVikey") else { return }
        let old = persistentDomain(forName: domain) ?? [:]
        for key in ["width", "opacity", "functions", "position", "lastChinese", "autoMode",
                    "ignoredKeyboards", "NSStatusItem Preferred Position VikeyKeyboard"] {
            if object(forKey: key) == nil, let value = old[key] {
                set(value, forKey: key)
            }
        }
        set(true, forKey: "migratedVikey")
    }
}
