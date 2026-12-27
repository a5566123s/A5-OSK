import AppKit

/// Only undo a change that began with a known-off keyboard in this lock cycle.
struct LockKeyboardPolicy {
    private(set) var ownsKeyboard = false
    private var observedLock = false

    mutating func update(enabled: Bool, locked: Bool, keyboardOn: Bool?) -> Bool? {
        guard let keyboardOn else { return nil }
        if locked && enabled {
            guard !observedLock else { return nil }
            observedLock = true
            ownsKeyboard = !keyboardOn
            return ownsKeyboard ? true : nil
        }
        observedLock = false
        defer { ownsKeyboard = false }
        return ownsKeyboard && keyboardOn ? false : nil
    }
}

/// Notifications are hints. Always check this user's actual console session before acting.
enum LockSession {
    static var locked: Bool? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return nil }
        return locked(in: session)
    }

    static func locked(in session: [String: Any]) -> Bool? {
        guard session["kCGSSessionOnConsoleKey"] as? Bool == true else { return nil }
        guard let state = session["CGSSessionScreenIsLocked"] else { return false }
        return state as? Bool
    }
}
