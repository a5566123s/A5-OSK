import Foundation

@main
struct TypingGesturesTests {
    private static let zero = CGPoint(x: 0, y: 0)

    static func main() {
        testJitterAndDrag()
        testSpacingAndReversal()
        testDominantDirection()
        testStepLimit()
        testSymbolChoices()
        print("TypingGestures tests passed")
    }

    static func testJitterAndDrag() {
        let origin = CGPoint(x: 100, y: 50)
        var trackpad = SpaceTrackpad(origin: origin)
        precondition(!trackpad.dragged && trackpad.move(to: origin).isEmpty)
        for _ in 0..<20 {
            precondition(trackpad.move(to: CGPoint(x: 103, y: 54)).isEmpty)
            precondition(trackpad.move(to: CGPoint(x: 97, y: 46)).isEmpty)
        }
        precondition(!trackpad.dragged)
        precondition(trackpad.move(to: CGPoint(x: 109, y: 50)).isEmpty)
        precondition(trackpad.dragged)
        precondition(trackpad.move(to: origin).isEmpty && trackpad.dragged)
    }

    static func testSpacingAndReversal() {
        var horizontal = SpaceTrackpad(origin: zero)
        precondition(horizontal.move(to: CGPoint(x: 6, y: 0)).isEmpty)
        precondition(horizontal.move(to: CGPoint(x: 13, y: 0)).isEmpty)
        precondition(horizontal.move(to: CGPoint(x: 15, y: 0)) == [0x7C])
        precondition(horizontal.move(to: CGPoint(x: 28, y: 0)) == [0x7C])
        precondition(horizontal.move(to: CGPoint(x: 20, y: 0)).isEmpty)
        precondition(horizontal.move(to: CGPoint(x: 14, y: 0)) == [0x7B])

        var vertical = SpaceTrackpad(origin: zero)
        precondition(vertical.move(to: CGPoint(x: 0, y: 21)).isEmpty && vertical.dragged)
        precondition(vertical.move(to: CGPoint(x: 0, y: 22)) == [0x7D])
        precondition(vertical.move(to: CGPoint(x: 0, y: -22)) == [0x7E, 0x7E])
    }

    static func testDominantDirection() {
        var horizontal = SpaceTrackpad(origin: zero)
        for index in 1...12 {
            let step = CGFloat(index)
            precondition(horizontal.move(to: CGPoint(x: step * 14, y: step * 3)) == [0x7C])
        }
        precondition(horizontal.move(to: CGPoint(x: 168, y: 58)) == [0x7D])

        var vertical = SpaceTrackpad(origin: zero)
        for index in 1...12 {
            let step = CGFloat(index)
            precondition(vertical.move(to: CGPoint(x: step * 4, y: step * -22)) == [0x7E])
        }
        precondition(vertical.move(to: CGPoint(x: 34, y: -264)) == [0x7B])
    }

    static func testStepLimit() {
        var trackpad = SpaceTrackpad(origin: zero)
        let farPoint = CGPoint(x: 14 * 100.0 + 4, y: 0)
        precondition(trackpad.move(to: farPoint) == Array(repeating: 0x7C, count: 16))
        precondition(trackpad.move(to: farPoint).isEmpty)
        precondition(trackpad.move(to: CGPoint(x: farPoint.x + 10, y: 0)) == [0x7C])
        precondition(trackpad.move(to: zero) == Array(repeating: 0x7B, count: 16))
    }

    static func testSymbolChoices() {
        let shiftedSymbols: [UInt16: String] = [
            0x32: "~", 0x12: "!", 0x13: "@", 0x14: "#", 0x15: "$", 0x17: "%",
            0x16: "^", 0x1A: "&", 0x1C: "*", 0x19: "(", 0x1D: ")", 0x1B: "_",
            0x18: "+", 0x21: "{", 0x1E: "}", 0x2A: "|", 0x29: ":", 0x27: "\"",
            0x2B: "<", 0x2F: ">", 0x2C: "?",
        ]
        let letterCodes: Set<UInt16> = [
            0x0C, 0x0D, 0x0E, 0x0F, 0x11, 0x10, 0x20, 0x22, 0x1F, 0x23,
            0x00, 0x01, 0x02, 0x03, 0x05, 0x04, 0x26, 0x28, 0x25,
            0x06, 0x07, 0x08, 0x09, 0x0B, 0x2D, 0x2E,
        ]
        let characterCodes = letterCodes.union(shiftedSymbols.keys)
        for code in UInt16.min...UInt16.max {
            let choices = SymbolChoices.options(for: code)
            if characterCodes.contains(code) {
                precondition((2...8).contains(choices.count), "Unexpected option count for key \(code)")
                precondition(Set(choices).count == choices.count, "Duplicate option for key \(code)")
            } else {
                precondition(choices.isEmpty, "Unexpected options for key \(code)")
            }
            if let shifted = shiftedSymbols[code] {
                precondition(choices.contains(shifted), "Missing shifted symbol for key \(code)")
            }
        }
        precondition(SymbolChoices.options(for: 0x2B).contains("，"))
        precondition(SymbolChoices.options(for: 0x2F).contains("。"))
        precondition(SymbolChoices.options(for: 0x0E).contains("é"))
    }
}
