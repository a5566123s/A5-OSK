import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var updates: UpdateChecker

    init(model: SettingsModel) {
        self.model = model
        updates = model.updates
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    private var keys: Keyboard { model.keyboard }
    private var launcher: LauncherPanel { model.launcher }
    private let widths = [640, 780, 920, 1080, 1200]
    private let opacityLevels = [100, 85, 70]

    var body: some View {
        GeometryReader { area in
            let compact = area.size.width < 680
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { model.close() } label: {
                        Text("完成").foregroundStyle(Color.settingsBlue).frame(minWidth: 76, minHeight: 44)
                    }
                }
                .overlay(Text("A5 OSK 设置").font(.system(size: 19, weight: .semibold)).allowsHitTesting(false))
                .padding(.horizontal, 10)
                Divider()
                HStack(spacing: 6) {
                    ForEach(SettingsPage.allCases, id: \.self) { page in
                        let active = page == model.page
                        Button { model.selectPage(page) } label: {
                            VStack(spacing: 5) {
                                Image(systemName: page.icon).font(.system(size: 23, weight: .medium)).frame(height: 26)
                                    .overlay(alignment: .topTrailing) {
                                        if page == .about && updates.showBadge {
                                            Circle().fill(.red).frame(width: 9, height: 9).offset(x: 5)
                                        }
                                    }
                                Text(page.rawValue).font(.system(size: compact ? 14 : 16, weight: .medium))
                                    .lineLimit(1).minimumScaleFactor(0.9)
                            }
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .foregroundStyle(active ? Color.settingsBlue : Color.primary)
                            .background {
                                if active { GlassPlate(radius: 20).background(Color.settingsBlue.opacity(0.09), in: .rect(cornerRadius: 20)) }
                            }
                        }
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 9)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        switch model.page {
                        case .size: sizes(previewHeight: min(138, max(72, area.size.height - 504)))
                        case .popup: automatic
                        case .display: display
                        case .entry: entry
                        case .privacy: privacy
                        case .about: AboutUpdatesView(updates: updates)
                        }
                    }
                    .frame(maxWidth: 900, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, compact ? 16 : 28).padding(.vertical, 18)
                }
                .id(model.page)
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.22))
            }
            .font(.system(size: compact ? 16 : 18, weight: .medium))
            .buttonStyle(TouchStyle())
            .background {
                if solid {
                    Color(nsColor: .windowBackgroundColor)
                } else {
                    LinearGradient(colors: [.indigo.opacity(0.15), .white.opacity(scheme == .light ? 0.48 : 0.02),
                                            .blue.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.34), lineWidth: 1).allowsHitTesting(false))
        }
        .ignoresSafeArea()
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 21, weight: .semibold)).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func sizes(previewHeight: CGFloat) -> some View {
        HStack {
            heading("键盘大小")
            Spacer()
            Button {
                model.change {
                    if keys.panel.isVisible { keys.hide() }
                    else { model.showKeyboard() }
                }
            } label: {
                Label(keys.panel.isVisible ? "隐藏键盘" : "显示键盘", systemImage: "keyboard")
                    .foregroundStyle(Color.settingsBlue).frame(minHeight: 44)
            }
        }
        ChoiceStrip(labels: ["小号", "紧凑", "标准", "大号", "特大"],
                    selection: keys.screenWidthPercent == 0 ? widths.firstIndex(of: Int(keys.width)) : nil) {
            model.selectWidth(points: widths[$0])
        }
        HStack(spacing: 14) {
            ForEach([80, 100], id: \.self) { percent in
                WidthIllustration(percent: percent, selected: keys.screenWidthPercent == percent,
                                  height: previewHeight) { model.selectWidth(percent: percent) }
            }
        }
        HStack {
            heading("横向分体")
            Spacer()
            if keys.splitPercent > 0 {
                ChoiceStrip(labels: ["平板", "电脑"], selection: keys.tabletSplit ? 0 : 1) { index in
                    model.change { keys.tabletSplit = index == 0 }
                }
                .frame(width: 230)
            }
        }
        ChoiceStrip(labels: ["连体", "小间距", "中间距", "大间距"],
                    selection: [0, 14, 22, 30].firstIndex(of: keys.splitPercent)) { index in
            model.change { keys.splitPercent = [0, 14, 22, 30][index] }
        }
        if keys.splitPercent > 0 {
            heading("分体中间区域")
            ChoiceStrip(labels: SplitMode.allCases.map { $0 == .vibe ? "Vibe" : $0.title },
                        selection: SplitMode.allCases.firstIndex(of: keys.splitMode)) { index in
                model.change { keys.splitMode = SplitMode.allCases[index] }
            }
            if keys.splitMode == .blank {
                Text("点「显示工具」恢复上次使用的模式，点旁边的空白处可重新选择。").font(.callout).foregroundStyle(.secondary)
            }
        }
        Divider().padding(.vertical, 3)
        HStack {
            heading("悬浮球大小")
            Spacer()
            PillPreview(factor: CGFloat(launcher.scalePercent) / 100,
                        voice: launcher.voiceEnabled, coding: launcher.codingEnabled, visible: keys.panel.isVisible)
                .allowsHitTesting(false).accessibilityHidden(true)
        }.frame(minHeight: 54)
        ChoiceStrip(labels: LauncherPanel.scaleOptions.map { "\($0)%" },
                    selection: LauncherPanel.scaleOptions.firstIndex(of: launcher.scalePercent)) { i in
            model.change { launcher.scalePercent = LauncherPanel.scaleOptions[i] }
        }
    }

    @ViewBuilder private var automatic: some View {
        heading("点按输入框时自动弹出")
        ForEach(AutoMode.allCases, id: \.rawValue) { mode in
            let selected = model.autoShow.mode == mode
            Button { model.change { model.autoShow.mode = mode } } label: {
                HStack {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.settingsBlue : Color.secondary)
                    Text(mode.title)
                    Spacer()
                }
                .padding(.horizontal, 20).frame(height: 52)
                .background(GlassPlate(selected: selected))
            }.accessibilityAddTraits(selected ? .isSelected : [])
        }
        Divider()
        HStack {
            heading("实体键盘")
            Spacer()
            if !model.autoShow.excluded.isEmpty {
                Button { model.change { model.autoShow.excluded = [] } } label: {
                    Text("恢复识别所有设备").foregroundStyle(Color.settingsBlue).frame(minHeight: 44)
                }
            }
        }
        Text("只勾选实际用于打字的设备。鼠标和无线接收器也可能出现在这里。")
            .font(.system(size: 14)).foregroundStyle(.secondary)
        if let devices = model.devices, !devices.isEmpty {
            ForEach(devices, id: \.id) { device in
                SettingRow(icon: "keyboard", title: device.name, value: !model.autoShow.excluded.contains(device.id)) {
                    model.change { model.autoShow.excluded.formSymmetricDifference([device.id]) }
                }
            }
        } else {
            Text(model.devices == nil ? "未能检测设备" : "当前没有连接实体键盘").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var display: some View {
        heading("键盘不透明度")
        ChoiceStrip(labels: opacityLevels.map { "\($0)%" },
                    selection: opacityLevels.firstIndex(of: Int((keys.opacity * 100).rounded()))) { i in
            model.change { keys.opacity = CGFloat(opacityLevels[i]) / 100 }
        }
        SettingRow(icon: "circle.lefthalf.filled", title: "鼠标离开后自动半透明", value: keys.fade.enabled) {
            model.change { keys.fade.enabled.toggle() }
        }
        Divider()
        heading("键盘位置")
        SettingRow(icon: "rectangle.on.rectangle", title: "智能避让输入框", value: keys.smartAvoidance) {
            model.change {
                keys.smartAvoidance.toggle()
                model.autoShow.configure()
                model.autoShow.avoidCurrentFocus()
            }
        }
        SettingRow(icon: "pin", title: "固定键盘位置", detail: "禁止手动拖动，仍可智能避让和归位。", value: keys.dragLocked) {
            model.change { keys.dragLocked.toggle() }
        }
        SettingRow(icon: BottomKeyboardIcon.name, title: "移到屏幕底部") {
            model.change { keys.show(centered: true) }
        }
    }

    @ViewBuilder private var entry: some View {
        heading("键盘入口")
        SettingRow(icon: "menubar.rectangle", title: "加宽菜单栏按钮", value: model.wide) {
            model.change { model.wide.toggle() }
        }
        SettingRow(icon: "capsule", title: "显示悬浮球", detail: "长按键盘图标区域，松开即可打开设置。", value: model.floating) {
            model.toggleLauncher()
        }
        SettingRow(icon: "mic", title: "悬浮球显示豆包语音", value: launcher.voiceEnabled) {
            model.change { launcher.voiceEnabled.toggle() }
        }
        SettingRow(icon: "chevron.left.forwardslash.chevron.right", title: "悬浮球显示 Vibe Coding",
                   value: launcher.codingEnabled) { model.change { launcher.codingEnabled.toggle() } }
        Divider()
        heading("按键")
        SettingRow(icon: "arrow.up.and.down.and.arrow.left.and.right", title: "空格键触控板",
                   detail: "按住空格滑动移动光标，先点 Shift 可选中文字。", value: keys.cursorPadEnabled) {
            model.change { keys.cursorPadEnabled.toggle() }
        }
        SettingRow(icon: "character.cursor.ibeam", title: "长按弹出符号",
                   detail: "长按数字、标点或字母，再滑到符号上松开或轻点选择。", value: keys.symbolHoldEnabled) {
            model.change { keys.symbolHoldEnabled.toggle() }
        }
        SettingRow(icon: "list.clipboard.fill", title: "剪贴板",
                   detail: "点键盘顶部的「剪贴板」，可管理文本宏和查看剪贴板历史。") {
            model.close()
            model.showKeyboard()
            keys.openShelf()
        }
        SettingRow(icon: "text.bubble", title: "同步输入法候选词",
                   detail: "支持豆包拼音、系统简体拼音和日语输入法。日语可按空格转换，再点选顶部候选词。", value: keys.syncCandidates) {
            model.change { keys.syncCandidates.toggle() }
        }
        SettingRow(icon: "keyboard", title: "高亮实体按键", value: keys.highlights.enabled) {
            model.change { keys.highlights.enabled.toggle() }
        }
        if !keys.missingPresets.isEmpty {
            heading("恢复预设快捷键")
            ForEach(keys.missingPresets, id: \.1) { name, shortcut in
                SettingRow(icon: "plus.circle", title: name + "    " + shortcut.title) {
                    model.change { keys.restorePresets(shortcut) }
                }
            }
            if keys.missingPresets.count > 1 {
                SettingRow(icon: "arrow.counterclockwise", title: "恢复全部已删预设") {
                    model.change { keys.restorePresets() }
                }
            }
        }
    }

    @ViewBuilder private var privacy: some View {
        heading("剪贴板")
        SettingRow(icon: "clipboard", title: "剪贴板历史",
                   detail: "仅在内存保留最近 20 条新复制的短文本，可能含敏感内容。关闭或退出即清空。",
                   value: keys.textLibrary.historyEnabled) {
            model.change { keys.textLibrary.historyEnabled.toggle() }
        }
        if keys.textLibrary.historyEnabled {
            SettingRow(icon: "trash", title: "清空剪贴板历史",
                       detail: "保留系统剪贴板当前内容。") {
                model.change { keys.textLibrary.clearHistory() }
            }
        }
        Divider()
        heading("锁屏键盘")
        SettingRow(icon: "lock", title: "锁屏键盘联动", detail: "锁屏时显示系统辅助键盘，解锁后只收起由 A5 OSK 打开的键盘。",
                   value: model.lockKeyboard.enabled) {
            if !model.lockKeyboard.enabled && !AXIsProcessTrusted() {
                model.close()
                model.openPrivacy()
            } else {
                model.change { model.lockKeyboard.enabled.toggle() }
            }
        }
        if model.lockKeyboard.failed {
            Text("联动未完成，请检查输入法菜单与辅助功能权限。").foregroundStyle(.orange)
        }
        Text("请保留菜单栏的输入法菜单，首次测试前备好其他解锁方式。")
            .foregroundStyle(.secondary).font(.system(size: 15))
        SettingRow(icon: "person.2", title: "锁屏键盘设置", detail: "设置所有用户的登录窗口，与日常锁屏分开。") {
            model.close()
            model.openLockSettings()
        }
        Divider()
        heading("辅助功能权限")
        SettingRow(icon: "accessibility", title: "打开辅助功能设置",
                   detail: AXIsProcessTrusted() ? "已授权 A5 OSK" : "需要授权才能使用自动弹出和锁屏联动。") {
            model.close()
            if AXIsProcessTrusted(), let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            } else { model.openPrivacy() }
        }
    }
}
