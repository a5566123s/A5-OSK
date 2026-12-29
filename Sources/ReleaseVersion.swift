struct ReleaseVersion: Comparable, CustomStringConvertible {
    private let major: Int
    private let minor: Int
    private let patch: Int

    init?(_ raw: String) {
        let bytes = raw.utf8
        let version = bytes.first == 0x76 ? bytes.dropFirst() : bytes[...]
        let components = version.split(separator: 0x2E, omittingEmptySubsequences: false)
        guard components.count == 3,
              let major = Self.parseComponent(components[0]),
              let minor = Self.parseComponent(components[1]),
              let patch = Self.parseComponent(components[2]) else {
            return nil
        }

        self.major = major
        self.minor = minor
        self.patch = patch
    }

    var description: String {
        "\(major).\(minor).\(patch)"
    }

    static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    private static func parseComponent(_ bytes: String.UTF8View.SubSequence) -> Int? {
        guard let first = bytes.first,
              first != 0x30 || bytes.count == 1,
              bytes.allSatisfy({ (0x30...0x39).contains($0) }) else {
            return nil
        }

        return Int(String(decoding: bytes, as: UTF8.self))
    }
}
