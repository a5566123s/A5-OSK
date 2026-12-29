import Foundation

@main
struct PinyinSwipeTests {
    static func main() {
        var jitter = PinyinSwipe()
        precondition(jitter.update(dx: 5, dy: 6) == nil && !jitter.moved)
        precondition(jitter.update(dx: -5, dy: -6) == nil && !jitter.moved)

        var left = PinyinSwipe()
        precondition(left.update(dx: -31, dy: 0) == nil && left.moved)
        precondition(left.update(dx: -32, dy: 0) == .next)
        precondition(left.update(dx: -64, dy: 0) == nil)
        precondition(left.update(dx: 0, dy: 0) == nil && left.moved)
        precondition(left.update(dx: 64, dy: 0) == nil)

        var right = PinyinSwipe()
        precondition(right.update(dx: 32, dy: 0) == .previous && right.moved)

        var returned = PinyinSwipe()
        precondition(returned.update(dx: 0, dy: 8) == nil && returned.moved)
        precondition(returned.update(dx: 0, dy: 0) == nil && returned.moved)

        var vertical = PinyinSwipe()
        precondition(vertical.update(dx: 5, dy: 7) == nil && vertical.moved)
        precondition(vertical.update(dx: 40, dy: 80) == nil)

        var diagonal = PinyinSwipe()
        precondition(diagonal.update(dx: 33, dy: 23) == nil && diagonal.moved)
        precondition(diagonal.update(dx: 33, dy: 22) == .previous)

        var scroll = PinyinScroll()
        precondition(scroll.update(dx: -18, dy: 0, time: 0, began: true, phased: true, momentum: false) == nil)
        precondition(scroll.update(dx: -17, dy: 2, time: 0.1, began: false, phased: true, momentum: false) == .next)
        precondition(scroll.update(dx: -60, dy: 0, time: 0.5, began: false, phased: true, momentum: false) == nil)
        precondition(scroll.update(dx: 80, dy: 0, time: 1, began: false, phased: false, momentum: true) == nil)
        precondition(scroll.update(dx: 50, dy: 0, time: 1.1, began: true, phased: true, momentum: false) == .previous)
        precondition(scroll.update(dx: -40, dy: 1, time: 2, began: false, phased: false, momentum: false) == .next)
        print("PinyinSwipe tests passed")
    }
}
