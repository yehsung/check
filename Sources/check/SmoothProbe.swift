import AppKit
import CheckCore
import CoreVideo
import SwiftUI

/// 클라우드 맥에서 플래피 · 타이밍 바가 고르게 그려지는지 재는 문. **시험 가지에만 있다** — 출시 판에 넣지 않는다.
/// `--smooth-probe flappy|timing_bar --smooth-out <폴더> [--smooth-pace now|each|sixty|beat]` 가 없으면 아무 일도 하지 않는다.
///  · frames.bin — 배정밀도 넷(종류 · 켜진 뒤 흐른 초 · 값 둘)씩. 종류: 1 틱(그 장의 시각 · 판 값) 2 그림(판 값 · 0) 3 화면 박자(보일 때 · 주기)
///    4 누름(사건이 난 때 · 몇 번째) 5 단계가 바뀜(단계 번호 · 점수) 6 박자를 들음(MiniGameBeat 가 신호를 받은 때)
///  · close.txt — 창의 빨간 단추 자리(닫은 뒤 6 이 끊기는지 본다)
///  · state.txt — 누르는 도구가 읽는 지금 판(한 줄을 제자리에 덮어쓴다)
///  · pace: now = 앱 그대로 · each = 화면 박자마다 · sixty = 정확히 1/60초 · beat = 화면 신호(MiniGameBeat · 고친 것)
enum SmoothProbe {
    static let game: MiniGameKind? = value("--smooth-probe").flatMap(MiniGameKind.init(rawValue:))
    static var isOn: Bool { game != nil }
    static let usesBeat = value("--smooth-pace") == "beat"

    private static func value(_ name: String) -> String? {
        let all = ProcessInfo.processInfo.arguments
        guard let i = all.firstIndex(of: name), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    @MainActor private static var stateFile: Int32 = -1
    @MainActor private static var seq = 0
    @MainActor private static var presses = 0
    @MainActor private static var lastPhase = -1
    @MainActor private static var tickUptime = 0.0
    @MainActor private static var board = CGRect.zero
    @MainActor private static var last: (at: Double, phase: Int, score: Int, extra: [Double]) = (0, 0, 0, [0, 0, 0, 0, 0])
    @MainActor private static var link: CVDisplayLink?
    private static let buffer = Buffer()

    @MainActor static func startIfRequested(store: WorkTimerStore) {
        guard let game, let out = value("--smooth-out") else { return }
        switch value("--smooth-pace") {
        case "each": MiniGameFrameRate.paceOverride = 0.001
        case "sixty": MiniGameFrameRate.paceOverride = 1.0 / 60.0
        default: break
        }
        buffer.open(out + "/frames.bin")
        stateFile = open(out + "/state.txt", O_RDWR | O_CREAT | O_TRUNC, 0o644)
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                store.selectMiniGame(game)
                store.openMiniGameWindow()
                NSApp.activate(ignoringOtherApps: true)
                CheckMiniGameWindowController.shared.currentWindow?.makeKeyAndOrderFront(nil)
                startVsync()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated {
                let hz = MiniGameFrameRateMonitor.shared.refreshHz
                let screen = NSScreen.main
                let meta = "game=\(game.rawValue) pace=\(value("--smooth-pace") ?? "now") refreshHz=\(hz) interval=\(MiniGameFrameRate.minimumInterval(forRefreshRate: hz)) "
                    + "screen=\(screen.map { "\(Int($0.frame.width))x\(Int($0.frame.height))@\($0.backingScaleFactor)" } ?? "-") "
                    + "reduceMotion=\(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) key=\(CheckMiniGameWindowController.shared.currentWindow?.isKeyWindow ?? false)\n"
                try? meta.write(toFile: out + "/meta.txt", atomically: true, encoding: .utf8)
            }
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in buffer.flush() }
    }

    @MainActor private static func startVsync() {
        CVDisplayLinkCreateWithActiveCGDisplays(&link)
        guard let link else { return }
        CVDisplayLinkSetOutputHandler(link) { _, _, output, _, _ in
            let o = output.pointee
            let period = o.videoTimeScale > 0 ? Double(o.videoRefreshPeriod) / Double(o.videoTimeScale) : 0
            buffer.add(3, CACurrentMediaTime(), Double(o.hostTime) / CVGetHostClockFrequency(), period)
            return kCVReturnSuccess
        }
        CVDisplayLinkStart(link)
    }

    // MARK: 게임 뷰가 부르는 곳

    @MainActor static func tick(_ date: Date, value: Double) {
        guard isOn else { return }
        let now = CACurrentMediaTime()
        tickUptime = now + date.timeIntervalSinceNow
        buffer.add(1, now, tickUptime, value)
    }

    @MainActor static func heard() { if isOn { buffer.add(6, CACurrentMediaTime(), 0, 0) } }

    @MainActor static func press(at eventTime: TimeInterval) {
        guard isOn else { return }
        presses += 1
        buffer.add(4, CACurrentMediaTime(), eventTime, Double(presses))
    }

    @MainActor static func draw(_ game: FlappyGame) {
        guard isOn else { return }
        let phase: Int = switch game.phase { case .ready: 0; case .running: 1; case .over: 2; case .result: 3 }
        let next = game.pipes.first { $0.x + FlappyGame.pipeWidth > game.hitbox.minX } ?? game.pipes.first
        note(phase: phase, score: game.score, value: Double(game.scrolled), extra: [
            Double(game.hitbox.midY), Double(game.bird.vy), Double(next?.center(at: game.elapsed + 0.25) ?? FlappyGame.height / 2),
            Double(next?.gap ?? 130), Double(next?.x ?? 999)])
    }

    @MainActor static func draw(_ game: TimingBarGame) {
        guard isOn else { return }
        var value = -1.0, hit = 0.0
        let phase: Int
        switch game.phase {
        case .ready: phase = 0
        case .running(let round, let t):
            phase = 1
            value = timing(game) ?? -1
            hit = tickUptime + 0.5 / 60 + untilTarget(game, t: t, period: TimingBarGame.period(round: round))
        case .roundResult: phase = 2; value = timing(game) ?? -1
        case .finished: phase = 3
        }
        note(phase: phase, score: game.total, value: value, extra: [Double(game.round), hit])
    }

    /// 판이 흐르는 동안 늘 커지는 값(라운드 × 100 + 그 라운드에서 흐른 초 · 결과를 보이는 동안은 50 을 더한다).
    static func timing(_ game: TimingBarGame) -> Double? {
        switch game.phase {
        case .running(let round, let t): Double(round) * 100 + t
        case .roundResult(let round, _, let hold): Double(round) * 100 + 50 + TimingBarGame.resultHold - hold
        case .ready, .finished: nil
        }
    }

    /// 마커가 다음에 목표 한가운데를 지날 때까지의 초(0.08초보다 가까우면 그다음 번).
    private static func untilTarget(_ game: TimingBarGame, t: Double, period: Double) -> Double {
        let center = game.target.center
        var a = 0.08, before = TimingBarGame.markerPosition(t: t + a, period: period) - center
        while a < period * 2 {
            let after = TimingBarGame.markerPosition(t: t + a + 0.002, period: period) - center
            if before * after <= 0, before != after { return a + 0.002 * before / (before - after) }
            a += 0.002; before = after
        }
        return 0.1
    }

    @MainActor private static func note(phase: Int, score: Int, value: Double, extra: [Double]) {
        let now = CACurrentMediaTime()
        buffer.add(2, now, value, 0)
        if phase != lastPhase { lastPhase = phase; buffer.add(5, now, Double(phase), Double(score)) }
        last = (now, phase, score, extra)
        writeState()
    }

    /// 자리만 바뀌었을 때도 쓴다 — 시작 카드에서는 다시 그리지 않아 판 자리가 도구에 안 갈 수 있다.
    @MainActor private static func writeState() {
        seq += 1
        let fields = [last.at, Double(last.phase), Double(last.score), Double(presses), board.minX, board.minY, board.width, board.height] + last.extra
        var line = "\(seq) " + fields.map { String(format: "%.5f", $0) }.joined(separator: " ")
        line += String(repeating: " ", count: max(0, 255 - line.utf8.count)) + "\n"
        _ = line.withCString { pwrite(stateFile, $0, 256, 0) }
    }

    /// 판 칸의 화면 자리(주 화면 왼쪽 위 원점 — 마우스 사건이 쓰는 좌표).
    @MainActor static func place(_ local: CGRect) {
        guard isOn, let window = CheckMiniGameWindowController.shared.currentWindow, let content = window.contentView,
              let primary = NSScreen.screens.first else { return }
        let inside = content.isFlipped ? local
            : CGRect(x: local.minX, y: content.bounds.height - local.maxY, width: local.width, height: local.height)
        let screen = window.convertToScreen(content.convert(inside, to: nil))
        board = CGRect(x: screen.minX, y: primary.frame.maxY - screen.maxY, width: screen.width, height: screen.height)
        if let red = window.standardWindowButton(.closeButton), let out = value("--smooth-out") {
            let spot = window.convertToScreen(red.convert(red.bounds, to: nil))
            try? "\(spot.midX) \(primary.frame.maxY - spot.midY)".write(toFile: out + "/close.txt", atomically: true, encoding: .utf8)
        }
        writeState()
    }

    /// 배정밀도 수를 모았다가 1초에 한 번 뒤 줄에서 쓴다(재는 일이 그리는 일을 늦추지 않게).
    final class Buffer: @unchecked Sendable {
        private let lock = NSLock(), queue = DispatchQueue(label: "smooth-probe")
        private var values: [Double] = []
        private var file: Int32 = -1
        func open(_ path: String) { file = Darwin.open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644); values.reserveCapacity(1 << 16) }
        func add(_ kind: Double, _ at: Double, _ a: Double, _ b: Double) {
            lock.lock(); values.append(kind); values.append(at); values.append(a); values.append(b); lock.unlock()
        }
        func flush() {
            queue.async { [self] in
                lock.lock(); let out = values; values.removeAll(keepingCapacity: true); lock.unlock()
                _ = out.withUnsafeBytes { write(file, $0.baseAddress, $0.count) }
            }
        }
    }
}

/// 재기용 갈림: `beat` 일 때만 고친 틀, 아니면 지금 나간 앱의 틀 그대로.
struct SmoothLoop<Content: View>: View {
    let refreshHz: Int
    let paused: Bool
    @ViewBuilder let content: (Date) -> Content
    var body: some View {
        if SmoothProbe.usesBeat {
            MiniGameBeat(refreshHz: refreshHz, paused: paused, content: content)
        } else {
            TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: refreshHz), paused: paused)) { context in
                content(context.date)
            }
        }
    }
}
