import SwiftUI

struct OnboardingHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var expanded = true

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let palette = ArtworkPalette(solid: reduceTransparency)
            let bankHeight = min(158, max(0, size.height - 108))
            let bankWidth = min(205, size.width * 0.276)
            let centerWidth = min(130, size.width * 0.20)

            VStack(spacing: 21) {
                launcher
                ZStack(alignment: .top) {
                    if expanded {
                        HStack(spacing: 7) {
                            OnboardingKeyBank(left: true, tablet: true)
                                .frame(width: bankWidth, height: bankHeight)
                            trackpad(palette)
                                .frame(width: centerWidth, height: bankHeight)
                            OnboardingKeyBank(left: false, tablet: true)
                                .frame(width: bankWidth, height: bankHeight)
                        }
                        .padding(11).padding(.top, 9)
                        .overlay(alignment: .top) {
                            Capsule().fill(Color.secondary.opacity(0.27)).frame(width: 60, height: 4).padding(.top, 8)
                        }
                        .background {
                            let shell = RoundedRectangle(cornerRadius: 22)
                            shell.fill(palette.shell)
                                .overlay(shell.strokeBorder(palette.rim, lineWidth: 1))
                                .shadow(color: palette.shadow, radius: 1, y: 4)
                                .shadow(color: palette.shadow, radius: 16, y: 13)
                        }
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -9)))
                    }
                }
                .frame(height: bankHeight + 20, alignment: .top)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height)
            .background {
                waves
                    .clipped()
                    .accessibilityHidden(true)
            }
        }
    }

    private var launcher: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                expanded.toggle()
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "keyboard")
                Text(verbatim: "OSK")
                Circle()
                    .fill(expanded ? Color(red: 0.30, green: 0.86, blue: 0.78) : Color(white: 0.57))
                    .frame(width: 6, height: 6)
                ForEach(["chevron.left.forwardslash.chevron.right", "mic"], id: \.self) { symbol in
                    Image(systemName: symbol).frame(width: 36, height: 36)
                        .background(Color(white: 0.21), in: Circle())
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.leading, 15).padding(.trailing, 5)
            .frame(height: 46)
            .background {
                Capsule()
                    .fill(Color(white: 0.045))
                    .overlay(Capsule().strokeBorder(Color(white: 0.24), lineWidth: 1))
                    .shadow(color: .black.opacity(0.24), radius: 7, y: 4)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(expanded ? Text("收起示例键盘") : Text("展开示例键盘"))
    }

    private func trackpad(_ palette: ArtworkPalette) -> some View {
        VStack(spacing: 4) {
            Canvas { context, size in
                let spacing: CGFloat = 9
                let columns = max(1, Int((size.width - 14) / spacing))
                let rows = max(1, Int((size.height - 14) / spacing))
                var dots = Path()
                for row in 0..<rows {
                    for column in 0..<columns {
                        let x = size.width / 2 + (CGFloat(column) - CGFloat(columns - 1) / 2) * spacing
                        let y = size.height / 2 + (CGFloat(row) - CGFloat(rows - 1) / 2) * spacing
                        dots.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                    }
                }
                context.fill(dots, with: .color(palette.dots))

                let x = size.width * 0.48
                let y = size.height * 0.45
                let ring = Path(ellipseIn: CGRect(x: x - 13, y: y - 13, width: 26, height: 26))
                context.fill(ring, with: .color(palette.ringFill))
                context.stroke(ring, with: .color(palette.accent), lineWidth: 1.8)

                var pointer = Path()
                pointer.move(to: CGPoint(x: x + 4, y: y + 4))
                pointer.addLine(to: CGPoint(x: x + 6, y: y + 22))
                pointer.addLine(to: CGPoint(x: x + 10, y: y + 17))
                pointer.addLine(to: CGPoint(x: x + 14, y: y + 23))
                pointer.addLine(to: CGPoint(x: x + 17, y: y + 21))
                pointer.addLine(to: CGPoint(x: x + 13, y: y + 15))
                pointer.addLine(to: CGPoint(x: x + 20, y: y + 14))
                pointer.closeSubpath()
                context.fill(pointer, with: .color(Color(white: 0.10)))
                context.stroke(pointer, with: .color(.white), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            }
            .background(palette.pad, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.rim, lineWidth: 1))

            HStack(spacing: 4) {
                ForEach(["左键", "右键"], id: \.self) { title in
                    Text(verbatim: title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(palette.specialKey, in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    private var waves: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            for layer in 0...2 {
                let d = CGFloat(layer) * 0.09
                var ribbon = Path()
                ribbon.move(to: CGPoint(x: 0, y: h * (0.11 + d)))
                ribbon.addCurve(to: CGPoint(x: w, y: h * (0.16 + d)),
                                control1: CGPoint(x: w * 0.32, y: h * (0.10 + d)),
                                control2: CGPoint(x: w * 0.49, y: h * (1.27 - d)))
                ribbon.addLine(to: CGPoint(x: w, y: h * (0.61 + d)))
                ribbon.addCurve(to: CGPoint(x: 0, y: h * (0.49 + d)),
                                control1: CGPoint(x: w * 0.71, y: h * (0.88 + d * 0.4)),
                                control2: CGPoint(x: w * 0.31, y: h * (0.91 + d * 0.4)))
                ribbon.closeSubpath()
                context.opacity = reduceTransparency ? 0.18 : [0.42, 0.75, 0.48][layer]
                let colors: [Color] = [.cyan, .blue, .indigo, Color(red: 0.49, green: 0.34, blue: 0.96)]
                context.fill(ribbon, with: .linearGradient(Gradient(colors: colors),
                                                            startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.4)))
                context.stroke(ribbon, with: .color(.white.opacity(0.65)), lineWidth: 1)
            }
        }
    }
}

struct OnboardingKeyBank: View {
    let left: Bool
    let tablet: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let palette = ArtworkPalette(solid: reduceTransparency)
        Canvas { context, size in
            let keys = tablet ? tabletKeys(in: size) : desktopKeys(in: size)
            for key in keys {
                let shape = Path(roundedRect: key.rect, cornerRadius: min(6, key.rect.width * 0.25))
                let fill = key.accent ? palette.returnKey : (key.special ? palette.specialKey : palette.key)
                context.fill(shape, with: .color(fill))
                context.stroke(shape, with: .color(palette.rim), lineWidth: 0.65)

                let label = key.label.isEmpty ? Text(Image(systemName: "globe")) : Text(verbatim: key.label)
                let fontSize = min(tablet ? 15 : 13, key.rect.width * (key.label.count > 1 ? 0.40 : 0.64),
                                   key.rect.height * 0.48)
                context.draw(label.font(.system(size: fontSize, weight: .semibold))
                    .foregroundColor(key.accent ? palette.returnInk : palette.ink),
                             at: CGPoint(x: key.rect.midX, y: key.rect.midY))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private struct Key {
        let label: String
        let rect: CGRect
        var special = false
        var accent = false

        init(_ spec: KeySpec, rect: CGRect, tablet: Bool = false) {
            label = tablet ? spec.label.uppercased() : String(spec.label.split(separator: " ").first ?? "")
            self.rect = rect
            special = spec.shifted == nil && spec.code != 49
            accent = spec.code == 36
        }

        init(label: String, rect: CGRect, special: Bool = false) {
            self.label = label
            self.rect = rect
            self.special = special
        }
    }

    private func tabletKeys(in size: CGSize) -> [Key] {
        // Sample the letters layout in a coordinate space with two 160-point banks.
        TabletPage.letters.buttons(width: 360, pad: 0, gap: 3, cut: 40, top: 0, step: 40)
            .compactMap { action, frame in
                guard (frame.midX < 180) == left else { return nil }
                let rect = CGRect(x: (frame.minX - (left ? 0 : 200)) * size.width / 160,
                                  y: frame.minY * size.height / 160,
                                  width: frame.width * size.width / 160,
                                  height: frame.height * size.height / 160)
                switch action {
                case .key(let spec): return Key(spec, rect: rect, tablet: true)
                case .page(_, let label): return Key(label: label, rect: rect, special: true)
                case .symbol(let label, _): return Key(label: label, rect: rect)
                }
            }
    }

    private func desktopKeys(in size: CGSize) -> [Key] {
        let bottom = Keyboard.bottom
        let space = bottom[4]
        let bottomRow = [space] + bottom.prefix(4) + bottom.suffix(4) + [space]
        let rows = KeyLayout.splitRows + [bottomRow]
        let gap = min(4, size.width * 0.018, size.height * 0.025)
        let unit = (size.width + gap) / 7
        let step = (size.height + gap) / CGFloat(rows.count)
        return rows.enumerated().flatMap { index, row in
            let middle = (row.count + 1) / 2
            let outerFirst = left ? Array(row.prefix(middle)) : Array(row.dropFirst(middle).reversed())
            let extraSpaceColumns = index == 4 ? 2 : 0
            return outerFirst.enumerated().map { offset, spec in
                let start = offset == 0 ? 0 : offset + extraSpaceColumns
                let end = offset == outerFirst.count - 1 ? 7 : offset + 1 + extraSpaceColumns
                let rect = CGRect(x: left ? CGFloat(start) * unit : CGFloat(7 - end) * unit,
                                  y: CGFloat(index) * step,
                                  width: CGFloat(end - start) * unit - gap, height: step - gap)
                return Key(spec, rect: rect)
            }
        }
    }
}

private struct ArtworkPalette {
    let solid: Bool
    var shell: Color { Color(nsColor: .tray).opacity(solid ? 1 : 0.92) }
    var rim: Color { .white.opacity(0.38) }
    var key: Color { Color(nsColor: .face) }
    var specialKey: Color { Color(nsColor: .special) }
    var pad: Color { Color(nsColor: .tint) }
    var ink: Color { Color(nsColor: .ink) }
    var dots: Color { Color(nsColor: .muted).opacity(0.23) }
    var accent: Color { .settingsBlue }
    var ringFill: Color { Color.settingsBlue.opacity(0.14) }
    var returnKey: Color { Color(nsColor: .accent) }
    var returnInk: Color { .white }
    var shadow: Color { .black.opacity(0.19) }
}
