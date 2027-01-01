import AppKit
import ServiceManagement

private func clickLauncher(_ tile: Tile, in panel: LauncherPanel) {
    let point = tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
    precondition(panel.pill.hitTest(point) === tile)
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        panel.sendEvent(NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
    }
}

private func command(_ button: Tile, _ title: String) {
    let menu = button.menu!
    let index = menu.items.firstIndex { $0.title.hasPrefix(title) }!
    menu.performActionForItem(at: index)
}

private func changeName(_ button: Tile, to text: String, cancel: Bool = false) {
    command(button, "重命名…")
    let editor = ShortcutNameEditor.shared
    precondition(editor.isVisible)
    editor.field.stringValue = text
    if cancel { editor.cancelOperation(nil) }
    else { editor.save() }
    precondition(!editor.isVisible)
}

private func saveAddition(_ name: String, existing: Bool = false) {
    let editor = ShortcutNameEditor.shared
    precondition(editor.isVisible && editor.title == (existing ? "快捷键已存在" : "添加快捷键"))
    editor.field.stringValue = name
    editor.save()
    precondition(!editor.isVisible)
}

@main
struct KeyboardTests {
    static func main() {
        _ = NSApplication.shared
        ShortcutOrderTests.run()
        let suite = "local.a5osk.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = suite + ".legacy"
        defaults.setPersistentDomain(["width": 1080, "opacity": 0.7, "ignoredKeyboards": ["receiver"],
                                      "unrelated": "skip"], forName: legacy)
        defer { defaults.removePersistentDomain(forName: legacy) }
        defaults.set(1.0, forKey: "opacity")
        defaults.importVikeySettings(from: legacy)
        precondition(defaults.integer(forKey: "width") == 1080)
        precondition(defaults.double(forKey: "opacity") == 1.0)
        precondition(defaults.stringArray(forKey: "ignoredKeyboards") == ["receiver"])
        precondition(defaults.object(forKey: "unrelated") == nil)
        defaults.removeObject(forKey: "ignoredKeyboards")
        defaults.importVikeySettings(from: legacy)
        precondition(defaults.object(forKey: "ignoredKeyboards") == nil)
        print("PASS: one-time settings migration preserves new choices")
        let positions = PanelPositions(defaults: defaults)
        let left = CGRect(x: -1400, y: 0, width: 1400, height: 880)
        let saved = CGRect(x: -1250, y: 100, width: 800, height: 380)
        positions.save(saved, area: left, id: "left")
        precondition(positions.preferred(size: saved.size, area: left, id: "left") == saved)
        precondition(positions.preferred(size: saved.size, area: left, id: "other").minY == 18)
        let moved = CGRect(x: 100, y: -100, width: 1600, height: 980)
        let expected = CGRect(x: 300, y: 20, width: 800, height: 380)
        precondition(positions.preferred(size: saved.size, area: moved, id: "left") == expected)
        let keyboard = Keyboard(defaults: defaults)
        precondition(keyboard.fade.enabled && keyboard.smartAvoidance)
        keyboard.fade.enabled = false
        keyboard.opacity = 0.85
        precondition(keyboard.opacity == 0.85 && !defaults.bool(forKey: "autoFade"))
        keyboard.opacity = 1.0
        let launcher = LauncherPanel(defaults: defaults)
        precondition(!launcher.canBecomeKey && !launcher.canBecomeMain && !launcher.hidesOnDeactivate)
        var toggled = false
        launcher.pill.toggle = { toggled.toggle() }
        precondition(launcher.pill.accessibilityPerformPress() && toggled)
        launcher.alphaValue = 0
        launcher.ignoresMouseEvents = true
        launcher.showAtSavedPosition()
        let mic = launcher.pill.microphone
        var calls = 0
        launcher.pill.onVoice = { button in
            precondition(button === mic)
            calls += 1
        }
        precondition(launcher.voiceEnabled && mic.frame.maxX == launcher.pill.bounds.maxX - 2)
        let hoverArea = launcher.pill.trackingAreas.first { $0.owner === launcher.pill }!
        precondition(hoverArea.options.contains(.inVisibleRect))
        launcher.pill.updateTrackingAreas()
        precondition(launcher.pill.trackingAreas.contains { $0 === hoverArea })
        clickLauncher(mic, in: launcher)
        precondition(calls == 1 && toggled && !keyboard.panel.isVisible,
                     "Mic actions \(calls), keyboard toggle \(toggled), panel \(keyboard.panel.isVisible)")
        let pill = launcher.pill
        let bar = pill.bar
        precondition(launcher.codingEnabled && !pill.barVisible && pill.bounds.width == 170)
        precondition(NSImage(systemSymbolName: pill.coding.icon, accessibilityDescription: nil) != nil)
        var strokes = [Stroke]()
        bar.send = { strokes.append($0) }
        let initial = launcher.frame
        let vibeExpected = [Stroke(code: 53), Stroke(code: 48),
                        Stroke(code: 126, flags: [.maskNumericPad, .maskSecondaryFn]),
                        Stroke(code: 125, flags: [.maskNumericPad, .maskSecondaryFn]),
                        Stroke(code: 9, flags: .maskCommand), Stroke(code: 36, flags: .maskShift), Stroke(code: 36)]
        func codingPoint() -> CGFloat { launcher.frame.minX + pill.coding.frame.midX }
        let originalX = codingPoint()
        // Opening while the original compact hover animation is still running
        // must not leave the command strip clipped to the hover width.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            launcher.animator().setFrame(NSRect(x: initial.minX - 40, y: initial.minY,
                                                 width: initial.width + 40, height: initial.height), display: true)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))
        clickLauncher(pill.coding, in: launcher)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.22))
        precondition(launcher.frame.width == initial.width + bar.bounds.width)
        precondition(pill.barVisible && pill.barOnLeft && originalX == codingPoint())
        precondition(bar.buttons.count == vibeExpected.count && !bar.frame.intersects(mic.frame))
        for button in bar.buttons {
            precondition(button.repeatAction == nil)
            clickLauncher(button, in: launcher)
            precondition(pill.barVisible && !keyboard.panel.isVisible && calls == 1 && toggled)
        }
        precondition(strokes == vibeExpected)
        if let bitmap = pill.bitmapImageRepForCachingDisplay(in: pill.bounds) {
            pill.cacheDisplay(in: pill.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/vibe.png"))
        }
        clickLauncher(pill.coding, in: launcher)
        precondition(!pill.barVisible && launcher.frame == initial)
        _ = bar.buttons.last?.accessibilityPerformPress()
        precondition(strokes == vibeExpected)
        defaults.set(PanelPositions.identifier(launcher.screen!), forKey: "launcherDisplay")
        defaults.set([0.0, 0.5], forKey: "launcherAnchor")
        launcher.showAtSavedPosition()
        let edgeX = codingPoint()
        clickLauncher(pill.coding, in: launcher)
        precondition(!pill.barOnLeft && pill.barVisible && edgeX == codingPoint())
        precondition(launcher.screen!.visibleFrame.contains(launcher.frame) && !bar.frame.intersects(mic.frame))
        launcher.voiceEnabled = false
        precondition(pill.barVisible && mic.isHidden && !bar.frame.intersects(pill.coding.frame))
        clickLauncher(bar.buttons[1], in: launcher)
        precondition(strokes == vibeExpected + [Stroke(code: 48)])
        testVibeEditing(launcher, defaults: defaults)
        precondition(strokes == vibeExpected + [Stroke(code: 48)] && calls == 1 && toggled)
        launcher.codingEnabled = false
        precondition(!pill.barVisible && pill.bounds.width == 98 && !LauncherPanel(defaults: defaults).codingEnabled)
        launcher.orderOut(nil)
        print("PASS: Vibe Coding toggle, 7 standalone key clicks, screen edges, independent preferences")
        precondition(mic.isHidden && !LauncherPanel(defaults: defaults).voiceEnabled)
        _ = mic.accessibilityPerformPress()
        precondition(calls == 1)
        launcher.voiceEnabled = true
        precondition(launcher.pill.bounds.width == 134 && mic.frame.maxX == 132)
        launcher.codingEnabled = true
        precondition(pill.bounds.width == 170 && mic.frame.maxX == 168)
        launcher.pill.keyboardVisible = true
        print("PASS: independent mic click with keyboard hidden, toggle and persistence")
        launcher.pill.displayIfNeeded()
        if let bitmap = launcher.pill.bitmapImageRepForCachingDisplay(in: launcher.pill.bounds) {
            launcher.pill.cacheDisplay(in: launcher.pill.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/pill.png"))
        }
        testLauncherScale()
        testTouchSettings()
        OnboardingTests.run()
        testPinyinBar()
        TextToolsTests.run()
        VibeMacroTests.run()
        SplitCenterTests.run()
        testInputAvoidance()
        testScreenWidthPercent()
        let panel = keyboard.panel
        let view = panel.contentView!
        precondition(!panel.canBecomeKey && !panel.canBecomeMain && panel.styleMask.contains(.nonactivatingPanel))
        precondition(panel.level == .floating && !panel.hidesOnDeactivate)
        precondition(Keyboard.bottom.reduce(0) { $0 + $1.width } == 15)
        precondition(InputMethod.isChinese("com.bytedance.inputmethod.doubaoime.pinyin"))
        precondition(InputMethod.isChinese("com.apple.inputmethod.SCIM.ITABC"))
        precondition(!InputMethod.isChinese("com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese"))
        let area = NSRect(x: 0, y: 0, width: 1440, height: 900)
        func render(_ name: String) {
            panel.displayIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
        }
        for expanded in [true, false] {
            keyboard.shortcutsVisible = expanded
            for w in [640, 780, 920, 1080, 1200] {
                for fn in [false, true] {
                    for access in [false, true] {
                        keyboard.width = CGFloat(w)
                        keyboard.functions = fn
                        keyboard.layout(centered: true, permission: access, screenFrame: area)
                        precondition(area.contains(panel.frame))
                        let tiles = view.subviews.compactMap { $0 as? Tile }
                        let direct = tiles.filter { $0.style == .shortcut }
                        let arrows = tiles.filter { ["chevron.left", "chevron.right"].contains($0.icon) }
                        let add = tiles.filter { $0.icon == "plus" }
                        precondition(tiles.count == 77 + (fn ? 13 : 0) + (access ? 0 : 1) + direct.count + add.count + arrows.count)
                        precondition(tiles.contains { $0.icon == "pin" })
                        precondition(tiles.contains { $0.icon == BottomKeyboardIcon.name })
                        precondition(add.count == (expanded ? 1 : 0))
                        precondition(tiles.first { $0.icon == "command" }?.selected == expanded)
                        if expanded {
                            let find = direct.first { $0.title == "查找" }!
                            let number = tiles.first { $0.title == "1" }!
                            precondition(find.frame.maxY < number.frame.minY && number.frame.minY - find.frame.maxY < 10)
                            precondition(direct.allSatisfy { $0.frame.minY == find.frame.minY && $0.frame.width >= 70 && $0.frame.height >= 44 })
                            if fn { precondition(tiles.first { $0.title == "F1" }!.frame.maxY < find.frame.minY) }
                            precondition(w == 640 ? arrows.count == 2 : direct.count == 9 && arrows.isEmpty)
                        } else { precondition(direct.isEmpty && arrows.isEmpty) }
                        let microphones = tiles.filter { $0.icon == "mic.fill" }
                        precondition(microphones.count == 1 && microphones[0].repeatAction == nil)
                        precondition(microphones[0].title == (w >= 780 ? "豆包语音" : ""))
                        precondition(!microphones[0].frame.intersects(view.subviews.first { $0 is Handle }!.frame))
                        let grip = view.subviews.first { $0 is Handle }!
                        precondition(tiles.filter { $0.icon == "command" }.count == 1)
                        let clipboard = tiles.first { $0.title == "剪贴板" }!
                        precondition(clipboard.icon == "list.clipboard.fill" && clipboard.frame.width >= 68)
                        precondition(clipboard.icon != tiles.first { $0.toolTip == "粘贴" }?.icon)
                        for (index, tile) in tiles.enumerated() {
                            precondition(!tile.frame.intersects(grip.frame))
                            precondition(view.bounds.contains(tile.frame))
                            precondition(!tiles.dropFirst(index + 1).contains { $0.frame.intersects(tile.frame) })
                            if tile.icon == BottomKeyboardIcon.name {
                                precondition(tile.toolTip == "移到屏幕底部" && BottomKeyboardIcon.image.isValid)
                            } else if !tile.icon.isEmpty {
                                precondition(NSImage(systemSymbolName: tile.icon, accessibilityDescription: nil) != nil, tile.icon)
                            }
                        }
                        if w == 640 && fn && access {
                            panel.appearance = NSAppearance(named: .darkAqua)
                            render(expanded ? "shortcut-compact" : "compact")
                        }
                        if w == 920 && !fn {
                            panel.appearance = NSAppearance(named: .aqua)
                            render((expanded ? "shortcut-" : "") + (access ? "keyboard" : "permission"))
                        }
                    }
                }
            }
        }
        keyboard.layout(permission: true, screenFrame: area)
        var sent = [Stroke]()
        keyboard.onStroke = { sent.append($0) }
        let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 240, height: 60))
        let host = NSWindow(contentRect: editor.frame, styleMask: .titled, backing: .buffered, defer: false)
        host.contentView = editor
        precondition(host.makeFirstResponder(editor))
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        func tap(_ label: String) {
            guard let tile = view.subviews.compactMap({ $0 as? Tile }).first(where: { $0.title == label }) else { fatalError("Missing key " + label + " after strokes " + String(describing: sent)) }
            let center = tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: center, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                precondition(tile.acceptsFirstMouse(for: event))
                panel.sendEvent(event)
                precondition(host.firstResponder === editor && !panel.isKeyWindow)
            }
        }
        func tapIcon(_ icon: String) {
            let control = view.subviews.compactMap { $0 as? Tile }.first { $0.icon == icon }!
            precondition(control.accessibilityPerformPress())
        }
        let vibeLibrary = ShortcutLibrary(defaults: defaults, scope: .vibe)
        let beforeVibe = vibeLibrary.ordered
        bar.onCustom = { [weak bar] in keyboard.chooseVibeKey { bar?.refresh(showing: $0) } }
        launcher.showAtSavedPosition()
        clickLauncher(pill.coding, in: launcher)
        defer { launcher.orderOut(nil) }
        func startPicker() {
            let plus = bar.subviews.compactMap { $0 as? Tile }.first { $0.title == "＋" }!
            clickLauncher(plus, in: launcher)
            let picker = bar.picker!
            picker.choose(picker.primary[.keys]!)
            precondition(keyboard.recording && panel.isVisible)
        }
        let naming = ShortcutNameEditor.shared
        naming.keyboard = keyboard
        keyboard.setRecording(true)
        let common = bar.subviews.compactMap { $0 as? Tile }.first { $0.title == "＋" }!
        clickLauncher(common, in: launcher)
        let choices = bar.picker!
        choices.choose(choices.groups[.keys]!.first { $0.title == "终端中断" }!)
        precondition(naming.isVisible && !keyboard.recording && vibeLibrary.ordered == beforeVibe)
        naming.cancelOperation(nil)
        startPicker()
        tap("⌃ ctrl")
        tap("c")
        precondition(naming.isVisible && vibeLibrary.ordered == beforeVibe && !keyboard.recording)
        saveAddition("终止")
        precondition(bar.buttons.first?.title == "终止")
        startPicker()
        tap("⌃ ctrl")
        tap("c")
        precondition(naming.field.stringValue == "终止")
        saveAddition("", existing: true)
        precondition(bar.buttons.first?.title == "⌃C")
        precondition(vibeLibrary.ordered == [Shortcut(8, .maskControl)] + beforeVibe && panel.isVisible)
        startPicker()
        tap("F2")
        saveAddition("")
        precondition(vibeLibrary.ordered.first == Shortcut(120, []))
        startPicker()
        tap("⌘ cmd")
        tap("取消")
        precondition(!keyboard.recording && vibeLibrary.ordered.count == beforeVibe.count + 2)
        keyboard.hide()
        startPicker()
        tap("a")
        precondition(panel.isVisible && !keyboard.recording && naming.isVisible)
        naming.field.stringValue = "未保存"
        naming.close()
        precondition(!panel.isVisible && !vibeLibrary.ordered.contains(Shortcut(0, [])))
        startPicker()
        tap("a")
        saveAddition("选择 A")
        precondition(!panel.isVisible && !keyboard.recording && vibeLibrary.ordered.first == Shortcut(0, []))
        startPicker()
        tap("取消")
        precondition(!panel.isVisible && sent.isEmpty && !keyboard.recording)
        precondition(ShortcutLibrary(defaults: defaults).ordered == Shortcut.presets.map { $0.1 })
        keyboard.layout(permission: true, screenFrame: area)
        panel.orderFrontRegardless()
        print("PASS: Vibe custom key picker, chords, single keys, cancel, visibility and isolation")
        let highlights = keyboard.highlights
        func lit() -> [Tile] { view.subviews.compactMap { $0 as? Tile }.filter { $0.hardwareDown } }
        precondition(highlights.enabled)
        highlights.refresh(secure: false) { [54, 60, 8].contains($0) }
        precondition(Set(lit().map(\.title)) == Set(["⌘ cmd", "⇧", "c"]) && lit().count == 3)
        precondition(keyboard.fade.physicalInput && sent.isEmpty)
        render("highlight")
        highlights.refresh(secure: false) { $0 == 8 }
        precondition(lit().map(\.title) == ["c"])
        highlights.refresh(secure: false) { _ in false }
        precondition(lit().isEmpty && !keyboard.fade.physicalInput)
        tap("⌘ cmd")
        highlights.refresh(secure: false) { [55, 61, 62, 123, 122, 63].contains($0) }
        precondition(Set(lit().map(\.title)) == Set(["⌘ cmd", "⌥ opt", "⌃ ctrl", "←", "F1", "Fn"]))
        highlights.refresh(secure: true) { _ in fatalError("Secure input must not query keys") }
        precondition(lit().isEmpty && view.subviews.compactMap { $0 as? Tile }.contains { $0.title == "⌘ cmd" && $0.selected })
        tap("⌘ cmd")
        highlights.refresh(secure: false) { $0 == 36 }
        highlights.enabled = false
        highlights.refresh(secure: false) { _ in fatalError("Disabled highlight queried keys") }
        precondition(lit().isEmpty && sent.isEmpty)
        highlights.enabled = true
        print("PASS: physical key chords, release, secure input, independent mouse modifiers and disabled state")
        let library = ShortcutLibrary(defaults: defaults)
        // The toggle relayout uses the actual display. Measure the collapsed
        // panel there too, not on the 1440 x 900 fixture used for snapshots.
        keyboard.layout(permission: true)
        let startHeight = panel.frame.height
        tap("快捷键")
        precondition(keyboard.shortcutsVisible && defaults.bool(forKey: "shortcutsVisible") && panel.frame.height > startHeight)
        tap("查找")
        tap("查找")
        precondition(sent == Array(repeating: Shortcut(3).stroke, count: 2) && keyboard.shortcutsVisible)
        sent.removeAll()
        func shortcutKey(_ name: String) -> Tile {
            view.subviews.compactMap { $0 as? Tile }.first { $0.title == name || $0.icon == name }!
        }
        func drag(_ name: String, to target: String, outside: Bool = false) {
            let key = shortcutKey(name)
            let other = shortcutKey(target)
            let from = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: nil)
            var to = other.convert(CGPoint(x: other.bounds.midX, y: other.bounds.midY), to: nil)
            if outside { to.y -= 120 }
            for kind in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: kind, location: kind == .leftMouseDown ? from : to,
                                              modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                              context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
                if kind == .leftMouseDown { key.mouseDown(with: event) }
                if kind == .leftMouseDragged { key.mouseDragged(with: event) }
                if kind == .leftMouseUp { key.mouseUp(with: event) }
            }
            precondition(sent.isEmpty && !panel.isKeyWindow && host.firstResponder === editor)
        }
        let original = library.ordered
        let interrupt = Shortcut(8, .maskControl)
        tapIcon("plus")
        tap("⌃ ctrl")
        tap("c")
        precondition(naming.isVisible && !keyboard.recording && library.ordered == original)
        naming.cancelOperation(nil)
        precondition(library.ordered == original && sent.isEmpty)
        tapIcon("plus")
        tap("⌃ ctrl")
        tap("c")
        saveAddition("  中断  ")
        precondition(library.ordered == [interrupt] + original && panel.isVisible)
        let renamed = shortcutKey("中断")
        precondition(renamed.hint == "⌃C" && renamed.toolTip!.contains("⌃C"))
        precondition(ShortcutLibrary(defaults: defaults).name(interrupt) == "中断")
        precondition(vibeLibrary.name(interrupt) == nil && sent.isEmpty)
        render("named-main")
        tap("中断")
        precondition(sent == [interrupt.stroke])
        sent.removeAll()
        drag("中断", to: "查找")
        precondition(library.ordered[1] == interrupt && library.buttons[1].label == "中断")
        let reorderedBindings = library.ordered
        tapIcon("plus")
        tap("⌃ ctrl")
        tap("c")
        precondition(naming.field.stringValue == "中断")
        saveAddition("中断进程", existing: true)
        precondition(library.ordered == reorderedBindings && library.buttons[1].label == "中断进程")
        changeName(shortcutKey("中断进程"), to: "中断")
        print("PASS: named shortcut creation defers writes, handles duplicates and preserves order")
        changeName(shortcutKey("中断"), to: "取消本次编辑", cancel: true)
        precondition(library.name(interrupt) == "中断")
        command(shortcutKey("中断"), "恢复默认名称")
        precondition(library.name(interrupt) == nil && shortcutKey("⌃C").hint.isEmpty)
        command(shortcutKey("⌃C"), "删除「")
        changeName(shortcutKey("查找"), to: "搜索")
        changeName(shortcutKey("搜索"), to: "   ")
        precondition(library.name(Shortcut(3)) == nil && shortcutKey("查找").hint == "⌘F")
        print("PASS: keyboard rename, original stroke, reorder, cancel, reset, blank and preset")
        drag("查找", to: "重做")
        precondition(library.ordered[2] == original[0])
        drag("查找", to: "存储", outside: true)
        precondition(library.ordered[2] == original[0])
        drag("查找", to: "存储")
        precondition(library.ordered == original)
        command(shortcutKey("截屏工具"), "删除「")
        precondition(library.ordered == Array(original.dropLast()))
        shortcutKey("plus").menu!.performActionForItem(at: 0)
        precondition(library.ordered == original)
        for shortcut in original { library.remove(shortcut) }
        keyboard.layout(permission: true, screenFrame: area)
        tap("恢复预设快捷键")
        precondition(library.ordered == original && sent.isEmpty)
        tapIcon("plus")
        tap("a")
        precondition(keyboard.recording && sent.isEmpty)
        tap("⌘ cmd")
        tap("⇧")
        tap("K")
        saveAddition("  ")
        let custom = Shortcut(40, [.maskCommand,.maskShift])
        precondition(!keyboard.recording && sent.isEmpty && library.ordered == [custom] + Shortcut.presets.map({ $0.1 }) && custom.title == "⇧⌘K")
        library.add(custom)
        library.add(Shortcut(3))
        library.add(Shortcut(999))
        precondition(library.ordered == [custom] + Shortcut.presets.map({ $0.1 }))
        drag(custom.title, to: "查找")
        precondition(library.ordered[1] == custom)
        tap(custom.title)
        precondition(sent == [custom.stroke])
        sent.removeAll()
        let customTile = view.subviews.compactMap { $0 as? Tile }.first { $0.title == custom.title }!
        command(customTile, "删除「")
        precondition(library.ordered == Shortcut.presets.map({ $0.1 }))
        keyboard.width = 640
        keyboard.layout(permission: true, screenFrame: area)
        drag("查找", to: "chevron.right")
        precondition(library.ordered[6] == original[0])
        drag("查找", to: "chevron.left")
        drag("查找", to: "存储")
        precondition(library.ordered == original && sent.isEmpty)
        tapIcon("chevron.right")
        tap("截屏工具")
        precondition(sent == [Shortcut.presets.last!.1.stroke])
        tapIcon("chevron.left")
        tap("查找")
        precondition(sent.last == Shortcut(3).stroke)
        sent.removeAll()
        keyboard.width = 1200
        keyboard.layout(permission: true, screenFrame: area)
        for (_, item) in Shortcut.presets {
            precondition(item.valid && item.stroke.events(from: nil).count == 2)
        }
        keyboard.setRecording(true)
        tap("⌥ opt")
        tap("取消")
        precondition(!keyboard.recording && library.ordered == Shortcut.presets.map({ $0.1 }) && sent.isEmpty)
        tap("快捷键")
        precondition(!keyboard.shortcutsVisible && panel.frame.height == startHeight && keyboard.functions)
        print("PASS: per-display positions, shortcut row toggle, paging, capture, presets and deletion")
        var voiceTaps = 0
        keyboard.onVoice = { _ in voiceTaps += 1 }
        tap("⌘ cmd")
        tap("豆包语音")
        tap("豆包语音")
        precondition(voiceTaps == 2 && sent.isEmpty)
        for key in ["⌘ cmd","c","v","⇧","!","⇪","A","⇧","a","⇪","⇧","⌘ cmd","Z","←","↑","↓","→","⌫","空格"] { tap(key) }
        precondition(sent.map(\.code) == [8,9,18,0,0,6,123,126,125,124,51,49])
        precondition(sent.prefix(6).map(\.flags) == [.maskCommand, [], .maskShift, .maskShift, [], [.maskCommand, .maskShift]])
        for stroke in sent {
            let pair = stroke.events(from: nil)
            precondition(pair.map(\.type) == [.keyDown,.keyUp])
            precondition(pair.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == stroke.code && $0.flags == stroke.flags })
        }
        for label in ["撤销", "全选", "剪切", "拷贝", "粘贴"] { tap(label) }
        precondition(sent.suffix(5).map(\.code) == [6,0,7,8,9])
        precondition(sent.suffix(5).allSatisfy { $0.flags == .maskCommand })
        tap("⌃ ctrl")
        tap("⌥ opt")
        tap("→")
        precondition(sent.last?.flags == [.maskNumericPad, .maskSecondaryFn, .maskControl, .maskAlternate])
        let right = view.subviews.compactMap { $0 as? Tile }.first { $0.title == "→" }!
        right.repeatAction?()
        precondition(sent.count == 18)
        tap("→")
        right.repeatAction?()
        precondition(sent.last?.repeating == true && sent.last?.code == 124)
        keyboard.layout(permission: false, screenFrame: area)
        var asked = false
        keyboard.onAccess = { asked = true }
        tap("豆包语音")
        precondition(asked && voiceTaps == 2)
        asked = false
        tap("a")
        precondition(asked && sent.count == 20)
        let controller = AutoShow(keyboard: keyboard, defaults: defaults)
        precondition(controller.mode == .disconnected && controller.excluded.isEmpty)
        keyboard.hide()
        highlights.refresh(secure: false) { _ in fatalError("Hidden panel queried keys") }
        precondition(lit().isEmpty)
        let click = CGPoint(x: 300, y: 100)
        func apply(_ connected: Bool, _ editable: Bool?) {
            controller.apply(mode: .disconnected, connected: connected, editable: editable, point: click)
        }
        apply(true, true)
        precondition(!panel.isVisible)
        apply(false, true)
        precondition(controller.automatic && panel.isVisible && !panel.isKeyWindow)
        apply(false, nil)
        precondition(panel.isVisible)
        apply(false, false)
        precondition(!panel.isVisible)
        apply(false, true)
        apply(true, nil)
        precondition(!panel.isVisible)
        keyboard.show()
        apply(true, false)
        precondition(panel.isVisible && !controller.automatic)
        keyboard.hide()
        if let screen = NSScreen.main, screen.visibleFrame.height > 700 {
            let point = CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.minY + 35)
            keyboard.showAutomatically(near: point)
            precondition(!keyboard.frame.contains(point))
            let home = positions.preferred(size: keyboard.frame.size, area: screen.visibleFrame, id: PanelPositions.identifier(screen))
            keyboard.place(on: screen)
            precondition(keyboard.frame == home)
            keyboard.place(on: screen, avoiding: home.insetBy(dx: 100, dy: 50), click: point)
            keyboard.place(on: screen)
            precondition(keyboard.frame == home)
            keyboard.hide()
        }
        for role in ["AXTextField", "AXTextArea", "AXSearchField", "AXSecureTextField"] {
            precondition(EditableTarget.accepts(role: role, enabled: nil, editable: nil, settable: true))
            precondition(!EditableTarget.accepts(role: role, enabled: false, editable: nil, settable: true))
            precondition(!EditableTarget.accepts(role: role, enabled: true, editable: false, settable: true))
            precondition(!EditableTarget.accepts(role: role, enabled: true, editable: nil, settable: false))
        }
        for role in ["AXStaticText", "AXButton", "AXMenuItem", "AXWebArea"] {
            precondition(!EditableTarget.accepts(role: role, enabled: true, editable: nil, settable: false))
        }
        print("PASS: popup lifecycle, hardware gate, manual override, accessibility roles")
        print("PASS: 40 layouts, focus policy, clicks, modifiers, CGEvent pairs and permission gate")
    }
}

private func testInputAvoidance() {
    guard let screen = NSScreen.main, screen.visibleFrame.height >= 550 else { return }
    let suite = "local.a5osk.tests.avoidance." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let keys = Keyboard(defaults: defaults)
    keys.panel.ignoresMouseEvents = true
    keys.opacity = 0
    defer { keys.hide() }
    let controller = AutoShow(keyboard: keys, defaults: defaults)
    let area = screen.visibleFrame
    let originY = NSScreen.screens.first!.frame.maxY
    let middle = CGRect(x: area.midX - 130, y: area.midY - 20, width: 260, height: 40)
    let upper = middle.offsetBy(dx: 0, dy: area.height / 2 - 48)
    func focus(_ box: CGRect, mode: AutoMode) {
        controller.apply(mode: mode, connected: false, editable: true,
                         point: CGPoint(x: box.midX, y: originY - box.midY),
                         bounds: CGRect(x: box.minX, y: originY - box.maxY, width: box.width, height: box.height))
        precondition(keys.panel.isVisible && area.contains(keys.frame))
        precondition(!keys.frame.intersects(box))
    }
    keys.screenWidthPercent = 100
    keys.functions = true
    keys.dragLocked = true
    keys.show(centered: true)
    let home = keys.frame
    keys.hide()
    focus(middle, mode: .always)
    precondition(controller.automatic && keys.frame.width == home.width && keys.dragLocked)
    focus(upper, mode: .always)
    if home.maxY + 12 <= upper.minY { precondition(keys.frame == home) }
    keys.show()
    focus(middle, mode: .off)
    precondition(!controller.automatic)
    for shortcuts in [true, false] {
        keys.shortcutsVisible = shortcuts
        keys.layout()
        precondition(!keys.frame.intersects(middle) && keys.frame.width == home.width)
        let buttons = keys.panel.surface.subviews.compactMap { $0 as? Tile }
        for button in buttons { precondition(keys.panel.surface.bounds.contains(button.frame)) }
    }
    keys.place(on: screen, avoiding: area, click: CGPoint(x: area.midX, y: area.midY))
    precondition(!keys.frame.contains(CGPoint(x: area.midX, y: area.midY)))
    keys.smartAvoidance = false
    precondition(keys.frame == home && keys.screenWidthPercent == 100)
    keys.place(on: screen, avoiding: middle)
    precondition(keys.frame == home)
    keys.smartAvoidance = true
    keys.place(on: screen, avoiding: middle)
    precondition(!keys.frame.intersects(middle))
    keys.show(centered: true)
    precondition(keys.frame == home)
    print("PASS: automatic and manual avoidance, pinned full width, shortcuts, large editor and restoration")
}

private func testPinyinBar() {
    typealias Provider = PinyinContext.Provider
    precondition(Provider("com.apple.inputmethod.SCIM.ITABC") == .apple)
    for typing in ["RomajiTyping", "KanaTyping"] {
        let prefix = "com.apple.inputmethod.Kotoeri." + typing
        for suffix in ["", ".Katakana", ".HalfWidthKana"] {
            let id = prefix + ".Japanese" + suffix
            precondition(Provider(id) == .japanese(id))
        }
        precondition(Provider(prefix + ".Roman") == nil && Provider(prefix + ".Japanese.FullWidthRoman") == nil)
        precondition(Provider(prefix + ".Japanese") != Provider(prefix + ".Japanese.Katakana"))
    }
    precondition(Provider("com.bytedance.inputmethod.doubaoime.pinyin") == .doubao)
    precondition(Provider("com.apple.inputmethod.SCIM.WBX") == nil && Provider("com.apple.keylayout.ABC") == nil)
    precondition(!PinyinReader.allowed(role: "AXTextField", subrole: "AXSecureTextField"))
    precondition(!PinyinReader.allowed(role: "AXSecureTextField", subrole: nil))
    precondition(!PinyinReader.allowed(role: "AXButton", subrole: nil))
    precondition(PinyinReader.allowed(role: "AXTextArea", subrole: nil))
    let pid = getpid()
    let context = PinyinContext(provider: .doubao, target: pid, owner: pid)
    let focus = AXUIElementCreateApplication(pid)
    let other = AXUIElementCreateSystemWide()
    let words = ["你好", "你好啊", "你", "好", "呢", "泥", "拟", "妮", "尼"]
    let items = words.enumerated().map { PinyinCandidate(number: $0.offset + 1, text: $0.element)! }
    let page = PinyinPage(context: context, focus: focus, window: focus, items: items, buttons: [])
    precondition(page.matches(page))
    var highlighted = page
    highlighted.selectedIndex = 1
    precondition(!page.matches(highlighted))
    precondition(!page.matches(PinyinPage(context: context, focus: other, window: focus, items: items, buttons: [])))
    precondition(!page.matches(PinyinPage(context: context, focus: focus, window: other, items: items, buttons: [])))
    precondition(!page.matches(PinyinPage(context: context, focus: focus, window: focus, items: Array(items.dropLast()), buttons: [])))

    let suite = "local.a5osk.tests.pinyin." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let keyboard = Keyboard(defaults: defaults)
    let panel = keyboard.panel
    panel.alphaValue = 0
    panel.ignoresMouseEvents = true
    defer { keyboard.hide() }
    precondition(keyboard.syncCandidates)
    keyboard.show()
    for width in [640, 920, 1200] {
        for shortcut in [true, false] {
            keyboard.width = CGFloat(width)
            keyboard.shortcutsVisible = shortcut
            keyboard.functions = shortcut
            keyboard.layout(permission: true)
            let original = panel.surface.subviews
            let frame = panel.frame
            let hidden = original.map(\.isHidden)
            keyboard.displayCandidates(items)
            let added = panel.surface.subviews.compactMap { $0 as? Tile }.filter { $0.toolTip?.hasPrefix("选择候选词") == true }
            precondition(added.map(\.title) == words && panel.frame == frame)
            let arrows = panel.surface.subviews.compactMap { $0 as? Tile }.filter {
                ["候选词上一页", "候选词下一页"].contains($0.toolTip ?? "")
            }
            precondition(arrows.count == 2 && arrows[0].frame.maxX <= added[0].frame.minX)
            precondition(arrows[1].frame.minX >= added.last!.frame.maxX)
            for key in added + arrows {
                precondition(key.onSwipe != nil && key.onScroll != nil)
                precondition(panel.surface.bounds.contains(key.frame) && key.frame.width > 35)
                precondition(!original.contains { !$0.isHidden && $0.frame.intersects(key.frame) })
            }
            let middle = added[4]
            var turns = [PinyinDirection]()
            var taps = 0
            middle.onSwipe = { turns.append($0) }
            middle.action = { taps += 1 }
            let center = middle.convert(NSPoint(x: middle.bounds.midX, y: middle.bounds.midY), to: nil)
            func drag(_ distances: [CGFloat]) {
                for (i, dx) in distances.enumerated() {
                    let type: NSEvent.EventType = i == 0 ? .leftMouseDown :
                        (i == distances.count - 1 ? .leftMouseUp : .leftMouseDragged)
                    panel.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: center.x + dx, y: center.y),
                        modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                        eventNumber: 1, clickCount: 1, pressure: 1)!)
                }
            }
            drag([0, -40, -75, 0])
            drag([0, 48])
            drag([0, -12, 0])
            precondition(turns == [.next, .previous] && taps == 0)
            drag([0, 2, 0])
            precondition(taps == 1)
            keyboard.displayCandidates([])
            precondition(panel.frame == frame && panel.surface.subviews == original && original.map(\.isHidden) == hidden)
        }
    }
    let japanese = ["日本", "にほん", "ニホン"].enumerated().map { PinyinCandidate(number: $0.offset + 1, text: $0.element)! }
    for selected in [0, 1, nil] as [Int?] {
        keyboard.displayCandidates(japanese, selectedIndex: selected)
        let buttons = panel.surface.subviews.compactMap { $0 as? Tile }.filter { $0.toolTip?.hasPrefix("选择候选词") == true }
        precondition(buttons.map(\.title) == japanese.map(\.text))
        precondition(buttons.indices.filter { buttons[$0].selected } == [selected].compactMap { $0 })
    }
    keyboard.displayCandidates([])
    keyboard.syncCandidates = false
    keyboard.displayCandidates(items)
    precondition(!Keyboard(defaults: defaults).syncCandidates)
    precondition(panel.surface.subviews.allSatisfy { $0.toolTip?.hasPrefix("选择候选词") != true })
    print("PASS: pinyin providers, secure fields, stale focus/window/page, fixed layout and setting")
}

private func testTouchSettings() {
    let suite = "local.a5osk.tests.settings." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let keys = Keyboard(defaults: defaults)
    let launcher = LauncherPanel(defaults: defaults)
    let release = PublishedRelease(tag: "v1.15.0", notes: "Test", hasDMG: true)
    defaults.set(try! JSONEncoder().encode(release), forKey: "updates.dev.latest")
    let updates = UpdateChecker(defaults: defaults, source: .development, installed: "1.14.0")
    var login: SMAppService.Status = .notRegistered
    var opened = 0
    var failRegistration = false
    let item = LoginItem(status: { login }, register: {
        if failRegistration { throw CocoaError(.fileWriteNoPermission) }
        login = .enabled
    }, unregister: { login = .notRegistered }, openSettings: { opened += 1 })
    let model = SettingsModel(keyboard: keys, launcher: launcher,
                              autoShow: AutoShow(keyboard: keys, defaults: defaults),
                              lockKeyboard: LockKeyboardLink(), defaults: defaults, updates: updates, loginItem: item)
    precondition(!model.showAtLaunch)
    precondition(Startup.showKeyboard(defaults: defaults, mode: .off))
    model.showAtLaunch = true
    precondition(model.showAtLaunch && Startup.showKeyboard(defaults: defaults, mode: .always))
    model.showAtLaunch = false
    precondition(!Startup.showKeyboard(defaults: defaults, mode: .off))
    model.selectPage(.privacy)
    precondition(model.loginStatus == .notRegistered)
    model.toggleLogin()
    precondition(model.loginStatus == .enabled && !model.showAtLaunch)
    model.toggleLogin()
    precondition(model.loginStatus == .notRegistered)
    login = .notFound
    model.refresh()
    model.toggleLogin()
    precondition(model.loginStatus == .enabled)
    model.toggleLogin()
    failRegistration = true
    model.toggleLogin()
    precondition(model.loginError != nil && model.loginStatus == .notRegistered)
    login = .requiresApproval
    model.refresh()
    precondition(model.loginError == nil && model.loginStatus == .requiresApproval)
    model.toggleLogin()
    precondition(opened == 1 && login == .requiresApproval)
    login = .enabled
    model.refresh()
    precondition(model.loginStatus == .enabled)
    model.selectPage(.size)
    precondition(Startup.FileVault(output: "FileVault is On.\n", exitCode: 0) == .on)
    precondition(Startup.FileVault(output: "FileVault is Off.\n", exitCode: 0) == .off)
    precondition(Startup.FileVault(output: "FileVault is Off.", exitCode: 1) == .unknown)
    precondition(Startup.FileVault(output: "unexpected", exitCode: 0) == .unknown)
    let pref = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: pref) }
    precondition(Startup.loginKeyboard(at: pref) == nil)
    for enabled in [true, false] {
        let plist = ["accessibilitySettings": ["virtualKeyboardOnOff": enabled]]
        try! PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: pref)
        precondition(Startup.loginKeyboard(at: pref) == enabled)
    }
    print("PASS: launch visibility, login item toggle, approval, failure, external changes, login keyboard and FileVault")
    let panel = keys.panel
    panel.alphaValue = 0
    panel.ignoresMouseEvents = true
    defer { keys.hide() }
    model.selectWidth(percent: 100)
    precondition(keys.screenWidthPercent == 100 && panel.isVisible)
    model.selectWidth(points: 920)
    precondition(keys.screenWidthPercent == 0 && keys.width == 920)
    let buttons = panel.surface.subviews.compactMap { $0 as? Tile }
    let gear = buttons.first { $0.icon == "gearshape" }!
    precondition(gear.showsBadge && keys.updateAvailable && !updates.automatic)
    updates.toggleSkip()
    precondition(!gear.showsBadge && !keys.updateAvailable)
    updates.toggleSkip()
    precondition(gear.showsBadge && keys.updateAvailable)
    let pin = buttons.first { $0.icon == "pin" }!
    pin.action?()
    precondition(keys.dragLocked && pin.selected && pin.icon == "pin.fill")
    precondition(Keyboard(defaults: defaults).dragLocked)
    var dragged = false
    keys.onDragStart = { dragged = true }
    let press = NSEvent.mouseEvent(with: .leftMouseDown,
        location: NSPoint(x: panel.frame.width / 2, y: panel.frame.height - 15), modifierFlags: [],
        timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    panel.surface.mouseDown(with: press)
    precondition(!dragged)
    let area = panel.screen!.visibleFrame
    panel.setFrameOrigin(NSPoint(x: area.minX, y: area.maxY - panel.frame.height))
    buttons.first { $0.icon == BottomKeyboardIcon.name }!.action?()
    precondition(abs(keys.frame.midX - area.midX) <= 1 && abs(keys.frame.minY - area.minY - 18) <= 1)
    precondition(keys.dragLocked)
    keys.dragLocked = false
    precondition(!Keyboard(defaults: defaults).dragLocked)
    let settings = SettingsWindow(model: model)
    settings.alphaValue = 0
    settings.ignoresMouseEvents = true
    settings.present(on: panel.screen)
    model.selectPage(.entry)
    launcher.alphaValue = 0
    launcher.ignoresMouseEvents = true
    launcher.showAtSavedPosition()
    defer { launcher.orderOut(nil) }
    let originalPosition = launcher.frame.origin
    for show in [false, true] {
        let menu = StatusMenu.make(visible: panel.isVisible, launcherVisible: model.floating,
                                   settings: {}, toggle: {}, toggleLauncher: model.toggleLauncher,
                                   restart: {}, quit: {})
        let index = menu.indexOfItem(withTitle: show ? "显示悬浮球" : "隐藏悬浮球")
        precondition(index >= 0)
        menu.performActionForItem(at: index)
        precondition(launcher.isVisible == show && model.floating == show)
        precondition(defaults.bool(forKey: "showLauncher") == show)
        precondition(panel.isVisible && settings.isVisible)
    }
    precondition(launcher.frame.origin == originalPosition)
    print("PASS: status menu toggles launcher independently and preserves its location and preference")
    for page in SettingsPage.allCases {
        model.selectPage(page)
        settings.contentView?.layoutSubtreeIfNeeded()
        precondition(model.page == page && settings.isVisible)
    }
    model.close()
    precondition(!settings.isVisible)
    var taps = 0, holds = 0
    let pill = launcher.pill
    pill.toggle = { taps += 1 }
    pill.openSettings = { holds += 1 }
    func gesture(_ type: NSEvent.EventType, _ time: TimeInterval, x: CGFloat = 20) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 15), modifierFlags: [],
            timestamp: time, windowNumber: launcher.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    pill.mouseDown(with: gesture(.leftMouseDown, 0))
    pill.mouseUp(with: gesture(.leftMouseUp, 0.1))
    precondition(taps == 1 && holds == 0)
    pill.mouseDown(with: gesture(.leftMouseDown, 1))
    pill.mouseUp(with: gesture(.leftMouseUp, 1.6, x: 22))
    precondition(taps == 1 && holds == 1)
    var finishedDrag = false
    pill.onDrag = { _, finished in finishedDrag = finished }
    pill.mouseDown(with: gesture(.leftMouseDown, 2))
    pill.mouseDragged(with: gesture(.leftMouseDragged, 2.2, x: 36))
    pill.mouseUp(with: gesture(.leftMouseUp, 2.7))
    precondition(finishedDrag && taps == 1 && holds == 1)
    print("PASS: touch settings, pin, bottom placement, launcher tap and hold")
}

private func testLauncherScale() {
    let suite = "local.a5osk.tests.launcher-scale." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let screen = NSScreen.main!
    defaults.set(PanelPositions.identifier(screen), forKey: "launcherDisplay")
    defaults.set([1.0, 1.0], forKey: "launcherAnchor")
    let panel = LauncherPanel(defaults: defaults)
    panel.alphaValue = 0
    panel.ignoresMouseEvents = true
    panel.showAtSavedPosition()
    defer { panel.orderOut(nil) }
    let pill = panel.pill
    let mic = pill.microphone
    var micCalls = 0
    pill.onVoice = { button in
        precondition(button === mic)
        micCalls += 1
    }
    var strokes = [Stroke]()
    pill.bar.send = { strokes.append($0) }
    func checkGeometry(at percent: Int) {
        let scale = CGFloat(percent) / 100
        precondition(panel.frame.height == 36 * scale)
        precondition(abs(mic.convert(mic.bounds, to: nil).height - 34 * scale) < 0.001)
        precondition(screen.visibleFrame.contains(panel.frame))
    }

    precondition(panel.scalePercent == 100 && !pill.barVisible)
    checkGeometry(at: 100)
    // Simulate hover animation frames. Expanding the OSK label to the left must
    // keep both accessory buttons and their hit targets fixed on the screen.
    for percent in LauncherPanel.scaleOptions {
        panel.scalePercent = percent
        let compact = panel.frame
        let scale = CGFloat(percent) / 100
        let controls = [mic, pill.coding]
        let initial = controls.map { panel.convertToScreen($0.convert($0.bounds, to: nil)) }
        for step in [1, 2, 3, 4, 2, 0] {
            let growth = (CGFloat(step) * 10 * scale).rounded()
            panel.setFrame(NSRect(x: compact.minX - growth, y: compact.minY,
                                  width: compact.width + growth, height: compact.height), display: true)
            for (button, start) in zip(controls, initial) {
                let current = panel.convertToScreen(button.convert(button.bounds, to: nil))
                precondition(abs(current.midX - start.midX) < 0.01, "Hover drift at \(percent)%")
                let point = panel.convertPoint(fromScreen: NSPoint(x: start.midX, y: start.midY))
                precondition(pill.hitTest(point) === button)
            }
        }
    }
    for (index, percent) in [125, 150, 175, 200, 100].enumerated() {
        panel.scalePercent = percent
        precondition(panel.scalePercent == percent)
        precondition(LauncherPanel(defaults: UserDefaults(suiteName: suite)!).scalePercent == percent)
        if index == 0 { clickLauncher(pill.coding, in: panel) }
        precondition(pill.barVisible)
        checkGeometry(at: percent)
        clickLauncher(mic, in: panel)
        clickLauncher(pill.bar.buttons.first!, in: panel)
        precondition(micCalls == index + 1 && strokes == Array(repeating: Stroke(code: 53), count: index + 1))
        precondition(pill.barVisible)
    }
    clickLauncher(pill.coding, in: panel)
    precondition(!pill.barVisible)
    checkGeometry(at: 100)
    let bar = pill.bar
    bar.fit(maxWidth: VibeBar.minimumWidth)
    precondition(bar.bounds.width <= VibeBar.minimumWidth && bar.buttons.count == 1)
    let controls = bar.subviews.compactMap { $0 as? Tile }
    precondition(controls.map(\.title) == ["Esc", "‹", "›", "＋"])
    precondition(controls.allSatisfy { bar.bounds.contains($0.frame) })
    print("PASS: Launcher scale defaults, persistence, geometry, callbacks and screen bounds")
}

private func testScreenWidthPercent() {
    let suite = "local.a5osk.tests.screen-width." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(1200, forKey: "width")
    let keyboard = Keyboard(defaults: defaults)
    let panel = keyboard.panel
    let view = panel.contentView!
    let area = NSRect(x: 0, y: 0, width: 1920, height: 1080)

    func layout(in screen: NSRect, width: CGFloat, permission: Bool = true) -> [Tile] {
        keyboard.layout(centered: true, permission: permission, screenFrame: screen)
        precondition(panel.frame.width == width, "Expected panel width \(width) on \(screen)")
        precondition(screen.contains(panel.frame), "Panel exceeds \(screen)")
        return view.subviews.compactMap { $0 as? Tile }
    }

    precondition(keyboard.screenWidthPercent == 0 && keyboard.width == 1200)
    let fixedTiles = layout(in: area, width: 1200)
    let fixedLetter = fixedTiles.first { $0.title == "a" }!
    let fixedLetterSize = fixedLetter.frame.size
    let fixedFontSize = fixedLetter.size
    let fixedSettingsSize = fixedTiles.first { $0.icon == "gearshape" }!.frame.size

    for (percent, width) in [(80, CGFloat(1536)), (100, CGFloat(1904))] {
        keyboard.screenWidthPercent = percent
        precondition(Keyboard(defaults: defaults).screenWidthPercent == percent)
        let tiles = layout(in: area, width: width)
        let letter = tiles.first { $0.title == "a" }!
        let settings = tiles.first { $0.icon == "gearshape" }!
        precondition(letter.frame.width > fixedLetterSize.width && letter.frame.height > fixedLetterSize.height)
        precondition(letter.size > fixedFontSize)
        precondition(settings.frame.width > fixedSettingsSize.width && settings.frame.height > fixedSettingsSize.height)
    }

    let small = NSRect(x: 0, y: 0, width: 1280, height: 720)
    let smallLetter = layout(in: small, width: 1264).first { $0.title == "a" }!
    precondition(smallLetter.frame.height >= fixedLetterSize.height && smallLetter.frame.width > fixedLetterSize.width)

    keyboard.functions = true
    keyboard.shortcutsVisible = true
    for screen in [area, small, NSRect(x: 0, y: 0, width: 1024, height: 768),
                   NSRect(x: 49, y: 0, width: 1871, height: 1055),
                   NSRect(x: 0, y: 0, width: 3840, height: 2160),
                   NSRect(x: -2560, y: 0, width: 2560, height: 1080)] {
        let tiles = layout(in: screen, width: screen.width - 16, permission: false)
        precondition(tiles.contains { $0.title == "F1" })
        precondition(tiles.contains { $0.style == .shortcut })
        precondition(tiles.contains { $0.icon == "lock.shield" })
        let grip = view.subviews.first { $0 is Handle }!
        for (index, tile) in tiles.enumerated() {
            precondition(view.bounds.contains(tile.frame) && !tile.frame.intersects(grip.frame), tile.title)
            precondition(!tiles.dropFirst(index + 1).contains { $0.frame.intersects(tile.frame) }, tile.title)
        }
    }

    keyboard.width = 1200
    precondition(keyboard.screenWidthPercent == 0 && Keyboard(defaults: defaults).screenWidthPercent == 0)
    _ = layout(in: area, width: 1200)
    print("PASS: fixed and percentage widths, scaling, persistence and display changes")
}

private func testVibeEditing(_ panel: LauncherPanel, defaults: UserDefaults) {
    let bar = panel.pill.bar
    let library = ShortcutLibrary(defaults: defaults, scope: .vibe)
    let initial = library.ordered
    let main = ShortcutLibrary(defaults: defaults).ordered
    let size = panel.frame.width
    func find(_ title: String) -> Tile {
        bar.subviews.compactMap { $0 as? Tile }.first { $0.title == title }!
    }
    func choose(_ prefix: String) {
        clickLauncher(find("＋"), in: panel)
        let picker = bar.picker!
        let options = picker.groups.values.flatMap { $0 } + Array(picker.primary.values)
        picker.choose(options.first { $0.title == prefix }!)
        precondition(bar.picker == nil && !picker.isVisible)
    }
    func drag(_ button: Tile, to target: Tile, cancel: Bool = false) {
        let from = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        var to = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
        if cancel { to.y += 100 }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: type == .leftMouseDown ? from : to,
                                          modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                          context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
        }
    }
    let interrupt = Shortcut(8, .maskControl)
    choose("终端中断")
    precondition(library.ordered == initial)
    ShortcutNameEditor.shared.cancelOperation(nil)
    precondition(library.ordered == initial)
    choose("终端中断")
    saveAddition("中断")
    precondition(ShortcutLibrary(defaults: defaults).name(interrupt) == nil)
    precondition(find("中断").toolTip!.contains("⌃C"))
    let reopenedName = LauncherPanel(defaults: defaults).pill.bar.buttons.first?.title
    precondition(reopenedName == "中断")
    let savedSend = bar.send
    var received = [Stroke]()
    bar.send = { received.append($0) }
    _ = find("中断").accessibilityPerformPress()
    precondition(received == [interrupt.stroke])
    bar.send = savedSend
    let pill = panel.pill
    pill.displayIfNeeded()
    if let bitmap = pill.bitmapImageRepForCachingDisplay(in: pill.bounds) {
        pill.cacheDisplay(in: pill.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/named-vibe.png"))
    }
    changeName(find("中断"), to: "›")
    drag(find("›"), to: find("Tab"))
    precondition(library.ordered[2] == interrupt)
    changeName(find("›"), to: String(repeating: "中文长名称", count: 12))
    precondition(bar.buttons[2].frame.width <= 144 && bar.buttons[2].toolTip!.contains("⌃C"))
    command(bar.buttons[2], "删除「")
    precondition(library.name(interrupt) == nil && library.ordered == initial)
    changeName(find("Enter"), to: "执行")
    precondition(find("执行").isReturnKey && find("执行").toolTip!.contains("↩"))
    command(find("执行"), "恢复默认名称")
    print("PASS: Vibe names, independent binding, reload, long names and navigation symbol collision")
    drag(find("Enter"), to: find("Esc"), cancel: true)
    precondition(library.ordered == initial)
    drag(find("Enter"), to: find("Tab"))
    precondition(library.ordered[1] == initial.last && bar.buttons[1].title == "Enter")
    let reopened = LauncherPanel(defaults: defaults)
    precondition(reopened.pill.bar.buttons[1].title == "Enter")
    drag(find("Enter"), to: find("⇧↩"))
    precondition(library.ordered == initial)
    command(find("Enter"), "删除「")
    precondition(panel.frame.width < size && !library.ordered.contains(initial.last!))
    choose("Enter")
    precondition(library.ordered == initial && panel.frame.width == size)
    choose("复制")
    saveAddition("")
    library.add(Shortcut(8))
    precondition(library.ordered == [Shortcut(8)] + initial)
    command(find("⌘C"), "删除「")
    for _ in initial { command(bar.buttons[0], "删除「") }
    precondition(library.ordered.isEmpty && LauncherPanel(defaults: defaults).pill.bar.buttons.isEmpty)
    choose("恢复全部")
    precondition(library.ordered == initial)
    for code: UInt16 in [0,1,2,3,4,5,6,7,8,9,11,12] { library.add(Shortcut(code)) }
    bar.refresh()
    let first = library.ordered[0]
    let count = bar.buttons.count
    precondition(count < library.ordered.count && bar.bounds.width <= 600)
    drag(bar.buttons[0], to: find("›"))
    precondition(library.ordered[count] == first && bar.buttons.first?.title == first.title)
    drag(bar.buttons[0], to: find("‹"))
    precondition(library.ordered[count - 1] == first && bar.buttons.last?.title == first.title)
    _ = find("›").accessibilityPerformPress()
    precondition(bar.buttons.first?.title == library.ordered[count].title)
    for _ in 0..<library.ordered.count { command(bar.buttons[0], "删除「") }
    choose("恢复全部")
    precondition(library.ordered == initial && ShortcutLibrary(defaults: defaults).ordered == main)
    print("PASS: Vibe drag, cancel, restore, empty state, add, duplicate, paging and persistence")
}
