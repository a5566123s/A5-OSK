import Foundation

@main
struct UpdateTests {
    @MainActor
    static func wait(_ checker: UpdateChecker) async {
        for _ in 0..<100 where checker.checking { try? await Task.sleep(nanoseconds: 5_000_000) }
        precondition(!checker.checking)
    }

    @MainActor
    static func main() async throws {
        precondition(ReleaseVersion("v1.10.0")! > ReleaseVersion("1.9.99")!)
        precondition(ReleaseVersion("1.14.10")! > ReleaseVersion("1.14.2")!)
        precondition(ReleaseVersion("v1.14.0") == ReleaseVersion("1.14.0"))
        for invalid in ["v1.2", "v1.2.3-beta", "v01.0.0", "1.-2.3", "1.0.3/../", "1.0.999999999999999999999"] {
            precondition(ReleaseVersion(invalid) == nil)
        }
        let paths = ["/opt/homebrew/Cellar/a5-osk/1.14.0/libexec", "/usr/local/opt/a5-osk/libexec",
                     "/Users/test/Library/Application Support/A5 OSK/Homebrew"]
        for path in paths {
            precondition(InstallSource.identify(app: URL(fileURLWithPath: path + "/A5 OSK.app"), release: true) == .homebrew)
        }
        let app = URL(fileURLWithPath: "/Applications/A5 OSK.app")
        precondition(InstallSource.identify(app: app, release: true) == .dmg)
        precondition(InstallSource.identify(app: app, release: false) == .development)
        let page = PublishedRelease.project.appendingPathComponent("releases/tag/v1.15.0")
        let (tag, version) = try PublishedRelease.stableTag(url: page, status: 200)
        precondition(tag == "v1.15.0" && version.description == "1.15.0")
        for url in ["https://example.org/releases/tag/v1.15.0", page.absoluteString + "-beta",
                    page.absoluteString + "?a=1", "https://github.com/a5566123s/A5-OSK/releases/latest"] {
            precondition((try? PublishedRelease.stableTag(url: URL(string: url), status: 200)) == nil)
        }
        for (status, expected) in [(403, PublishedRelease.CheckError.denied), (404, .invalid), (429, .limited), (500, .invalid)] {
            do {
                _ = try PublishedRelease.stableTag(url: page, status: status)
                preconditionFailure("Unexpected success")
            } catch let error as PublishedRelease.CheckError {
                precondition(error == expected)
            }
        }
        let feed = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry><link href="\(page.absoluteString)-beta"/><content>Preview</content></entry>
          <entry><link rel="alternate" href="\(page.absoluteString)"/>
            <content type="html">&lt;p&gt;键盘 &amp;amp; OSK&lt;/p&gt;&lt;ul&gt;&lt;li&gt;更新&lt;/li&gt;&lt;/ul&gt;</content>
          </entry>
        </feed>
        """.utf8)
        let notes = ReleaseNotes.text(from: feed, page: page)
        precondition(notes == "键盘 & OSK\n\n• 更新")
        precondition(ReleaseNotes.text(from: feed, page: PublishedRelease.project) == nil)
        for bad in [Data(), Data("<!DOCTYPE feed>".utf8) + feed, Data(repeating: 0x20, count: 1_048_577)] {
            precondition(ReleaseNotes.text(from: bad, page: page) == nil)
        }
        let hash = String(repeating: "ab", count: 32)
        let asset = "A5-OSK-1.15.0-universal.dmg"
        let sums = Data("\(hash)  \(asset)\n\(hash)  source.tar.gz\n".utf8)
        precondition(PublishedRelease.listsDMG(sums, version: version))
        precondition(!PublishedRelease.listsDMG(sums, version: ReleaseVersion("1.14.0")!))
        for bad in ["", "abc  \(asset)", "\(hash)  \(asset).zip", "\(hash)  ../\(asset)"] {
            precondition(!PublishedRelease.listsDMG(Data(bad.utf8), version: version))
        }
        let live = PublishedRelease(tag: tag, notes: notes!, hasDMG: true)
        precondition(live.download?.absoluteString == "https://github.com/a5566123s/A5-OSK/releases/download/v1.15.0/A5-OSK-1.15.0-universal.dmg")
        let pending = PublishedRelease(tag: tag, notes: "", hasDMG: false)
        precondition(pending.download == nil && pending.page == page && pending.version == version)
        let suite = "local.a5osk.updates-test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var calls = 0
        var newest = live
        var offline = false
        let fetch: (PublishedRelease?) async throws -> PublishedRelease = { cached in
            calls += 1
            if calls == 3 { precondition(cached?.tag == live.tag) }
            if offline { throw URLError(.notConnectedToInternet) }
            return newest
        }
        let dev = UpdateChecker(defaults: defaults, source: .development, installed: "1.15.0", fetch: fetch)
        dev.schedule()
        precondition(!dev.automatic && !dev.checking)
        dev.check()
        await wait(dev)
        precondition(!dev.newer && dev.lastSuccess != nil && !dev.canInstall)
        let client = UpdateChecker(defaults: defaults, source: .dmg, installed: "1.14.0", fetch: fetch)
        var badges = [Bool]()
        client.onBadge = { badges.append($0) }
        client.schedule()
        client.check()
        await wait(client)
        precondition(client.automatic && client.showBadge && calls == 2 && badges == [true])
        client.toggleSkip()
        precondition(client.isSkipped && !client.showBadge && badges.last == false)
        let restored = UpdateChecker(defaults: defaults, source: .homebrew, installed: "1.14.0", fetch: fetch)
        restored.schedule()
        precondition(restored.isSkipped && !restored.checking && restored.latest?.notes == live.notes)
        restored.check()
        await wait(restored)
        precondition(calls == 3 && restored.isSkipped)
        restored.launchUpdate = { _ in preconditionFailure("Tests cannot launch a production app") }
        restored.didInstall = { preconditionFailure("Tests cannot exit the process") }
        precondition(restored.canInstall)
        restored.toggleSkip()
        precondition(restored.showBadge)
        restored.toggleSkip()
        newest = PublishedRelease(tag: "v1.16.0", notes: "", hasDMG: false)
        defaults.set(Date(timeIntervalSinceNow: -UpdateChecker.day - 1), forKey: "updates.attempt")
        restored.schedule()
        await wait(restored)
        precondition(calls == 4 && restored.showBadge && !restored.isSkipped)
        offline = true
        restored.check()
        await wait(restored)
        precondition(restored.failure != nil && restored.showBadge)
        restored.toggleAutomatic()
        let disabled = UpdateChecker(defaults: defaults, source: .dmg, installed: "1.17.0", fetch: fetch)
        disabled.schedule()
        precondition(!disabled.automatic && !disabled.checking && !disabled.showBadge)
        print("PASS: release links, Atom notes, checksums, distribution, daily checks, offline cache, skip and restore")
    }
}
