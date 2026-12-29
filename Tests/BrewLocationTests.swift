import Foundation

@main
struct BrewLocationTests {
    static func main() {
        let home = URL(fileURLWithPath: "/Users/test")
        let arm = URL(fileURLWithPath: "/opt/homebrew", isDirectory: true)
        let intel = URL(fileURLWithPath: "/usr/local", isDirectory: true)
        let custom = URL(fileURLWithPath: "/custom/homebrew")
        let available = [arm, intel, custom]
        let cellar = "/Cellar/a5-osk/1.2.3/libexec/A5 OSK.app"
        let opt = "/opt/a5-osk/libexec/A5 OSK.app"
        let launcher = "/Users/test/Library/Application Support/A5 OSK/Homebrew/A5 OSK.app"

        func check(_ path: String, _ prefixes: [URL], _ expected: URL?, line: UInt = #line) {
            let app = URL(fileURLWithPath: path, isDirectory: true)
            precondition(BrewLocation.prefix(for: app, home: home, available: prefixes) == expected,
                         "Unexpected prefix for \(path) at line \(line)")
        }

        check("/opt/homebrew" + cellar, available, arm)
        check("/usr/local/Cellar/a5-osk/1.2.3_1/libexec/A5 OSK.app", available, intel)
        check("/opt/homebrew" + opt, available, arm)
        check("/usr/local" + opt, available, intel)
        check("/opt/homebrew" + cellar, [intel], nil)
        check("/custom/homebrew" + cellar, available, nil)
        check("/opt/homebrew-extra" + cellar, available, nil)
        check("/opt/homebrew/Cellar/other/1.2.3/libexec/A5 OSK.app", available, nil)
        check("/opt/homebrew/Cellar/a5-osk/latest/libexec/A5 OSK.app", available, nil)
        check("/opt/homebrew/opt/a5-osk/libexec/a5 osk.app", available, nil)
        check("/opt/homebrew/opt/a5-osk/libexec/A5 OSK.app", available, nil)
        check("/opt/homebrew" + opt + "/Contents", available, nil)
        check("/opt/homebrew/." + opt, available, nil)
        check("/opt/homebrew/Cellar/../" + opt.dropFirst(), available, nil)
        check("/opt/homebrew/" + opt, available, nil)

        check(launcher, [custom, arm, arm], arm)
        check(launcher, [intel], intel)
        check(launcher, available, nil)
        check(launcher, [custom], nil)
        check(launcher, [], nil)
        check("/Users/other" + launcher.dropFirst(home.path.count), [arm], nil)

        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let relative = URL(string: "opt/homebrew/opt/a5-osk/libexec/A5%20OSK.app", relativeTo: root)!
        let remote = URL(string: "file://example.com/opt/homebrew/opt/a5-osk/libexec/A5%20OSK.app")!
        let encodedSlash = URL(string: "file:///opt%2Fhomebrew/opt/a5-osk/libexec/A5%20OSK.app")!
        for app in [relative, remote, encodedSlash] {
            precondition(BrewLocation.prefix(for: app, home: home, available: available) == nil,
                         "Accepted invalid app URL \(app)")
        }

        print("BrewLocationTests passed")
    }
}
