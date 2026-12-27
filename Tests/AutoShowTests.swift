@main
struct AutoShowTests {
    static func main() {
        checkMatrix(mode: .disconnected, connected: false, expectations: [
            (true, .show, .none),
            (false, .none, .hide),
            (nil, .none, .none),
        ])
        checkMatrix(mode: .disconnected, connected: true, expectations: [
            (true, .none, .hide),
            (false, .none, .hide),
            (nil, .none, .hide),
        ])
        checkMatrix(mode: .always, connected: false, expectations: [
            (true, .show, .none),
            (false, .none, .hide),
            (nil, .none, .none),
        ])
        checkMatrix(mode: .always, connected: true, expectations: [
            (true, .show, .none),
            (false, .none, .hide),
            (nil, .none, .none),
        ])
        checkMatrix(mode: .off, connected: false, expectations: [
            (true, .none, .hide),
            (false, .none, .hide),
            (nil, .none, .hide),
        ])
        checkMatrix(mode: .off, connected: true, expectations: [
            (true, .none, .hide),
            (false, .none, .hide),
            (nil, .none, .hide),
        ])

        checkTransitions("Keyboard connects and disconnects", steps: [
            (.disconnected, false, true, .show),
            (.disconnected, true, true, .hide),
            (.disconnected, true, true, .none),
            (.disconnected, false, true, .show),
        ])
        checkTransitions("Focus changes through an unknown state", steps: [
            (.always, true, nil, .none),
            (.always, true, true, .show),
            (.always, true, nil, .none),
            (.always, true, false, .hide),
            (.always, true, nil, .none),
            (.always, true, true, .show),
        ])
        checkTransitions("Mode is disabled and re-enabled", steps: [
            (.always, true, true, .show),
            (.off, true, nil, .hide),
            (.off, false, true, .none),
            (.always, false, true, .show),
        ])
        checkTransitions("Manual window survives focus, keyboard, and mode changes",
                         initiallyVisible: true, steps: [
            (.always, false, false, .none),
            (.disconnected, false, true, .none),
            (.disconnected, true, nil, .none),
            (.off, true, true, .none),
        ])

        checkExternalClicks()
    }

    private static func checkExternalClicks() {
        var tracker = ExternalClickTracker()
        precondition(!tracker.mouseUp(), "A panel drag can end without an external mouse-down")

        tracker.mouseDown()
        precondition(tracker.mouseUp(), "An external mouse-down matches the next mouse-up")
        precondition(!tracker.mouseUp(), "An external click is consumed only once")

        tracker.mouseDown()
        tracker.cancel()
        precondition(!tracker.mouseUp(), "A delayed mouse-up after cancellation is ignored")

        tracker.mouseDown()
        precondition(tracker.mouseUp(), "The next external click still works after cancellation")
    }

    private static func checkMatrix(
        mode: AutoMode,
        connected: Bool,
        expectations: [(editable: Bool?, hidden: PopupAction, autoVisible: PopupAction)]
    ) {
        for (editable, hidden, autoVisible) in expectations {
            checkAction(mode: mode, connected: connected, editable: editable,
                        visible: false, automatic: false, expected: hidden)
            checkAction(mode: mode, connected: connected, editable: editable,
                        visible: false, automatic: true, expected: hidden)
            checkAction(mode: mode, connected: connected, editable: editable,
                        visible: true, automatic: false, expected: .none)
            checkAction(mode: mode, connected: connected, editable: editable,
                        visible: true, automatic: true, expected: autoVisible)
        }
    }

    private static func checkTransitions(
        _ name: String,
        initiallyVisible: Bool = false,
        steps: [(mode: AutoMode, connected: Bool, editable: Bool?, expected: PopupAction)]
    ) {
        var visible = initiallyVisible
        var automatic = false

        for (index, step) in steps.enumerated() {
            let action = checkAction(
                mode: step.mode, connected: step.connected, editable: step.editable,
                visible: visible, automatic: automatic, expected: step.expected,
                context: "\(name), step \(index + 1)"
            )
            switch action {
            case .show:
                visible = true
                automatic = true
            case .hide:
                visible = false
                automatic = false
            case .none:
                break
            }
        }
    }

    @discardableResult
    private static func checkAction(
        mode: AutoMode,
        connected: Bool,
        editable: Bool?,
        visible: Bool,
        automatic: Bool,
        expected: PopupAction,
        context: String = "Policy matrix"
    ) -> PopupAction {
        let actual = PopupPolicy.action(
            mode: mode, connected: connected, editable: editable,
            visible: visible, automatic: automatic
        )
        precondition(
            actual == expected,
            "\(context): mode=\(mode.rawValue), connected=\(connected), " +
                "editable=\(String(describing: editable)), visible=\(visible), " +
                "automatic=\(automatic), expected=\(expected), actual=\(actual)"
        )
        return actual
    }
}
