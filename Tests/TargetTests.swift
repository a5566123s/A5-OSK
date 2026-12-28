import AppKit

@main
struct TargetTests {
    static func main() {
        let app = NSApplication.shared
        guard let screen = NSScreen.main?.frame else {
            print("SKIP native AX test: no WindowServer in this session")
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 100, y: 180, width: 480, height: 340),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        let field = NSTextField(frame: NSRect(x: 12, y: 282, width: 410, height: 30))
        let search = NSSearchField(frame: NSRect(x: 12, y: 234, width: 410, height: 28))
        let editor = NSTextView(frame: NSRect(x: 12, y: 95, width: 410, height: 110))
        editor.string = "Line 1\nLine 2\nLine 3"
        let button = NSButton(title: "Test", target: nil, action: nil)
        button.frame = NSRect(x: 12, y: 20, width: 110, height: 34)
        let views: [NSView] = [field, search, editor, button]
        for view in views { window.contentView!.addSubview(view) }
        window.makeKeyAndOrderFront(nil)
        let pid = ProcessInfo.processInfo.processIdentifier
        func test(_ index: Int) {
            guard index < views.count else {
                window.orderOut(nil)
                print("PASS native AX field, search, text area and non-editor")
                exit(0)
            }
            let view = views[index]
            if view !== button { precondition(window.makeFirstResponder(view)) }
            if view === editor { editor.setSelectedRange(NSRange(location: 8, length: 0)) }
            let center = window.convertPoint(toScreen: NSPoint(x: view.frame.midX, y: view.frame.midY))
            let point = CGPoint(x: center.x, y: screen.maxY - center.y)
            DispatchQueue.global().async {
                let result = EditableTarget.at(point, pid: pid)
                if index < 3 {
                    precondition(result.bounds?.contains(point) == true)
                    let focus = EditableTarget.focused(pid: pid)
                    precondition(focus?.bounds.contains(point) == true)
                    if index == 2 {
                        print("Native editor insertion point available:", focus?.caret != nil)
                        if let caret = focus?.caret { precondition(result.bounds!.contains(caret)) }
                    } else {
                        precondition(focus?.caret == nil)
                    }
                }
                precondition(result.editable == (index < 3), "unexpected editable state for view \(index): \(String(describing: result))")
                DispatchQueue.main.async { test(index + 1) }
            }
        }
        DispatchQueue.main.async { test(0) }
        app.run()
    }
}
