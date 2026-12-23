import AppKit
import CheckCore
import SwiftUI

/// 클라우드 맥 '실제 조작 한 판' — 아잉 윷놀이의 문(`CheckPlayProbe` 와 같은 약속 · 대표 #d_jovCoonG6wTM · 상시 규칙 r_aApYP6hSxReM).
/// **시험 가지에만 있다.** 인자(`--check-play-probe yut`)가 없으면 아무 일도 하지 않는다.
///
/// 켜지면 윷놀이 창(로비)을 열고 윷 결과를 정한 수열로 바꾼다(`--check-play-seed` — 모든 조작이 나오는 판). 그 밖의 규칙 · 화면 · 누름 길은 앱 그대로다.
/// 판 상태는 숨은 칸(`yut-board` — 말판과 같은 자리 · 누름은 안 받는다)의 이름과 기록 파일로만 내보낸다. 말을 대신 옮기는 길은 없다.
@MainActor
enum CheckPlayYut {
    nonisolated static let boardID = "yut-board"
    nonisolated static let isOn: Bool = {
        #if CHECK_MAS
        return false
        #else
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: CheckPlayProbe.argument), i + 1 < a.count else { return false }
        return a[i + 1] == "yut"
        #endif
    }()

    private static var log: CheckPlayProbe.ProbeLog?
    private static var last = ""
    private static var lastAt = Date.distantPast

    static func start(store: WorkTimerStore) {
        let a = ProcessInfo.processInfo.arguments
        log = CheckPlayProbe.logPath(a).flatMap(CheckPlayProbe.ProbeLog.init(path:))
        if let i = a.firstIndex(of: "--check-play-seed"), i + 1 < a.count, let seed = UInt64(a[i + 1]) {
            var state = seed
            store.yut.practiceRoll = {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int((state >> 33) % 16)
            }
        }
        NSApp.setActivationPolicy(.regular)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            MainActor.assumeIsolated {
                store.yut.openWindow()
                NSApp.activate(ignoringOtherApps: true)
                CheckYutWindowController.shared.currentWindow?.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// 판 상태 글(키=값). 자리는 말판 왼쪽 위에서 잰 pt. 고른 말(`pick`)은 **화면이 들고 있는 값**이라, 누름이 화면까지 갔는지가 여기서 보인다.
    static func state(store: YutStore, table: YutTable, picked: Int?, elapsed: Double) -> String {
        let game = table.game
        let g = GamesYutGeometry(side: YutWindowLayout.boardSide)
        let event = store.playing?.event
        var throwing = false
        if case .thrown = event, elapsed < GamesYutThrowMotion.landed { throwing = true }
        let ready = store.acceptsInput && !throwing
        let legal = ready && !table.isFinished && table.isMyTurn && game.phase == .moving ? table.legal : []
        let sources = GamesYutPickRule.sources(legal: legal, in: game,
                                               newPieceOpacity: GamesYutPickRule.newPieceOpacity(event: event, elapsed: elapsed))
        let pick = GamesYutPickRule.effectivePick(picked, legal: legal, in: game, sources: sources)
        func at(_ foot: CGPoint) -> String { let c = g.pieceCenter(foot); return "\(Int(c.x)),\(Int(c.y))" }
        var kind = "-"
        if case .thrown = event { kind = "thrown" }
        if case .moved = event { kind = "moved" }
        // 한 줄씩 붙인다 — 클라우드 맥의 옛 컴파일러가 긴 식의 타입 검사를 시간 안에 못 끝낸 적이 있다(12-22 순록 식).
        let phase: String = game.winnerSide != nil ? "finished" : (game.phase == .throwing ? "throwing" : "moving")
        var parts: [String] = []
        parts.append("phase=" + phase)
        parts.append("turn=" + (table.isMyTurn ? "me" : "bot"))
        parts.append("ready=" + (ready ? "1" : "0"))
        parts.append("pending=" + game.pending.map(\.name).joined(separator: ","))
        parts.append("mine=" + positions(game.pieces[0]))
        parts.append("theirs=" + positions(game.pieces[1]))
        parts.append("pick=" + (pick.map { String($0) } ?? "-"))
        parts.append("tapped=" + (picked.map { String($0) } ?? "-"))
        let spots: [String] = sources.sorted().map { (s: Int) -> String in "\(s):" + at(GamesYutPickRule.foot(of: s, geometry: g)) }
        parts.append("src=" + spots.joined(separator: ";"))
        let targets = GamesYutPickRule.targets(from: pick, legal: legal, in: game, geometry: g)
        let ghosts: [String] = targets.map { (t: GamesYutPickRule.Target) -> String in "\(t.move.result.rawValue)>\(t.move.to):" + at(t.foot) }
        parts.append("ghost=" + ghosts.joined(separator: ";"))
        let moves: [String] = legal.map { (m: YutMove) -> String in
            let n: [Int] = [GamesYutPickRule.source(m, in: game), m.result.rawValue, m.to, m.captures.count, m.stacksWith.count]
            return n.map { String($0) }.joined(separator: ",")
        }
        parts.append("legal=" + moves.joined(separator: ";"))
        parts.append("win=" + (game.winnerSide.map { String($0) } ?? "-"))
        parts.append("result=" + (store.showsResult ? "1" : "0"))
        // 재생기가 움직임을 줄이고 있나 · 시스템 값 — 줄이고 있으면 윷이 구르는 모습이 없어 '다 멈춘 뒤 넘어가나'를 잴 수 없다(12-22 두 실행이 그랬다).
        parts.append("reduce=" + (store.playback.reducesMotion ? "1" : "0") + (NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? "/1" : "/0"))
        parts.append("ev=\(store.playing?.serial ?? 0):" + kind)
        parts.append(String(format: "t=%.2f/%.2f/%.2f", elapsed, event?.settled ?? 0, store.playing?.end ?? 0))
        return parts.joined(separator: " ")
    }

    private static func positions(_ pieces: [YutPiece]) -> String {
        pieces.map { String($0.pos) }.joined(separator: ",")
    }

    /// 0.1초마다 · 상태가 바뀌면 바로 한 줄(움직임이 끝난 뒤에만 다음으로 갔는지를 이 기록으로 잰다).
    /// `--check-play-full-motion`: 러너가 '움직임 줄이기'를 못 끄면 재생기만 움직임을 켠 것으로 둔다(시스템 값 전달은 V0412YutMacClickTests 가 잰다).
    static func forceFullMotionIfAsked(_ store: YutStore) {
        guard ProcessInfo.processInfo.arguments.contains("--check-play-full-motion"), store.playback.reducesMotion else { return }
        store.setReducesMotion(false)
    }

    static func note(_ state: String, now: Date = Date()) {
        guard let log else { return }
        let key = state.components(separatedBy: " t=").first ?? state
        guard key != last || now.timeIntervalSince(lastAt) >= 0.1 else { return }
        last = key
        lastAt = now
        guard let data = try? JSONSerialization.data(withJSONObject: ["t": now.timeIntervalSince1970, "state": state], options: [.sortedKeys]) else { return }
        log.append(data + Data([0x0A]))
    }
}

/// 말판 뒤에 까는 숨은 칸(시험 때만). 0.05초마다 상태 글을 새로 쓴다.
struct CheckPlayYutBoardProbe: View {
    let store: YutStore
    let picked: Int?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { _ in
            let _ = DispatchQueue.main.async { CheckPlayYut.forceFullMotionIfAsked(store) }
            if let table = store.table {
                let state = CheckPlayYut.state(store: store, table: table, picked: picked,
                                               elapsed: store.playing?.elapsed(now: store.playNow) ?? 0)
                let _ = CheckPlayYut.note(state)
                Color.clear
                    .accessibilityElement()
                    .accessibilityIdentifier(CheckPlayYut.boardID)
                    .accessibilityLabel(state)
                    .accessibilityValue(state)
            }
        }
    }
}
