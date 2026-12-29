import Foundation

@main
struct InstallerTests {
    typealias Failure = UpdateInstaller.Failure
    static let fm = FileManager.default
    static let old = ReleaseVersion("1.13.0")!
    static let new = ReleaseVersion("1.14.0")!

    static func expect(_ expected: Failure, _ test: () async throws -> Void) async throws {
        do {
            try await test()
            preconditionFailure("Expected \(expected)")
        } catch let failure as Failure {
            precondition(failure == expected, "Expected \(expected), got \(failure)")
        }
    }

    static func main() async throws {
        let pin = try String(contentsOfFile: "Tools/release.sha1", encoding: .utf8)
        precondition(UpdateInstaller.certificate == pin.trimmingCharacters(in: .whitespacesAndNewlines))
        for path in ["/Volumes/A5 OSK/A5 OSK.app", "/private/tmp/AppTranslocation/id/d/A5 OSK.app",
                     "/opt/homebrew/Cellar/a5-osk/1.13.0/libexec/A5 OSK.app"] {
            precondition(!UpdateInstaller.canReplace(URL(fileURLWithPath: path)))
        }
        let root = fm.temporaryDirectory.appendingPathComponent("a5-update-\(UUID().uuidString)").resolvingSymlinksInPath()
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let app = root.appendingPathComponent("A5 OSK.app")
        let brew = root.appendingPathComponent("bin/brew").path
        let test = UpdateInstaller(app: app, current: old, target: new, progress: { _ in }, launch: { _ in
            preconditionFailure("Should not launch")
        })
        let release = PublishedRelease(tag: "v1.14.0", notes: "", hasDMG: true)
        try await expect(.unavailable) {
            try await UpdateInstaller.install(release, source: .development, installed: "1.13.0",
                                              progress: test.progress, launch: test.launch)
        }
        var calls = [[String]]()
        for stop in [1, 2] {
            calls = []
            try await expect(stop == 1 ? .brewUpdate : .brewUpgrade) {
                try await test.upgradeBrew(prefix: root, localCopy: false) { path, args, env in
                    precondition(path == brew && env["HOMEBREW_NO_INSTALL_CLEANUP"] == "1")
                    calls.append(args)
                    return calls.count < stop
                }
            }
            precondition(calls == [["update"], ["upgrade", "a5566123s/tap/a5-osk"]].prefix(stop).map { $0 })
        }
        try await expect(.signature) {
            try await test.upgradeBrew(prefix: root, localCopy: false) { _, _, _ in true }
        }
        print("PASS: release pin, unsafe paths, development exclusion, brew errors and missing app")

        // Optional integration test with previously published, signed release artifacts.
        guard CommandLine.arguments.contains("--signed-fixtures") else { return }
        let fixtures = URL(fileURLWithPath: ".build/public").resolvingSymlinksInPath()
        let oldDir = fixtures.appendingPathComponent("v1.13.0/brew-extracted")
        let newDir = fixtures.appendingPathComponent("v1.14.0/brew-extracted")
        let image = fixtures.appendingPathComponent("v1.14.0/A5-OSK-1.14.0-universal.dmg")
        let libexec = root.appendingPathComponent("opt/a5-osk/libexec")
        try fm.createDirectory(at: libexec.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: libexec, withDestinationURL: oldDir)
        try await expect(.pending) {
            try await test.upgradeBrew(prefix: root, localCopy: false) { _, _, _ in true }
        }
        let upgraded = UpdateInstaller(app: app, current: old, target: new, progress: { print($0) },
                                       launch: { $0.path == newDir.appendingPathComponent("A5 OSK.app").path })
        try await upgraded.upgradeBrew(prefix: root, localCopy: false) { _, args, _ in
            if args.first == "upgrade" {
                try! fm.removeItem(at: libexec)
                try! fm.createSymbolicLink(at: libexec, withDestinationURL: newDir)
            }
            return true
        }
        print("PASS: simulated Homebrew opt switch, signed target, stale tap")
        try fm.copyItem(at: oldDir.appendingPathComponent("A5 OSK.app"), to: app)
        let invalid = root.appendingPathComponent("invalid.dmg")
        try Data("untrusted".utf8).write(to: invalid)
        try await expect(.signature) { try await test.installImage(invalid) }
        let failed = UpdateInstaller(app: app, current: old, target: new, progress: { print($0) }, launch: { url in
            precondition((try? UpdateInstaller.version(url)) == new)
            return false
        })
        try await expect(.launch) { try await failed.installImage(image) }
        precondition((try? UpdateInstaller.version(app)) == old)
        try UpdateInstaller.verify(app)
        print("PASS: invalid image rejected and simulated launch failure restored 1.13.0")
        let success = UpdateInstaller(app: app, current: old, target: new, progress: { print($0) },
                                      launch: { $0 == app && (try? UpdateInstaller.version($0)) == new })
        try await success.installImage(image)
        try UpdateInstaller.verify(app)
        precondition((try? UpdateInstaller.version(app)) == new)
        print("PASS: signed DMG 1.13.0 -> 1.14.0 on disposable copy")
    }
}
