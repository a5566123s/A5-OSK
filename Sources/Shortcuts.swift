import AppKit

struct Shortcut: Codable, Hashable {
    let code: UInt16
    private let modifiers: UInt64

    static let allowed: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
    static let names: [UInt16: String] = {
        let allKeys = KeyLayout.rows.flatMap { $0 } + KeyLayout.functionRow + Keyboard.bottom
        var result = [UInt16: String]()
        for key in allKeys where KeyboardState.modifiers[key.code] == nil && key.code != 57 && key.code != 1000 {
            result[key.code] = key.label.uppercased()
        }
        return result
    }()

    init(_ code: UInt16, _ flags: CGEventFlags = .maskCommand) {
        self.code = code
        modifiers = flags.intersection(Self.allowed).rawValue
    }

    var validKey: Bool { Self.names[code] != nil && modifiers & ~Self.allowed.rawValue == 0 }
    var valid: Bool { validKey && modifiers != 0 }
    fileprivate var nameID: String { "\(code)-\(modifiers)" }
    var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }
    var title: String { Self.symbols(flags) + (Self.names[code] ?? "") }

    static func symbols(_ flags: CGEventFlags) -> String {
        let choices: [(CGEventFlags, String)] = [
            (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘")
        ]
        return choices.compactMap { flags.contains($0.0) ? $0.1 : nil }.joined()
    }

    var stroke: Stroke {
        var result = flags
        if (123...126).contains(code) { result.formUnion([.maskNumericPad, .maskSecondaryFn]) }
        if KeyLayout.functionRow.dropFirst().contains(where: { $0.code == code }) { result.insert(.maskSecondaryFn) }
        return Stroke(code: code, flags: result)
    }

    static let presets: [(String, Shortcut)] = [
        ("查找", Shortcut(3)), ("存储", Shortcut(1)), ("重做", Shortcut(6, [.maskShift, .maskCommand])),
        ("新标签页", Shortcut(17)), ("恢复标签", Shortcut(17, [.maskShift, .maskCommand])),
        ("聚焦搜索", Shortcut(49)), ("切换应用", Shortcut(48)),
        ("区域截屏", Shortcut(21, [.maskShift, .maskCommand])),
        ("截屏工具", Shortcut(23, [.maskShift, .maskCommand]))
    ]
}

struct ShortcutLibrary {
    let defaults: UserDefaults
    enum Scope { case keyboard, vibe }
    var scope: Scope = .keyboard
    private var storageKey: String { scope == .vibe ? "vibeKeyOrder" : "shortcutOrder" }
    private var presets: [(String, Shortcut)] {
        scope == .vibe ? VibeBar.keys.compactMap { key in key.item.shortcut.map { (key.label, $0) } } : Shortcut.presets
    }
    private func accepts(_ item: Shortcut) -> Bool { scope == .vibe ? item.validKey : item.valid }

    private var initial: [Shortcut] {
        let custom = scope == .keyboard ? read("customShortcuts") ?? [] : []
        return Array(custom.reversed()) + presets.map { $0.1 }
    }

    private func read(_ name: String) -> [Shortcut]? {
        guard let data = defaults.data(forKey: name) else { return nil }
        return try? JSONDecoder().decode([Shortcut].self, from: data)
    }

    // An empty saved list is intentional. Only use the legacy layout before the first edit.
    var ordered: [Shortcut] {
        get {
            let list = read(storageKey) ?? initial
            var seen = Set<Shortcut>()
            return list.filter { accepts($0) && seen.insert($0).inserted }
        }
        nonmutating set {
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: storageKey) }
        }
    }

    var missingPresets: [(String, Shortcut)] {
        let visible = Set(ordered)
        return presets.filter { !visible.contains($0.1) }
    }

    func add(_ item: Shortcut) {
        guard accepts(item), !ordered.contains(item) else { return }
        if scope == .vibe { vibeItems.insert(.key(item), at: 0) }
        else { ordered.insert(item, at: 0) }
    }

    // Names follow the binding across reorders without affecting Shortcut equality.
    private var namesKey: String { storageKey + "Names" }
    private var names: [String: String] {
        defaults.dictionary(forKey: namesKey) as? [String: String] ?? [:]
    }

    func name(_ item: Shortcut) -> String? { names[item.nameID] }

    func defaultName(_ item: Shortcut) -> String {
        presets.first { $0.1 == item }?.0 ?? item.title
    }

    func rename(_ item: Shortcut, to text: String) {
        guard ordered.contains(item) else { return }
        let label = text.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var labels = names
        labels[item.nameID] = label.isEmpty || label == defaultName(item) ? nil : label
        if labels.isEmpty { defaults.removeObject(forKey: namesKey) }
        else { defaults.set(labels, forKey: namesKey) }
    }

    func menu(for item: Shortcut, updated: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(StatusMenu.Command("重命名…", icon: "pencil") {
            ShortcutNameEditor.shared.edit(item: item, library: self, updated: updated)
        })
        if name(item) != nil {
            menu.addItem(StatusMenu.Command("恢复默认名称", icon: "arrow.counterclockwise") {
                rename(item, to: "")
                updated()
            })
        }
        menu.addItem(.separator())
        let label = name(item) ?? defaultName(item)
        menu.addItem(StatusMenu.Command("删除「" + label + "」", icon: "trash") {
            remove(item)
            updated()
        })
        return menu
    }

    func remove(_ item: Shortcut) {
        if name(item) != nil { rename(item, to: "") }
        if scope == .vibe { vibeItems.removeAll { $0 == .key(item) } }
        else { ordered.removeAll { $0 == item } }
    }

    func move(_ item: Shortcut, to index: Int) {
        var list = ordered
        guard let old = list.firstIndex(of: item), list.indices.contains(index), old != index else { return }
        list.remove(at: old)
        list.insert(item, at: index)
        ordered = list
    }

    func restore(_ item: Shortcut) {
        guard presets.contains(where: { $0.1 == item }), !ordered.contains(item) else { return }
        ordered.append(item)
    }

    struct Button {
        let label: String
        let shortcut: Shortcut
        var hint: String { label == shortcut.title ? "" : shortcut.title }
    }

    var buttons: [Button] {
        ordered.map { item in
            Button(label: name(item) ?? defaultName(item), shortcut: item)
        }
    }
}

enum VibeItem: Hashable {
    case key(Shortcut)
    case macro(UUID)

    var shortcut: Shortcut? {
        if case .key(let shortcut) = self { return shortcut }
        return nil
    }
}

extension ShortcutLibrary {
    // Keep the existing shortcut order compatible with earlier versions.
    // Only the macro IDs and their positions in the mixed row are additional.
    var vibeItems: [VibeItem] {
        get {
            var result = ordered.map(VibeItem.key)
            let slots = defaults.dictionary(forKey: "vibeMacroSlots") as? [String: Int] ?? [:]
            for (raw, index) in slots.sorted(by: { $0.value < $1.value }) {
                guard let id = UUID(uuidString: raw), index >= 0 else { continue }
                result.insert(.macro(id), at: min(index, result.count))
            }
            return result
        }
        nonmutating set {
            ordered = newValue.compactMap(\.shortcut)
            var slots = [String: Int]()
            for (index, item) in newValue.enumerated() {
                if case .macro(let id) = item { slots[id.uuidString] = index }
            }
            defaults.set(slots, forKey: "vibeMacroSlots")
        }
    }
}
