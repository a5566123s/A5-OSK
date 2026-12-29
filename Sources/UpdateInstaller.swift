import Foundation

struct UpdateInstaller {
    typealias Progress = @MainActor (String) -> Void
    typealias Launch = @MainActor (URL) async -> Bool
    typealias Command = (String, [String], [String: String]) -> Bool

    enum Failure: String, Error {
        case unavailable = "无法确认安装位置，请使用下方的手动更新方式。"
        case brewUpdate = "Homebrew 刷新失败。请检查网络，或在终端运行升级命令查看详情。"
        case brewUpgrade = "Homebrew 升级失败。请在终端运行升级命令查看详情。"
        case pending = "Homebrew 还未安装目标版本，可能发布源尚未同步。请稍后再试。"
        case localSigning = "本机签名副本更新失败。请检查钥匙串权限并手动运行 a5-osk。"
        case download = "下载未完成，请检查网络后重试。"
        case signature = "发布签名验证失败，已停止更新。"
        case version = "安装包版本或应用标识不匹配，已停止更新。"
        case mount = "无法打开磁盘映像，请重新下载。"
        case replace = "无法替换应用，请检查磁盘空间和写入权限，或手动安装。"
        case launch = "新版未能启动，当前键盘仍在运行。请检查系统提示或手动更新。"
        case restore = "无法自动恢复原应用。请先手动安装，再退出当前键盘。"
    }

    // Same release certificate as Tools/release.sha1 and the Homebrew formula.
    static let certificate = "E4CF28A9024E87E3A67FB766BE3B7CD7E4AF2C39"
    static let formula = "a5566123s/tap/a5-osk"
    private static let fm = FileManager.default
    let app: URL
    let current: ReleaseVersion
    let target: ReleaseVersion
    let progress: Progress
    let launch: Launch

    static func install(_ release: PublishedRelease, source: InstallSource, installed: String,
                        progress: @escaping Progress, launch: @escaping Launch) async throws {
        guard source != .development, source == InstallSource.current,
              let current = ReleaseVersion(installed), let target = release.version,
              target > current else { throw Failure.unavailable }
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let installer = Self(app: app, current: current, target: target, progress: progress, launch: launch)
        switch source {
        case .homebrew:
            let home = fm.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
            let available = ["/opt/homebrew", "/usr/local"].map { URL(fileURLWithPath: $0) }.filter {
                fm.isExecutableFile(atPath: $0.appendingPathComponent("bin/brew").path) &&
                fm.fileExists(atPath: $0.appendingPathComponent("opt/a5-osk/libexec/A5 OSK.app").path)
            }
            guard let prefix = BrewLocation.prefix(for: app, home: home, available: available) else {
                throw Failure.unavailable
            }
            try await installer.upgradeBrew(prefix: prefix, localCopy: app.path.hasPrefix(home.path + "/"))
        case .dmg:
            try await installer.downloadImage(release)
        case .development: throw Failure.unavailable
        }
    }

    func downloadImage(_ release: PublishedRelease) async throws {
        guard let url = release.download, release.version == target, Self.canReplace(app) else { throw Failure.unavailable }
        await progress("正在下载 \(release.tag)…")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 300
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        guard let (file, response) = try? await session.download(from: url) else { throw Failure.download }
        defer { try? Self.fm.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.url?.scheme == "https" else { throw Failure.download }
        try await installImage(file)
    }

    static func canReplace(_ app: URL) -> Bool {
        let parent = app.deletingLastPathComponent().path
        return !parent.hasPrefix("/Volumes/") && !parent.contains("/AppTranslocation/") &&
            !parent.contains("/Cellar/") && app.pathExtension == "app" && fm.isWritableFile(atPath: parent)
    }

    // Pass fixed commands and arguments directly, without shell interpolation. Run off the UI thread, with no terminal prompts.
    static func run(_ executable: String, _ arguments: [String], _ environment: [String: String] = [:]) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.currentDirectoryURL = URL(fileURLWithPath: "/")
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        let done = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in done.signal() }
        do { try task.run() } catch { return false }
        guard done.wait(timeout: .now() + 300) == .success else {
            if task.isRunning { task.terminate() }
            return false
        }
        return task.terminationStatus == 0
    }

    static func verify(_ url: URL, image: Bool = false) throws {
        let id = "local.a5osk.keyboard" + (image ? ".dmg" : "")
        let requirement = "identifier \"\(id)\" and certificate leaf = H\"\(certificate)\""
        guard run("/usr/bin/codesign", ["--verify", "--strict", "--all-architectures", "-R=" + requirement, url.path])
        else { throw Failure.signature }
    }

    static func version(_ url: URL) throws -> ReleaseVersion {
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "local.a5osk.keyboard",
              let value = info["CFBundleShortVersionString"] as? String,
              let version = ReleaseVersion(value) else { throw Failure.version }
        return version
    }

    func upgradeBrew(prefix: URL, localCopy: Bool, run: Command = Self.run) async throws {
        let brew = prefix.appendingPathComponent("bin/brew").path
        let libexec = prefix.appendingPathComponent("opt/a5-osk/libexec")
        let env = ["PATH": prefix.path + "/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                   "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1",
                   "HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK": "1", "GIT_TERMINAL_PROMPT": "0"]
        await progress("正在刷新 Homebrew…")
        guard run(brew, ["update"], env) else { throw Failure.brewUpdate }
        await progress("正在通过 Homebrew 升级 A5 OSK…")
        guard run(brew, ["upgrade", Self.formula], env) else { throw Failure.brewUpgrade }

        // Resolve opt only *after* brew has switched the symlink. A successful
        // command may mean the tap was stale and nothing changed.
        let updated = libexec.appendingPathComponent("A5 OSK.app").resolvingSymlinksInPath()
        try Self.verify(updated)
        guard try Self.version(updated) >= target else { throw Failure.pending }
        if localCopy {
            await progress("正在复用已有的本机签名…")
            let marker = app.deletingLastPathComponent().appendingPathComponent("enabled")
            guard Self.fm.fileExists(atPath: marker.path),
                  run("/bin/bash", [libexec.appendingPathComponent("homebrew.sh").path, "--enable-signing"], env),
                  try Self.version(app) == Self.version(updated) else { throw Failure.localSigning }
        }
        await progress("正在启动新版…")
        guard await launch(localCopy ? app : updated) else { throw Failure.launch }
    }

    func installImage(_ file: URL) async throws {
        guard Self.canReplace(app), target > current else { throw Failure.unavailable }
        await progress("正在验证磁盘映像…")
        let fm = Self.fm
        // Private staging on the destination volume allows an atomic exchange.
        guard let work = try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: app, create: true) else { throw Failure.replace }
        var keepBackup = false
        defer { if !keepBackup { try? fm.removeItem(at: work) } }
        let image = work.appendingPathComponent("Update.dmg")
        let mounted = work.appendingPathComponent("Volume")
        let staged = work.appendingPathComponent("A5 OSK.app")
        do {
            try fm.copyItem(at: file, to: image)
            try fm.createDirectory(at: mounted, withIntermediateDirectories: false)
        } catch { throw Failure.replace }
        try Self.verify(image, image: true)
        await progress("正在验证新版应用…")
        guard Self.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", mounted.path, image.path])
        else { throw Failure.mount }
        do {
            defer {
                if !Self.run("/usr/bin/hdiutil", ["detach", mounted.path]) { keepBackup = true }
            }
            let source = mounted.appendingPathComponent("A5 OSK.app")
            guard source.resolvingSymlinksInPath().path == source.standardizedFileURL.path,
                  Self.run("/usr/bin/ditto", [source.path, staged.path]) else { throw Failure.replace }
        }
        try Self.verify(staged)
        try Self.verify(app)
        guard try Self.version(staged) == target, try Self.version(app) == current else { throw Failure.version }
        await progress("正在替换并启动新版…")
        guard renamex_np(app.path, staged.path, UInt32(RENAME_SWAP)) == 0 else { throw Failure.replace }
        guard await launch(app) else {
            guard renamex_np(app.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
                keepBackup = true
                throw Failure.restore
            }
            throw Failure.launch
        }
    }
}
