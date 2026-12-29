import AppKit
import SwiftUI

/// Keep the editor in the foreground while choosing a toolbar item.
final class VibePicker: NSPanel {
    enum Section: String, CaseIterable {
        case keys = "常用按键", macros = "文本宏", presets = "恢复预设"
        var icon: String {
            switch self {
            case .keys: return "keyboard"
            case .macros: return "text.quote"
            case .presets: return "arrow.counterclockwise"
            }
        }
    }

    struct Entry {
        let title: String
        let detail: String
        let pinned: Bool
        let action: () -> Void

        init(_ title: String, detail: String = "", pinned: Bool = false, action: @escaping () -> Void) {
            self.title = title
            self.detail = detail
            self.pinned = pinned
            self.action = action
        }
    }

    struct Layout {
        let frame: NSRect
        let scale: CGFloat
        let rows: Int
        let columns: Int
        var cornerRadius: CGFloat { 24 * scale }

        // Layer clipping alone leaves the behind-window material and its shadow rectangular.
        func materialMask() -> NSImage {
            let corner = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            let inset = ceil(2 * cornerRadius)
            let side = 2 * inset + 1
            let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                context.addPath(corner.path(in: rect).cgPath)
                context.setFillColor(NSColor.black.cgColor)
                context.fillPath()
                return true
            }
            mask.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
            mask.resizingMode = .stretch
            return mask
        }

        init(anchor: NSRect, screen: NSRect, zoom: CGFloat) {
            let area = screen.insetBy(dx: 8, dy: 8)
            let above = area.maxY - anchor.maxY - 8
            let below = anchor.minY - area.minY - 8
            let space = max(above, below)
            // A header, tabs and footer take 192 points. Each row adds 60 plus an 8-point gap.
            let height = space >= 260 ? space : area.height
            let zoomLimit = min(max(1, area.width / 476), max(1, height / 396))
            scale = min(max(1, zoom), 1.4, zoomLimit, area.height / 260, area.width / 300)
            let width = min(476 * scale, area.width)
            columns = width / scale >= 406 ? 3 : 2
            rows = min(3, max(1, Int((height / scale - 192) / 68)))
            let size = NSSize(width: width, height: min(area.height, (192 + 68 * CGFloat(rows)) * scale))
            let y = below >= size.height || below >= above ? anchor.minY - size.height - 8 : anchor.maxY + 8
            frame = Placement.clamped(NSRect(x: anchor.midX - width / 2, y: y, width: width, height: size.height), in: area)
        }
    }

    let groups: [Section: [Entry]]
    let primary: [Section: Entry]
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    private var monitors = [Any]()
    var onDismiss: (() -> Void)?

    init(groups: [Section: [Entry]], primary: [Section: Entry], layout: Layout) {
        self.groups = groups
        self.primary = primary
        super.init(contentRect: layout.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "添加到快捷栏"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: layout.frame.size))
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.maskImage = layout.materialMask()
        glass.layer?.cornerRadius = layout.cornerRadius
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        contentView = glass
        let view = NSHostingView(rootView: VibeChoices(groups: groups, primary: primary, layout: layout,
            select: { [weak self] in self?.choose($0) }, dismiss: { [weak self] in self?.dismiss() }))
        view.sizingOptions = []
        view.frame = glass.bounds
        view.autoresizingMask = [.width, .height]
        glass.addSubview(view)
    }

    func present(from plus: NSView) {
        orderFrontRegardless()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let local = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self, weak plus] event in
            guard let self, event.window !== self else { return event }
            if event.type == .leftMouseDown, let plus, event.window === plus.window, plus.bounds.contains(plus.convert(event.locationInWindow, from: nil)) {
                return event
            }
            dismiss()
            return event
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in self?.dismiss() }
        monitors = [local, global].compactMap { $0 }
    }

    func choose(_ entry: Entry) {
        guard isVisible else { return }
        dismiss()
        entry.action()
    }

    func dismiss() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        orderOut(nil)
        onDismiss?()
    }

    deinit { monitors.forEach(NSEvent.removeMonitor) }
}

private struct VibeChoices: View {
    typealias Section = VibePicker.Section
    typealias Entry = VibePicker.Entry
    let groups: [Section: [Entry]]
    let primary: [Section: Entry]
    let layout: VibePicker.Layout
    let select: (Entry) -> Void
    let dismiss: () -> Void
    @State private var section = Section.keys
    @State private var page = 0
    @Environment(\.colorScheme) private var scheme
    private var scale: CGFloat { layout.scale }
    private var entries: [Entry] { groups[section] ?? [] }
    private var columns: Int { section == .macros ? 2 : layout.columns }
    private var capacity: Int { columns * layout.rows }
    private var pages: Int { max(1, (entries.count + capacity - 1) / capacity) }

    var body: some View {
        VStack(spacing: 10 * scale) {
            HStack {
                Text("添加到快捷栏").font(.system(size: 20 * scale, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if pages > 1 {
                    Text("\(page + 1) / \(pages)").font(.system(size: 14 * scale, weight: .medium))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(.system(size: 16 * scale, weight: .semibold))
                        .frame(width: 44 * scale, height: 44 * scale)
                        .background(.primary.opacity(0.07), in: Circle())
                }.accessibilityLabel("关闭")
            }
            HStack(spacing: 4 * scale) {
                ForEach(Section.allCases, id: \.self) { tab in
                    let active = section == tab
                    Button {
                        section = tab
                        page = 0
                    } label: {
                        HStack(spacing: 5 * scale) {
                            if layout.columns == 3 { Image(systemName: tab.icon) }
                            Text(tab.rawValue).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 46 * scale)
                        .foregroundStyle(active ? Color.settingsBlue : .secondary)
                        .background { if active { GlassPlate(selected: true, radius: 14 * scale) } }
                    }
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(3 * scale)
            .background(.primary.opacity(0.055), in: .rect(cornerRadius: 17 * scale))
            if entries.isEmpty {
                VStack(spacing: 10 * scale) {
                    Image(systemName: section.icon).font(.system(size: 28 * scale))
                    Text(section == .macros ? "还没有文本宏" : "常用按键已全部添加")
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8 * scale), count: columns), spacing: 8 * scale) {
                    ForEach((page * capacity)..<min(entries.count, (page + 1) * capacity), id: \.self) { i in
                        tile(entries[i])
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            HStack(spacing: 8 * scale) {
                if pages > 1 { arrow(-1) }
                if let action = primary[section] {
                    Button { select(action) } label: {
                        Label(action.title, systemImage: section == .presets ? section.icon : "plus")
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 50 * scale)
                            .foregroundStyle(.white)
                            .background(LinearGradient(colors: [Color(red: 0.34, green: 0.44, blue: 0.97),
                                Color(red: 0.21, green: 0.28, blue: 0.85)], startPoint: .top, endPoint: .bottom),
                                in: .rect(cornerRadius: 16 * scale))
                    }
                } else {
                    Text("默认按键均已添加").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50 * scale)
                }
                if pages > 1 { arrow(1) }
            }
        }
        .padding(.horizontal, 16 * scale).padding(.vertical, 12 * scale)
        .font(.system(size: 16 * scale, weight: .semibold))
        .buttonStyle(TouchStyle())
        .background(LinearGradient(colors: [.indigo.opacity(0.14), .white.opacity(scheme == .light ? 0.5 : 0.035),
            .blue.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(RoundedRectangle(cornerRadius: layout.cornerRadius, style: .continuous)
            .strokeBorder(.white.opacity(0.36)).allowsHitTesting(false))
    }

    private func tile(_ entry: Entry) -> some View {
        Button { select(entry) } label: {
            HStack(spacing: 6) {
                VStack(spacing: 3 * scale) {
                    Text(entry.title).lineLimit(section == .macros ? 2 : 1).minimumScaleFactor(0.78)
                    if !entry.detail.isEmpty {
                        Text(entry.detail).font(.system(size: 14 * scale, weight: .medium)).foregroundStyle(Color.settingsBlue)
                    }
                }
                if entry.pinned { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.settingsBlue) }
            }
            .padding(.horizontal, 6 * scale)
            .frame(maxWidth: .infinity, minHeight: 60 * scale, maxHeight: 60 * scale)
            .background(GlassPlate(radius: 15 * scale))
        }
        .accessibilityLabel(entry.title)
        .accessibilityValue(entry.pinned ? "已添加" : entry.detail)
    }

    private func arrow(_ delta: Int) -> some View {
        Button { page = (page + delta + pages) % pages } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 54 * scale, height: 50 * scale)
                .background(GlassPlate(radius: 15 * scale))
        }
        .accessibilityLabel(delta < 0 ? "上一页" : "下一页")
        .accessibilityValue("第 \(page + 1) 页，共 \(pages) 页")
    }
}
