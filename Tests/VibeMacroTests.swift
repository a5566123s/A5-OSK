import AppKit

enum VibeMacroTests {
    static func run() {
        for screen in [NSRect(x: -1280, y: 0, width: 1280, height: 720),
                       NSRect(x: 0, y: 0, width: 375, height: 568),
                       NSRect(x: 0, y: 0, width: 640, height: 320)] {
            for zoom in LauncherPanel.scaleOptions {
                for point in [CGPoint(x: screen.minX, y: screen.minY), CGPoint(x: screen.midX, y: screen.midY),
                              CGPoint(x: screen.maxX - 34, y: screen.maxY - 34)] {
                    let anchor = NSRect(origin: point, size: NSSize(width: 34, height: 34))
                    let layout = VibePicker.Layout(anchor: anchor, screen: screen, zoom: CGFloat(zoom) / 100)
                    precondition(screen.contains(layout.frame) && layout.rows >= 1 && layout.columns >= 2)
                    precondition(layout.scale >= 1 && layout.frame.height >= 260)
                    if point.x != screen.midX { precondition(!layout.frame.intersects(anchor)) }
                }
            }
        }
        let suite = "local.a5osk.tests.vibe-macros." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let custom = Shortcut(8, .maskControl)
        let legacy = [Shortcut(48, []), custom, Shortcut(53, [])]
        let customName = "中断"
        let keyTitles = ["Tab", customName, "Esc"]
        defaults.set(try! JSONEncoder().encode(legacy), forKey: "vibeKeyOrder")
        defaults.set(["\(custom.code)-\(custom.flags.rawValue)": customName], forKey: "vibeKeyOrderNames")

        let keyboard = Keyboard(defaults: defaults)
        let library = keyboard.textLibrary
        var inserted = [String]()
        var strokes = [Stroke]()
        var keyboardToggles = 0
        keyboard.onInsert = { inserted.append($0); return true }
        keyboard.onStroke = { strokes.append($0) }
        let macro = TextMacro(name: "回复", text: "第一行\n第二行")
        let mixedTitles = ["Tab", macro.name, customName, "Esc"]

        func open(_ panel: LauncherPanel) {
            let bar = panel.pill.bar
            bar.send = { strokes.append($0) }
            bar.bindMacros(to: keyboard)
            panel.pill.toggle = { keyboardToggles += 1 }
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
            panel.showAtSavedPosition()
            pointer(panel, from: panel.pill.coding)
            precondition(panel.pill.barVisible)
        }

        do {
            let panel = LauncherPanel(defaults: defaults)
            defer { panel.orderOut(nil) }
            open(panel)
            let bar = panel.pill.bar
            precondition(bar.buttons.map(\.title) == keyTitles, "Preserve legacy Vibe key names and order")

            library.save(macro)
            let plus = plusTile(in: bar)
            let toggledPicker = openPicker(panel, from: plus)
            pointer(panel, from: plus)
            precondition(!toggledPicker.isVisible && bar.picker?.isVisible != true)

            let hiddenPicker = openPicker(panel, from: plusTile(in: bar))
            panel.orderOut(nil)
            precondition(!hiddenPicker.isVisible && bar.picker == nil)
            panel.showAtSavedPosition()

            let picker = openPicker(panel, from: plusTile(in: bar))
            let entry = picker.groups[.macros]!.first { $0.title == macro.name }!
            precondition(!entry.pinned)
            picker.choose(entry)
            precondition(!picker.isVisible)
            precondition(bar.buttons.map(\.title) == [macro.name] + keyTitles)
            pointer(panel, from: bar.buttons[0])
            precondition(inserted == [macro.text] && strokes.isEmpty)
            precondition(keyboardToggles == 0 && !keyboard.panel.isVisible)

            pointer(panel, from: bar.buttons[0], to: bar.buttons[1])
            let reopenedPicker = openPicker(panel, from: plusTile(in: bar))
            let pinnedEntry = reopenedPicker.groups[.macros]!.first { $0.title == macro.name }!
            precondition(pinnedEntry.pinned)
            reopenedPicker.choose(pinnedEntry)
            precondition(!reopenedPicker.isVisible)
            precondition(bar.buttons.map(\.title) == mixedTitles)
            precondition(inserted == [macro.text] && strokes.isEmpty)

            let shortcuts = ShortcutLibrary(defaults: defaults, scope: .vibe)
            let extra = Shortcut(6)
            shortcuts.add(extra)
            precondition(shortcuts.vibeItems == [.key(extra), .key(legacy[0]), .macro(macro.id), .key(custom), .key(legacy[2])])
            shortcuts.remove(extra)
        }

        let panel = LauncherPanel(defaults: UserDefaults(suiteName: suite)!)
        defer { panel.orderOut(nil) }
        open(panel)
        let bar = panel.pill.bar
        precondition(bar.buttons.map(\.title) == mixedTitles)
        pointer(panel, from: bar.buttons[2])
        precondition(strokes == [custom.stroke] && inserted == [macro.text])

        let edited = TextMacro(id: macro.id, name: "新回复", text: "更新正文")
        library.save(edited)
        precondition(bar.buttons.map(\.title) == ["Tab", edited.name, customName, "Esc"])
        pointer(panel, from: bar.buttons[1])
        precondition(inserted == [macro.text, edited.text] && strokes == [custom.stroke])
        precondition(keyboardToggles == 0 && !keyboard.panel.isVisible)

        choose("从快捷栏移除", in: bar.buttons[1].menu!)
        precondition(bar.buttons.map(\.title) == keyTitles && library.macros == [edited])
        let picker = openPicker(panel, from: plusTile(in: bar))
        let entry = picker.groups[.macros]!.first { $0.title == edited.name }!
        picker.choose(entry)
        precondition(!picker.isVisible)
        precondition(bar.buttons.first?.title == edited.name)
        let stale = bar.buttons[0]
        library.delete(edited.id)
        stale.action?()
        precondition(inserted == [macro.text, edited.text])
        precondition(bar.buttons.map(\.title) == keyTitles, "Deleting the source macro removes its Vibe tile")
        library.save(edited)
        precondition(bar.buttons.map(\.title) == keyTitles, "No stale pins after deleting a macro")

        print("PASS: Vibe text macros, legacy keys, mixed order, and live updates")
    }

    private static func plusTile(in bar: VibeBar) -> Tile {
        bar.subviews.compactMap { $0 as? Tile }.first { $0.title == "＋" }!
    }

    private static func openPicker(_ panel: LauncherPanel, from plus: Tile) -> VibePicker {
        precondition(plus.menu == nil)
        pointer(panel, from: plus)
        guard let picker = panel.pill.bar.picker else {
            preconditionFailure("Clicking ＋ opens the Vibe picker")
        }
        precondition(picker.isVisible)
        precondition(!picker.canBecomeKey && !picker.canBecomeMain)
        precondition(panel.screen!.visibleFrame.contains(picker.frame))
        guard let maskImage = (picker.contentView as? NSVisualEffectView)?.maskImage else {
            preconditionFailure("The Vibe picker has a mask image")
        }
        guard let tiff = maskImage.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else {
            preconditionFailure("The Vibe picker mask can be decoded as a bitmap")
        }
        let maxX = bitmap.pixelsWide - 1
        let maxY = bitmap.pixelsHigh - 1
        let corners = [(0, 0), (maxX, 0), (0, maxY), (maxX, maxY)]
        precondition(corners.allSatisfy { x, y in
            (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 1) <= 0.05
        }, "All four Vibe picker mask corners are nearly transparent")
        precondition((bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.alphaComponent ?? 0) >= 0.95,
                     "The Vibe picker mask center is nearly opaque")
        return picker
    }

    private static func choose(_ title: String, in menu: NSMenu) {
        menu.performActionForItem(at: menu.items.firstIndex { $0.title == title }!)
    }

    private static func pointer(_ panel: LauncherPanel, from source: Tile, to target: Tile? = nil) {
        func center(_ tile: Tile) -> NSPoint {
            tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil)
        }
        let start = center(source)
        let end = center(target ?? source)
        precondition(panel.pill.hitTest(start) === source)
        let events: [NSEvent.EventType] = target == nil
            ? [.leftMouseDown, .leftMouseUp] : [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        for type in events {
            panel.sendEvent(NSEvent.mouseEvent(with: type, location: type == .leftMouseDown ? start : end,
                modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        }
    }
}
