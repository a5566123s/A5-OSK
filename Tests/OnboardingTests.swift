import AppKit
import ServiceManagement

enum OnboardingTests {
    static func run() {
        let suite = "local.a5osk.tests.guide." + UUID().uuidString
        let legacy = suite + ".legacy"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            defaults.removePersistentDomain(forName: legacy)
        }
        func firstUse() -> Bool { OnboardingLaunch.firstUse(defaults, domain: suite, legacy: legacy) }
        defaults.register(defaults: ["width": 920, "showLauncher": true])
        precondition(firstUse())
        defaults.importVikeySettings(from: legacy)
        precondition(firstUse(), "an interrupted first run should still be available")
        for key in ["completed", "skipped", "existing"] {
            defaults.set(key, forKey: OnboardingLaunch.key)
            precondition(!firstUse())
        }
        for old: [String: Any] in [["migratedVikey": true], ["width": 780], ["autoMode": "off"],
                                  ["NSStatusItem Preferred Position VikeyKeyboard": 31]] {
            defaults.setPersistentDomain(old, forName: suite)
            precondition(!firstUse())
        }
        defaults.removePersistentDomain(forName: suite)
        defaults.setPersistentDomain(["autoMode": "always"], forName: legacy)
        precondition(!firstUse())
        defaults.importVikeySettings(from: legacy)
        precondition(defaults.string(forKey: "autoMode") == "always")
        for argument in ["--show-settings", "--check-for-updates", Relaunch.showFlag] {
            precondition(!OnboardingLaunch.automatic(firstUse: true, arguments: [argument]))
        }
        precondition(OnboardingLaunch.automatic(firstUse: true, arguments: []))
        precondition(!OnboardingLaunch.automatic(firstUse: false, arguments: []))
        print("PASS: first launch, interrupted/finished/skipped guide, old A5 and Vikey migration")

        var status = SMAppService.Status.notRegistered
        var requests = 0
        var registration: SMAppService.Status? = .enabled
        let item = LoginItem(status: { status }, register: {
            requests += 1
            guard let next = registration else { throw CocoaError(.fileWriteNoPermission) }
            status = next
        }, unregister: { requests += 1; status = .notRegistered }, openSettings: { preconditionFailure() })
        let keys = Keyboard(defaults: defaults)
        let auto = AutoShow(keyboard: keys, defaults: defaults)
        auto.suspended = true
        let settings = SettingsModel(keyboard: keys, launcher: LauncherPanel(defaults: defaults), autoShow: auto,
                                     lockKeyboard: LockKeyboardLink(), defaults: defaults, loginItem: item)
        keys.splitPercent = 14
        keys.splitMode = .numbers
        keys.width = 1080
        let original = settings.onboardingPreferences
        let replay = OnboardingModel(settings: settings, replay: true)
        precondition(replay.scenario == nil && replay.draft == original)
        var result: Bool?
        replay.close = { result = $0 }
        replay.advance()
        replay.scenario = .tablet
        precondition(replay.recommendation.width == .percent(100))
        precondition(replay.recommendation.layout.tablet && replay.recommendation.auto == .always)
        replay.advance()
        replay.advance()
        precondition(replay.step == .split && replay.preview.mode == .pointer)
        for mode in SplitMode.allCases { replay.preview.select(mode) }
        precondition(replay.preview.lastTool == .vibe)
        replay.chooseSplit(true)
        replay.back()
        precondition(replay.step == .split && replay.draft.layout.mode == .blank)
        replay.draft.login = true
        replay.requestExit()
        precondition(replay.confirmingExit && result == nil)
        replay.close(false)
        precondition(result == false && requests == 0 && settings.onboardingPreferences == original)
        precondition(defaults.object(forKey: Startup.showKey) == nil)

        let guide = OnboardingModel(settings: settings, replay: false)
        guide.close = { result = $0 }
        guide.advance()
        precondition(guide.recommendation.width == .points(920) && guide.recommendation.gap == 0)
        guide.scenario = .occasional
        precondition(guide.recommendation.width == .points(780) && guide.recommendation.auto == .off)
        guide.scenario = .coding
        guide.advance()
        guide.advance()
        precondition(guide.preview.mode == .vibe && !guide.preview.tablet)
        guide.preview.select(.cursor)
        guide.preview.select(.blank)
        guide.chooseSplit(true)
        guide.advance()
        guide.draft.login = true
        guide.advance()
        precondition(guide.step == .review)
        guide.visit(.startup)
        guide.advance()
        precondition(guide.step == .review)
        registration = nil
        result = nil
        guide.finish()
        precondition(result == nil && guide.loginProblem != nil && guide.step == .startup)
        precondition(requests == 1 && settings.onboardingPreferences == original)
        registration = .requiresApproval
        guide.advance()
        guide.finish()
        precondition(requests == 2 && guide.step == .startup && result == nil && !guide.draft.login)
        status = .enabled
        guide.refresh()
        precondition(guide.draft.login && guide.loginProblem == nil)
        guide.advance()
        guide.finish()
        precondition(result == true && requests == 2)
        precondition(keys.screenWidthPercent == 80 && keys.splitPercent == 22 && !keys.tabletSplit)
        precondition(keys.splitMode == .blank && SplitMode.lastActive(defaults) == .cursor)
        precondition(auto.mode == .off && !settings.showAtLaunch)
        precondition(!keys.panel.isVisible)
        let repeatGuide = OnboardingModel(settings: settings, replay: true)
        precondition(repeatGuide.draft == guide.draft)
        repeatGuide.requestExit()
        precondition(!repeatGuide.confirmingExit)
        print("PASS: recommendations, isolated draft, back/skip, approval, explicit apply and replay")

        var editor = PracticeEditor("把光标移到这里")
        editor.command(0)
        editor.move(1)
        editor.command(1)
        precondition(editor.clipboard == "光标移")
        editor.move(0)
        editor.command(2)
        precondition(editor.text == "光标移把光标移到这里")
        editor.command(3)
        precondition(editor.text == "把光标移到这里")
        editor.command(4)
        precondition(editor.text == "光标移把光标移到这里")
        editor.move(100)
        precondition(editor.cursor == editor.text.count)
        let window = OnboardingWindow(model: repeatGuide)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.present(on: NSScreen.main)
        defer { window.close() }
        for page in OnboardingStep.allCases {
            repeatGuide.step = page
            window.contentView?.layoutSubtreeIfNeeded()
            precondition(window.isVisible && repeatGuide.step == page)
        }
        repeatGuide.draft.launch.toggle()
        precondition(!window.windowShouldClose(window) && repeatGuide.confirmingExit)
        window.cancelOperation(nil)
        precondition(!repeatGuide.confirmingExit)
        precondition(!settings.showAtLaunch && requests == 2)
        print("PASS: local editor, seven native pages, window close and Escape preserve settings")
    }
}
