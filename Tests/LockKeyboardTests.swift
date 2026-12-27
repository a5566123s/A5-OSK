@main
struct LockKeyboardTests {
    static func main() {
        checkLockAndUnlock()
        checkManualKeyboard()
        checkDisabling()
        checkUnlockWithKeyboardAlreadyOff()
        checkUnknownKeyboardState()
        precondition(LockSession.locked(in: [:]) == nil)
        precondition(LockSession.locked(in: ["kCGSSessionOnConsoleKey": false, "CGSSessionScreenIsLocked": true]) == nil)
        precondition(LockSession.locked(in: ["kCGSSessionOnConsoleKey": true]) == false)
        precondition(LockSession.locked(in: ["kCGSSessionOnConsoleKey": true, "CGSSessionScreenIsLocked": true]) == true)
        print("PASS: local lock session, ownership, repeated locks, manual keyboard, disable and unknown state")
    }

    private static func checkLockAndUnlock() {
        var policy = LockKeyboardPolicy()

        precondition(policy.update(enabled: true, locked: true, keyboardOn: false) == true,
                     "The first lock should request showing the keyboard")
        precondition(policy.ownsKeyboard)

        precondition(policy.update(enabled: true, locked: true, keyboardOn: true) == nil,
                     "A duplicate lock notification should leave the visible keyboard alone")
        precondition(policy.ownsKeyboard)

        precondition(policy.update(enabled: true, locked: false, keyboardOn: true) == false,
                     "Unlocking should request hiding the keyboard owned by the policy")
        precondition(!policy.ownsKeyboard)

        precondition(policy.update(enabled: true, locked: true, keyboardOn: false) == true,
                     "A second lock should request showing the keyboard again")
        precondition(policy.ownsKeyboard)
    }

    private static func checkManualKeyboard() {
        for (enabled, locked) in [(true, false), (false, true)] {
            var policy = LockKeyboardPolicy()

            precondition(policy.update(enabled: true, locked: true, keyboardOn: true) == nil,
                         "Locking should preserve a keyboard that was already visible")
            precondition(!policy.ownsKeyboard)

            precondition(policy.update(enabled: true, locked: true, keyboardOn: false) == nil,
                         "The policy should still leave the keyboard alone during the same lock")
            precondition(!policy.ownsKeyboard)

            precondition(policy.update(enabled: enabled, locked: locked, keyboardOn: true) == nil,
                         "Unlocking or disabling should preserve a manually opened keyboard")
            precondition(!policy.ownsKeyboard)
        }
    }

    private static func checkDisabling() {
        var disabledPolicy = LockKeyboardPolicy()
        precondition(disabledPolicy.update(enabled: false, locked: true, keyboardOn: false) == nil,
                     "Locking with the feature disabled should leave the keyboard off")
        precondition(!disabledPolicy.ownsKeyboard)

        var policy = LockKeyboardPolicy()
        precondition(policy.update(enabled: true, locked: true, keyboardOn: false) == true)
        precondition(policy.ownsKeyboard)

        precondition(policy.update(enabled: false, locked: true, keyboardOn: true) == false,
                     "Disabling while locked should request hiding a visible keyboard the policy owns")
        precondition(!policy.ownsKeyboard)
    }

    private static func checkUnlockWithKeyboardAlreadyOff() {
        var policy = LockKeyboardPolicy()
        precondition(policy.update(enabled: true, locked: true, keyboardOn: false) == true)
        precondition(policy.ownsKeyboard)

        precondition(policy.update(enabled: true, locked: false, keyboardOn: false) == nil,
                     "Unlocking with the keyboard already off should require no action")
        precondition(!policy.ownsKeyboard)
    }

    private static func checkUnknownKeyboardState() {
        var policy = LockKeyboardPolicy()
        precondition(policy.update(enabled: true, locked: true, keyboardOn: nil) == nil,
                     "Locking with unknown keyboard visibility should require no action")
        precondition(!policy.ownsKeyboard)

        var owningPolicy = LockKeyboardPolicy()
        precondition(owningPolicy.update(enabled: true, locked: true, keyboardOn: false) == true)
        precondition(owningPolicy.update(enabled: true, locked: true, keyboardOn: nil) == nil,
                     "Unknown keyboard visibility during lock should require no action")
        precondition(owningPolicy.ownsKeyboard)
        precondition(owningPolicy.update(enabled: true, locked: false, keyboardOn: nil) == nil,
                     "Unlocking with unknown keyboard visibility should require no action")
    }
}
