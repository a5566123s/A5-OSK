import SwiftUI
import ServiceManagement

enum OnboardingLaunch {
    static let key = "onboardingState"
    static let replayFlag = "--show-onboarding"

    // Look at the saved domains before importVikeySettings writes its migration marker,
    // and before Keyboard registers defaults. A missing new key alone is not first use.
    static func firstUse(_ defaults: UserDefaults, domain: String, legacy: String = "local.vikey.keyboard") -> Bool {
        let saved = defaults.persistentDomain(forName: domain) ?? [:]
        if let state = saved[key] { return state as? String == "pending" }
        let old = defaults.persistentDomain(forName: legacy) ?? [:]
        func hasSettings(_ values: [String: Any]) -> Bool {
            values.keys.contains {
                $0.hasPrefix("NSStatusItem Preferred Position") ||
                (!$0.hasPrefix("NS") && !$0.hasPrefix("Apple") && !$0.hasPrefix("com.apple."))
            }
        }
        let fresh = !hasSettings(saved) && !hasSettings(old)
        defaults.set(fresh ? "pending" : "existing", forKey: key)
        return fresh
    }

    static func automatic(firstUse: Bool, arguments: [String]) -> Bool {
        firstUse && !arguments.contains { ["--show-settings", "--check-for-updates", Relaunch.showFlag].contains($0) }
    }
}

enum OnboardingStep: Int, CaseIterable {
    case welcome, scenario, access, split, tips, startup, review
}

enum OnboardingScenario: Int, CaseIterable {
    case mouse, tablet, coding, occasional

    var info: (String, String, String) {
        switch self {
        case .mouse: return ("computermouse", "鼠标输入", "没接实体键盘时，用鼠标打字")
        case .tablet: return ("ipad.landscape", "平板远程", "双手握持平板，用拇指打字")
        case .coding: return ("terminal", "终端与编程", "常用 Tab、方向键和组合键")
        case .occasional: return ("clock", "偶尔使用", "需要时才手动打开键盘")
        }
    }
}

struct OnboardingLayout: Equatable {
    var tablet: Bool
    var mode: SplitMode
    var lastTool: SplitMode

    mutating func select(_ new: SplitMode) {
        mode = new
        if new != .blank { lastTool = new }
    }
}

struct OnboardingPreferences: Equatable {
    enum Width: Equatable {
        case points(Int), percent(Int)
        var illustrationPercent: Int {
            switch self {
            case .points(let n): return min(96, max(40, n * 100 / 1440))
            case .percent(let p): return p
            }
        }
        var title: String {
            switch self {
            case .percent(let p): return p == 100 ? "全宽" : "屏宽 \(p)%"
            case .points(let n): return [640:"小号", 780:"紧凑", 920:"标准", 1080:"大号", 1200:"特大"][n] ?? "\(n) 点"
            }
        }
    }

    var width: Width
    var auto: AutoMode
    var gap: Int
    var layout: OnboardingLayout
    var launch: Bool
    var lock: Bool
    var login: Bool

    var layoutTitle: String {
        guard gap > 0 else { return "连体" }
        let spacing = gap == 14 ? "小间距" : gap == 30 ? "大间距" : "中间距"
        return (layout.tablet ? "平板" : "电脑") + "分体 · " + spacing + " · " + layout.mode.title
    }

    func recommended(for scene: OnboardingScenario) -> Self {
        var result = self
        switch scene {
        case .mouse:
            result.width = .points(920)
            result.auto = .disconnected
            result.gap = 0
        case .tablet, .coding:
            result.width = .percent(scene == .tablet ? 100 : 80)
            result.auto = scene == .tablet ? .always : .off
            result.gap = 22
            result.layout.tablet = scene == .tablet
            result.layout.select(scene == .tablet ? .pointer : .vibe)
        case .occasional:
            result.width = .points(780)
            result.auto = .off
            result.gap = 0
        }
        return result
    }
}

// Only the demo and draft change while navigating. The system owns AX authorization
// and the login-window keyboard; their actual state is re-read when the user returns.
final class OnboardingModel: ObservableObject {
    let settings: SettingsModel
    let replay: Bool
    private(set) var initial: OnboardingPreferences
    @Published var draft: OnboardingPreferences
    @Published var preview: OnboardingLayout
    @Published var scenario: OnboardingScenario?
    @Published var step: OnboardingStep = .welcome
    @Published var trusted = AXIsProcessTrusted()
    @Published var confirmingExit = false
    @Published var loginProblem: String?
    @Published var editingReview = false
    @Published var tip = 0
    var close: (Bool) -> Void = { _ in }
    var beforeSystemSettings: () -> Void = {}

    init(settings: SettingsModel, replay: Bool) {
        self.settings = settings
        self.replay = replay
        settings.refreshLogin()
        let prefs = settings.onboardingPreferences
        initial = prefs
        draft = prefs
        preview = prefs.layout
        scenario = replay ? nil : .mouse
    }

    var recommendation: OnboardingPreferences {
        scenario.map { draft.recommended(for: $0) } ?? draft
    }

    func refresh() {
        let allowed = AXIsProcessTrusted()
        if allowed != trusted {
            trusted = allowed
            if allowed && draft.lock && !initial.lock { loginProblem = nil }
        }
        guard step == .startup || step == .review else { return }
        settings.refreshLogin()
        // Don't re-register a login item the user disabled in System Settings.
        let enabled = settings.loginStatus == .enabled
        if initial.login != enabled {
            if draft.login == initial.login { draft.login = enabled }
            initial.login = enabled
            loginProblem = nil
        }
    }

    func visit(_ page: OnboardingStep) {
        if page == .split { preview = draft.layout }
        editingReview = true
        step = page
        refresh()
    }

    func advance() {
        if step == .scenario {
            draft = recommendation
            scenario = nil
            preview = draft.layout
        }
        let next = OnboardingStep(rawValue: step.rawValue + 1) ?? .review
        step = editingReview ? .review : next
        editingReview = false
        refresh()
    }

    func back() {
        step = editingReview ? .review : OnboardingStep(rawValue: step.rawValue - 1) ?? .welcome
        editingReview = false
        refresh()
    }

    func chooseSplit(_ enabled: Bool) {
        draft.gap = enabled ? (draft.gap == 0 ? 22 : draft.gap) : 0
        if enabled { draft.layout = preview }
        else {
            draft.layout = initial.layout
            preview = draft.layout
        }
        advance()
    }

    func requestExit() {
        if draft == initial { close(false) }
        else { confirmingExit = true }
    }

    func finish() {
        refresh()
        if draft.lock && !initial.lock && !trusted {
            visit(.startup)
            loginProblem = "启用锁屏联动前，请先允许辅助功能，或关闭锁屏联动。"
            return
        }
        if draft.login != initial.login {
            settings.setLogin(draft.login)
            if settings.loginStatus == .requiresApproval {
                draft.login = false
                visit(.startup)
                loginProblem = "登录项等待批准。点「登录时自动启动」前往系统设置，或先完成其他设置。"
                return
            }
            if let error = settings.loginError {
                visit(.startup)
                loginProblem = error
                return
            }
        }
        settings.applyOnboarding(draft, from: initial)
        close(true)
    }
}
