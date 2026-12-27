import Foundation

@main
struct PlacementTests {
    static func main() {
        func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(origin: CGPoint(x: x, y: y), size: CGSize(width: width, height: height))
        }

        func expect(_ actual: CGRect, _ expected: CGRect, line: UInt = #line) {
            precondition(actual.origin.x == expected.origin.x && actual.origin.y == expected.origin.y &&
                         actual.size.width == expected.size.width && actual.size.height == expected.size.height,
                         "Unexpected frame at line \(line)")
        }

        let area = rect(0, 0, 100, 100)
        let target = rect(45, 45, 10, 10)

        func panel(_ x: CGFloat, _ y: CGFloat) -> CGRect {
            rect(x, y, 20, 20)
        }

        expect(Placement.clamped(panel(2, 3), in: area), panel(2, 3))
        expect(Placement.avoiding(target, preferred: panel(2.5, 3.5), in: area), panel(2.5, 3.5))
        expect(Placement.avoiding(target, preferred: panel(13, 40), in: area), panel(13, 40))

        expect(Placement.avoiding(target, preferred: panel(40, 55), in: area), panel(40, 67))
        expect(Placement.avoiding(target, preferred: panel(40, 25), in: area), panel(40, 13))
        expect(Placement.avoiding(target, preferred: panel(25, 40), in: area), panel(13, 40))
        expect(Placement.avoiding(target, preferred: panel(55, 40), in: area), panel(67, 40))

        let negativeArea = rect(-100.5, -100.5, 100, 100)
        expect(Placement.clamped(panel(-120, -10), in: negativeArea), panel(-100, -21))
        expect(Placement.clamped(panel(-60.6, -40.4), in: negativeArea), panel(-61, -40))
        let negativeTarget = rect(-55.5, -55.5, 10, 10)
        expect(Placement.avoiding(negativeTarget, preferred: panel(-75, -60), in: negativeArea), panel(-88, -60))
        expect(Placement.clamped(rect(5, 5, 100, 100), in: area), area)

        let largeTarget = rect(30, 30, 40, 40)
        let largePanel = rect(8, 9, 80, 80)
        expect(Placement.avoiding(largeTarget, preferred: largePanel, in: area), rect(0, 0, 80, 80))
    }
}
