import Foundation

@main
struct PinyinCandidateTests {
    static func main() {
        let items = (1...9).map { PinyinCandidate(number: $0, text: "候选")! }
        precondition(items.map(\.keyCode) == [18, 19, 20, 21, 23, 22, 26, 28, 25])
        precondition(PinyinCandidate(number: 1, text: "  拼音  ")?.text == "  拼音  ")
        precondition(PinyinCandidate(number: 1, text: String(repeating: "汉", count: 128)) != nil)
        for number in [Int.min, 0, 10, Int.max] {
            precondition(PinyinCandidate(number: number, text: "候选") == nil)
        }
        for text in ["", " \u{3000}", "甲\t乙", "甲\0乙", "甲\n乙", "甲\u{2028}乙", String(repeating: "汉", count: 129)] {
            precondition(PinyinCandidate(number: 1, text: text) == nil)
        }
        for number in 1...9 {
            for suffix in ["", ".", "、", "．"] {
                precondition(PinyinCandidate.parseNumber(" \(number)\(suffix)\t") == number)
            }
        }
        for label in ["", "0", "10", "１", "١", "候选1", "1候选", "1..", "1.、", "1 .", ".1"] {
            precondition(PinyinCandidate.parseNumber(label) == nil)
        }
        precondition(PinyinCandidate.validPage(items))
        precondition(PinyinCandidate.validPage([items[0]]))
        precondition(!PinyinCandidate.validPage([]))
        precondition(!PinyinCandidate.validPage([items[1]]))
        precondition(!PinyinCandidate.validPage([items[0], items[2]]))
        precondition(!PinyinCandidate.validPage([items[0], items[0]]))
        precondition(!PinyinCandidate.validPage([items[0], items[2], items[1]]))
        let first = AppleCandidateRange(nativeStart: 0, count: 16, capacity: 7, anchor: "你好", start: 0)
        let second = first.moved(.next)!
        let last = second.moved(.next)!
        precondition(first.range == 0..<7 && first.moved(.previous) == nil)
        precondition(second.range == 7..<14 && first.continuing(second) == second)
        precondition(last.range == 14..<16 && last.moved(.next) == nil)
        precondition(last.moved(.previous)?.moved(.previous) == first)
        let changed = AppleCandidateRange(nativeStart: 0, count: 16, capacity: 7, anchor: "好", start: 0)
        precondition(changed.continuing(last) == changed)
        let jp = AppleCandidateRange(nativeStart: 6, count: 51, capacity: 9, anchor: "日本", start: 6)
        let earlier = jp.moved(.previous)!
        precondition(earlier.range == 0..<6 && earlier.moved(.next) == jp)
        precondition(jp.moved(.next)?.moved(.previous) == jp)
        print("PinyinCandidate tests passed")
    }
}
