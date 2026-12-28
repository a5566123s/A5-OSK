import SwiftUI

extension Color {
    static let settingsBlue = Color(nsColor: NSColor(0x364FD8, dark: 0xA1B5FF))
}

struct GlassPlate: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    var selected = false
    var radius: CGFloat = 15

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let light = scheme == .light
        let base = solid ? Color(nsColor: .controlBackgroundColor) : .white.opacity(light ? 0.38 : 0.08)
        shape.fill(base)
            .overlay(shape.fill(Color.settingsBlue.opacity(selected ? 0.11 : 0)))
            .overlay(shape.strokeBorder(selected ? Color.settingsBlue : .white.opacity(light ? 0.76 : 0.19),
                                        lineWidth: selected ? 2 : 1))
            .shadow(color: .black.opacity(0.07), radius: 4, y: 2)
    }
}

struct TouchStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.68 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct ChoiceStrip: View {
    let labels: [String]
    let selection: Int?
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { index in
                let chosen = selection == index
                Button { select(index) } label: {
                    Text(labels[index])
                        .fontWeight(chosen ? .semibold : .medium)
                        .foregroundStyle(chosen ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if chosen {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.46, blue: 0.97),
                                                                 Color(red: 0.21, green: 0.28, blue: 0.85)],
                                                         startPoint: .top, endPoint: .bottom))
                            }
                        }
                        .overlay(alignment: .leading) {
                            if index > 0 && !chosen && selection != index - 1 {
                                Rectangle().fill(.secondary.opacity(0.25)).frame(width: 1).padding(.vertical, 10)
                            }
                        }
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .frame(height: 50)
        .padding(2)
        .background(GlassPlate())
    }
}

struct SettingRow: View {
    let icon: String
    let title: String
    var detail: String = ""
    var value: Bool?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Group {
                    if icon == BottomKeyboardIcon.name {
                        Image(nsImage: BottomKeyboardIcon.image).renderingMode(.template)
                    } else {
                        Image(systemName: icon).font(.system(size: 21, weight: .medium))
                    }
                }
                .foregroundStyle(Color.settingsBlue)
                .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).fontWeight(.medium).lineLimit(2)
                    if !detail.isEmpty { Text(detail).font(.system(size: 14)).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if let value {
                    Capsule()
                        .fill(value ? Color.indigo : Color.secondary.opacity(0.34))
                        .frame(width: 48, height: 28)
                        .overlay(alignment: value ? .trailing : .leading) {
                            Circle().fill(.white).frame(width: 23, height: 23)
                                .shadow(color: .black.opacity(0.2), radius: 2, y: 1).padding(2.5)
                        }
                        .animation(.easeOut(duration: 0.14), value: value)
                } else {
                    Image(systemName: "chevron.right").font(.body.bold()).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 17).padding(.vertical, 10)
            .frame(minHeight: 58).background(GlassPlate())
        }
        .accessibilityValue(value.map { $0 ? "开" : "关" } ?? "")
    }
}

struct WidthIllustration: View {
    let percent: Int
    let selected: Bool
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        let title = percent == 80 ? "屏宽 80%" : "全宽（平板远程）"
        Button(action: action) {
            VStack(spacing: 8) {
                Canvas { context, size in
                    let w = min(size.width * 0.80, size.height * 1.58)
                    let h = w / 1.58
                    let origin = CGPoint(x: (size.width - w) / 2, y: (size.height - h) / 2)
                    context.translateBy(x: origin.x, y: origin.y)
                    context.scaleBy(x: w / 180, y: w / 180)
                    func fill(_ rect: CGRect, _ radius: CGFloat, _ color: Color) {
                        context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(color))
                    }
                    fill(CGRect(x: 0, y: 0, width: 180, height: 111), 6, Color(white: 0.16))
                    let screen = Path(roundedRect: CGRect(x: 3, y: 3, width: 174, height: 106), cornerRadius: 4)
                    context.fill(screen, with: .linearGradient(Gradient(colors: [.cyan, .blue, .indigo]),
                                                              startPoint: .zero, endPoint: CGPoint(x: 166, y: 104)))
                    context.drawLayer { layer in
                        layer.clip(to: screen)
                        var wave = Path()
                        wave.move(to: CGPoint(x: 0, y: 6))
                        wave.addCurve(to: CGPoint(x: 180, y: 36), control1: CGPoint(x: 83, y: -15),
                                      control2: CGPoint(x: 128, y: 101))
                        wave.addLine(to: CGPoint(x: 180, y: 0))
                        wave.addLine(to: .zero)
                        wave.closeSubpath()
                        layer.fill(wave, with: .color(.white.opacity(0.32)))
                        layer.fill(Path(ellipseIn: CGRect(x: -18, y: 49, width: 220, height: 126)),
                                   with: .color(.indigo.opacity(0.48)))
                    }
                    let width = 172 * CGFloat(percent) / 100
                    let left = (180 - width) / 2
                    let unit = (width - 4) / 11
                    fill(CGRect(x: left, y: 67, width: width, height: 41), 4, Color(white: 0.84))
                    for row in 0..<3 {
                        for col in 0..<11 {
                            if row == 2 && (4...7).contains(col) { continue }
                            let x = left + 3 + CGFloat(col) * unit
                            let keyWidth = (row == 2 && col == 3 ? unit * 5 : unit) - 2
                            fill(CGRect(x: x, y: 70 + CGFloat(row) * 12, width: keyWidth, height: 10), 2,
                                 row == 2 && col == 10 ? .indigo : .white)
                        }
                    }
                    let base = Path(roundedRect: CGRect(x: -15, y: 109, width: 210, height: 5), cornerRadius: 3)
                    context.fill(base, with: .linearGradient(Gradient(colors: [.white, .gray]),
                                                             startPoint: CGPoint(x: 0, y: 109),
                                                             endPoint: CGPoint(x: 0, y: 114)))
                }
                .frame(height: height).accessibilityHidden(true)
                Text(title).fontWeight(.semibold).foregroundStyle(selected ? Color.settingsBlue : Color.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(GlassPlate(selected: selected))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(.white, Color.settingsBlue)
                        .font(.system(size: 22)).padding(10)
                }
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// Render the preview using the same control as the live launcher, without exposing a second input target.
struct PillPreview: NSViewRepresentable {
    let factor: CGFloat
    let voice: Bool
    let coding: Bool
    let visible: Bool
    func makeNSView(context: Context) -> LauncherPill { LauncherPill(defaults: .standard) }
    func updateNSView(_ pill: LauncherPill, context: Context) {
        pill.microphone.isHidden = !voice
        pill.coding.isHidden = !coding
        pill.keyboardVisible = visible
        pill.positionControls()
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LauncherPill, context: Context) -> CGSize? {
        CGSize(width: ceil((98 + (voice ? 36 : 0) + (coding ? 36 : 0)) * factor), height: 36 * factor)
    }
}
