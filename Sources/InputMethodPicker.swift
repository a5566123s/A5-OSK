import AppKit

// The globe menu lives inside the nonactivating keyboard. Its rows are
// addressed by input-source ID, since two modes can share a localized name.
final class InputMethodPicker: HoldPicker {
    struct Option {
        let id: String
        let name: String

        var title: String {
            switch id {
            case "com.apple.keylayout.ABC": return "英语 · ABC"
            case "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese": return "日语 · 平假名（罗马字）"
            case "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese": return "日语 · 平假名（假名）"
            default: return name.isEmpty ? id : name
            }
        }
    }

    func present(over key: Tile, methods: [Option], current: String?, select: @escaping (String) -> Void) {
        guard let parent = key.superview, !methods.isEmpty else { return }
        frame = parent.bounds
        parent.addSubview(self)
        let available = key.frame.minY - 16
        let pitch = min(68, max(48, key.frame.height.rounded()))
        let rows = max(1, min(methods.count, Int(available / pitch), 5))
        let height = min(pitch, floor(available / CGFloat(rows)))
        let columns = min(max(1, Int((bounds.width - 28) / 200)), 3, (methods.count + rows - 1) / rows)
        let width = min(260, floor((bounds.width - 28) / CGFloat(columns)))
        let slots = rows * columns
        let capacity = methods.count > slots ? max(1, slots - 1) : slots
        let pages = (methods.count + capacity - 1) / capacity
        let index = methods.firstIndex { $0.id == current } ?? 0
        bubble.size = NSSize(width: width * CGFloat(columns) + 10, height: height * CGFloat(rows) + 10)
        bubble.origin.x = min(max(6, key.frame.midX - bubble.width / 2), bounds.width - bubble.width - 6)
        bubble.origin.y = key.frame.minY - bubble.height - 4

        func show(_ page: Int, in picker: InputMethodPicker) {
            picker.subviews = []
            picker.choices = []
            func row(_ i: Int, title: String, label: String) -> Tile {
                let rect = NSRect(x: picker.bubble.minX + 8 + CGFloat(i / rows) * width,
                                  y: picker.bubble.minY + 8 + CGFloat(i % rows) * height,
                                  width: width - 6, height: height - 6)
                let tile = Tile(frame: rect)
                tile.style = .shortcut
                tile.title = title
                tile.size = min(19, height * 0.34)
                tile.setAccessibilityElement(true)
                tile.setAccessibilityRole(.button)
                tile.setAccessibilityLabel(label)
                picker.addSubview(tile)
                picker.choices.append(tile)
                return tile
            }

            for (i, method) in methods.dropFirst(page * capacity).prefix(capacity).enumerated() {
                let active = method.id == current
                let item = row(i, title: (active ? "✓  " : "") + method.title, label: "选择输入法 " + method.title)
                item.toolTip = method.name
                item.setAccessibilityValue(active)
                if active {
                    item.restingColor = .tint
                    item.labelColor = NSColor(0x3557CF, dark: 0xADC4FF)
                }
                item.action = { [weak picker] in
                    guard let picker, picker.superview != nil else { return }
                    picker.onDismiss?()
                    select(method.id)
                }
            }
            if pages > 1 {
                let next = row(capacity, title: "下一页  \(page + 1)/\(pages)  ›", label: "输入法下一页")
                next.action = { [weak picker] in
                    guard let picker else { return }
                    show((page + 1) % pages, in: picker)
                }
            }
        }
        show(index / capacity, in: self)
    }
}
