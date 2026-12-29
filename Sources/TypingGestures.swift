import Foundation

struct SpaceTrackpad {
    private let origin: CGPoint
    private var lastPoint: CGPoint
    private var pending = CGPoint(x: 0, y: 0)
    private(set) var dragged = false

    init(origin: CGPoint) {
        self.origin = origin
        lastPoint = origin
    }

    mutating func move(to point: CGPoint) -> [UInt16] {
        let dx = pending.x + (point.x - lastPoint.x)
        let dy = pending.y + (point.y - lastPoint.y)
        guard dx.isFinite, dy.isFinite else { return [] }
        lastPoint = point
        pending = CGPoint(x: dx, y: dy)

        if !dragged && hypot(point.x - origin.x, point.y - origin.y) >= 8 {
            dragged = true
        }

        let horizontal = abs(dx) >= abs(dy)
        let distance = horizontal ? dx : dy
        let spacing: CGFloat = horizontal ? 14 : 22
        guard abs(distance) >= spacing else { return [] }

        // Drop cross-axis drift and any whole steps above the per-event limit.
        let count = Int(min(16, (abs(distance) / spacing).rounded(.down)))
        let remainder = distance.truncatingRemainder(dividingBy: spacing)
        pending = horizontal ? CGPoint(x: remainder, y: 0) : CGPoint(x: 0, y: remainder)

        let keyCode: UInt16
        if horizontal {
            keyCode = distance < 0 ? 0x7B : 0x7C
        } else {
            keyCode = distance < 0 ? 0x7E : 0x7D
        }
        return Array(repeating: keyCode, count: count)
    }
}

enum SymbolChoices {
    static func options(for code: UInt16) -> [String] {
        choices[code] ?? []
    }

    private static let choices: [UInt16: [String]] = [
        0x32: ["~", "～", "｀", "≈", "∼"], // `
        0x12: ["!", "！", "１", "①", "¹"], // 1
        0x13: ["@", "＠", "２", "②", "²"], // 2
        0x14: ["#", "＃", "３", "③", "³"], // 3
        0x15: ["$", "＄", "¥", "￥", "€", "£", "４", "④"], // 4
        0x17: ["%", "％", "‰", "５", "⑤"], // 5
        0x16: ["^", "＾", "…", "６", "⑥"], // 6
        0x1A: ["&", "＆", "§", "７", "⑦"], // 7
        0x1C: ["*", "＊", "×", "·", "８", "⑧"], // 8
        0x19: ["(", "（", "「", "『", "９", "⑨"], // 9
        0x1D: [")", "）", "」", "』", "０", "⓪"], // 0
        0x1B: ["_", "＿", "－", "–", "—", "−"], // -
        0x18: ["+", "＋", "＝", "±", "≠", "≡"], // =
        0x21: ["{", "｛", "［", "【", "〔", "「"], // [
        0x1E: ["}", "｝", "］", "】", "〕", "」"], // ]
        0x2A: ["|", "｜", "＼", "¦", "‖", "、"], // backslash
        0x29: [":", "：", "；", "∶"], // ;
        0x27: ["\"", "‘", "’", "“", "”", "′", "″"], // '
        0x2B: ["<", "＜", "，", "、", "〈", "《", "≤"], // ,
        0x2F: [">", "＞", "。", "．", "〉", "》", "≥", "…"], // .
        0x2C: ["?", "？", "／", "÷", "⁄", "¿"], // /

        0x0C: ["ℚ", "ʠ"], // q
        0x0D: ["ŵ", "ẅ", "ẃ", "ẁ"], // w
        0x0E: ["é", "è", "ê", "ë", "ē", "ė", "ě", "ę"], // e
        0x0F: ["®", "ŕ", "ř", "ṛ"], // r
        0x11: ["™", "ť", "ţ", "ț", "þ"], // t
        0x10: ["ý", "ÿ", "ŷ", "ȳ", "¥"], // y
        0x20: ["ú", "ù", "û", "ü", "ū", "ǔ", "ů", "µ"], // u
        0x22: ["í", "ì", "î", "ï", "ī", "ǐ", "ı"], // i
        0x1F: ["ó", "ò", "ô", "ö", "õ", "ō", "ø", "œ"], // o
        0x23: ["π", "¶", "þ", "℗"], // p
        0x00: ["á", "à", "â", "ä", "ã", "ā", "ǎ", "æ"], // a
        0x01: ["ß", "ś", "š", "ş", "ș", "§"], // s
        0x02: ["ď", "đ", "ð", "ḍ"], // d
        0x03: ["ƒ", "ḟ"], // f
        0x05: ["ğ", "ĝ", "ġ", "ģ"], // g
        0x04: ["ĥ", "ħ", "ḥ"], // h
        0x26: ["ĵ", "ǰ"], // j
        0x28: ["ķ", "ǩ", "ḳ"], // k
        0x25: ["ł", "ĺ", "ľ", "ļ", "£"], // l
        0x06: ["ź", "ž", "ż", "ẓ"], // z
        0x07: ["×", "ẋ", "ẍ"], // x
        0x08: ["ç", "ć", "č", "ĉ", "©", "¢"], // c
        0x09: ["✓", "√", "ṽ"], // v
        0x0B: ["ḃ", "ḅ", "β"], // b
        0x2D: ["ñ", "ń", "ň", "ņ", "ŋ"], // n
        0x2E: ["µ", "ṁ", "ṃ"], // m
    ]
}
