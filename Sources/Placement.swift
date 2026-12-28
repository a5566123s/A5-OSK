import CoreGraphics
import Foundation

enum Placement {
    static func clamped(_ frame: CGRect, in area: CGRect) -> CGRect {
        func coordinate(_ value: CGFloat, from lower: CGFloat, through upper: CGFloat) -> CGFloat {
            let firstPixel = ceil(lower)
            let lastPixel = floor(upper)
            if firstPixel <= lastPixel {
                return min(max(value.rounded(), firstPixel), lastPixel)
            }
            return min(max(value, lower), upper)
        }

        var result = frame
        result.origin.x = coordinate(frame.origin.x, from: area.origin.x,
                                     through: area.origin.x + (area.size.width - frame.size.width))
        result.origin.y = coordinate(frame.origin.y, from: area.origin.y,
                                     through: area.origin.y + (area.size.height - frame.size.height))
        return result
    }

    // Keep the click as a fallback for editors that span most of the screen.
    struct Input {
        private let bounds: CGRect
        private let focus: CGRect?

        init?(bounds: CGRect?, click: CGPoint?, in area: CGRect) {
            if let click, area.contains(click) {
                focus = CGRect(x: click.x - 8, y: click.y - 16, width: 16, height: 32)
            } else { focus = nil }
            if let bounds, bounds.intersects(area), !bounds.isEmpty {
                self.bounds = bounds.intersection(area)
            } else if let focus {
                self.bounds = focus
            } else { return nil }
        }

        // First try the normal keyboard on all four sides. Only limit the height
        // if moving the window alone cannot expose the field or the active line.
        func plan(preferred: CGRect, in area: CGRect) -> (target: CGRect, height: CGFloat) {
            var target = bounds
            if let focus, target.height > area.height / 4,
               Placement.avoiding(target, preferred: preferred, in: area).intersects(target) {
                target = focus
            }
            let moved = Placement.avoiding(target, preferred: preferred, in: area)
            guard moved.intersects(target.insetBy(dx: -12, dy: -12)) else {
                return (target, preferred.height)
            }
            let below = floor(target.minY - 12) - ceil(area.minY)
            let above = floor(area.maxY) - ceil(target.maxY + 12)
            let room = max(below, above)
            // With no click or insertion point, a full-size editor may provide
            // no usable space at all. Keep a usable keyboard in that case.
            return (target, room >= min(220, area.height / 3) ? min(room, preferred.height) : preferred.height)
        }
    }

    static func avoiding(_ target: CGRect, preferred: CGRect, in area: CGRect) -> CGRect {
        let left = target.origin.x - 12
        let right = target.origin.x + target.size.width + 12
        let bottom = target.origin.y - 12
        let top = target.origin.y + target.size.height + 12
        let width = preferred.size.width
        let height = preferred.size.height

        func overlap(_ frame: CGRect) -> CGFloat {
            let x = frame.origin.x
            let y = frame.origin.y
            return max(0, min(x + width, right) - max(x, left)) *
                   max(0, min(y + height, top) - max(y, bottom))
        }

        guard overlap(preferred) > 0 else { return preferred }

        let xs = [preferred.origin.x, floor(left - width), ceil(right)]
        let ys = [preferred.origin.y, floor(bottom - height), ceil(top)]

        func score(_ frame: CGRect) -> (CGFloat, CGFloat) {
            let dx = frame.origin.x - preferred.origin.x
            let dy = frame.origin.y - preferred.origin.y
            return (overlap(frame), dx * dx + dy * dy)
        }

        // Combining the axis positions also covers corners when every side overlaps.
        let candidates = xs.flatMap { x in
            ys.map { y in
                clamped(CGRect(origin: CGPoint(x: x, y: y), size: preferred.size), in: area)
            }
        }
        return candidates.min { score($0) < score($1) } ?? preferred
    }
}
