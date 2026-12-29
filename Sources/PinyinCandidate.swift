import Foundation

struct PinyinCandidate: Equatable {
    private static let keyCodes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    let number: Int
    let text: String
    var keyCode: UInt16 { Self.keyCodes[number - 1] }

    init?(number: Int, text: String) {
        guard (1...9).contains(number), text.count <= 128,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) == nil
        else { return nil }
        self.number = number
        self.text = text
    }

    static func parseNumber(_ label: String) -> Int? {
        var digits = label.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        if let last = digits.last, ".、．".contains(last) { digits = digits.dropLast() }
        guard digits.utf8.count == 1, let byte = digits.utf8.first,
              (49...57).contains(byte) else { return nil }
        return Int(byte) - 48
    }

    static func validPage(_ items: [PinyinCandidate]) -> Bool {
        !items.isEmpty && items.enumerated().allSatisfy { $0.element.number == $0.offset + 1 }
    }
}

// The system IME exposes its full list of candidate buttons. Page over those
// buttons without moving the text cursor or inserting any paging keystrokes.
struct AppleCandidateRange: Equatable {
    let nativeStart: Int
    let count: Int
    let capacity: Int
    let anchor: String
    var start: Int
    // Japanese conversion can open partway through the list. Align pages
    // to that native row so moving back and forward returns to the same words.
    var range: Range<Int> {
        let leading = nativeStart % capacity
        let size = start == 0 && leading > 0 ? leading : capacity
        return start..<min(start + size, count)
    }

    func moved(_ direction: PinyinDirection) -> Self? {
        var next = self
        switch direction {
        case .previous:
            guard start > 0 else { return nil }
            next.start = max(0, start - capacity)
        case .next:
            guard range.upperBound < count else { return nil }
            next.start = range.upperBound
        }
        return next
    }

    func continuing(_ previous: Self?) -> Self {
        guard let previous, nativeStart == previous.nativeStart, count == previous.count,
              capacity == previous.capacity, anchor == previous.anchor else { return self }
        return previous
    }
}
