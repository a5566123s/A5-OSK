struct KeySpec {
    let label: String
    let shifted: String?
    let code: UInt16
    let width: Double
}

enum KeyLayout {
    static let rows: [[KeySpec]] = [
        [
            KeySpec(label: "`", shifted: "~", code: 0x32, width: 1),
            KeySpec(label: "1", shifted: "!", code: 0x12, width: 1),
            KeySpec(label: "2", shifted: "@", code: 0x13, width: 1),
            KeySpec(label: "3", shifted: "#", code: 0x14, width: 1),
            KeySpec(label: "4", shifted: "$", code: 0x15, width: 1),
            KeySpec(label: "5", shifted: "%", code: 0x17, width: 1),
            KeySpec(label: "6", shifted: "^", code: 0x16, width: 1),
            KeySpec(label: "7", shifted: "&", code: 0x1A, width: 1),
            KeySpec(label: "8", shifted: "*", code: 0x1C, width: 1),
            KeySpec(label: "9", shifted: "(", code: 0x19, width: 1),
            KeySpec(label: "0", shifted: ")", code: 0x1D, width: 1),
            KeySpec(label: "-", shifted: "_", code: 0x1B, width: 1),
            KeySpec(label: "=", shifted: "+", code: 0x18, width: 1),
            KeySpec(label: "⌫", shifted: nil, code: 0x33, width: 2)
        ],
        [
            KeySpec(label: "⇥", shifted: nil, code: 0x30, width: 1.5),
            KeySpec(label: "q", shifted: "Q", code: 0x0C, width: 1),
            KeySpec(label: "w", shifted: "W", code: 0x0D, width: 1),
            KeySpec(label: "e", shifted: "E", code: 0x0E, width: 1),
            KeySpec(label: "r", shifted: "R", code: 0x0F, width: 1),
            KeySpec(label: "t", shifted: "T", code: 0x11, width: 1),
            KeySpec(label: "y", shifted: "Y", code: 0x10, width: 1),
            KeySpec(label: "u", shifted: "U", code: 0x20, width: 1),
            KeySpec(label: "i", shifted: "I", code: 0x22, width: 1),
            KeySpec(label: "o", shifted: "O", code: 0x1F, width: 1),
            KeySpec(label: "p", shifted: "P", code: 0x23, width: 1),
            KeySpec(label: "[", shifted: "{", code: 0x21, width: 1),
            KeySpec(label: "]", shifted: "}", code: 0x1E, width: 1),
            KeySpec(label: "\\", shifted: "|", code: 0x2A, width: 1.5)
        ],
        [
            KeySpec(label: "⇪", shifted: nil, code: 0x39, width: 1.75),
            KeySpec(label: "a", shifted: "A", code: 0x00, width: 1),
            KeySpec(label: "s", shifted: "S", code: 0x01, width: 1),
            KeySpec(label: "d", shifted: "D", code: 0x02, width: 1),
            KeySpec(label: "f", shifted: "F", code: 0x03, width: 1),
            KeySpec(label: "g", shifted: "G", code: 0x05, width: 1),
            KeySpec(label: "h", shifted: "H", code: 0x04, width: 1),
            KeySpec(label: "j", shifted: "J", code: 0x26, width: 1),
            KeySpec(label: "k", shifted: "K", code: 0x28, width: 1),
            KeySpec(label: "l", shifted: "L", code: 0x25, width: 1),
            KeySpec(label: ";", shifted: ":", code: 0x29, width: 1),
            KeySpec(label: "'", shifted: "\"", code: 0x27, width: 1),
            KeySpec(label: "↩", shifted: nil, code: 0x24, width: 2.25)
        ],
        [
            KeySpec(label: "⇧", shifted: nil, code: 56, width: 2.25),
            KeySpec(label: "z", shifted: "Z", code: 0x06, width: 1),
            KeySpec(label: "x", shifted: "X", code: 0x07, width: 1),
            KeySpec(label: "c", shifted: "C", code: 0x08, width: 1),
            KeySpec(label: "v", shifted: "V", code: 0x09, width: 1),
            KeySpec(label: "b", shifted: "B", code: 0x0B, width: 1),
            KeySpec(label: "n", shifted: "N", code: 0x2D, width: 1),
            KeySpec(label: "m", shifted: "M", code: 0x2E, width: 1),
            KeySpec(label: ",", shifted: "<", code: 0x2B, width: 1),
            KeySpec(label: ".", shifted: ">", code: 0x2F, width: 1),
            KeySpec(label: "/", shifted: "?", code: 0x2C, width: 1),
            KeySpec(label: "⇧", shifted: nil, code: 60, width: 2.75)
        ]
    ]

    // Keep the five typing columns under each thumb. The two inner columns
    // hold modifiers and punctuation. Reuse the original shifted labels and
    // key codes, consuming the two Shift keys in left-to-right order.
    static let splitRows: [[KeySpec]] = {
        let order = [
            "`12345-" + "=67890⌫",
            "qwert⇥\\" + "[]yuiop",
            "asdfg⇪'" + "↩hjkl;",
            "zxcvb⇧" + "⇧nm,./"
        ]
        return zip(rows, order).map { row, labels in
            var remaining = row
            return labels.map { label in
                let index = remaining.firstIndex { $0.label == String(label) }!
                return remaining.remove(at: index)
            }
        }
    }()

    static let functionRow: [KeySpec] = [
        KeySpec(label: "esc", shifted: nil, code: 0x35, width: 1.5),
        KeySpec(label: "F1", shifted: nil, code: 0x7A, width: 1.125),
        KeySpec(label: "F2", shifted: nil, code: 0x78, width: 1.125),
        KeySpec(label: "F3", shifted: nil, code: 0x63, width: 1.125),
        KeySpec(label: "F4", shifted: nil, code: 0x76, width: 1.125),
        KeySpec(label: "F5", shifted: nil, code: 0x60, width: 1.125),
        KeySpec(label: "F6", shifted: nil, code: 0x61, width: 1.125),
        KeySpec(label: "F7", shifted: nil, code: 0x62, width: 1.125),
        KeySpec(label: "F8", shifted: nil, code: 0x64, width: 1.125),
        KeySpec(label: "F9", shifted: nil, code: 0x65, width: 1.125),
        KeySpec(label: "F10", shifted: nil, code: 0x6D, width: 1.125),
        KeySpec(label: "F11", shifted: nil, code: 0x67, width: 1.125),
        KeySpec(label: "F12", shifted: nil, code: 0x6F, width: 1.125)
    ]
}
