import AppKit
import Carbon

@main
struct DoubaoVoiceTests {
    static func main() {
        let events = DoubaoVoice.events(source: nil)
        let rightSide = CGEventFlags(rawValue: 0x40)
        let pressedFlags: CGEventFlags = [.maskAlternate, rightSide]
        let otherModifiers: CGEventFlags = [.maskCommand, .maskControl, .maskShift]

        precondition(events.count == 2)
        precondition(events.map(\.type) == [.flagsChanged, .flagsChanged])
        precondition(events.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_RightOption) })
        precondition(events[0].flags.isSuperset(of: pressedFlags))
        precondition(events[0].flags.isDisjoint(with: otherModifiers))
        precondition(events[1].flags.isDisjoint(with: pressedFlags.union(otherModifiers)))

        precondition(DoubaoVoice.isDoubao("com.bytedance.inputmethod.doubaoime.pinyin"))
        precondition(DoubaoVoice.isDoubao("com.bytedance.inputmethod.doubaoime"))
        let rejectedIdentifiers: [String?] = [
            nil,
            "",
            "com.bytedance.inputmethod.doubaoimeOther",
            "ABC",
            "com.apple.keylayout.ABC",
            "com.apple.inputmethod.SCIM.ITABC",
        ]
        for identifier in rejectedIdentifiers {
            precondition(!DoubaoVoice.isDoubao(identifier))
        }

        print("PASS: Doubao Voice event sequence and identifier matching")
    }
}
