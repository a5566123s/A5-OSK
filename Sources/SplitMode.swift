import Foundation

enum SplitMode: String, CaseIterable {
    case pointer
    case cursor
    case numbers
    case vibe
    case blank

    var title: String {
        switch self {
        case .pointer:
            return "触控板"
        case .cursor:
            return "光标编辑"
        case .numbers:
            return "数字键盘"
        case .vibe:
            return "Vibe Coding"
        case .blank:
            return "留白"
        }
    }

    static func load(_ defaults: UserDefaults) -> SplitMode {
        let value = defaults.string(forKey: "splitCenterMode")
        return value.flatMap(SplitMode.init(rawValue:)) ?? .pointer
    }

    static func lastActive(_ defaults: UserDefaults) -> SplitMode {
        let value = defaults.string(forKey: "splitCenterLastActive")
        guard let mode = value.flatMap(SplitMode.init(rawValue:)), mode != .blank else {
            return .pointer
        }
        return mode
    }

    func save(_ defaults: UserDefaults) {
        if self == .blank {
            let current = SplitMode.load(defaults)
            if current != .blank {
                defaults.set(current.rawValue, forKey: "splitCenterLastActive")
            }
        }
        defaults.set(rawValue, forKey: "splitCenterMode")
    }
}
