import Foundation
import Combine

enum InstallSource: String {
    case development = "本机开发版"
    case dmg = "DMG"
    case homebrew = "Homebrew"

    static var current: Self {
        identify(app: Bundle.main.bundleURL.resolvingSymlinksInPath(),
                 release: Bundle.main.object(forInfoDictionaryKey: "A5Release") as? Bool == true)
    }

    static func identify(app: URL, release: Bool) -> Self {
        guard release else { return .development }
        let directory = app.deletingLastPathComponent().pathComponents
        // The optional per-user signing helper keeps a second copy outside the Cellar.
        if directory.suffix(3) == ["Application Support", "A5 OSK", "Homebrew"] ||
            (directory.last == "libexec" && directory.dropLast(2).last == "a5-osk") ||
            directory.suffix(3) == ["opt", "a5-osk", "libexec"] { return .homebrew }
        return .dmg
    }

    static let upgrade = "brew update && brew upgrade " + UpdateInstaller.formula
}

struct PublishedRelease: Codable {
    static let project = URL(string: "https://github.com/a5566123s/A5-OSK")!
    let tag: String
    let notes: String
    let hasDMG: Bool
    var version: ReleaseVersion? { ReleaseVersion(tag) }
    var page: URL { Self.project.appendingPathComponent("releases/tag/" + tag) }
    var download: URL? {
        guard hasDMG, let version else { return nil }
        return Self.project.appendingPathComponent("releases/download/\(tag)/A5-OSK-\(version)-universal.dmg")
    }

    enum CheckError: String, Error {
        case limited = "发布页面暂时限制了请求，请稍后重试。"
        case denied = "无法访问发布页面，请检查网络或稍后重试。"
        case invalid = "暂时无法获取正式版信息，请稍后重试。"
    }

    // GitHub redirects /releases/latest to the designated stable release.
    // Never use the first Atom entry as the latest version: it may be a preview.
    static func stableTag(url: URL?, status: Int) throws -> (String, ReleaseVersion) {
        if status == 429 { throw CheckError.limited }
        if status == 403 { throw CheckError.denied }
        guard status == 200, let url else { throw CheckError.invalid }
        let tag = url.lastPathComponent
        guard let version = ReleaseVersion(tag),
              url.absoluteString == project.appendingPathComponent("releases/tag/" + tag).absoluteString else {
            throw CheckError.invalid
        }
        return (tag, version)
    }

    static func listsDMG(_ data: Data, version: ReleaseVersion) -> Bool {
        guard data.count <= 65536, let text = String(data: data, encoding: .utf8) else { return false }
        return text.split(whereSeparator: \.isNewline).contains { row in
            let parts = row.split(whereSeparator: \.isWhitespace)
            return parts.count == 2 && parts[0].utf8.count == 64 && parts[0].allSatisfy(\.isHexDigit)
                && parts[1] == "A5-OSK-\(version)-universal.dmg"
        }
    }

    static func fetch(cached: Self? = nil) async throws -> Self {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.httpAdditionalHeaders = ["User-Agent": "A5-OSK"]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        var request = URLRequest(url: project.appendingPathComponent("releases/latest"))
        request.httpMethod = "HEAD"
        let (_, response) = try await session.data(for: request)
        let (tag, version) = try stableTag(url: response.url, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
        let previous = cached?.tag == tag ? cached : nil
        if let previous, previous.hasDMG && !previous.notes.isEmpty { return previous }

        // Optional metadata should never turn a successful version check into a failure.
        async let feed = metadata("releases.atom", session: session)
        async let sums = metadata("releases/download/\(tag)/SHA256SUMS", session: session)
        let page = project.appendingPathComponent("releases/tag/" + tag)
        let notes = await feed.flatMap { ReleaseNotes.text(from: $0, page: page) } ?? previous?.notes ?? ""
        let dmg = await sums.map { listsDMG($0, version: version) } ?? previous?.hasDMG ?? false
        return Self(tag: tag, notes: notes, hasDMG: dmg)
    }

    private static func metadata(_ path: String, session: URLSession) async -> Data? {
        var request = URLRequest(url: project.appendingPathComponent(path))
        request.timeoutInterval = 6
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

final class UpdateChecker: ObservableObject {
    let source: InstallSource
    let installed: String
    private let defaults: UserDefaults
    private let prefix: String
    private let fetch: (PublishedRelease?) async throws -> PublishedRelease
    private var timer: Timer?
    static let day: TimeInterval = 24 * 60 * 60
    @Published private(set) var latest: PublishedRelease?
    @Published private(set) var lastSuccess: Date?
    @Published private(set) var checking = false
    @Published private(set) var failure: String?
    @Published private(set) var automatic: Bool
    @Published private(set) var skipped: String?
    var onBadge: ((Bool) -> Void)?
    @Published private(set) var installing: String?
    @Published private(set) var installFailure: String?
    var launchUpdate: UpdateInstaller.Launch?
    var didInstall: (() -> Void)?

    var canInstall: Bool {
        guard newer, launchUpdate != nil, didInstall != nil else { return false }
        switch source {
        case .development: return false
        case .homebrew: return true
        case .dmg:
            return latest?.download != nil && UpdateInstaller.canReplace(Bundle.main.bundleURL.resolvingSymlinksInPath())
        }
    }

    @MainActor
    func install() {
        guard canInstall, !checking, installing == nil, let release = latest,
              let launchUpdate, let didInstall else { return }
        installing = "正在准备更新…"
        installFailure = nil
        Task {
            do {
                try await UpdateInstaller.install(release, source: source, installed: installed,
                                                  progress: { self.installing = $0 }, launch: launchUpdate)
                installing = nil
                didInstall()
            } catch {
                installing = nil
                installFailure = (error as? UpdateInstaller.Failure)?.rawValue ?? "更新未完成，请手动更新。"
                schedule()
            }
        }
    }

    init(defaults: UserDefaults = .standard, source: InstallSource = .current,
         installed: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0",
         fetch: @escaping (PublishedRelease?) async throws -> PublishedRelease = PublishedRelease.fetch) {
        self.defaults = defaults
        self.source = source
        self.installed = installed
        self.fetch = fetch
        prefix = source == .development ? "updates.dev." : "updates."
        automatic = defaults.object(forKey: prefix + "automatic") as? Bool ?? (source != .development)
        skipped = defaults.string(forKey: prefix + "skipped")
        if let data = defaults.data(forKey: prefix + "latest"),
           let release = try? JSONDecoder().decode(PublishedRelease.self, from: data), release.version != nil {
            latest = release
            lastSuccess = defaults.object(forKey: prefix + "success") as? Date
        }
    }

    deinit { timer?.invalidate() }

    var newer: Bool {
        guard let remote = latest?.version, let local = ReleaseVersion(installed) else { return false }
        return remote > local
    }
    var isSkipped: Bool { newer && skipped == latest?.version?.description }
    var showBadge: Bool { newer && !isSkipped }

    func toggleSkip() {
        guard installing == nil, newer, let version = latest?.version else { return }
        skipped = isSkipped ? nil : version.description
        defaults.set(skipped, forKey: prefix + "skipped")
        onBadge?(showBadge)
    }

    func toggleAutomatic() {
        automatic.toggle()
        defaults.set(automatic, forKey: prefix + "automatic")
        schedule()
    }

    // Persist attempts as well as successes so a network failure or a restart
    // does not produce a burst of requests. Manual checks bypass this interval.
    func schedule() {
        timer?.invalidate()
        guard automatic else { return }
        if let date = defaults.object(forKey: prefix + "attempt") as? Date {
            let remaining = Self.day + date.timeIntervalSinceNow
            if remaining > 0 && remaining <= Self.day {
                timer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
                    self?.schedule()
                }
                return
            }
        }
        check()
    }

    func check() {
        guard !checking, installing == nil else { return }
        installFailure = nil
        checking = true
        failure = nil
        defaults.set(Date(), forKey: prefix + "attempt")
        schedule()
        Task { @MainActor [weak self, fetch] in
            guard let self else { return }
            defer { self.checking = false }
            do {
                let release = try await fetch(self.latest)
                self.latest = release
                self.lastSuccess = Date()
                self.defaults.set(try JSONEncoder().encode(release), forKey: self.prefix + "latest")
                self.defaults.set(self.lastSuccess, forKey: self.prefix + "success")
                self.onBadge?(self.showBadge)
            } catch let error as PublishedRelease.CheckError {
                self.failure = error.rawValue
            } catch {
                self.failure = "无法连接 GitHub，请检查网络后重试。"
            }
        }
    }
}
