@main
struct LayoutTests {
    static func main() {
        precondition(KeyLayout.rows.count == 4)
        precondition(KeyLayout.rows.allSatisfy { $0.reduce(0) { $0 + $1.width } == 15 })
        let codes: [[UInt16]] = [
            [50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24, 51],
            [48, 12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42],
            [57, 0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39, 36],
            [56, 6, 7, 8, 9, 11, 45, 46, 43, 47, 44, 60]
        ]
        precondition(KeyLayout.rows.map { $0.map(\.code) } == codes)
        precondition(KeyLayout.splitRows.map { $0.map(\.code).sorted() } == codes.map { $0.sorted() })
        precondition(KeyLayout.splitRows[3].filter { $0.label == "⇧" }.map(\.code) == [56, 60])
        precondition(KeyLayout.rows[0].first?.label == "`")
        precondition(KeyLayout.rows[0].last?.label == "⌫")
        precondition(KeyLayout.rows[1].first?.label == "⇥")
        precondition(KeyLayout.rows[1].last?.label == "\\")
        precondition(KeyLayout.rows[2].first?.label == "⇪")
        precondition(KeyLayout.rows[2].last?.label == "↩")

        let bottomRow = KeyLayout.rows[3]
        precondition(bottomRow.first?.code == 56)
        precondition(bottomRow.last?.code == 60)
        precondition(bottomRow.map(\.label) == ["⇧", "z", "x", "c", "v", "b", "n", "m", ",", ".", "/", "⇧"])
        precondition(bottomRow.first?.width == 2.25)
        precondition(bottomRow.last?.width == 2.75)

        let allKeys = KeyLayout.rows.flatMap { $0 }
        for key in allKeys where key.label.count == 1 && key.label.first?.isLetter == true {
            precondition(key.label == key.label.lowercased())
            precondition(key.shifted == key.label.uppercased())
            precondition(key.width == 1)
        }
        precondition(KeyLayout.rows[0].map(\.shifted) == ["~", "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "_", "+", nil])
        precondition(KeyLayout.functionRow.count == 13)
        precondition(KeyLayout.functionRow.allSatisfy { $0.shifted == nil })
        precondition(KeyLayout.functionRow.reduce(0) { $0 + $1.width } == 15)
        precondition(KeyLayout.functionRow.map(\.label) == ["esc", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12"])
        precondition(KeyLayout.functionRow.map(\.code) == [0x35, 0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F])
    }
}
