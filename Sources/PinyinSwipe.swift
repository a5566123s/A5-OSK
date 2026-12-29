import Foundation

enum PinyinDirection: Equatable {
    case previous, next
}

struct PinyinSwipe {
    private(set) var moved = false
    private var triggered = false

    mutating func update(dx: CGFloat, dy: CGFloat) -> PinyinDirection? {
        if !moved && hypot(dx, dy) >= 8 {
            moved = true
        }

        let horizontal = abs(dx)
        guard !triggered, horizontal >= 32, horizontal >= abs(dy) * 1.5 else {
            return nil
        }

        triggered = true
        return dx < 0 ? .next : .previous
    }
}

// A new batch of candidate tiles may replace the one under a two-finger
// scroll. Keep the gesture on the keyboard, not on an individual tile.
struct PinyinScroll {
    private var swipe = PinyinSwipe()
    private var last: TimeInterval?
    private var x: CGFloat = 0
    private var y: CGFloat = 0

    mutating func update(dx: CGFloat, dy: CGFloat, time: TimeInterval, began: Bool,
                         phased: Bool, momentum: Bool) -> PinyinDirection? {
        guard !momentum else { return nil }
        if began || (!phased && time - (last ?? time) > 0.24) {
            self = PinyinScroll()
        }
        last = time
        x += dx
        y += dy
        return swipe.update(dx: x, dy: y)
    }
}
