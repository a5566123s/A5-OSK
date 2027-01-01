import SwiftUI

// All the practice controls operate exclusively on sample data. In particular the
// cursor pad has its own selection, undo stack and clipboard, not NSPasteboard.
struct PracticeEditor {
    var text: String
    var cursor: Int
    var anchor: Int?
    private(set) var clipboard = "示例"
    private var undo: [(String, Int)] = []
    private var redo: [(String, Int)] = []

    init(_ text: String, cursor: Int = 4) {
        self.text = text
        self.cursor = min(text.count, max(0, cursor))
    }

    var range: Range<Int> {
        let start = anchor ?? cursor
        return min(start, cursor)..<max(start, cursor)
    }

    mutating func move(_ to: Int) {
        cursor = max(0, min(text.count, to))
    }

    @discardableResult
    mutating func command(_ index: Int) -> String {
        let selection = range
        switch index {
        case 0:
            anchor = anchor == nil ? cursor : nil
            return anchor == nil ? "" : "滑动选择文字"
        case 1:
            guard !selection.isEmpty else { return "请先选字" }
            clipboard = String(text.dropFirst(selection.lowerBound).prefix(selection.count))
            anchor = nil
            return "已复制"
        case 2:
            undo.append((text, cursor))
            if undo.count > 20 { undo.removeFirst() }
            redo.removeAll()
            let replaced = String(text.prefix(selection.lowerBound)) + clipboard + String(text.dropFirst(selection.upperBound))
            text = String(replaced.prefix(20))
            move(selection.lowerBound + clipboard.count)
            anchor = nil
            return "已粘贴"
        case 3:
            guard let previous = undo.popLast() else { return "没有可撤销的编辑" }
            redo.append((text, cursor))
            (text, cursor) = previous
        default:
            guard let next = redo.popLast() else { return "没有可重做的编辑" }
            undo.append((text, cursor))
            (text, cursor) = next
        }
        anchor = nil
        return ""
    }
}

struct PracticeText: View {
    let editor: PracticeEditor
    var body: some View {
        let letters = Array(editor.text)
        HStack(spacing: 0) {
            ForEach(0...letters.count, id: \.self) { index in
                if editor.cursor == index { Rectangle().fill(Color.settingsBlue).frame(width: 2, height: 24) }
                if index < letters.count {
                    Text(String(letters[index])).background(editor.range.contains(index) ? Color.blue.opacity(0.28) : .clear)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(editor.text)
        .accessibilityValue("光标在第 \(editor.cursor) 个字后，已选择 \(editor.range.count) 个字")
    }
}

struct PracticeCursorPad: View {
    @Binding var editor: PracticeEditor
    let space: Bool
    @State private var origin: Int?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "chevron.left")
            Text(space ? "空格" : "左右滑动").foregroundStyle(Color.primary)
            Image(systemName: "chevron.right")
        }
        .foregroundStyle(Color.settingsBlue)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: space ? .face : .tint), in: .rect(cornerRadius: 12))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            if origin == nil { origin = editor.cursor }
            editor.move((origin ?? editor.cursor) + Int(value.translation.width / 14))
        }.onEnded { _ in origin = nil })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(space ? "空格键移动光标" : "左右滑动移动光标")
        .accessibilityAdjustableAction { editor.move(editor.cursor + ($0 == .increment ? 1 : -1)) }
    }
}

struct PracticeKey: View {
    let title: String
    var active = false
    let action: () -> Void

    init(_ title: String, active: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.active = active
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).lineLimit(1).minimumScaleFactor(0.76)
                .fontWeight(.semibold).foregroundStyle(active ? Color.white : Color(nsColor: .ink))
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                .background(active ? Color(nsColor: .accent) : Color(nsColor: .face), in: .rect(cornerRadius: 9))
                .shadow(color: .black.opacity(0.14), radius: 0.6, y: 1.4)
        }.accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct OnboardingSplit: View {
    @ObservedObject var model: OnboardingModel
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sample = ""
    @State private var editor = PracticeEditor("把光标移到这里")
    @State private var point = CGPoint(x: 0.45, y: 0.36)
    @State private var startTime: Date?
    @State private var startPoint: CGPoint?
    @State private var dragged = false

    private var mode: SplitMode { model.preview.mode }

    private var hint: String {
        switch mode {
        case .pointer: return "在中间拖动蓝圈，松手定位。轻点单击，长按右击。沿右侧滑动滚屏。"
        case .cursor: return "在中间左右滑动移动光标，先点「选择」可以选字。"
        case .numbers: return "点中间的数字键，试着输入一个带小数的数。"
        case .vibe: return "Vibe Coding　这里使用示例。实际使用时与悬浮球共用快捷栏。"
        case .blank: return "收起中区工具。点「显示工具」可回到上一个模式。"
        }
    }

    private var prompt: String {
        if !sample.isEmpty { return sample }
        switch mode {
        case .pointer: return "试着把蓝圈拖到右上角，再轻点一下。"
        case .cursor: return ""
        case .numbers: return "点按数字键试一试"
        case .vibe: return "点按快捷键或「示例宏」查看结果"
        case .blank: return "两侧键盘保留，中间空出来。"
        }
    }

    private func select(_ next: SplitMode) {
        guard next != mode else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
            model.preview.select(next)
            sample = ""
            editor = PracticeEditor("把光标移到这里")
            startTime = nil
            startPoint = nil
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("试试分体键盘").font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text("切换中区工具，试用后再选布局。").guideNote()
                }
                Spacer()
                ChoiceStrip(labels: ["平板", "电脑"], selection: model.preview.tablet ? 0 : 1) { index in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { model.preview.tablet = index == 0 }
                }.frame(width: 175)
            }
            ChoiceStrip(labels: SplitMode.allCases.map { $0 == .vibe ? "Vibe" : $0.title },
                        selection: SplitMode.allCases.firstIndex(of: mode)) { select(SplitMode.allCases[$0]) }
            HStack(spacing: 10) {
                Image(systemName: mode == .cursor ? "text.cursor" : "keyboard").foregroundStyle(Color.settingsBlue)
                if mode == .cursor { PracticeText(editor: editor).layoutPriority(1) }
                Text(prompt).lineLimit(2).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if mode == .numbers {
                    Button { sample = "" } label: {
                        Text("清空").frame(minWidth: 54, minHeight: 44).foregroundStyle(Color.settingsBlue)
                    }
                }
            }.padding(.horizontal, 14).frame(height: 52).background(GlassPlate())
            VStack(spacing: 8) {
                Capsule().fill(.secondary.opacity(0.3)).frame(width: 64, height: 4)
                HStack(spacing: 10) {
                    OnboardingKeyBank(left: true, tablet: model.preview.tablet)
                    center.frame(width: compact ? 240 : 256).id(mode)
                    OnboardingKeyBank(left: false, tablet: model.preview.tablet)
                }.frame(height: 196)
            }
            .padding(11).background(Color(nsColor: .tray), in: .rect(cornerRadius: 19))
            .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(.secondary.opacity(0.15)))
            Text(hint).guideNote().multilineTextAlignment(.center)
        }.padding(.vertical, 12)
    }

    @ViewBuilder private var center: some View {
        switch mode {
        case .pointer:
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    pointerPad
                    VStack {
                        Image(systemName: "chevron.up")
                        Capsule().frame(width: 4, height: 32)
                        Image(systemName: "chevron.down")
                    }
                    .foregroundStyle(Color.settingsBlue).frame(width: 44).frame(maxHeight: .infinity)
                    .background(Color.settingsBlue.opacity(0.1), in: .rect(cornerRadius: 13))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 4).onChanged { value in
                        sample = value.translation.height > 0 ? "在蓝圈位置向下滚动" : "在蓝圈位置向上滚动"
                    })
                    .accessibilityLabel("上下滑动滚屏")
                }
                HStack(spacing: 5) {
                    PracticeKey("左键") { sample = "已在蓝圈位置单击" }
                    PracticeKey("右键") { sample = "已在蓝圈位置右击" }
                }.frame(height: 44)
            }
        case .cursor:
            VStack(spacing: 6) {
                PracticeCursorPad(editor: $editor, space: false)
                HStack(spacing: 5) {
                    ForEach(0..<5, id: \.self) { index in
                        PracticeKey(["选择","复制","粘贴","撤销","重做"][index],
                                    active: index == 0 && editor.anchor != nil) { sample = editor.command(index) }
                    }
                }.frame(height: 44).font(.system(size: 14))
            }
        case .numbers:
            matrix(["7","8","9","4","5","6","1","2","3","−","0","."], columns: 3) { key in
                if key == "−" { sample = sample.hasPrefix("−") ? String(sample.dropFirst()) : "−" + sample }
                else if sample.count < 15 && !(key == "." && sample.contains(".")) {
                    if key == "." && (sample == "" || sample == "−") { sample += "0" }
                    sample += key
                }
            }
        case .vibe:
            let items = ["Esc","Tab","↑","↓","粘贴","⇧ Enter","Enter","示例宏"]
            let actions = ["退出当前操作","制表或补全","上一条命令","下一条命令","⌘ V","换行","回车","请帮我检查这段代码。"]
            matrix(items, columns: 2) { key in
                if let index = items.firstIndex(of: key) { sample = key + "　" + actions[index] }
            }
        case .blank:
            Button { select(model.preview.lastTool) } label: {
                Label("显示工具", systemImage: "rectangle.grid.2x2")
                    .padding(.horizontal, 14).frame(minHeight: 52).background(GlassPlate())
            }.foregroundStyle(Color.settingsBlue)
        }
    }

    private func matrix(_ labels: [String], columns: Int, perform: @escaping (String) -> Void) -> some View {
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(0..<columns, id: \.self) { column in
                        let key = labels[row * columns + column]
                        PracticeKey(key) { perform(key) }
                    }
                }
            }
        }
    }

    private var pointerPad: some View {
        GeometryReader { area in
            ZStack {
                Canvas { context, size in
                    var dots = Path()
                    for x in stride(from: 8.0, to: size.width, by: 12) {
                        for y in stride(from: 8.0, to: size.height, by: 12) {
                            dots.addEllipse(in: CGRect(x: x, y: y, width: 1.6, height: 1.6))
                        }
                    }
                    context.fill(dots, with: .color(.secondary.opacity(0.3)))
                }
                Circle().fill(Color.settingsBlue.opacity(0.14)).stroke(Color.settingsBlue, lineWidth: 2)
                    .frame(width: 34, height: 34)
                    .overlay(Image(systemName: "cursorarrow").font(.system(size: 22)).offset(x: 9, y: 11))
                    .position(x: point.x * area.size.width, y: point.y * area.size.height)
                Text("拖动蓝圈").font(.system(size: 13)).foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 10)
            }
            .background(Color.settingsBlue.opacity(0.08), in: .rect(cornerRadius: 13))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                if startTime == nil { startTime = value.time; startPoint = point; dragged = false }
                let delta = value.translation
                if hypot(delta.width, delta.height) > 5 { dragged = true }
                if dragged, let origin = startPoint {
                    point.x = min(0.87, max(0.13, origin.x + delta.width / area.size.width))
                    point.y = min(0.75, max(0.14, origin.y + delta.height / area.size.height))
                    sample = "松手，将指针定位到蓝圈。"
                }
            }.onEnded { value in
                let long = value.time.timeIntervalSince(startTime ?? value.time) >= 0.5
                sample = dragged ? "已定位。再轻点一下，试试单击。" : long ? "已在蓝圈位置右击" : "已在蓝圈位置单击"
                startTime = nil
                startPoint = nil
            })
            .accessibilityElement(children: .ignore).accessibilityLabel("拖动蓝圈定位")
            .accessibilityAdjustableAction { point.x = min(0.87, max(0.13, point.x + ($0 == .increment ? 0.1 : -0.1))) }
        }
    }
}
