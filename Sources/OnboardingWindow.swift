import SwiftUI

final class OnboardingWindow: NSPanel, NSWindowDelegate {
    let model: OnboardingModel
    private var guideLevel: NSWindow.Level { .init(rawValue: NSWindow.Level.floating.rawValue + 1) }
    override var canBecomeKey: Bool { true }

    init(model: OnboardingModel) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 800, height: 624),
                   styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "A5 OSK 使用引导"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        minSize = NSSize(width: 560, height: 405)
        delegate = self
        let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        glass.blendingMode = .behindWindow
        glass.material = .underWindowBackground
        glass.state = .active
        contentView = glass
        let content = NSHostingView(rootView: OnboardingView(model: model, settings: model.settings))
        content.sizingOptions = []
        content.frame = glass.bounds
        content.autoresizingMask = [.width, .height]
        glass.addSubview(content)
        model.beforeSystemSettings = { [weak self] in self?.level = .normal }
    }

    func present(on screen: NSScreen? = nil) {
        if !isVisible, let area = (screen ?? NSScreen.main)?.visibleFrame {
            var rect = frame
            rect.size.width = min(rect.width, area.width - 16)
            rect.size.height = min(rect.height, area.height - 16)
            rect.origin = CGPoint(x: area.midX - rect.width / 2, y: area.midY - rect.height / 2)
            let keyboard = model.settings.keyboard
            if keyboard.panel.isVisible {
                rect = Placement.avoiding(keyboard.frame, preferred: rect, in: area)
            }
            setFrame(Placement.clamped(rect, in: area), display: false)
        }
        level = guideLevel
        makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        level = guideLevel
        model.refresh()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.requestExit()
        return false
    }

    override func cancelOperation(_ sender: Any?) {
        if model.confirmingExit { model.confirmingExit = false }
        else { model.requestExit() }
    }
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject var settings: SettingsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        GeometryReader { area in
            let compact = area.size.width < 680
            VStack(spacing: 0) {
                ZStack(alignment: .trailing) {
                    HStack(spacing: 7) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                            .accessibilityHidden(true)
                        Text(model.replay ? "重新体验" : "使用引导").font(.system(size: 18, weight: .semibold))
                    }.frame(maxWidth: .infinity)
                    Button { model.requestExit() } label: {
                        Text(model.replay ? "退出体验" : "跳过引导")
                            .foregroundStyle(Color.settingsBlue).frame(minWidth: 92, minHeight: 48)
                    }.padding(.trailing, 8)
                }
                Divider()
                ScrollView {
                    VStack(spacing: 0) {
                        content(compact: compact)
                    }
                    .frame(maxWidth: 900)
                    .frame(maxWidth: .infinity, minHeight: max(0, area.size.height - 134))
                    .padding(.horizontal, model.step == .welcome ? 0 : compact ? 16 : 26)
                }
                .id(model.step)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 9)))
                Divider()
                footer(compact: compact)
            }
            .font(.system(size: 16, weight: .medium))
            .buttonStyle(TouchStyle())
            .background {
                if solid { Color(nsColor: .windowBackgroundColor) }
                else {
                    LinearGradient(colors: [.indigo.opacity(0.15), .white.opacity(scheme == .light ? 0.48 : 0.02),
                                            .blue.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: model.step)
            .disabled(model.confirmingExit)
            .overlay { if model.confirmingExit { exitConfirmation } }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func content(compact: Bool) -> some View {
        switch model.step {
        case .welcome:
            VStack(spacing: 12) {
                OnboardingHero().frame(height: compact ? 260 : 302)
                Text(model.replay ? "再次体验 A5 OSK" : "欢迎使用 A5 OSK")
                    .font(.system(size: compact ? 31 : 38, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text(model.replay ? "从你现在的设置开始，最后再决定是否应用更改。" : "用鼠标或触屏在 Mac 上打字、按组合键、操作终端。")
                    .font(.system(size: compact ? 16 : 18)).foregroundStyle(.secondary)
                Text("点一下上方的 OSK，试试收起和唤出键盘。").guideNote()
            }.padding(.vertical, 15)
        case .scenario: scenes(compact)
        case .access: permission
        case .split: OnboardingSplit(model: model, compact: compact)
        case .tips: OnboardingTips(tab: $model.tip)
        case .startup: startup
        case .review: review
        }
    }

    private var exitConfirmation: some View {
        ZStack {
            Color.black.opacity(0.24)
            VStack(spacing: 16) {
                Text(model.replay ? "退出本次体验？" : "跳过本次引导？").font(.title2.bold())
                Text("尚未应用的选择会丢弃。已在系统设置中更改的权限和登录窗口选项会保留。")
                    .fixedSize(horizontal: false, vertical: true)
                Text("以后可从「设置 → 关于与更新」重新体验。").guideNote()
                HStack(spacing: 14) {
                    action(model.replay ? "放弃更改" : "跳过引导") { model.close(false) }
                    action("继续设置", primary: true) { model.confirmingExit = false }
                }
            }
            .buttonStyle(TouchStyle()).font(.system(size: 16))
            .padding(26).frame(maxWidth: 442)
            .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 22))
            .shadow(radius: 20, y: 6)
        }
    }

    private func action(_ title: String, icon: String? = nil, primary: Bool = false,
                        plain: Bool = false, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 7) {
                if icon == "chevron.left" { Image(systemName: "chevron.left") }
                Text(title)
                if let icon, icon != "chevron.left" { Image(systemName: icon) }
            }
            .font(.system(size: primary ? 17 : 16, weight: .semibold))
            .foregroundStyle(primary ? Color.white : Color.settingsBlue)
            .padding(.horizontal, plain ? 8 : 18)
            .frame(minWidth: primary ? 136 : 82, minHeight: 52)
            .background {
                if primary {
                    RoundedRectangle(cornerRadius: 15)
                        .fill(LinearGradient(colors: [Color(nsColor: NSColor(0x5975F7, dark: 0x5975F7)), Color(nsColor: NSColor(0x3647D9, dark: 0x3647D9))],
                                             startPoint: .top, endPoint: .bottom))
                        .shadow(color: .indigo.opacity(0.2), radius: 6, y: 3)
                } else if !plain { GlassPlate() }
            }
            .contentShape(Rectangle())
        }
    }

    private func footer(compact: Bool) -> some View {
        HStack(spacing: compact ? 7 : 12) {
            if model.step != .welcome { action("返回", icon: "chevron.left") { model.back() } }
            Text("\(model.step.rawValue + 1) / 7").font(.system(size: 14)).monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("第 \(model.step.rawValue + 1) 步，共 7 步")
            if !compact {
                HStack(spacing: 6) {
                    ForEach(OnboardingStep.allCases, id: \.self) { page in
                        Capsule().fill(page == model.step ? Color.settingsBlue :
                                        page.rawValue < model.step.rawValue ? Color.settingsBlue.opacity(0.5) : Color.secondary.opacity(0.25))
                            .frame(width: page == model.step ? 22 : 7, height: 7)
                    }
                }.accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            switch model.step {
            case .welcome:
                action(model.replay ? "重新体验" : "开始设置", icon: "arrow.right", primary: true) { model.advance() }
            case .scenario where model.scenario != nil:
                action("保留现有设置", plain: true) { model.scenario = nil; model.advance() }
                action("采用推荐", icon: "arrow.right", primary: true) { model.advance() }
            case .access where !model.trusted:
                action("稍后授权", plain: true) { model.advance() }
                action("打开系统设置", icon: "arrow.up.right", primary: true) { openPrivacy() }
            case .split:
                if model.draft.gap > 0 && model.preview != model.draft.layout {
                    action("保留原布局", plain: true) { model.preview = model.draft.layout; model.advance() }
                }
                action(model.draft.gap > 0 ? "改用连体" : "保持连体", plain: true) { model.chooseSplit(false) }
                action(compact ? "使用此布局" : "使用此分体布局", primary: true) { model.chooseSplit(true) }
            case .review:
                action(model.draft == model.initial ? "完成" : "应用并完成", primary: true) { model.finish() }
            default:
                action(model.editingReview ? "返回确认" : model.step == .startup ? "查看设置" : "继续",
                       icon: "arrow.right", primary: true) { model.advance() }
            }
        }
        .padding(.horizontal, compact ? 14 : 26).frame(height: 84)
    }

    private func openPrivacy() {
        model.beforeSystemSettings()
        settings.openPrivacy()
    }

    private func scenes(_ compact: Bool) -> some View {
        let plan = model.recommendation
        return VStack(spacing: 15) {
            GuideHeading("你平时怎么用 Mac？", "选一个最常用的场景，看看适合你的键盘。")
            LazyVGrid(columns: [.init(spacing: 12), .init()], spacing: 12) {
                ForEach(OnboardingScenario.allCases, id: \.self) { scene in
                    let (icon, title, subtitle) = scene.info
                    let selected = scene == model.scenario
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { model.scenario = scene }
                    } label: {
                        HStack(spacing: compact ? 8 : 13) {
                            Image(systemName: icon).font(.system(size: compact ? 22 : 26))
                                .foregroundStyle(Color.settingsBlue).frame(width: 30)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title).font(.system(size: 17, weight: .semibold))
                                Text(subtitle).font(.system(size: compact ? 13 : 14)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }.multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? Color.settingsBlue : .secondary.opacity(0.5))
                                .font(.system(size: 21))
                        }.padding(.horizontal, compact ? 10 : 16).frame(maxWidth: .infinity, minHeight: 84)
                            .background(GlassPlate(selected: selected))
                    }.accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: 20) {
                KeyboardIllustration(percent: plan.width.illustrationPercent, split: plan.gap > 0)
                    .accessibilityHidden(true).frame(width: compact ? 110 : 152, height: compact ? 72 : 93)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.scenario == nil ? "现有设置" : "推荐配置").guideNote()
                    Text(plan.width.title + " · " + plan.layoutTitle).font(.system(size: 17, weight: .semibold))
                    Text(plan.auto == .off ? "关闭自动弹出，手动唤出" : "自动弹出　" + plan.auto.title).guideNote()
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 18).padding(.vertical, 12).background(GlassPlate())
            Text("最后确认时才会应用。你也可以在「设置」中单独调整。").guideNote()
        }.padding(.vertical, 16)
    }

    private func badge(_ icon: String, success: Bool, size: CGFloat) -> some View {
        Image(systemName: icon).font(.system(size: size * 0.58, weight: .medium))
            .foregroundStyle(.white).frame(width: size, height: size)
            .background(LinearGradient(colors: success ? [.mint, Color(nsColor: NSColor(0x108566, dark: 0x108566))] : [Color(nsColor: NSColor(0x60ADFF, dark: 0x60ADFF)), Color(nsColor: NSColor(0x394FDD, dark: 0x394FDD))],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .shadow(color: (success ? Color.green : .blue).opacity(0.2), radius: 8, y: 4)
            .padding(8).background((success ? Color.green : Color.settingsBlue).opacity(0.11), in: Circle())
            .accessibilityHidden(true)
    }

    private var permission: some View {
        let ok = model.trusted
        return VStack(spacing: 23) {
            badge(ok ? "checkmark" : "figure.arms.open", success: ok, size: 82)
                .contentTransition(.symbolEffect(.replace))
            GuideHeading(ok ? "已允许辅助功能" : "允许 A5 OSK 使用辅助功能",
                         ok ? "现在可以识别输入框，向当前应用发送按键。" : "用于识别输入框，并把你点按的按键发送给当前应用。")
            VStack(spacing: 11) {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Text("系统设置")
                        Image(systemName: "chevron.right")
                        Text("隐私与安全性")
                        Image(systemName: "chevron.right")
                        Text("辅助功能")
                    }.font(.system(size: 15)).frame(height: 54)
                    Divider()
                    HStack(spacing: 12) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 50, height: 50)
                        Text("A5 OSK").bold()
                        Spacer()
                        Label(ok ? "已授权" : "未授权", systemImage: ok ? "checkmark.circle" : "clock")
                            .foregroundStyle(ok ? Color.green : Color.settingsBlue)
                    }.padding(.horizontal, 18).frame(height: 72)
                }.background(GlassPlate())
                Text(ok ? "你可以随时在系统设置中关闭这项权限。" : "在列表中打开 A5 OSK。找不到时，点「＋」添加 A5 OSK.app。").guideNote()
            }.frame(maxWidth: 580)
            Text(ok ? "识别输入框时不会读取框内文字。" : "稍后授权也能继续体验。引导中的练习不会发到其他应用。").guideNote()
        }.multilineTextAlignment(.center).padding(.vertical, 22)
    }

    private var startup: some View {
        VStack(alignment: .leading, spacing: 10) {
            GuideHeading("启动与登录", "选择登录 Mac 后，A5 OSK 如何启动。")
            if settings.loginStatus == .requiresApproval {
                SettingRow(icon: "power", title: "登录时自动启动", detail: "等待系统批准，点此查看登录项。") {
                    model.beforeSystemSettings()
                    settings.openLoginItems()
                }
            } else {
                SettingRow(icon: "power", title: "登录时自动启动", detail: "登录后自动运行 A5 OSK。", value: model.draft.login) {
                    model.loginProblem = nil
                    model.draft.login.toggle()
                }
            }
            if let problem = model.loginProblem {
                Text(problem).font(.system(size: 14)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            SettingRow(icon: "keyboard", title: "启动时显示屏幕键盘", detail: "和点按输入框时的自动弹出分开设置。",
                       value: model.draft.launch) { model.draft.launch.toggle() }
            Text("登录前与锁屏").font(.system(size: 17, weight: .semibold)).padding(.top, 4)
            SettingRow(icon: "person.2", title: "登录窗口辅助键盘",
                       detail: settings.loginKeyboard == true ? "已开启系统键盘，适用于所有用户。" : "登录前如何使用 macOS 自带的键盘？") {
                model.beforeSystemSettings()
                settings.openLockSettings()
            }
            SettingRow(icon: "lock", title: "锁屏键盘联动",
                       detail: model.trusted ? "锁屏时调出系统键盘，解锁时只收起由 A5 OSK 打开的键盘。" : "需要辅助功能权限。锁屏时调出系统键盘。",
                       value: model.draft.lock) {
                if !model.draft.lock && !model.trusted { openPrivacy() }
                else { model.loginProblem = nil; model.draft.lock.toggle() }
            }
            Text("请保留菜单栏的输入法菜单。首次测试锁屏前，备好其他解锁方式。").guideNote()
        }.padding(.vertical, 14)
    }

    private func summary(_ icon: String, _ title: String, _ value: String, _ page: OnboardingStep) -> some View {
        Button { model.visit(page) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(Color.settingsBlue).frame(width: 23)
                Text(title).fixedSize()
                Spacer(minLength: 4)
                Text(value).font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.system(size: 14)).foregroundStyle(.secondary)
            }.frame(minHeight: 57).contentShape(Rectangle())
        }
    }

    private var review: some View {
        let plan = model.draft
        let login = settings.loginStatus == .requiresApproval ? "登录项待批准" : plan.login ? "登录后启动" : "手动启动"
        return VStack(spacing: 15) {
            badge(model.trusted ? "checkmark" : "keyboard", success: model.trusted, size: 60)
            GuideHeading(model.trusted ? "准备就绪" : "最后，确认你的设置",
                         model.trusted ? "点下面任意一项，还可以调整。" : "你可以现在授权辅助功能，也可以稍后再做。")
            VStack(spacing: 0) {
                summary("keyboard", "键盘", plan.width.title + " · " + plan.layoutTitle, .split)
                Divider()
                summary("hand.tap", "自动弹出", plan.auto.title, .scenario)
                Divider()
                summary("accessibility", "辅助功能", model.trusted ? "已授权" : "待授权", .access)
                Divider()
                summary("power", "启动与登录", login + (plan.launch ? " · 显示键盘" : " · 不主动显示键盘") +
                        (plan.lock ? " · 锁屏联动开" : ""), .startup)
            }.padding(.horizontal, 17).background(GlassPlate()).frame(maxWidth: 610)
            Text(model.trusted ? "点菜单栏的键盘图标或悬浮球上的 OSK，就能随时开合键盘。" :
                    "稍后可在「设置 → 启动与权限」授权。授权前，自动弹出不可用。").guideNote()
        }.padding(.vertical, 18)
    }
}

struct GuideHeading: View {
    let title: String
    let detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 29, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(detail).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}

extension View {
    func guideNote() -> some View {
        font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
