import SwiftUI

struct AboutUpdatesView: View {
    @ObservedObject var updates: UpdateChecker
    let replayOnboarding: () -> Void
    @State private var expanded = false
    @State private var copied = false
    @State private var copyReset: Task<Void, Never>?
    private let project = PublishedRelease.project

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 66, height: 66).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("A5 OSK").font(.system(size: 25, weight: .bold))
                    Text("版本 \(updates.installed)  ·  \(updates.source.rawValue)")
                        .font(.system(size: 15)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                action(updates.checking ? "检查中…" : "检查更新", icon: "arrow.clockwise", primary: true) {
                    updates.check()
                }.disabled(updates.checking || updates.installing != nil)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(GlassPlate(radius: 20))

            SettingRow(icon: "calendar", title: "自动检查更新",
                       detail: "开启后每天向 GitHub 查询一次正式版，不自动安装。", value: updates.automatic) {
                updates.toggleAutomatic()
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    if updates.checking || updates.installing != nil {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: statusIcon).foregroundStyle(statusColor)
                    }
                    Text(status).font(.system(size: 17, weight: .semibold))
                    Spacer(minLength: 0)
                    if let time = updates.lastSuccess {
                        Text(time.formatted(.dateTime.month().day().hour().minute()))
                            .font(.system(size: 13)).foregroundStyle(.secondary)
                            .help("上次成功检查")
                    }
                }
                if let failure = updates.installFailure {
                    Text(failure).font(.system(size: 15)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else if let failure = updates.failure, updates.installing == nil {
                    Text(failure + (updates.latest == nil ? "" : " 下方是上次的检查结果。"))
                        .font(.system(size: 15)).foregroundStyle(.secondary)
                }
                if let release = updates.latest {
                    if updates.newer && updates.installing == nil { updateActions(release) }
                    if !release.notes.isEmpty {
                        Divider()
                        Button { expanded.toggle() } label: {
                            HStack {
                                Text("更新日志 · \(release.tag)").font(.system(size: 16, weight: .semibold))
                                Spacer()
                                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            }.foregroundStyle(Color.settingsBlue).frame(minHeight: 44)
                        }
                        Text(verbatim: Self.plainNotes(release.notes))
                            .font(.system(size: 15)).lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineLimit(expanded ? nil : 3)
                            .textSelection(.enabled)
                    } else if !updates.newer || updates.source == .homebrew ||
                                (updates.source == .dmg && release.download != nil) {
                        action("在发布页查看更新日志", icon: "arrow.up.right") {
                            NSWorkspace.shared.open(release.page)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 14).background(GlassPlate(selected: updates.showBadge))

            SettingRow(icon: "arrow.counterclockwise", title: "重新体验使用引导",
                       detail: "练习分体键盘和手势，确认后才会更改配置。", action: replayOnboarding)
                .foregroundStyle(Color.settingsBlue)
                .disabled(updates.installing != nil)

            HStack(spacing: 10) {
                link("GitHub 项目", icon: "chevron.left.forwardslash.chevron.right", url: project)
                link("反馈问题", icon: "bubble.left", url: project.appendingPathComponent("issues/new"))
                link("许可证", icon: "doc.text", url: project.appendingPathComponent("blob/main/LICENSE"))
            }
        }
        .onChange(of: updates.latest?.tag) { expanded = false; copied = false }
    }

    private var status: String {
        if let progress = updates.installing { return progress }
        if updates.installFailure != nil { return "更新未完成" }
        if updates.checking { return "正在查询 GitHub…" }
        if updates.failure != nil { return "未能完成检查" }
        guard let latest = updates.latest else { return "尚未检查更新" }
        if updates.isSkipped { return "已跳过 \(latest.tag)" }
        if updates.newer { return "发现新版本 \(latest.tag)" }
        if updates.source == .development || latest.version != ReleaseVersion(updates.installed) {
            return "公开最新版为 \(latest.tag)"
        }
        return "已是最新版本"
    }

    private var statusIcon: String {
        if updates.failure != nil || updates.installFailure != nil { return "exclamationmark.triangle.fill" }
        if updates.showBadge { return "arrow.down.circle.fill" }
        if updates.isSkipped || updates.latest == nil { return "info.circle" }
        return "checkmark.circle.fill"
    }

    private var statusColor: Color {
        if updates.failure != nil || updates.installFailure != nil { return .orange }
        if updates.showBadge { return .settingsBlue }
        return updates.latest == nil || updates.isSkipped ? .secondary : .green
    }

    @ViewBuilder private func updateActions(_ release: PublishedRelease) -> some View {
        let oneClick = updates.canInstall
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { updateButtons(release, oneClick: oneClick) }.fixedSize()
            VStack(alignment: .leading, spacing: 8) { updateButtons(release, oneClick: oneClick) }
        }
        .disabled(updates.checking)
        if oneClick {
            Text(updates.source == .homebrew ? "通过 Homebrew 更新，完成后自动重启 A5 OSK。" :
                 "验证发布签名后替换应用，完成后自动重启 A5 OSK。")
                .font(.system(size: 14)).foregroundStyle(.secondary)
        }
        if updates.source == .homebrew && (copied || !oneClick || updates.installFailure != nil) {
            Text("手动升级时，先退出 A5 OSK，在终端运行以下命令，再运行 a5-osk。")
                .font(.system(size: 14)).foregroundStyle(.secondary)
            Text(InstallSource.upgrade).font(.system(size: 14, design: .monospaced)).textSelection(.enabled)
        }
    }

    @ViewBuilder private func updateButtons(_ release: PublishedRelease, oneClick: Bool) -> some View {
        if oneClick {
            action("立即更新", icon: "arrow.down.circle.fill", primary: true) { updates.install() }
        }
        switch updates.source {
        case .homebrew:
            action(copied ? "命令已复制" : "复制升级命令", icon: "doc.on.doc", primary: !oneClick) {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(InstallSource.upgrade, forType: .string)
                copyReset?.cancel()
                copyReset = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { copied = false }
                }
            }
        case .dmg:
            action(release.download == nil ? "查看发布页" : "下载 DMG", icon: "arrow.down.circle", primary: !oneClick) {
                NSWorkspace.shared.open(release.download ?? release.page)
            }
        case .development:
            action("查看发布页", icon: "arrow.up.right", primary: true) { NSWorkspace.shared.open(release.page) }
        }
        action(updates.isSkipped ? "恢复提醒" : "跳过此版本", icon: updates.isSkipped ? "bell" : "bell.slash") {
            updates.toggleSkip()
        }
    }

    private func action(_ title: String, icon: String, primary: Bool = false,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: icon).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(primary ? .white : Color.settingsBlue)
                .frame(minHeight: 46).padding(.horizontal, 16)
                .background(primary ? Color(red: 0.24, green: 0.33, blue: 0.84) : Color.settingsBlue.opacity(0.1), in: Capsule())
        }
    }

    private func link(_ title: String, icon: String, url: URL) -> some View {
        Button { NSWorkspace.shared.open(url) } label: {
            Label(title, systemImage: icon).font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.settingsBlue).frame(maxWidth: .infinity, minHeight: 52)
                .background(GlassPlate())
        }
    }

    // Display release notes as text. Remote Markdown cannot open links or load images.
    static func plainNotes(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?m)^#{1,6}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^[-*] "#, with: "• ", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "```sh", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
