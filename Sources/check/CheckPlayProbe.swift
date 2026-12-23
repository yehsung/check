import AppKit
import CheckCore
import Combine
import SwiftUI

/// 클라우드 맥 '실제 조작 한 판' 시험의 문(대표 #d_zOfZdIJc7LQD · 상시 규칙 r_aApYP6hSxReM).
///
/// **왜 프로덕션 바이너리에 두는가**: 맥 게임 고장은 OS 키 · 마우스 길에서 난다(12-21 탱크 1:1 — 헤드리스 시험은 다 초록이었다).
/// 그 길을 타려면 **출시와 같은 앱**을 진짜 키보드 · 마우스로 몰아야 하고, 몰려면 로그인 없이 게임 창을 열고
/// 판 상태를 밖에서 읽을 수 있어야 한다. 그 문이 이것이다. 시험은 GitHub 클라우드 맥에서만 돈다(`qa/mac-play/`).
///
/// 인자(`--check-play-probe <게임>`)가 없으면 **아무 일도 하지 않는다** — 창도 · 파일도 · 타이머도 없다.
/// 맥 앱스토어 판에는 없다(설정 창 진단 문 `CheckSettingsWindowProbe` 와 같은 이유 — 실행 인자로 여는 숨은 기능).
///
/// 켜지면:
///  ① 앱을 보통 앱(독에 뜨는)으로 올리고 그 게임의 미니게임 창을 바로 연다(XCUITest 는 메뉴 막대 앱을 앞으로 못 올린다).
///  ② 판 칸의 손쉬운 사용 값이 사람 글 대신 기계가 읽는 상태 글이 된다(XCUITest 가 읽는다 — `tankState`).
///  ③ `--check-play-log <경로>` 가 있으면 0.2초마다(단계가 바뀌면 바로) JSON 한 줄을 덧붙인다(고리 실험 · 판정이 읽는다).
enum CheckPlayProbe {
    static let argument = "--check-play-probe"
    static let logArgument = "--check-play-log"
    /// XCUITest 가 판 칸을 찾는 이름(사람에게는 안 읽힌다 — 손쉬운 사용 식별자).
    static let tankBoardID = "tank-board"

    /// 켜진 게임(없으면 nil). 실행 중 바뀌지 않는다.
    static let game: MiniGameKind? = parse(ProcessInfo.processInfo.arguments)
    /// 산타 보스전(웹 게임 창 — 미니게임 종류가 아니라 따로 센다 · `CheckPlaySanta`).
    static let santaValue = "santa"
    static let isSanta: Bool = parseSanta(ProcessInfo.processInfo.arguments)
    static var isOn: Bool { game != nil || isSanta }

    static func parse(_ arguments: [String]) -> MiniGameKind? {
        #if CHECK_MAS
        return nil
        #else
        guard let i = arguments.firstIndex(of: argument), i + 1 < arguments.count else { return nil }
        return MiniGameKind(rawValue: arguments[i + 1])
        #endif
    }

    static func parseSanta(_ arguments: [String]) -> Bool {
        #if CHECK_MAS
        return false
        #else
        guard let i = arguments.firstIndex(of: argument), i + 1 < arguments.count else { return false }
        return arguments[i + 1] == santaValue
        #endif
    }

    static func logPath(_ arguments: [String]) -> String? {
        guard let i = arguments.firstIndex(of: logArgument), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    /// 앱이 다 뜬 뒤 한 번. 인자가 없으면 false.
    @MainActor
    @discardableResult
    static func startIfRequested(store: WorkTimerStore) -> Bool {
        if CheckPlayYut.isOn { CheckPlayYut.start(store: store); return true }
        guard isOn else { return false }
        log = logPath(ProcessInfo.processInfo.arguments).flatMap(ProbeLog.init(path:))
        // 메뉴 막대부터 누르는 판(`--check-play-entry`)은 출시와 같은 메뉴 막대 앱 그대로 둔다 — 보통 앱으로 올리면 팝오버가 여닫히는 모양이 달라진다.
        if !CheckPlaySanta.isEntry { NSApp.setActivationPolicy(.regular) }
        // 스토어 · 창 배선이 끝난 다음 바퀴에 연다(applicationDidFinishLaunching 안에서는 아직 키 모니터가 안 섰을 수 있다).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                if isSanta {
                    CheckPlaySanta.start(store: store)
                    return
                }
                guard let game else { return }
                store.selectMiniGame(game)
                store.openMiniGameWindow()
                NSApp.activate(ignoringOtherApps: true)
                CheckMiniGameWindowController.shared.currentWindow?.makeKeyAndOrderFront(nil)
                write(["event": "opened", "game": game.rawValue])
            }
        }
        return true
    }

    // MARK: 판 상태 글

    /// 판 칸의 손쉬운 사용 값(시험 때만). 키=값을 빈칸으로 잇는다 — XCUITest 가 갈라 읽는다.
    /// 자리(`me` · `foes`)는 **판 상자 안 pt**(왼쪽 위 원점) — XCUITest 가 판 칸 frame 에 더해 누를 자리를 정한다.
    static func tankState(_ engine: TankEngine) -> String {
        var parts = [
            "phase=\(phaseName(engine.phase))", "stage=\(engine.stage)", "attempt=\(engine.attempt)", "lives=\(engine.lives)",
            "score=\(engine.score)", "tick=\(engine.tickNo)", "nextShell=\(engine.nextShellId)",
            "myShells=\(engine.shells.filter { $0.owner == 0 }.count)", "myMines=\(engine.mines.filter { $0.owner == 0 }.count)",
        ]
        if let me = engine.tanks.first {
            let p = TankMacLayout.point(x: Double(me.x), y: Double(me.y))
            parts += ["meU=\(me.x),\(me.y)", "me=\(Int(p.x)),\(Int(p.y))", "aim=\(me.aim)", "alive=\(me.alive ? 1 : 0)"]
        }
        let foes = engine.tanks.dropFirst().filter(\.alive).map { t -> String in
            let p = TankMacLayout.point(x: Double(t.x), y: Double(t.y))
            return "\(Int(p.x)),\(Int(p.y))"
        }
        parts.append("foes=\(foes.joined(separator: ";"))")
        return parts.joined(separator: " ")
    }

    static func phaseName(_ phase: TankPhase) -> String {
        switch phase {
        case .ready: "ready"
        case .intro: "intro"
        case .playing: "playing"
        case .cleared: "cleared"
        case .hit: "hit"
        case .allClear: "allClear"
        case .over: "over"
        case .result: "result"
        }
    }

    /// 0.2초 박자(시험 때만 뛴다 — 평소엔 아무것도 안 내보내고 곧바로 끝나는 빈 흐름).
    /// 판이 멈춘 단계(시작 카드 · 결과)에는 게임 프레임이 안 돌아 `tick` 이 기록을 못 남긴다 — 고리 도구는 그때도 판 자리가 필요하다.
    @MainActor static let ticker: AnyPublisher<Date, Never> = isOn
        ? Timer.publish(every: 0.2, on: .main, in: .common).autoconnect().eraseToAnyPublisher()
        : Empty<Date, Never>().eraseToAnyPublisher()

    // MARK: 기록 파일

    @MainActor static var log: ProbeLog?
    @MainActor private static var lastWrite = Date.distantPast
    @MainActor private static var lastPhase: TankPhase?
    /// 판 상자의 창 안 자리(SwiftUI 전역 좌표 = 창 내용 왼쪽 위 원점). 화면 자리로 바꿔 기록에 싣는다.
    @MainActor static var boardFrameInWindow: CGRect?

    /// 프레임마다 불린다. 0.2초에 한 줄, 단계가 바뀌면 바로 한 줄.
    @MainActor
    static func noteTank(_ engine: TankEngine, now: Date = Date()) {
        guard isOn, log != nil else { return }
        let phaseChanged = lastPhase != engine.phase
        guard phaseChanged || now.timeIntervalSince(lastWrite) >= 0.2 else { return }
        lastWrite = now
        lastPhase = engine.phase
        var line: [String: Any] = ["t": now.timeIntervalSince1970, "state": tankState(engine)]
        if let rect = boardRectOnScreen() {
            line["board"] = [rect.minX, rect.minY, rect.width, rect.height].map { Int($0.rounded()) }
        }
        write(line)
    }

    /// 판 상자의 화면 자리(CG 좌표 — 주 화면 왼쪽 위 원점, 클릭 · 캡처가 쓰는 좌표).
    @MainActor
    static func boardRectOnScreen() -> CGRect? {
        guard let local = boardFrameInWindow,
              let window = CheckMiniGameWindowController.shared.currentWindow,
              let content = window.contentView else { return nil }
        // SwiftUI 전역 좌표는 위에서 아래로 자란다. 창 내용 뷰가 뒤집혀 있지 않으면 y 를 뒤집어 창 좌표로 옮긴다.
        let inContent = content.isFlipped
            ? local
            : CGRect(x: local.minX, y: content.bounds.height - local.maxY, width: local.width, height: local.height)
        let onScreen = window.convertToScreen(content.convert(inContent, to: nil))
        guard let primary = NSScreen.screens.first else { return nil }
        return CGRect(x: onScreen.minX, y: primary.frame.maxY - onScreen.maxY, width: onScreen.width, height: onScreen.height)
    }

    @MainActor
    static func write(_ object: [String: Any]) {
        guard let log, JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        log.append(data + Data([0x0A]))
    }

    /// 덧붙이기만 하는 기록 파일(없으면 만든다).
    final class ProbeLog {
        private let handle: FileHandle

        init?(path: String) {
            if !FileManager.default.fileExists(atPath: path) {
                guard FileManager.default.createFile(atPath: path, contents: nil) else { return nil }
            }
            guard let handle = FileHandle(forWritingAtPath: path) else { return nil }
            handle.seekToEndOfFile()
            self.handle = handle
        }

        func append(_ data: Data) { handle.write(data) }
    }
}

/// 판 상자의 창 안 자리를 재는 투명 뒤판(시험 때만 붙는다).
struct CheckPlayProbeFrameReader: View {
    var body: some View {
        GeometryReader { g in
            let frame = g.frame(in: .global)
            Color.clear
                .onAppear { CheckPlayProbe.boardFrameInWindow = frame }
                .onChange(of: frame) { _, next in CheckPlayProbe.boardFrameInWindow = next }
        }
    }
}
