import AppKit

// Remains in the nonactivating panel so the insertion point stays in the editor.
class HoldPicker: NSView {
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    var choices = [Tile]()
    var bubble = NSRect.zero
    var onDismiss: (() -> Void)?

    func track(_ point: NSPoint, finished: Bool, overKey: Bool) {
        let current = choices.first { $0.frame.insetBy(dx: -2, dy: 0).contains(point) }
        for tile in choices { tile.selected = tile === current }
        if finished {
            if let current { current.action?() }
            else if !overKey { onDismiss?() }
        }
    }

    override func mouseDown(with event: NSEvent) { onDismiss?() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.13).setFill()
        bounds.fill()
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 9
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
        shadow.set()
        NSColor.special.setFill()
        NSBezierPath(roundedRect: bubble, xRadius: 14, yRadius: 14).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class SymbolPicker: HoldPicker {
    func present(over key: Tile, options: [String], insert: @escaping (String) -> Void) {
        guard let parent = key.superview, !options.isEmpty else { return }
        frame = parent.bounds
        let width = min(max(48, key.frame.width), 76, (bounds.width - 28) / CGFloat(options.count))
        let height = min(72, max(46, key.frame.height))
        bubble.size = NSSize(width: width * CGFloat(options.count) + 8, height: height + 12)
        bubble.origin.x = min(max(6, key.frame.midX - bubble.width / 2), bounds.width - bubble.width - 6)
        bubble.origin.y = key.frame.minY >= bubble.height + 8 ? key.frame.minY - bubble.height - 4 : key.frame.maxY + 4
        for (index, symbol) in options.enumerated() {
            let item = Tile(frame: NSRect(x: bubble.minX + 6 + CGFloat(index) * width, y: bubble.minY + 6,
                                          width: width - 4, height: height))
            item.title = symbol
            // Full-width punctuation can be visually identical to ASCII.
            let fullWidth = symbol.unicodeScalars.first.map { (0xFF01...0xFF5E).contains($0.value) } ?? false
            if fullWidth || symbol.first?.isASCII == true {
                item.style = .shortcut
                item.hint = fullWidth ? "全角" : "半角"
                item.size = min(20, height * 0.39)
            } else {
                item.size = min(32, height * 0.48)
            }
            item.setAccessibilityElement(true)
            item.setAccessibilityRole(.button)
            item.setAccessibilityLabel("输入符号 " + item.hint + symbol)
            item.action = { [weak self] in
                guard let self, self.superview != nil else { return }
                self.onDismiss?()
                insert(symbol)
            }
            addSubview(item)
            choices.append(item)
        }
        parent.addSubview(self)
    }
}
