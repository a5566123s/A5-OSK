import Foundation

enum BrewLocation {
    static func prefix(for app: URL, home: URL, available: [URL]) -> URL? {
        guard let appPath = localPath(app) else { return nil }

        var prefixes: [String: URL] = [:]
        for url in available {
            if let path = localPath(url), path == "/opt/homebrew" || path == "/usr/local" {
                prefixes[path] = prefixes[path] ?? url
            }
        }

        if let homePath = localPath(home) {
            let base = homePath == "/" ? "" : homePath
            let launcher = base + "/Library/Application Support/A5 OSK/Homebrew/A5 OSK.app"
            if appPath.utf8.elementsEqual(launcher.utf8) {
                return prefixes.count == 1 ? prefixes.values.first : nil
            }
        }

        for (path, url) in prefixes where appPath.hasPrefix(path + "/") {
            let suffix = appPath.dropFirst(path.count + 1)
            if suffix.utf8.elementsEqual("opt/a5-osk/libexec/A5 OSK.app".utf8) {
                return url
            }
            let parts = suffix.split(separator: "/", omittingEmptySubsequences: false)
            if parts.count == 5,
               parts[0] == "Cellar", parts[1] == "a5-osk",
               parts[2].range(of: #"\A[0-9]+(?:\.[0-9]+)*(?:_[0-9]+)?\z"#, options: .regularExpression) != nil,
               parts[3] == "libexec", parts[4].utf8.elementsEqual("A5 OSK.app".utf8) {
                return url
            }
        }
        return nil
    }

    private static func localPath(_ url: URL) -> String? {
        guard url.isFileURL, url.baseURL == nil, url.host?.isEmpty != false,
              let encodedPath = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              encodedPath.range(of: "%2f", options: .caseInsensitive) == nil else { return nil }
        let path = url.path
        guard path.hasPrefix("/"), !path.contains("\0"), !path.contains("//"),
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        return path
    }
}
