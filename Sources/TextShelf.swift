import AppKit

// A temporary keyboard layer, with no key window or focus change on selection.
final class TextShelf: NSView {
    override var isFlipped: Bool { true }
    let library: TextLibrary
    var onClose: (() -> Void)?
    var onEdit: ((TextMacro?) -> Void)?
    var onInsert: ((String) -> Bool)?
    private var page = 0
    private var confirming = false
    private var error = false

    init(frame: NSRect, library: TextLibrary) {
        self.library = library
        super.init(frame: frame)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.tray.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).fill()
    }

    private func select(_ history: Bool) {
        library.clipboardTabSelected = history
        page = 0
        confirming = false
        error = false
        refresh()
    }

    @discardableResult
    private func button(_ frame: NSRect, _ title: String, icon: String = "", help: String = "",
                        style: Tile.Style = .special, action: @escaping (TextShelf) -> Void) -> Tile {
        let tile = Tile(frame: frame)
        tile.title = title
        tile.icon = icon
        tile.size = min(20, max(14, frame.height * 0.34))
        tile.style = style
        tile.setAccessibilityElement(true)
        tile.setAccessibilityRole(.button)
        tile.setAccessibilityLabel(help.isEmpty ? title : help)
        tile.action = { [weak self, weak tile] in
            guard let self, self.superview != nil, tile?.superview === self else { return }
            action(self)
        }
        addSubview(tile)
        return tile
    }

    func refresh() {
        subviews = []
        let clips = library.clipboardTabSelected
        let w = bounds.width, h = bounds.height
        let pad: CGFloat = 10, gap: CGFloat = 6
        let bar = min(58, max(38, floor(h * 0.17)))
        let tab = min(168, floor(w * 0.19), floor((w - 2 * pad - 3 * bar - 68 - 6 * gap) / 3))
        let left = pad + (tab + gap) * 2
        let usable = h - 2 * pad - bar - gap
        let rows = min(4, max(1, Int(usable / 58)))
        let columns = min(4, max(1, Int((w - 2 * pad) / 285)))
        let capacity = rows * columns
        let count = clips ? library.history.count : library.macros.count
        let pages = max(1, (count + capacity - 1) / capacity)
        page = min(page, pages - 1)
        func header(_ x: CGFloat, _ width: CGFloat) -> NSRect {
            NSRect(x: x, y: pad, width: width, height: bar)
        }
        button(header(pad, tab), "文本宏", icon: "text.quote") { $0.select(false) }.selected = !clips
        button(header(pad + tab + gap, tab), "剪贴板", icon: "clipboard") { $0.select(true) }.selected = clips
        if !clips {
            button(header(left, tab), "新建", icon: "plus", style: .primary) { $0.onEdit?(nil) }
        } else if count > 0 {
            button(header(left, tab), confirming ? "确认清空" : "清空历史") { shelf in
                if shelf.confirming { shelf.confirming = false; shelf.library.clearHistory() }
                else { shelf.confirming = true; shelf.refresh() }
            }
        }
        let right = w - pad - bar
        button(header(right, bar), "", icon: "xmark", help: "关闭剪贴板面板") { $0.onClose?() }
        if pages > 1 {
            let prev = right - 2 * (bar + gap) - 68
            button(header(prev, bar), "", icon: "chevron.left", help: "文本上一页") {
                $0.page = ($0.page + pages - 1) % pages
                $0.refresh()
            }
            label("\(page + 1) / \(pages)", in: header(prev + bar, 68))
            button(header(right - gap - bar, bar), "", icon: "chevron.right", help: "文本下一页") {
                $0.page = ($0.page + 1) % pages
                $0.refresh()
            }
        }
        if count == 0 || error {
            let optIn = clips && !library.historyEnabled
            let message = error ? "请先点一下可编辑的普通输入框，再试一次。" :
                optIn ? "开启后仅在内存保存最近 20 条新复制的短文本。敏感内容也可能被记录。" :
                clips ? "开启后新复制的文本会显示在这里。关闭历史或退出即清空。" :
                "保存常用回复、地址或提示词，之后轻点即可输入。"
            let middle = pad + bar + gap + usable / 2
            label(message, in: NSRect(x: pad, y: middle - 52, width: w - 2 * pad, height: 48))
            if error || optIn || !clips {
                button(NSRect(x: w / 2 - 100, y: middle, width: 200, height: min(48, usable / 2)),
                       error ? "返回" : optIn ? "开启剪贴板历史" : "新建文本宏", style: .primary) {
                    if $0.error { $0.error = false; $0.refresh() }
                    else if optIn { $0.library.historyEnabled = true }
                    else { $0.onEdit?(nil) }
                }
            }
            return
        }

        let strideX = (w - 2 * pad + gap) / CGFloat(columns)
        let strideY = (usable + gap) / CGFloat(rows)
        let side = min(58, strideY - gap)
        for index in 0..<min(capacity, count - page * capacity) {
            let i = index + page * capacity
            let macro = clips ? nil : library.macros[i]
            let text = macro?.text ?? library.history[i]
            let preview = String(text.prefix(90)).replacingOccurrences(of: "\n", with: " ↵ ")
            let rect = NSRect(x: pad + CGFloat(index % columns) * strideX,
                              y: pad + bar + gap + CGFloat(index / columns) * strideY,
                              width: strideX - side - 2 * gap, height: strideY - gap)
            let item = button(rect, macro?.name ?? preview, style: .shortcut) { shelf in
                if shelf.onInsert?(text) == true { shelf.onClose?() }
                else { shelf.error = true; shelf.refresh() }
            }
            if macro != nil { item.hint = preview }
            item.onSwipe = { [weak self] direction in
                guard let self, pages > 1 else { return }
                page = min(pages - 1, max(0, page + (direction == .next ? 1 : -1)))
                refresh()
            }
            button(NSRect(x: rect.maxX + gap, y: rect.minY, width: side, height: rect.height),
                   "", icon: clips ? "trash" : "pencil", help: clips ? "删除此条历史" : "编辑文本宏") {
                if let macro { $0.onEdit?(macro) }
                else { $0.library.forget(text) }
            }
        }
    }

    private func label(_ text: String, in rect: NSRect) {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .muted
        label.alignment = .center
        label.frame = rect
        let height = min(rect.height, label.cell?.cellSize(forBounds: rect).height ?? 24)
        label.frame = NSRect(x: rect.minX, y: rect.midY - height / 2, width: rect.width, height: height)
        addSubview(label)
    }
}
