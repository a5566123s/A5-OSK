import AppKit

// The two thumbs share G and V. Duplicate views use the same hardware codes,
// so a tap on either side types once and physical highlighting reaches both.
enum TabletPage {
    case letters, numbers, symbols

    enum Action {
        case key(KeySpec)
        case symbol(String, quick: Bool = false)
        case page(TabletPage, String)
    }

    private struct Row {
        let left: [Action]
        let right: [Action]
        var inset: CGFloat = 0
    }

    private static let keys = KeyLayout.rows.flatMap { $0 }
    private static func characters(_ labels: String) -> [Action] {
        labels.map { c in
            let text = String(c)
            if let key = keys.first(where: { $0.label == text }) { return .key(key) }
            return .symbol(text)
        }
    }

    private var rows: [Row] {
        let space = Action.key(KeySpec("空格", 49))
        let enter = Action.key(KeySpec("换行", 36))
        let delete = Action.key(KeySpec("⌫", 51))
        let language = Action.key(KeySpec("", 1000))
        switch self {
        case .letters:
            return [
                Row(left: Self.characters("qwert"), right: Self.characters("yuiop")),
                Row(left: Self.characters("asdfg"), right: Self.characters("ghjkl"), inset: 0.5),
                Row(left: [.key(KeySpec("⇧", 56))] + Self.characters("zxcv"),
                    right: Self.characters("vbnm") + [delete]),
                Row(left: [.page(.numbers, "123")] + Self.characters(",") + [space],
                    right: [space, language, enter])
            ]
        case .numbers, .symbols:
            let numbers = self == .numbers
            let toggle = Action.page(numbers ? .symbols : .numbers, numbers ? "符号" : "123")
            return [
                Row(left: Self.characters(numbers ? "12345" : "@#$%&"),
                    right: Self.characters(numbers ? "67890" : "*+=_|")),
                Row(left: Self.characters(numbers ? "-/:~(" : "[]{}<"),
                    right: Self.characters(numbers ? ")…@“”" : ">\\^`·")),
                Row(left: [toggle] + Self.characters(numbers ? "。，、" : "「」《"),
                    right: Self.characters(numbers ? "?!." : "》;'") + [delete]),
                Row(left: [.page(.letters, "ABC"), .symbol(numbers ? "," : "\""), space],
                    right: [space, enter])
            ]
        }
    }

    // Lay out from the outside in. Mirroring the pitches, including the last
    // fractional point, keeps the two halves aligned at odd window widths.
    func buttons(width: CGFloat, pad: CGFloat, gap: CGFloat, cut: CGFloat,
                 top: CGFloat, step: CGFloat) -> [(Action, NSRect)] {
        let half = floor((width - 2 * pad + gap - cut) / 2)
        let unit = self == .letters ? floor(half / 5.5) : half / 5.5
        var result: [(Action, NSRect)] = []
        // Keep the panel stationary across pages. Omit the optional strip if
        // fitting it would make the number keys too short to tap comfortably.
        let strip = self == .numbers && step >= 62 ? max(44, (step * 0.62).rounded()) : 0
        if strip > 0 {
            let symbols = "。@.-?!#%&+…《》「」·=*×÷"
            let pitch = (width - 2 * pad) / CGFloat(symbols.count)
            for (i, symbol) in symbols.enumerated() {
                let start = (CGFloat(i) * pitch).rounded()
                let end = (CGFloat(i + 1) * pitch).rounded()
                result.append((.symbol(String(symbol), quick: true),
                               NSRect(x: pad + start, y: top, width: end - start, height: strip)))
            }
        }
        let height = step - strip / 4
        for (index, row) in rows.enumerated() {
            for left in [true, false] {
                let actions = left ? row.left : Array(row.right.reversed())
                let pitches: [CGFloat]
                if self == .letters && index < 3 {
                    pitches = index == 2 ? [1.5, 1, 1, 1, 1] : [1, 1, 1, 1, 1]
                } else if index == 3 {
                    pitches = actions.count == 3 ? [2, 1, 2.5] : [1.5, 4]
                } else {
                    pitches = Array(repeating: 5.5 / CGFloat(actions.count), count: actions.count)
                }
                var column = row.inset
                for (action, pitch) in zip(actions, pitches) {
                    let start = (column * unit).rounded()
                    column += pitch
                    let end = (column * unit).rounded()
                    let x = left ? pad + start : width - pad + gap - end
                    let y = top + strip + (CGFloat(index) * height).rounded()
                    let bottom = top + strip + (CGFloat(index + 1) * height).rounded()
                    result.append((action, NSRect(x: x, y: y, width: end - start - gap, height: bottom - y - gap)))
                }
            }
        }
        return result
    }
}
