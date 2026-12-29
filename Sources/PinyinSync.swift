import AppKit
import Carbon

// Only keep the current page in memory. AX round trips must not block typing.
final class PinyinSync {
    private let queue = DispatchQueue(label: "local.a5osk.candidates", qos: .userInitiated)
    private var timer: Timer?
    private var reading = false
    private var busy = false
    private var dismissed = false
    private var revision = 0
    private var page: PinyinPage?
    var onChange: (() -> Void)?
    var selectedIndex: Int? { page?.selectedIndex }
    var items: [PinyinCandidate] { dismissed ? [] : page?.items ?? [] }

    deinit { timer?.invalidate() }

    func setActive(_ active: Bool) {
        guard active != (timer != nil) else { return }
        timer?.invalidate()
        timer = nil
        clear()
        guard active else { return }
        let clock = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.refresh() }
        clock.tolerance = 0.025
        timer = clock
        RunLoop.main.add(clock, forMode: .common)
    }

    func clear() {
        revision += 1
        dismissed = false
        if page != nil {
            page = nil
            onChange?()
        }
    }

    func dismiss() {
        dismissed = true
        revision += 1
        onChange?()
    }

    func refresh() {
        guard timer != nil else { return }
        guard let context = PinyinContext.current() else { clear(); return }
        if let page, page.context != context { clear() }
        guard !reading, !busy else { return }
        let token = revision
        let current = page
        reading = true
        queue.async { [weak self] in
            let result = PinyinReader.read(context, continuing: current)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                reading = false
                guard revision == token, timer != nil else { return }
                guard let result, PinyinContext.current() == context else { clear(); return }
                if let page, page.matches(result) { return }
                if let page, !CFEqual(page.focus, result.focus) { dismissed = false }
                page = result
                revision += 1
                if !dismissed { onChange?() }
            }
        }
    }

    // Clicks and gestures both belong to the snapshot where they began.
    private enum Request {
        case choose(PinyinCandidate)
        case turn(PinyinDirection)
    }

    func action(for item: PinyinCandidate) -> () -> Void {
        let token = revision
        return { [weak self] in self?.submit(.choose(item), token: token) }
    }

    func canTurn(_ direction: PinyinDirection) -> Bool {
        guard let range = page?.appleRange else { return page?.context.provider == .doubao }
        return range.moved(direction) != nil
    }

    func pagingAction() -> (PinyinDirection) -> Void {
        let token = revision
        return { [weak self] direction in self?.submit(.turn(direction), token: token) }
    }

    private func submit(_ request: Request, token: Int) {
        guard token == revision, !busy, !dismissed, let page else { return }
        if case .turn(let direction) = request, !canTurn(direction) { return }
        guard PinyinContext.current() == page.context else { clear(); return }
        busy = true
        revision += 1
        let ticket = revision
        queue.async { [weak self] in
            let fresh = PinyinReader.read(page.context, continuing: page)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard revision == ticket, let fresh, page.matches(fresh),
                      PinyinContext.current() == page.context else {
                    busy = false
                    clear()
                    return
                }
                queue.async { [weak self] in
                    let result: PinyinPage?
                    switch request {
                    case .choose(let item):
                        PinyinReader.choose(item, on: fresh)
                        result = nil
                    case .turn(let direction):
                        result = PinyinReader.turn(direction, on: fresh)
                    }
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        busy = false
                        guard revision == ticket else { return }
                        guard let result, PinyinContext.current() == page.context,
                              CFEqual(result.focus, page.focus) else { clear(); return }
                        self.page = result
                        onChange?()
                    }
                }
            }
        }
    }
}
