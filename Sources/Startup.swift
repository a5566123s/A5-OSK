import Foundation
import ServiceManagement

// Use the system's registration as the only source of truth. The user can
// revoke a login item in System Settings without relaunching the app.
struct LoginItem {
    var status: () -> SMAppService.Status = { SMAppService.mainApp.status }
    var register: () throws -> Void = { try SMAppService.mainApp.register() }
    var unregister: () throws -> Void = { try SMAppService.mainApp.unregister() }
    var openSettings: () -> Void = { SMAppService.openSystemSettingsLoginItems() }

    func toggle() throws {
        switch status() {
        case .enabled: try unregister()
        case .notRegistered, .notFound: try register()
        case .requiresApproval: openSettings()
        @unknown default: openSettings()
        }
    }
}

enum Startup {
    static let showKey = "showKeyboardAtLaunch"

    static func showKeyboard(defaults: UserDefaults, mode: AutoMode) -> Bool {
        // Preserve pre-switch behavior until the user makes an explicit choice.
        (defaults.object(forKey: showKey) as? Bool) ?? (mode == .off)
    }

    // This machine-wide preference has no public setter. Treat absent or
    // unrecognizable values as unknown and leave changes to System Settings.
    static func loginKeyboard(at url: URL = URL(fileURLWithPath: "/Library/Preferences/com.apple.loginwindow.plist")) -> Bool? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let settings = plist["accessibilitySettings"] as? [String: Any] else { return nil }
        return settings["virtualKeyboardOnOff"] as? Bool
    }

    enum FileVault {
        case on, off, unknown

        init(output: String, exitCode: Int32) {
            guard exitCode == 0 else { self = .unknown; return }
            switch output.components(separatedBy: .newlines).first {
            case "FileVault is On.": self = .on
            case "FileVault is Off.": self = .off
            default: self = .unknown
            }
        }

        static func read() -> Self {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/fdesetup")
            process.arguments = ["status"]
            process.environment = ["LC_ALL": "C", "LANG": "C"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return .unknown }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return Self(output: String(decoding: data, as: UTF8.self), exitCode: process.terminationStatus)
        }
    }
}
