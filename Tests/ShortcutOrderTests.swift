import Foundation

enum ShortcutOrderTests {
    static func run() {
        let suite = "local.a5osk.tests.shortcuts." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        func reopen() -> ShortcutLibrary {
            ShortcutLibrary(defaults: UserDefaults(suiteName: suite)!)
        }

        let first = Shortcut(0)
        let second = Shortcut(8)
        let presets = Shortcut.presets.map { $0.1 }
        let preset = presets[0]
        defaults.set(try! JSONEncoder().encode([first, second]), forKey: "customShortcuts")

        let library = reopen()
        precondition(library.ordered == [second, first] + presets, "Legacy customs migrate in reverse order")
        precondition(library.missingPresets.isEmpty)

        library.move(second, to: 2)
        let moved = [first, preset, second] + Array(presets.dropFirst())
        precondition(library.ordered == moved, "Moving across a preset uses the final index")
        library.add(second)
        library.add(preset)
        precondition(reopen().ordered == moved, "Adding existing shortcuts preserves order and uniqueness")

        library.remove(preset)
        library.remove(first)
        let reopened = reopen()
        precondition(reopened.ordered == [second] + Array(presets.dropFirst()), "Deletions persist across reopening")
        precondition(reopened.missingPresets.map { $0.1 } == [preset])

        for item in reopened.ordered { reopened.remove(item) }
        let empty = reopen()
        precondition(empty.ordered.isEmpty, "An empty list persists across reopening")
        precondition(empty.missingPresets.count == presets.count)

        empty.restore(first)
        precondition(empty.ordered.isEmpty, "Restore only accepts deleted presets")
        empty.restore(preset)
        precondition(empty.ordered == [preset], "Restore brings back only the selected preset")
        precondition(!empty.missingPresets.contains { $0.1 == preset })

        empty.add(first)
        empty.restore(preset)
        empty.restore(presets[1])
        precondition(reopen().ordered == [first, preset, presets[1]], "Add prepends and restore appends without duplicates")
    }
}
