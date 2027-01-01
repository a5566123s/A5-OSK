import SwiftUI

struct OnboardingTips: View {
    @Binding var tab: Int

    var body: some View {
        VStack(spacing: 15) {
            GuideHeading("实用技巧", "在这里练习，随时可以跳过。")
            ChoiceStrip(labels: ["空格键", "长按符号", "地球键", "悬浮球"], selection: tab) { tab = $0 }
            PracticeTip(tab: tab).id(tab)
        }.padding(.vertical, 16)
    }
}

private struct PracticeTip: View {
    let tab: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editor = PracticeEditor("用空格键移动光标")
    @State private var expanded = false
    @State private var input = ""
    @State private var language = 0
    @State private var showing = true
    @State private var run = 0
    @State private var demonstrating = false
    @State private var touch = false
    @State private var held = false

    private let languages = ["简体拼音", "ABC", "日语"]
    private let titles = ["滑动空格键移动光标", "长按数字键输入符号", "轻点或长按地球键", "从悬浮球打开设置"]
    private let details = [
        "按住空格左右滑动。先点 ⇧，再滑动就能选中文字。",
        "按住 2 约 0.4 秒，松开后点选符号。",
        "轻点切换中英文。长按后松手，可选择已启用的输入法。",
        "长按 OSK 约半秒，看到「设置」后松手。"
    ]

    var body: some View {
        VStack(spacing: 13) {
            VStack(spacing: 20) {
                Text(titles[tab]).font(.system(size: 18, weight: .semibold))
                result.frame(height: 50)
                keys.frame(height: 64).frame(maxWidth: 400)
            }
            .frame(maxWidth: .infinity, minHeight: 230)
            .background(GlassPlate())
            HStack(spacing: 14) {
                Text(details[tab]).font(.system(size: 15)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { demonstrating = true; run += 1 } label: {
                    Label("演示一次", systemImage: "arrow.counterclockwise")
                        .frame(minHeight: 44).fixedSize(horizontal: true, vertical: false)
                }.foregroundStyle(Color.settingsBlue)
            }
        }
        .task(id: run) {
            guard demonstrating else { return }
            expanded = false
            touch = false
            if tab == 0 { editor = PracticeEditor("用空格键移动光标", cursor: 6) }
            do {
                try await Task.sleep(for: .milliseconds(80))
                withAnimation(reduceMotion ? nil : .easeInOut(duration: tab == 0 ? 0.85 : 0.4)) { touch = true }
                if tab == 0 {
                    for _ in 0..<4 {
                        try await Task.sleep(for: .milliseconds(210))
                        editor.move(editor.cursor - 1)
                    }
                } else {
                    try await Task.sleep(for: .milliseconds(tab == 1 ? 400 : 500))
                    expanded = true
                }
                touch = false
                demonstrating = false
            } catch { return }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in
            if demonstrating { demonstrating = false; touch = false; run += 1 }
        })
    }

    @ViewBuilder private var result: some View {
        switch tab {
        case 0: PracticeText(editor: editor).font(.system(size: 23, weight: .medium))
        case 1:
            if expanded {
                HStack(spacing: 6) {
                    ForEach(SymbolChoices.options(for: 0x13), id: \.self) { symbol in
                        PracticeKey(symbol) { input = symbol; expanded = false }.frame(width: 54)
                    }
                }
            } else { Text(input.isEmpty ? "输入符号" : "已输入　" + input).font(.title2) }
        case 2:
            if expanded {
                HStack(spacing: 6) {
                    ForEach(languages.indices, id: \.self) { i in
                        PracticeKey(languages[i], active: language == i) { language = i; expanded = false }.frame(width: 108)
                    }
                }
            } else { Text(languages[language]).font(.title2) }
        default:
            if expanded { Label("A5 OSK 设置", systemImage: "gearshape").foregroundStyle(Color.settingsBlue).font(.title2) }
            else { Text(showing ? "键盘已显示" : "键盘已收起").font(.title2) }
        }
    }

    @ViewBuilder private var keys: some View {
        switch tab {
        case 0:
            HStack(spacing: 11) {
                PracticeKey("⇧", active: editor.anchor != nil) { editor.command(0) }
                    .accessibilityLabel("Shift 选择文字").frame(width: 94)
                PracticeCursorPad(editor: $editor, space: true).overlay { indicator(slide: true) }
            }.font(.system(size: 19, weight: .semibold))
        case 1:
            HStack(spacing: 10) {
                PracticeKey("1") { input = "1"; expanded = false }
                holdButton { input = "2" } label: { Text("2") }
                PracticeKey("3") { input = "3"; expanded = false }
            }.font(.system(size: 20, weight: .semibold)).frame(width: 340)
        case 2:
            holdButton { language = language == 0 ? 1 : 0 } label: {
                Label(["中", "英", "日"][language], systemImage: "globe").font(.title2)
            }.frame(width: 112).accessibilityLabel("地球键")
        default:
            holdButton { showing.toggle() } label: {
                HStack(spacing: 12) {
                    Image(systemName: held ? "gearshape" : "keyboard")
                    Text(held ? "设置" : "OSK")
                    Circle().fill(showing ? Color.teal : Color.gray).frame(width: 8, height: 8)
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                    Image(systemName: "mic")
                }.font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
            }.frame(width: 226, height: 56)
        }
    }

    private func indicator(slide: Bool = false) -> some View {
        GeometryReader { area in
            Circle().fill(Color.settingsBlue.opacity(0.24)).stroke(Color.settingsBlue, lineWidth: 2)
                .frame(width: 31, height: 31)
                .position(x: area.size.width * (slide ? (touch ? 0.22 : 0.78) : 0.62), y: area.size.height * 0.62)
                .opacity(demonstrating ? 1 : 0)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func holdButton<Content: View>(tap: @escaping () -> Void, @ViewBuilder label: () -> Content) -> some View {
        let duration = tab == 1 ? 0.4 : 0.5
        return label()
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .background(tab == 3 ? Color.black : Color(nsColor: .face), in: .rect(cornerRadius: tab == 3 ? 30 : 12))
            .shadow(color: .black.opacity(0.16), radius: 1, y: 2)
            .overlay { indicator() }
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 30) {
                held = true
                if tab != 3 { expanded = true }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { value in
                defer { held = false }
                if held { expanded = true }
                else if hypot(value.translation.width, value.translation.height) < 12 { expanded = false; tap() }
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { expanded = false; tap() }
            .accessibilityAction(named: "长按") { expanded = true }
    }
}
