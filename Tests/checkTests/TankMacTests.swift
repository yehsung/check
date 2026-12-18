import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// MARK: - 아잉 탱크 — 맥 혼자 판 화면(2026-12-07, 대표 #d_0YgTe8wFuxE2 "네모난 미니 탱크로")
//
// 재는 것: ① 종류 계약 ② 엔진 ↔ 화면 왕복(`TankScreen` — 키 · 마우스 → 엔진 → 허브가 받는 알림) ③ 입력(키 표 · 걸쇠 · 모니터) ·
// ④ 배치(판 좌표 ↔ 점 · 카드 단추 판정) ⑤ 상태 칸 · 결과 글자 ⑥ 스토어(이어하기 자리 · 그룹 잠금) ⑦ 점수 제출(대본 서버) ·
// ⑧ 그림 주입 · 폴백 ⑨ 렌더(여덟 상태 × 두 모드 — 사람이 직접 본다).
// 모든 시험은 결과를 잰다 — 같은 시험 안에 **다르게 나와야 하는 기준선**을 둔다(누르지 않으면 안 움직인다 · 막히면 안 켜진다 …).

private typealias TS = TankScreen

/// 판을 연 뒤 소개(1.5초)를 넘긴 화면 하나.
@MainActor
private func tkPlaying(stage: Int = 1, seed: UInt64 = 7) -> TankScreen {
    var s = TankScreen(readyAt: 1)
    let notes = s.start(stage: stage, seed: seed, best: 0)
    precondition(notes == [.playing(true)])
    var frames = 0
    while s.phase != .playing && frames < 200 {
        _ = s.frame(dt: 0.05, frozen: false)
        frames += 1
    }
    return s
}

/// 소개를 넘긴 엔진(렌더 · 장면용).
private func tkEngine(stage: Int, seed: UInt64 = 7) -> TankEngine {
    var e = TankEngine(seed: seed, startStage: stage)
    e.start()
    for _ in 0..<TankConst.introTicks { e.tick(0) }
    return e
}

/// 주석만 걷는다(글자 리터럴은 남긴다 — 소스 계약이 배선 글자를 잰다).
private func tkStripComments(_ source: String) -> String {
    var out = ""
    let chars = Array(source)
    var i = 0
    var inString = false
    while i < chars.count {
        let c = chars[i]
        let next: Character = i + 1 < chars.count ? chars[i + 1] : "\0"
        if inString {
            out.append(c)
            if c == "\\", i + 1 < chars.count { out.append(next); i += 2; continue }
            if c == "\"" { inString = false }
            i += 1
            continue
        }
        if c == "\"" { inString = true; out.append(c); i += 1; continue }
        if c == "/" && next == "/" {
            while i < chars.count && chars[i] != "\n" { i += 1 }
            continue
        }
        if c == "/" && next == "*" {
            var depth = 1
            i += 2
            while i < chars.count && depth > 0 {
                if chars[i] == "/" && i + 1 < chars.count && chars[i + 1] == "*" { depth += 1; i += 2; continue }
                if chars[i] == "*" && i + 1 < chars.count && chars[i + 1] == "/" { depth -= 1; i += 2; continue }
                i += 1
            }
            continue
        }
        out.append(c)
        i += 1
    }
    return out
}

private func tkSource(_ name: String) throws -> String {
    try String(contentsOf: CheckCoreSourceLayout.repoRoot
        .appendingPathComponent("Sources/check", isDirectory: true)
        .appendingPathComponent(name), encoding: .utf8)
}

/// 공백을 한 칸으로(줄바꿈 · 들여쓰기가 바뀌어도 배선 글자가 같으면 같다).
private func tkSquash(_ s: String) -> String {
    s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ")
}

// MARK: - ① 종류 계약

@Suite("아잉 탱크 맥 — 종류 계약")
struct TankMacKindTests {
    @Test("tank: 다섯째(맨 뒤) · rawValue 'tank' · '아잉 탱크' · 실재하는 아이콘 · 상한 = 엔진 · 맥에만 · 접으면 기록이 남는다")
    @MainActor
    func kindContract() {
        #expect(MiniGameKind.allCases.last == .tank && MiniGameKind.allCases.count == 6)   // 맥 0.4.6: 다섯째 언덕 드라이브 뒤 여섯째
        #expect(MiniGameKind(rawValue: "tank") == .tank)
        #expect(MiniGameKind.tank.title == "아잉 탱크")
        #expect(MiniGameKind.tank.icon == "scope")
        #expect(NSImage(systemSymbolName: MiniGameKind.tank.icon, accessibilityDescription: nil) != nil, "없는 SF Symbol 이다")
        #expect(MiniGameKind.tank.maxScore == TankConst.maxScore, "허브 상한이 엔진 상한과 다르다 — 정직한 20판이 버려진다")
        #expect(MiniGameKind.macCases.contains(.tank))
        // 아이폰 1.0.25 가 두 막대 조작과 같이 열었다(main 합침 12-17) — 폰 목록 여섯째.
        #expect(MiniGameKind.phoneCases.contains(.tank), "폰 1.0.25 의 탱크가 폰 목록에서 빠졌다")
        #expect(CheckMiniGameWindowView.PauseState.quittingKeepsTheScore(.tank))
        // 점수 글자: 허브(순위 행 · 결과)가 'N점' 이 아니라 판 글자로 쓴다. 기준선 — 앞 넷은 옛 글자 그대로.
        let score = TankConst.score(clearedStage: 13, groupTicks: 5_034)
        #expect(MiniGameKind.tank.scoreText(score) == "13번째 판 · 1:23.9")
        #expect(MiniGameRankRow.scoreLabel(score, kind: .tank) == "13번째 판 · 1:23.9")
        #expect(MiniGameRankRow.scoreLabel(42, kind: .crossy) == MiniGameKind.crossy.scoreText(42))
        #expect(MiniGameRankRow.scoreLabel(42, kind: nil) == "42점")
        #expect(MiniGameRankRow.scoreWidth(for: .tank) == MiniGameRankRow.tankScoreWidth)
        #expect(MiniGameRankRow.scoreWidth(for: .flappy) == MiniGameRankRow.scoreWidth)
        // 일일 미션 줄의 그림은 게임 아이콘 그대로(미션 키 daily_tank — 서버 갈래 몫).
        #expect(DailyMissionCopy.icon(game: "tank") == "scope")
        #expect(DailyMissionStatus.key(game: MiniGameKind.tank.rawValue) == "daily_tank")
    }

    @Test("순위 행 점수 칸: 가장 긴 탱크 점수가 112pt 칸 안에 줄지 않고 선다(기준선: 옛 66pt 칸엔 안 든다)")
    @MainActor
    func longestTankScoreFits() throws {
        let longest = MiniGameKind.tank.scoreText(TankConst.score(clearedStage: 20, groupTicks: 5_999 * 5))
        let renderer = ImageRenderer(content: Text(longest).font(.caption.bold()).monospacedDigit().fixedSize())
        renderer.scale = 2
        let width = try #require(renderer.nsImage).size.width
        print("[탱크 점수 칸] '\(longest)' \(String(format: "%.1f", width))pt / \(MiniGameRankRow.tankScoreWidth)pt")
        #expect(width <= MiniGameRankRow.tankScoreWidth)
        #expect(width > MiniGameRankRow.scoreWidth, "옛 칸에도 들어간다면 넓힐 까닭이 없다 — 재는 글자가 틀렸다")
    }
}

// MARK: - ② 엔진 ↔ 화면 왕복

@Suite("아잉 탱크 맥 — 엔진 ↔ 화면 왕복(TankScreen)")
struct TankMacScreenTests {
    @Test("시작: 시작 카드에서 키 이동은 판을 안 켜고 · 스페이스는 이어하기 자리로 켠다 · 돌고 있으면 다시 안 켠다")
    @MainActor
    func startPaths() {
        var s = TS(readyAt: 6)
        #expect(!s.isRunning && s.engine.startStage == 6 && s.hud.stage == 6)
        // 이동 키는 시작이 아니다(시작 카드의 W 는 아무 일도 안 한다).
        #expect(s.keys(moveBits: TankInput.up, mineDelta: 0, checkpoint: 6, frozen: false, seed: 1, best: 0, blocked: false).isEmpty)
        #expect(!s.isRunning && s.game.moveBits == 0)
        // 스페이스 = 기본(이어하기 자리).
        let notes = s.keys(moveBits: 0, mineDelta: 1, checkpoint: 6, frozen: false, seed: 1, best: 0, blocked: false)
        #expect(notes == [.playing(true)] && s.isRunning && s.engine.stage == 6 && s.phase == .intro)
        // 돌고 있으면 스페이스는 지뢰다(다시 시작이 아니다) — 판 번호 · 소개 그대로.
        #expect(s.keys(moveBits: 0, mineDelta: 1, checkpoint: 1, frozen: false, seed: 2, best: 0, blocked: false).isEmpty)
        #expect(s.engine.stage == 6 && s.engine.runSeed == 1)
    }

    @Test("카드 단추: [처음부터] = 1번째 · [6번째 판부터] = 6 · 단추 밖 = 기본(6) · 열린 자리 없으면 단추 하나(1)")
    @MainActor
    func cardButtonsPickTheStage() throws {
        let rects = TankCardLayout.buttonRects(checkpoint: 6)
        #expect(rects.map(\.button) == [.fromStart, .fromCheckpoint])
        let fromStart = try #require(rects.first { $0.button == .fromStart }).rect
        let fromCheckpoint = try #require(rects.first { $0.button == .fromCheckpoint }).rect
        func startStage(at p: CGPoint, checkpoint: Int) -> Int? {
            var s = TS(readyAt: checkpoint)
            let u = TankMacLayout.units(p)
            let notes = s.click(x: u.x, y: u.y, hit: TankCardLayout.hit(p, checkpoint: checkpoint), checkpoint: checkpoint,
                                frozen: false, seed: 3, best: 0, blocked: false)
            return notes == [.playing(true)] ? s.engine.stage : nil
        }
        #expect(startStage(at: CGPoint(x: fromStart.midX, y: fromStart.midY), checkpoint: 6) == 1)
        #expect(startStage(at: CGPoint(x: fromCheckpoint.midX, y: fromCheckpoint.midY), checkpoint: 6) == 6)
        #expect(startStage(at: CGPoint(x: 20, y: 20), checkpoint: 6) == 6, "카드 밖 클릭이 기본(이어하기)이 아니다")
        let single = TankCardLayout.buttonRects(checkpoint: 1)
        #expect(single.count == 1 && single[0].button == .fromStart)
        #expect(startStage(at: CGPoint(x: single[0].rect.midX, y: single[0].rect.midY), checkpoint: 1) == 1)
        // 모르는 저장값(7)은 1 — 단추 하나.
        #expect(TankCardLayout.buttonRects(checkpoint: 7).count == 1)
    }

    @Test("막힘 · 얼림: 그룹이 막았거나 정지 중이면 클릭 · 스페이스가 판을 안 켠다(기준선: 둘 다 풀리면 켜진다)")
    @MainActor
    func blockedOrFrozenNeverStarts() {
        for (blocked, frozen) in [(true, false), (false, true), (true, true)] {
            var s = TS(readyAt: 1)
            #expect(s.click(x: 0, y: 0, hit: nil, checkpoint: 1, frozen: frozen, seed: 1, best: 0, blocked: blocked).isEmpty)
            #expect(s.keys(moveBits: 0, mineDelta: 1, checkpoint: 1, frozen: frozen, seed: 1, best: 0, blocked: blocked).isEmpty)
            #expect(!s.isRunning, "막힘 \(blocked) · 얼림 \(frozen) 에서 판이 켜졌다")
        }
        var open = TS(readyAt: 1)
        #expect(open.click(x: 0, y: 0, hit: nil, checkpoint: 1, frozen: false, seed: 1, best: 0, blocked: false) == [.playing(true)])
    }

    @Test("이동: 오른쪽을 누르고 있으면 내 탱크가 오른쪽으로 가고 · 떼면 선다 · 차체가 오른쪽을 본다(기준선: 안 누르면 제자리)")
    @MainActor
    func holdingMovesTheTank() {
        var still = tkPlaying()
        var moving = still
        #expect(still.phase == .playing, "전제: 소개가 안 끝났다")
        let x0 = still.engine.tanks[0].x
        _ = moving.keys(moveBits: TankInput.right, mineDelta: 0, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        for _ in 0..<10 {
            _ = still.frame(dt: 0.05, frozen: false)
            _ = moving.frame(dt: 0.05, frozen: false)
        }
        #expect(still.engine.tanks[0].x == x0, "안 눌렀는데 움직였다 — 기준선이 깨졌다")
        #expect(moving.engine.tanks[0].x > x0 + 300, "오른쪽을 눌렀는데 \(moving.engine.tanks[0].x - x0)u 만 갔다")
        #expect(abs(moving.hullAngles[0] ?? 9) < 0.01, "차체가 오른쪽(0 rad)을 안 본다: \(moving.hullAngles[0] ?? .nan)")
        // 떼면 선다.
        _ = moving.keys(moveBits: 0, mineDelta: 0, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        _ = moving.frame(dt: 0.05, frozen: false)
        let x1 = moving.engine.tanks[0].x
        for _ in 0..<5 { _ = moving.frame(dt: 0.05, frozen: false) }
        #expect(moving.engine.tanks[0].x == x1, "뗐는데 계속 간다 — 키가 굳었다")
    }

    @Test("겨눔 · 발사: 판 위 점을 가리키면 포탑이 그쪽 · 클릭하면 내 포탄이 나간다(기준선: 클릭 안 하면 포탄 없음)")
    @MainActor
    func mouseAimsAndClickFires() {
        var s = tkPlaying()
        let me = s.engine.tanks[0]
        #expect(me.aim == 192, "전제: 처음 포탑은 위")
        s.hover(x: me.x + 4 * TankConst.cell, y: me.y, frozen: false)
        _ = s.frame(dt: 0.05, frozen: false)
        #expect(s.engine.tanks[0].aim == 0, "오른쪽을 가리켰는데 포탑이 \(s.engine.tanks[0].aim)")
        var noFire = s
        for _ in 0..<2 { _ = noFire.frame(dt: 0.05, frozen: false) }
        #expect(!noFire.engine.shells.contains { $0.owner == 0 }, "안 쐈는데 내 포탄이 있다")
        // 아래를 클릭 — 겨눔이 그 점으로 옮고 포탄이 나간다.
        _ = s.click(x: me.x, y: me.y + 4 * TankConst.cell, hit: nil, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        for _ in 0..<2 { _ = s.frame(dt: 0.05, frozen: false) }
        #expect(s.engine.tanks[0].aim == 64, "아래를 클릭했는데 포탑이 \(s.engine.tanks[0].aim)")
        #expect(s.engine.shells.contains { $0.owner == 0 && !$0.dead }, "클릭했는데 포탄이 안 나갔다")
        #expect(s.hud.shellsLeft == TankConst.meMaxShells - 1)
        // 얼어 있으면 hover · 클릭이 겨눔을 안 바꾼다.
        let before = s
        s.hover(x: me.x - 4 * TankConst.cell, y: me.y, frozen: true)
        #expect(s == before, "정지 중 마우스가 겨눔을 바꿨다")
    }

    @Test("지뢰: 스페이스 한 번 = 지뢰 하나(째깍) · 상태 칸이 째깍으로 바뀐다(기준선: 안 누르면 놓을 수 있음)")
    @MainActor
    func spaceLaysAMine() {
        var s = tkPlaying()
        #expect(s.hud.mine == .ready)
        _ = s.keys(moveBits: 0, mineDelta: 1, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        _ = s.frame(dt: 0.05, frozen: false)
        #expect(s.engine.mines.filter { $0.owner == 0 && !$0.dead }.count == 1, "스페이스를 눌렀는데 지뢰가 없다")
        guard case .ticking(let left) = s.hud.mine else {
            Issue.record("상태 칸이 째깍이 아니다: \(s.hud.mine)")
            return
        }
        #expect(left > 0 && left <= TankConst.mineFuse)
        // 정지 중 스페이스는 버린다(지뢰가 늘지 않는다).
        _ = s.keys(moveBits: 0, mineDelta: 1, checkpoint: 1, frozen: true, seed: 0, best: 0, blocked: false)
        _ = s.frame(dt: 0.05, frozen: false)
        #expect(s.engine.mines.filter { $0.owner == 0 }.count == 1)
    }

    @Test("얼림: 정지 중엔 시간 · 이동이 안 흐른다(기준선: 풀리면 흐른다)")
    @MainActor
    func frozenFramesDoNothing() {
        var s = tkPlaying()
        _ = s.keys(moveBits: TankInput.right, mineDelta: 0, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        let before = s.engine
        for _ in 0..<10 { #expect(s.frame(dt: 0.05, frozen: true).isEmpty) }
        #expect(s.engine == before, "정지 중에 엔진이 돌았다")
        // 정지에 들어가며 놓는다(허브가 isPaused 에서 releaseAll) — 풀린 뒤 저절로 안 간다.
        s.releaseAll()
        _ = s.frame(dt: 0.05, frozen: false)
        #expect(s.engine.tanks[0].x == before.tanks[0].x, "놓았는데 갔다")
        #expect(s.engine.tickNo > before.tickNo, "풀렸는데 시간이 안 흐른다 — 기준선이 깨졌다")
    }

    @Test("판 깸 → 다음 판 · 이어하기 자리: 5번째를 깨고 6번째에 들어서는 그 프레임에만 checkpoint(6) 을 알린다 · 점수 알림은 깬 판이 늘 때만")
    @MainActor
    func clearingAdvancesAndNotesTheCheckpoint() {
        var e = tkEngine(stage: 5)
        for slot in e.tanks.indices where slot > 0 { e.tanks[slot].alive = false }
        var s = TS(engine: e)
        var notes: [TankScreenNote] = []
        for _ in 0..<80 { notes += s.frame(dt: 0.05, frozen: false) }
        #expect(s.engine.stage == 6 && s.engine.cleared == 5, "5번째를 깨고 6번째로 안 갔다: \(s.engine.stage) · \(s.engine.cleared)")
        #expect(notes.filter { if case .checkpoint = $0 { true } else { false } } == [.checkpoint(6)], "이어하기 알림: \(notes)")
        let scores = notes.compactMap { if case .score(let v) = $0 { v } else { nil } }
        #expect(scores.count == 1 && TankConst.decode(score: scores[0]).stage == 5, "점수 알림: \(scores)")
        // 기준선: 1번째 → 2번째는 이어하기 자리가 아니다.
        var e1 = tkEngine(stage: 1)
        for slot in e1.tanks.indices where slot > 0 { e1.tanks[slot].alive = false }
        var s1 = TS(engine: e1)
        var notes1: [TankScreenNote] = []
        for _ in 0..<80 { notes1 += s1.frame(dt: 0.05, frozen: false) }
        #expect(s1.engine.stage == 2)
        #expect(!notes1.contains { if case .checkpoint = $0 { true } else { false } }, "2번째 판에서 이어하기 자리를 알렸다")
    }

    @Test("끝: 그만두기(interrupt)는 깬 판으로 결과를 한 번 알리고 · 두 번째는 조용하다 · 결과 카드에서 클릭하면 새 판")
    @MainActor
    func interruptFinishesOnce() {
        var e = tkEngine(stage: 3)
        e.cleared = 2
        e.clearGroupTicks = 1_234
        var s = TS(engine: e, bestAtStart: 0)
        let first = s.interrupt()
        #expect(first == [.finished(e.score), .playing(false)], "끝 알림: \(first)")
        #expect(s.interrupt().isEmpty, "두 번 끝냈다 — 같은 판이 두 번 올라간다")
        #expect(s.frame(dt: 0.05, frozen: false).isEmpty)
        #expect(s.aimX == nil && s.aimY == nil, "끝났는데 겨눔이 남았다")
        #expect(TankResultText.title(score: e.score) == "2번째 판까지")
        // 결과 카드에서 클릭 = 다시(새 씨앗).
        #expect(s.click(x: 0, y: 0, hit: .fromStart, checkpoint: 1, frozen: false, seed: 99, best: e.score, blocked: false) == [.playing(true)])
        #expect(s.engine.runSeed == 99 && s.engine.stage == 1 && s.bestAtStart == e.score)
        #expect(s.engine.cleared == 0 && s.effects.isEmpty)
    }

    @Test("목숨을 다 쓰면 결과로 간다(끝 연출 뒤) · 결과 알림은 한 번")
    @MainActor
    func losingAllLivesEndsTheRun() {
        var e = tkEngine(stage: 1)
        e.lives = 1
        // 내 탱크 자리에 째깍 끝난 남의 지뢰를 둔다 — 다음 틱에 터져 마지막 목숨을 잃는다.
        let me = e.tanks[0]
        e.mines.append(TankMine(id: 900, owner: 1, x: me.x, y: me.y, fuse: 1))
        var s = TS(engine: e)
        var notes: [TankScreenNote] = []
        for _ in 0..<400 where s.isRunning { notes += s.frame(dt: 0.05, frozen: false) }
        #expect(s.phase == .result, "목숨을 다 썼는데 결과로 안 갔다: \(s.phase)")
        #expect(notes.filter { if case .finished = $0 { true } else { false } }.count == 1, "끝 알림: \(notes)")
        #expect(notes.last == .playing(false))
    }

    @Test("효과: 지뢰가 터지면 펑 효과가 생기고 수명(0.55초) 뒤 사라진다")
    @MainActor
    func boomEffectLivesAndDies() {
        var e = tkEngine(stage: 1)
        let target = e.tanks[1]
        e.mines.append(TankMine(id: 901, owner: 0, x: target.x - TankConst.cell, y: target.y, fuse: 1))
        var s = TS(engine: e)
        _ = s.frame(dt: 0.05, frozen: false)
        #expect(s.effects.contains { $0.kind == .boom }, "지뢰가 터졌는데 펑 효과가 없다: \(s.effects.map(\.kind))")
        for _ in 0..<14 { _ = s.frame(dt: 0.05, frozen: false) }
        #expect(!s.effects.contains { $0.kind == .boom }, "0.7초가 지났는데 펑이 남았다")
    }

    @Test("차체 각: 8방향으로 자른다 — 벽에 비벼 한 축이 작으면 그 축은 0")
    func hullAngleSnaps() {
        #expect(TS.angle(dx: 20, dy: 0) == 0)
        #expect(abs(TS.angle(dx: 3, dy: 20) - Double.pi / 2) < 1e-9, "비벼 가기가 대각선으로 읽혔다")
        #expect(abs(TS.angle(dx: 20, dy: 20) - Double.pi / 4) < 1e-9)
        #expect(abs(TS.angle(dx: -20, dy: 0) - Double.pi) < 1e-9)
        #expect(abs(TS.angle(ofAim: 64) - Double.pi / 2) < 1e-9)
        #expect(abs(TS.angle(ofAim: -64) - TS.angle(ofAim: 192)) < 1e-9)
        // 처음 서 있는 차체는 가까운 축(대각 겨눔 40 → 오른쪽 아래가 아니라 아래 · 20 → 오른쪽).
        #expect(abs(TS.axisAngle(ofAim: 40) - Double.pi / 2) < 1e-9 && TS.axisAngle(ofAim: 20) == 0)
        #expect(abs(TS.axisAngle(ofAim: 250) - 0) < 1e-9 && abs(TS.axisAngle(ofAim: 150) - Double.pi) < 1e-9)
        #expect(abs(TS.axisAngle(ofAim: -100) - TS.axisAngle(ofAim: 156)) < 1e-9)
    }

    @Test("시작 카드 미리 보기: 고른 시작 판을 깔아 본 엔진을 그린다(화면 상태는 그대로 시작 카드)")
    @MainActor
    func readyPreviewShowsTheStartMap() {
        let ready = TS(readyAt: 6)
        let shown = TankBoardPainter.displayEngine(ready)
        #expect(ready.engine.tanks.isEmpty && ready.phase == .ready, "전제: 시작 카드는 판을 안 깔았다")
        #expect(shown.stage == 6 && shown.tanks.count == 1 + TankHUD.ready(stage: 6).mates.count, "미리 보기 판이 6번째가 아니다")
        #expect(shown.cells.contains { $0 != 0 }, "미리 보기에 블록이 없다")
        // 기준선: 도는 판은 화면의 엔진 그대로.
        let running = tkPlaying(stage: 2)
        #expect(TankBoardPainter.displayEngine(running) == running.engine)
    }
}

// MARK: - ③ 입력(키 표 · 걸쇠 · 모니터)

@Suite("아잉 탱크 맥 — 입력")
struct TankMacInputTests {
    @Test("이동 키 표: ↑W · ↓S · ←A · →D(물리 자리) — 스페이스 · Q · 숫자는 이동이 아니다 · 테트리스 표는 그대로")
    func moveKeyTable() {
        typealias K = MiniGameSpaceKey
        #expect(K.tankMoveBit(forKeyCode: 126) == TankInput.up && K.tankMoveBit(forKeyCode: 13) == TankInput.up)
        #expect(K.tankMoveBit(forKeyCode: 125) == TankInput.down && K.tankMoveBit(forKeyCode: 1) == TankInput.down)
        #expect(K.tankMoveBit(forKeyCode: 123) == TankInput.left && K.tankMoveBit(forKeyCode: 0) == TankInput.left)
        #expect(K.tankMoveBit(forKeyCode: 124) == TankInput.right && K.tankMoveBit(forKeyCode: 2) == TankInput.right)
        for code: UInt16 in [49, 12, 18, 53, 36] { #expect(K.tankMoveBit(forKeyCode: code) == nil, "\(code) 가 이동이 됐다") }
        #expect(K.modifierCancelsHeldMoves(.command) && K.modifierCancelsHeldMoves(.option) && K.modifierCancelsHeldMoves(.control))
        #expect(!K.modifierCancelsHeldMoves(.shift) && !K.modifierCancelsHeldMoves([]) && !K.modifierCancelsHeldMoves(.capsLock))
    }

    @Test("걸쇠: 누름은 비트를 켜고(얼면 안 켠다) · 뗌은 언제나 그 비트만 끄고 · 넷 다 놓기 · 출구 releaseAll 이 탱크 이동도 놓는다")
    func latch() {
        typealias S = MiniGameSpaceKey.TankStroke
        var input = MiniGameInput()
        MiniGameKeyLatch.apply(S(bit: TankInput.up, isDown: true), to: &input, isFrozen: false)
        MiniGameKeyLatch.apply(S(bit: TankInput.right, isDown: true), to: &input, isFrozen: false)
        #expect(input.tankMoveBits == TankInput.up | TankInput.right, "대각선이 안 된다")
        MiniGameKeyLatch.apply(S(bit: TankInput.left, isDown: true), to: &input, isFrozen: true)
        #expect(input.tankMoveBits & TankInput.left == 0, "얼었는데 누름을 받았다")
        MiniGameKeyLatch.apply(S(bit: TankInput.up, isDown: false), to: &input, isFrozen: true)
        #expect(input.tankMoveBits == TankInput.right, "얼었을 때 뗌을 버렸다 — 이어하기 뒤 키가 굳는다")
        MiniGameKeyLatch.apply(S(bit: TankInput.down, isDown: false), to: &input, isFrozen: false)
        #expect(input.tankMoveBits == TankInput.right, "안 눌린 키의 뗌이 다른 비트를 건드렸다")
        MiniGameKeyLatch.apply(.releaseAll, to: &input, isFrozen: false)
        #expect(input.tankMoveBits == 0)
        MiniGameKeyLatch.apply(S(bit: TankInput.down, isDown: true), to: &input, isFrozen: false)
        input.tankMineCount = 3
        MiniGameKeyLatch.releaseAll(&input)
        #expect(input.tankMoveBits == 0, "판이 끝나는 출구가 탱크 이동을 안 놓는다 — 다음 판이 혼자 굴러간다")
        #expect(input.tankMineCount == 3, "출구가 지난 사건(지뢰 수)을 되돌렸다")
    }

    @MainActor
    @Test("모니터: install 이 탱크 처리기를 쥐고 · remove 가 놓는다(합성 이벤트 없이 발화로)")
    func installArmsTheTankHandler() {
        final class Box { var strokes: [MiniGameSpaceKey.TankStroke] = [] }
        let box = Box()
        defer { MiniGameSpaceKey.remove() }
        MiniGameSpaceKey.install(shouldConsume: { false }, action: {}, tankSelected: { true }, wantsTankKeys: { true },
                                 onTankKey: { box.strokes.append($0) })
        MiniGameSpaceKey.fireTankKeyForTesting(.init(bit: TankInput.left, isDown: true))
        MiniGameSpaceKey.fireTankKeyForTesting(.releaseAll)
        #expect(box.strokes == [.init(bit: TankInput.left, isDown: true), .releaseAll])
        MiniGameSpaceKey.remove()
        MiniGameSpaceKey.fireTankKeyForTesting(.init(bit: TankInput.up, isDown: true))
        #expect(box.strokes.count == 2, "remove 뒤에도 탱크 처리기가 살아 있다")
    }

    @Test("모니터 소스 계약: 수식키 가지가 맨 앞 · 탱크 가지는 테트리스 가지보다 앞 · 뗌이 게이트보다 먼저 · 엄격한 게이트 · 반복은 삼키기만")
    func monitorWiring() throws {
        let panel = tkStripComments(try tkSource("MiniGamePanel.swift"))
        let start = try #require(panel.range(of: "static func install(shouldConsume:"))
        let end = try #require(panel.range(of: "static func remove()", range: start.upperBound..<panel.endIndex))
        let install = String(panel[start.lowerBound..<end.lowerBound])
        #expect(install.contains("matching: [.keyDown, .keyUp, .flagsChanged]"))
        let flags = try #require(install.range(of: "if event.type == .flagsChanged {"))
        let repeatRead = try #require(install.range(of: "event.isARepeat"))
        #expect(flags.lowerBound < repeatRead.lowerBound, "수식키 사건에서 isARepeat 를 읽는다 — 앱이 죽는다")
        let tank = try #require(install.range(of: "if let tankBit, tankSelected() {"), "탱크 가지가 없다")
        let tetris = try #require(install.range(of: "if let key = stroke {"))
        #expect(tank.lowerBound < tetris.lowerBound, "탱크 가지가 테트리스 가지 뒤다 — ↑ 가 회전으로 샌다")
        let branch = String(install[tank.lowerBound..<tetris.lowerBound])
        #expect(branch.contains("strokeBelongsToGame"), "엄격한 게이트를 안 쓴다 — 남의 창의 WASD 를 삼킨다")
        #expect(!branch.contains("shouldConsume") && !branch.contains("yieldsToOtherWindow"), "스페이스 게이트를 쓴다")
        let release = try #require(branch.range(of: "onTankKey(TankStroke(bit: tankBit, isDown: false))"))
        let guardBelongs = try #require(branch.range(of: "guard belongs else { return false }"))
        #expect(release.lowerBound < guardBelongs.lowerBound, "뗌이 게이트 뒤다 — 정지 중 뗀 키가 굳는다")
        #expect(branch.contains("guard !isRepeat, wantsTankKeys() else { return true }"), "키 반복이 누름이 된다 · 또는 받지 않는 키를 흘린다")
        let remove = String(panel[end.lowerBound...].prefix(400))
        #expect(remove.contains("armedTankKey = nil"), "remove() 가 탱크 처리기를 안 놓는다")
    }

    @Test("허브 소스 계약: 탱크면 스페이스 = 지뢰 칸 · 이동 누름은 판이 돌고 안 얼었을 때만 · 바뀐 것만 쓴다 · 큰 판 가지")
    func hubWiring() throws {
        let panel = tkSquash(tkStripComments(try tkSource("MiniGamePanel.swift")))
        #expect(panel.contains("if store.miniGameKind == .tank { guard TankRankSheetGate.spaceReachesBoard(showsSheet: showsTankRanks) else { return } input.tankMineCount &+= 1 } else { input.actionCount += 1 }"))
        #expect(panel.contains("tankSelected: { store.miniGameKind == .tank }"))
        #expect(panel.contains("wantsTankKeys: { store.miniGameKind == .tank && isPlaying && !pauseState.isFrozen }"))
        #expect(panel.contains("MiniGameKeyLatch.apply(stroke, to: &next, isFrozen: pauseState.isFrozen) guard next != input else { return } input = next"))
        #expect(panel.contains("if store.miniGameKind == .tank { tankGameArea(visibleRows: layout.visibleRows) } else {"))
        #expect(panel.contains("onCheckpoint: { store.noteTankCheckpoint($0) }"))
        // 〔GGL v2 · 12-11〕 탱크는 혼자뿐이라 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw) — 시작 카드 막힘 까닭은 늘 없음.
        #expect(panel.contains("blockReason: nil,"))
        #expect(!panel.contains("miniGameSoloLockReason") && !panel.contains("soloLockReason"), "탱크에 v1 그룹 잠금이 남았다")
        #expect(!panel.contains("miniGameBlockReason") && !panel.contains("lockedKinds"), "임시 자리 잠금이 남았다")
        // 순위 덮개를 열면 도는 판을 먼저 멈춘다(3-2-1 중이어도 — 12-07 검토, 판정은 `TankRankSheetGate`).
        #expect(panel.contains("private func openTankRanks() { if let next = TankRankSheetGate.pauseOnOpen(isPlaying: isPlaying, pause: pauseState) { applyPause(next) } showsTankRanks = true }"))
    }

    @Test("잎 뷰 소스 계약: 프레임 루프는 판이 돌 때만 · 프로브는 가드 앞 · 정지에 들어가면 놓는다 · 허브 끝내기 토큰을 interrupt 로")
    func leafWiring() throws {
        let leaf = tkSquash(tkStripComments(try tkSource("MiniGameTank.swift")))
        #expect(leaf.contains("paused: !screen.isRunning || host.isPaused"), "결과 · 시작 카드에서도 프레임이 돈다(유휴 CPU)")
        #expect(leaf.contains("MiniGameFrameProbe.note() guard screen.isRunning, !host.isPaused else { lastTick = nil; return }"))
        #expect(leaf.contains(".onChange(of: host.interruptToken) { _, _ in var next = screen let notes = next.interrupt()"))
        #expect(leaf.contains("guard paused else { return } var next = screen next.releaseAll()"))
        #expect(leaf.contains("case .finished(let score): host.onFinished(score)"))
        #expect(leaf.contains("case .checkpoint(let stage): onCheckpoint(stage)"))
        #expect(!leaf.contains("Date()"), "잎 뷰가 시계를 직접 읽는다 — 시간은 TimelineView 의 날짜뿐")
    }
}

// MARK: - ④ 배치

@Suite("아잉 탱크 맥 — 배치(순수)")
struct TankMacLayoutTests {
    @Test("구역 672×400 = 판 상자 476 + 14 + 상태 칸 182 · 판 442×374 가 상자 안 · 머리글 32 + 10")
    @MainActor
    func areaSplits() {
        #expect(TankMacLayout.areaSize == CGSize(width: 672, height: 400))
        #expect(TankMacLayout.boardBoxSize == CGSize(width: 476, height: 400))
        #expect(TankMacLayout.boardBoxSize.width + TankMacLayout.columnSpacing + TankMacLayout.statusWidth == TankMacLayout.areaSize.width)
        #expect(TankMacLayout.boardSize == CGSize(width: 442, height: 374))
        let o = TankMacLayout.boardOrigin
        #expect(o.x >= 0 && o.y >= 0 && o.x + 442 <= 476 && o.y + 374 <= 400)
        let card = CGRect(origin: TankCardLayout.origin, size: TankCardLayout.size)
        #expect(CGRect(origin: .zero, size: TankMacLayout.boardBoxSize).contains(card))
        for item in TankCardLayout.buttonRects(checkpoint: 16) { #expect(card.contains(item.rect), "\(item.button) 단추가 카드 밖이다") }
    }

    @Test("판 좌표 ↔ 점: 왕복이 1u 안에 맞고 · 칸 가운데가 칸 가운데로 · NaN · 무한 점에서 안 죽는다")
    @MainActor
    func unitsRoundTrip() {
        for (x, y) in [(512, 512), (5000, 7000), (13 * 1024 - 1, 11 * 1024 - 1)] {
            let p = TankMacLayout.point(x: Double(x), y: Double(y))
            let u = TankMacLayout.units(p)
            #expect(abs(u.x - x) <= 1 && abs(u.y - y) <= 1, "\((x, y)) → \(p) → \(u)")
        }
        let center = TankMacLayout.point(x: Double(TankConst.centerX(14)), y: Double(TankConst.centerY(14)))
        #expect(abs(center.x - (TankMacLayout.boardOrigin.x + 34 * 1.5)) < 0.01 && abs(center.y - (TankMacLayout.boardOrigin.y + 34 * 1.5)) < 0.01)
        _ = TankMacLayout.units(CGPoint(x: CGFloat.nan, y: CGFloat.infinity))
        _ = TankMacLayout.units(CGPoint(x: -CGFloat.infinity, y: 1e300))
    }
}

// MARK: - ⑤ 상태 칸 · 결과 글자

@Suite("아잉 탱크 맥 — 상태 칸 · 결과 글자")
struct TankMacHUDTests {
    @Test("상태 칸: 시작 카드는 고른 판의 동료 수 · 놀이 중 쓰러진 동료는 거짓 · 소개 동안 시간 0 · 30초 전 경고")
    func hudValues() {
        let ready = TankHUD.ready(stage: 5)
        #expect(ready.stage == 5 && ready.line == "방패는 옆에서" && ready.mates.count == 3 && ready.matesLeft == 3)
        var e = tkEngine(stage: 1)
        #expect(TankHUD(engine: e).mates == [true, true])
        e.tanks[1].alive = false
        #expect(TankHUD(engine: e).mates == [false, true] && TankHUD(engine: e).matesLeft == 1)
        e.stageTick = 600
        #expect(TankHUD(engine: e).stageDeciseconds == 100 && !TankHUD(engine: e).timeWarning)
        e.stageTick = TankConst.timeWarnFrom
        #expect(TankHUD(engine: e).timeWarning)
        var intro = TankEngine(seed: 1, startStage: 2)
        intro.start()
        intro.stageTick = 50
        #expect(TankHUD(engine: intro).stageDeciseconds == 0, "소개 동안 시간이 흐른다")
    }

    @Test("결과 글자: 깬 판 없음 · N번째 판까지 · 묶음 글자 · 신기록 / 다 깸 / 최고")
    func resultText() {
        #expect(TankResultText.title(score: 0) == "깬 판 없음")
        let s13 = TankConst.score(clearedStage: 13, groupTicks: 5_034)
        #expect(TankResultText.title(score: s13) == "13번째 판까지")
        #expect(TankResultText.groupLine(score: s13) == "11~13번째 1:23.9")
        #expect(TankResultText.subtitle(score: s13, bestAtStart: 0) == "11~13번째 1:23.9 · 신기록!")
        #expect(TankResultText.isRecord(score: s13, bestAtStart: 0))
        let best = TankConst.score(clearedStage: 15, groupTicks: 9_000)
        #expect(TankResultText.subtitle(score: s13, bestAtStart: best) == "11~13번째 1:23.9 · 최고 15번째 판")
        #expect(!TankResultText.isRecord(score: s13, bestAtStart: best))
        let all = TankConst.score(clearedStage: 20, groupTicks: 6_000)
        #expect(TankResultText.subtitle(score: all, bestAtStart: best).hasSuffix(" · 다 깼어요!"))
        #expect(TankResultText.subtitle(score: 0, bestAtStart: 0) == "포탄은 벽에 한 번 튕겨요")
        #expect(TankStartChoice.checkpointTitle(11) == "11번째 판부터" && TankStartChoice.fromStartTitle == "처음부터")
    }

    /// 12-08 세 기기 글 맞춤(아이폰 기준): 최고 0 = '최고 깬 판 없음'(전에 맥만 '최고 기록 없음') · 정지 카드 부제 '지금' 없음.
    /// 기준선: 최고가 있으면 판 · 시간 글이 나와 0 과 다르다 · 다른 게임 정지 부제는 그대로 '지금 그만두면 …'.
    @Test("세 기기 글: 상태 칸 최고 0 = '최고 깬 판 없음' · 탱크 정지 부제 = 아이폰 글")
    func iPhoneTextsOnMac() {
        #expect(TankSideInfo.bestLine(0) == "최고 깬 판 없음")
        let s13 = TankConst.score(clearedStage: 13, groupTicks: 5_034)
        #expect(TankSideInfo.bestLine(s13) == "최고 13번째 판 · " + TankScoreText.clock(deciseconds: TankConst.decode(score: s13).deciseconds))
        #expect(TankSideInfo.bestLine(s13) != TankSideInfo.bestLine(0))
        #expect(CheckMiniGameWindowView.pauseSubtitle(.tank) == "그만두면 여기까지 깬 판이 기록돼요")
        #expect(CheckMiniGameWindowView.pauseSubtitle(.timingBar) == "지금 그만두면 이번 판 점수는 기록되지 않아요")
    }
}

// MARK: - ⑥ 스토어(이어하기 자리 · 그룹 잠금)

/// 〔GGL v2〕 내 그룹이 게임을 막은 상태를 세운다(스위치 `features.team_game_blocks` + `team_mine.teams[].game_blocks` — 앱이 읽는 그 길).
@MainActor
func tkBlock(_ store: WorkTimerStore, _ keys: [String], switchOn: Bool = true) {
    if store.session == nil {
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    }
    store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off, features: .init(teamGameBlocks: switchOn))
    var team = GroupSummary(teamId: "t-soma", name: "소마", role: .owner)
    team.gameBlocks = GameBlockList(keys)
    store.groupState.list = GroupList(status: .ok, mode: .group, teams: [team], requestsOut: [])
}

@MainActor
private func tkStore(host: String, defaults: UserDefaults? = nil, userID: String = "00000000-0000-0000-0000-000000000002",
                     function: String = #function) -> WorkTimerStore {
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: V0367AllTimeURLProtocol.session()
    )
    let home = CheckTestScratch.directory("token-" + host, function: function)
    let tokens = TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-" + host, function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults ?? CheckTestScratch.defaults(host, function: function),
        tokenUsage: tokens
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    store.currentTeamID = URLProtocolStub.stubTeamID
    return store
}

@MainActor
@discardableResult
private func tkWait(_ timeout: Double = 30, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

@MainActor
@Suite("아잉 탱크 맥 — 스토어", .serialized)
struct TankMacStoreTests {
    @Test("이어하기 자리: 6 · 11 · 16 만 · 올라가기만 · 계정마다 · 로그아웃이 지운다 · 바뀌면 관찰 값이 오른다")
    func checkpointIsPerAccountAndMonotone() {
        let defaults = CheckTestScratch.defaults("tank-checkpoint.test")
        let store = tkStore(host: "tank-checkpoint.test", defaults: defaults)
        #expect(store.tankCheckpoint == 1)
        let r0 = store.tankCheckpointRevision
        store.noteTankCheckpoint(7)
        #expect(store.tankCheckpoint == 1 && store.tankCheckpointRevision == r0, "이어하기 자리가 아닌 7 을 받았다")
        store.noteTankCheckpoint(11)
        #expect(store.tankCheckpoint == 11 && store.tankCheckpointRevision > r0)
        store.noteTankCheckpoint(6)
        #expect(store.tankCheckpoint == 11, "열린 자리가 내려갔다")
        // 다른 계정(같은 맥)은 자기 자리.
        let other = tkStore(host: "tank-checkpoint.test", defaults: defaults, userID: "00000000-0000-0000-0000-000000000009")
        #expect(other.tankCheckpoint == 1, "다른 계정이 내 이어하기 자리를 본다")
        // 로그아웃이 그 계정 자리를 지운다(다시 로그인해도 1).
        store.signOut(notifyServer: false)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
        #expect(store.tankCheckpoint == 1, "로그아웃이 이어하기 자리를 안 지웠다")
        // 기준선: 로그아웃이 없으면 남는다(위 1 이 '처음부터 안 적힘'이 아니라는 증거).
        let keep = tkStore(host: "tank-checkpoint-keep.test")
        keep.noteTankCheckpoint(16)
        let again = tkStore(host: "tank-checkpoint-keep.test", defaults: keep.defaults)
        #expect(again.tankCheckpoint == 16)
    }

    @Test("그룹 막기(GGL v2): 그룹이 모든 게임을 막아도 혼자 하는 탱크는 판 표를 묻는다 · 'tank' 키는 탱크 1:1 몫으로 설정 칸에 선다")
    func groupDoesNotLockTank() {
        let store = tkStore(host: "tank-lock.test")
        tkBlock(store, [GameBlockKey.all])
        #expect(store.gameBlocks.any, "전제: 막힘 값이 섰다")
        store.requestMiniGameRoundToken(kind: .tank)
        #expect(store.miniGameRoundTokenInFlightKind == .tank, "그룹이 막았다고 탱크 판 표를 묻지 않았다")
        // 〔0.4.9〕 아잉 탱크 1:1 이 들어와 'tank' 는 고를 수 있는 키다(공용 코어 GroupGameBlocks · 두 폰 시험과 같음).
        #expect(GameBlockKey.name(MiniGameKind.tank.rawValue) == "아잉 탱크", "탱크 1:1 이 설정 칸에 없다")
        // 'tank' 하나만 막아도 막는 것은 같은 그룹 사람과의 1:1 뿐 — 혼자 하는 탱크는 판 표를 그대로 묻는다.
        let solo = tkStore(host: "tank-lock-solo.test")
        tkBlock(solo, [MiniGameKind.tank.rawValue])
        #expect(solo.gameBlocks.any, "전제: 탱크 1:1 막기가 섰다")
        solo.requestMiniGameRoundToken(kind: .tank)
        #expect(solo.miniGameRoundTokenInFlightKind == .tank, "탱크 1:1 막기가 혼자 하는 탱크까지 막았다")
    }

    @Test("점수 제출(대본 서버): 판 시작이 minigame_start_round(tank) · 끝난 판이 그 토큰으로 minigame_submit_score(tank, 점수) · 상한 넘으면 안 올림")
    func roundTokenAndSubmit() async throws {
        let host = "tank-token.test"
        V0367AllTimeURLProtocol.script(host, path: "/rest/v1/rpc/minigame_start_round", game: "tank",
                                       [.init(status: 200, body: #"{"status":"ok","token":"tok-tank-1"}"#)])
        V0367AllTimeURLProtocol.script(host, path: "/rest/v1/rpc/minigame_submit_score", game: "tank",
                                       [.init(status: 200, body: #"{"status":"ok","best_score":1299123,"plays":1,"improved":true}"#)])
        let store = tkStore(host: host)
        store.selectMiniGame(.tank)
        #expect(store.miniGameKind == .tank)
        store.beginMiniGameRound(kind: .tank)
        await tkWait { store.hasUsableMiniGameToken(for: .tank) }
        #expect(store.hasUsableMiniGameToken(for: .tank), "tank 토큰을 못 받았다")
        let starts = V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_start_round")
        #expect(starts.contains { $0.game == "tank" }, "판 시작 요청이 tank 가 아니다: \(starts.map(\.game))")

        // 화면이 내는 끝 점수 그대로(12번째 판 · 묶음 시간 877틱).
        let score = TankConst.score(clearedStage: 12, groupTicks: 877 * 6)
        #expect(score == 1_299_123 || score > 1_200_000, "전제: 점수 식")
        store.recordMiniGameScore(kind: .tank, score: score)
        await tkWait { !V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").isEmpty && !store.hasMiniGamePendingSubmit(for: .tank) }
        let submit = try #require(V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").first)
        let body = try #require(try JSONSerialization.jsonObject(with: Data(submit.body.utf8)) as? [String: Any])
        #expect(body["p_game"] as? String == "tank" && body["p_score"] as? Int == score && body["p_token"] as? String == "tok-tank-1",
                "제출 본문: \(submit.body)")
        #expect(store.miniGameBest(.tank) >= score)
        #expect(store.miniGameBest(.crossy) == 0, "탱크 최고가 다른 게임 칸에 섞였다")
        // 상한(2,099,999) 초과는 올리지 않는다(기준선: 바로 위 정직한 점수는 올라갔다).
        store.recordMiniGameScore(kind: .tank, score: TankConst.maxScore + 1)
        try? await Task.sleep(for: .milliseconds(120))
        #expect(V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").count == 1)
    }

    @Test("화면 → 허브 → 스토어: 화면 모델이 낸 끝 알림의 점수가 그대로 장부를 거쳐 한 번 올라간다")
    func screenScoreReachesTheServerOnce() async throws {
        let host = "tank-ledger.test"
        V0367AllTimeURLProtocol.script(host, path: "/rest/v1/rpc/minigame_start_round", game: "tank",
                                       [.init(status: 200, body: #"{"status":"ok","token":"tok-tank-ledger"}"#)])
        let store = tkStore(host: host)
        store.selectMiniGame(.tank)
        // 화면: 2번째 판까지 깨고 그만둔다.
        var e = tkEngine(stage: 3)
        e.cleared = 2
        e.clearGroupTicks = 1_800
        var screen = TS(engine: e)
        store.beginMiniGameRound(kind: .tank)
        await tkWait { store.hasUsableMiniGameToken(for: .tank) }
        store.beginMiniGameLiveRound(kind: .tank)
        var finished: [Int] = []
        for note in screen.interrupt() {
            if case .finished(let score) = note {
                finished.append(score)
                store.finishMiniGameLiveRound(kind: .tank, score: score)
            }
        }
        for note in screen.interrupt() { if case .finished(let score) = note { store.finishMiniGameLiveRound(kind: .tank, score: score) } }
        await tkWait { !V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").isEmpty }
        try? await Task.sleep(for: .milliseconds(120))
        let submits = V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score")
        #expect(finished == [e.score])
        #expect(submits.count == 1 && submits.first?.game == "tank", "제출 \(submits.count)번: \(submits.map(\.body))")
        #expect(submits.first?.body.contains("\"p_score\":\(e.score)") ?? false)
    }
}

// MARK: - ⑧ 그림 주입 · 폴백

@Suite("아잉 탱크 맥 — 그림(Storage 이름 · 주입 · 폴백)")
struct TankMacArtTests {
    /// 칸 크기의 단색 PNG 하나.
    static func png(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<width { for y in 0..<height { rep.setColor(NSColor(red: 0.54, green: 0.45, blue: 0.9, alpha: 1), atX: x, y: y) } }
        return rep.representation(using: .png, properties: [:])!
    }

    @Test("이름: v0.2 §3 표 33장 · 파일 '<이름>@2x.png' · Storage 'game-art/tank/<이름>@2x.png'")
    func names() {
        #expect(TankArt.Kind.allCases.count == 33)
        #expect(TankArt.Kind.hullMe.fileName() == "hull_me@2x.png")
        #expect(TankArt.Kind.shellEnemy.remotePath() == "tank/shell_en@2x.png")
        let art = TankArt(cacheDirectory: FileManager.default.temporaryDirectory, readsCache: false, usesNetwork: false,
                          projectURL: URL(string: "https://example.invalid")!)
        #expect(art.remoteURL(.floor).absoluteString == "https://example.invalid/storage/v1/object/public/game-art/tank/floor@2x.png")
        #expect(Set(TankArt.Kind.allCases.map(\.rawValue)).count == 33)
    }

    @Test("주입: 폴더에 있는 그림만 읽고 · 없는 칸은 벡터(nil) · 빈 폴더 = 전부 벡터 · 칸 비율이 틀린 그림은 버린다")
    func injectionAndFallback() throws {
        let dir = CheckTestScratch.directory("tank-art-inject")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.png(width: 68, height: 68).write(to: dir.appendingPathComponent("hull_me@2x.png"))
        try Self.png(width: 68, height: 68).write(to: dir.appendingPathComponent("block_solid.png"))
        try Self.png(width: 300, height: 20).write(to: dir.appendingPathComponent("hull_en@2x.png"))
        let sprites = TankArt.injected(dir).sprites()
        #expect(sprites[.hullMe] != nil, "@2x 이름을 못 읽는다")
        #expect(sprites[.blockSolid] != nil, "맨 이름(.png)을 못 읽는다")
        #expect(sprites[.hullEnemy] == nil, "비율이 틀린 그림을 받아들였다")
        #expect(sprites[.turretMe] == nil && sprites.loadedCount == 2)
        let empty = CheckTestScratch.directory("tank-art-empty")
        #expect(TankArt.injected(empty).sprites().loadedCount == 0)
        #expect(TankArt.injectedFromEnvironment([:]) == nil)
        #expect(TankArt.injectedFromEnvironment([TankArt.testDirectoryVariable: dir.path])?.sprites().loadedCount == 2)
    }

    @Test("받기 판정: 200 + 쓸 만한 그림 = 바꿈 · 200 + 못 쓰는 그림 = 그대로 · 404 = 지움 · 5xx = 그대로")
    func outcomes() {
        let good = Self.png(width: 68, height: 68)
        #expect(TankArt.outcome(status: 200, data: good, kind: .hullMe) == .replace)
        #expect(TankArt.outcome(status: 200, data: Data("<html>".utf8), kind: .hullMe) == .keep)
        #expect(TankArt.outcome(status: 404, data: Data(), kind: .hullMe) == .revert)
        #expect(TankArt.outcome(status: 503, data: good, kind: .hullMe) == .keep)
        #expect(TankArt.outcome(status: 304, data: Data(), kind: .hullMe) == .keep)
    }
}

// MARK: - ⑨ 렌더(여덟 상태 × 두 모드)

@MainActor
@Suite("아잉 탱크 맥 — 렌더(사람이 본다)", .serialized)
struct TankMacRenderTests {
    static var outputDirectory: URL {
        if let path = ProcessInfo.processInfo.environment["CHECK_TANK_RENDER_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots/tank-mac", isDirectory: true)
    }

    /// 그림 주입: `CHECK_TANK_ART_DIR` 이 있으면 그 폴더, 없으면 빈 임시 폴더(= 벡터 폴백).
    static var art: TankArt {
        TankArt.injectedFromEnvironment() ?? TankArt.injected(CheckTestScratch.directory("tank-art-none"))
    }

    /// `withMe: false` = 내 행이 없는 순위표(최고 0 · 오늘 기록 없음 — 12-08 '최고 깬 판 없음' 렌더).
    static func store(_ name: String, withMe: Bool = true) -> WorkTimerStore {
        let store = tkStore(host: "tank-render-\(name).test")
        store.isMiniGamePanelVisible = true
        store.miniGameKind = .tank
        let me = store.session?.userID ?? "me"
        let rows: [(String, String, Int, Int)] = [
            ("u1", "탱크왕", 17, 9_480), (me, "나야", 13, 5_034), ("u3", "포탄장인", 12, 4_400),
            ("u4", "지뢰요정", 9, 6_100), ("u5", "튕김", 6, 1_200), ("u6", "아잉아잉", 3, 3_000),
        ]
        store.miniGameBoard = rows.filter { withMe || $0.0 != me }.enumerated().map { i, row in
            MiniGameBoardEntry(userID: row.0, name: row.1, avatarURL: nil, bestScore: TankConst.score(clearedStage: row.2, groupTicks: row.3),
                               bestAt: Date(timeIntervalSince1970: 1_796_000_000 + Double(i) * 60), plays: i + 1)
        }
        store.miniGameBoardLoaded = true
        store.miniGameYesterdayWinner = MiniGameWinner(day: "2026-12-06", userID: "u9", name: "어제왕", avatarURL: nil,
                                                       score: TankConst.score(clearedStage: 18, groupTicks: 7_000), awarded: false)
        return store
    }

    /// 창 한 장(어두운 · 밝은 모드).
    static func window(_ store: WorkTimerStore, scheme: ColorScheme, pause: CheckMiniGameWindowView.PauseState = .none,
                       screen: TankScreen? = nil, ranks: Bool = false) -> some View {
        CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true, initialPause: pause,
                                previewTankScreen: screen, previewTankRanks: ranks)
            .background(CheckTheme.background)
            .environment(\.colorScheme, scheme)
    }

    /// 두 모드 나란히 한 장 + 각 모드 한 장씩.
    static func render<V: View>(_ name: String, _ make: (ColorScheme) -> V) throws -> (dark: NSBitmapImageRep, light: NSBitmapImageRep) {
        let size = MiniGameWindowLayout.contentSize
        var out: [NSBitmapImageRep] = []
        try TankArt.$testOverride.withValue(art) {
            for scheme in [ColorScheme.dark, .light] {
                let view = make(scheme).frame(width: size.width, height: size.height)
                let image = try #require(CheckRenderSettle.nsImage(view, scale: 2), "\(name) 를 못 그렸다")
                out.append(try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))))
            }
            let pair = HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 8) {
                    Text("어두운 모드").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.white)
                    make(.dark).frame(width: size.width, height: size.height)
                }
                VStack(spacing: 8) {
                    Text("밝은 모드").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.white)
                    make(.light).frame(width: size.width, height: size.height)
                }
            }
            .padding(20)
            .background(Color(white: 0.12))
            let both = try #require(CheckRenderSettle.bitmap(pair, scale: 2))
            let dir = outputDirectory
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try #require(both.representation(using: .png, properties: [:])).write(to: dir.appendingPathComponent("\(name).png"))
        }
        return (out[0], out[1])
    }

    /// 판 상자 안 한 점(pt) → 창 비트맵의 색(0~255).
    static func pixel(_ bitmap: NSBitmapImageRep, board p: CGPoint) -> (r: Int, g: Int, b: Int) {
        let origin = MiniGameWindowLayout.gameColumnOrigin
        let x = Int(((origin.x + p.x) * 2).rounded())
        let y = Int(((origin.y + MiniGameWindowLayout.headerHeight + MiniGameWindowLayout.headerSpacing + p.y) * 2).rounded())
        let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .black
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    /// 판 칸 하나의 가운데(판 상자 좌표).
    static func cellCenter(col: Int, row: Int) -> CGPoint {
        CGPoint(x: TankMacLayout.boardOrigin.x + (CGFloat(col) + 0.5) * TankMacLayout.cell,
                y: TankMacLayout.boardOrigin.y + (CGFloat(row) + 0.5) * TankMacLayout.cell)
    }

    /// 같은 굽기 길(ImageRenderer · 같은 색 공간)로 그 색 한 칸을 구워 읽은 값 — 렌더 색을 손으로 적은 hex 와 견주면
    /// 색 공간 변환만큼 어긋난다(어두운 바닥 #262B38 이 (61, 68, 81) 로 읽혔다). 견줄 기준도 같은 길로 만든다.
    static func swatch(_ hex: UInt32) -> (r: Int, g: Int, b: Int) {
        let color = Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        guard let bitmap = CheckRenderSettle.bitmap(color.frame(width: 8, height: 8), scale: 2),
              let c = bitmap.colorAt(x: 8, y: 8)?.usingColorSpace(.sRGB) else { return (-999, -999, -999) }
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    static func near(_ a: (r: Int, g: Int, b: Int), _ hex: UInt32, tolerance: Int = 14) -> Bool {
        let b = swatch(hex)
        return abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance
    }

    @Test("여덟 상태 × 두 모드를 render-mac 에 그린다 · 바닥 색이 모드마다 다르다(구성은 한 벌) · 크기가 창 그대로")
    func renderAllStates() throws {
        defer { MiniGameSpaceKey.remove() }
        let loaded = Self.art.sprites().loadedCount
        print("[탱크 렌더] 그림 \(loaded)/\(TankArt.Kind.allCases.count)장 — \(loaded == 0 ? "전부 벡터 폴백" : "주입 그림 사용") · 폴더 \(ProcessInfo.processInfo.environment[TankArt.testDirectoryVariable] ?? "(없음)")")
        let size = MiniGameWindowLayout.contentSize

        // 1 로비(시작 카드 · 6번째 판 자리 열림).
        let lobbyStore = Self.store("lobby")
        lobbyStore.noteTankCheckpoint(6)
        let lobby = try Self.render("01-lobby") { Self.window(lobbyStore, scheme: $0) }
        // 2 시작(판 소개).
        var intro = TankScreen(readyAt: 1)
        _ = intro.start(stage: 3, seed: 11, best: 0)
        for _ in 0..<6 { _ = intro.frame(dt: 0.05, frozen: false) }
        _ = try Self.render("02-start-intro") { Self.window(Self.store("intro"), scheme: $0, screen: intro) }
        // 3 놀이 중(5번째 판 — 방패 · 막대 · 포탄).
        var play = TS(engine: tkEngine(stage: 5, seed: 5))
        let me = play.engine.tanks[0]
        _ = play.keys(moveBits: TankInput.up, mineDelta: 0, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        for _ in 0..<12 { _ = play.frame(dt: 0.05, frozen: false) }
        _ = play.click(x: me.x - 3 * TankConst.cell, y: me.y - 5 * TankConst.cell, hit: nil, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        for _ in 0..<4 { _ = play.frame(dt: 0.05, frozen: false) }
        _ = play.click(x: me.x - 6 * TankConst.cell, y: me.y - 2 * TankConst.cell, hit: nil, checkpoint: 1, frozen: false, seed: 0, best: 0, blocked: false)
        for _ in 0..<3 { _ = play.frame(dt: 0.05, frozen: false) }
        let playing = try Self.render("03-playing") { Self.window(Self.store("play"), scheme: $0, screen: play) }
        // 4 지뢰 터짐(동료 옆에서 — 쓰러진 동료 · 펑).
        var boomEngine = tkEngine(stage: 4, seed: 4)
        let mate = boomEngine.tanks[1]
        boomEngine.mines.append(TankMine(id: 77, owner: 0, x: mate.x - TankConst.cell / 2, y: mate.y + TankConst.cell / 2, fuse: 1))
        var boom = TS(engine: boomEngine)
        for _ in 0..<4 { _ = boom.frame(dt: 0.05, frozen: false) }
        #expect(boom.effects.contains { $0.kind == .boom }, "전제: 펑이 없다")
        _ = try Self.render("04-mine-boom") { Self.window(Self.store("boom"), scheme: $0, screen: boom) }
        // 5 판 깸.
        var clearEngine = tkEngine(stage: 2, seed: 2)
        for slot in clearEngine.tanks.indices where slot > 0 { clearEngine.tanks[slot].alive = false }
        var cleared = TS(engine: clearEngine)
        for _ in 0..<6 { _ = cleared.frame(dt: 0.05, frozen: false) }
        #expect(cleared.phase == .cleared, "전제: 판 깸이 아니다(\(cleared.phase))")
        _ = try Self.render("05-stage-clear") { Self.window(Self.store("clear"), scheme: $0, screen: cleared) }
        // 6 결과(13번째 판까지 · 신기록).
        var resultEngine = tkEngine(stage: 14, seed: 14)
        resultEngine.cleared = 13
        resultEngine.clearGroupTicks = 5_034
        resultEngine.phase = .result
        let resultStore = Self.store("result")
        resultStore.noteTankCheckpoint(11)
        let result = TS(engine: resultEngine, bestAtStart: TankConst.score(clearedStage: 12, groupTicks: 4_000))
        _ = try Self.render("06-result") { Self.window(resultStore, scheme: $0, screen: result) }
        // 7 일시정지(놀이 중 판 위 정지 카드).
        _ = try Self.render("07-paused") { Self.window(Self.store("pause"), scheme: $0, pause: .paused, screen: play) }
        // 8 그룹이 모두 막아도(GGL v2) 탱크 로비는 그대로다 — 시작 카드 막힘 없음.
        let lockStore = Self.store("lock")
        lockStore.noteTankCheckpoint(6)   // 기준선(01 로비)과 같은 자리 — 다른 것은 그룹 막힘 하나뿐
        tkBlock(lockStore, [GameBlockKey.all])
        let locked = try Self.render("08-group-all-blocked") { Self.window(lockStore, scheme: $0) }
        // 9 순위 덮개(상태 칸 [순위 보기 ›]).
        _ = try Self.render("09-rank-sheet") { Self.window(Self.store("ranks"), scheme: $0, pause: .paused, screen: play, ranks: true) }
        // 10 끈끈이 바닥 · 동료 맞음(12-08 그림 — 끈끈이 바닥 · 맞음 효과 · 막대 벽이 한 화면에).
        var stickyEngine = tkEngine(stage: 5, seed: 5)
        let meCell = (stickyEngine.tanks[0].y / TankConst.cell) * TankConst.cols + stickyEngine.tanks[0].x / TankConst.cell
        for c in [meCell - 2, meCell - 3, meCell - 2 - TankConst.cols] where stickyEngine.cells.indices.contains(c) && stickyEngine.cells[c] == 0 {
            stickyEngine.sticky.append(TankSticky(cell: c, left: TankConst.stickyLife, owner: 1))
        }
        let target = stickyEngine.tanks[1]
        stickyEngine.shells.append(TankShell(id: 901, owner: 0, x: target.x - 700, y: target.y, vx: 85, vy: 0, maxBounces: 1, immuneTank: 0, immuneLeft: 6))
        var stickyHit = TS(engine: stickyEngine)
        for _ in 0..<12 where !stickyHit.effects.contains(where: { $0.kind == .enemyDown }) { _ = stickyHit.frame(dt: 0.05, frozen: false) }
        _ = stickyHit.frame(dt: 0.05, frozen: false)
        #expect(stickyHit.effects.contains { $0.kind == .enemyDown }, "전제: 맞음 효과가 없다: \(stickyHit.effects.map(\.kind))")
        #expect(!stickyHit.engine.sticky.isEmpty, "전제: 끈끈이 바닥이 없다")
        _ = try Self.render("10-sticky-hit") { Self.window(Self.store("sticky"), scheme: $0, screen: stickyHit) }
        // 11 로비 · 최고 0(내 기록 없음 — 상태 칸 '최고 깬 판 없음' · '오늘 기록 없음', 12-08 세 기기 글 맞춤).
        let freshStore = Self.store("fresh", withMe: false)
        #expect(freshStore.miniGameBest(.tank) == 0, "전제: 최고가 0 이 아니다")
        _ = try Self.render("11-lobby-best0") { Self.window(freshStore, scheme: $0) }

        for bitmap in [lobby.dark, lobby.light, playing.dark, locked.light] {
            #expect(bitmap.pixelsWide == Int(size.width) * 2 && bitmap.pixelsHigh == Int(size.height) * 2)
        }
        // 바닥(칸 (0,0) — 1 · 5번째 판 둘 다 바닥)이 모드마다 그 모드 색이다. 구성은 같아 같은 자리가 바닥이다.
        let floorPoint = Self.cellCenter(col: 0, row: 0)
        let darkFloor = Self.pixel(playing.dark, board: floorPoint)
        let lightFloor = Self.pixel(playing.light, board: floorPoint)
        print("[탱크 렌더] 바닥 어두운 \(darkFloor) (기준 \(Self.swatch(0x262B38))) · 밝은 \(lightFloor) (기준 \(Self.swatch(0xECE8F6)))")
        #expect(Self.near(darkFloor, 0x262B38), "어두운 모드 바닥이 남색이 아니다: \(darkFloor)")
        #expect(Self.near(lightFloor, 0xECE8F6, tolerance: 20), "밝은 모드 바닥이 라벤더 안개가 아니다: \(lightFloor)")
        // 안 깨지는 블록(5번째 판 (1,2) 'B')은 두 모드 다 블록 색이고 바닥 색이 아니다(구성 한 벌).
        let block = Self.cellCenter(col: 1, row: 2)
        #expect(!Self.near(Self.pixel(playing.dark, board: block), 0x262B38), "어두운 모드에서 블록 자리가 바닥이다")
        #expect(!Self.near(Self.pixel(playing.light, board: block), 0xECE8F6, tolerance: 20), "밝은 모드에서 블록 자리가 바닥이다")
        // 〔GGL v2〕 그룹이 모두 막아도 시작 카드 단추 자리가 막힘 없는 로비와 같다(v1 은 여기를 흐려 잠갔다 — 차이 > 60).
        let button = TankCardLayout.buttonRects(checkpoint: 6)[1].rect
        let at = CGPoint(x: button.midX, y: button.midY)
        let open = Self.pixel(lobby.dark, board: at)
        let shut = Self.pixel(locked.dark, board: at)
        #expect(abs(open.r - shut.r) + abs(open.g - shut.g) + abs(open.b - shut.b) < 30, "그룹 막힘으로 탱크 시작 카드가 잠겼다: \(open) \(shut)")
    }
}

// MARK: - ⑩ 12-07 까다로운 검토(mac-solo-review)가 고친 자리

@MainActor
@Suite("아잉 탱크 맥 — 12-07 검토")
struct TankMacReviewTests {
    @Test("순위 덮개: 3-2-1 중에 열어도 멈춘다 · 덮개가 뜬 동안 ESC 는 덮개를 닫는다 · 스페이스는 판에 안 간다")
    func rankSheetGate() {
        typealias G = TankRankSheetGate
        // 기준선: 3-2-1 은 '얼어 있음'이다 — 옛 규칙(`isPlaying && !isFrozen` 일 때만 멈춤)은 여기서 아무것도 안 했다.
        #expect(MiniGamePauseState.resuming(2).isFrozen)
        #expect(G.pauseOnOpen(isPlaying: true, pause: .resuming(2)) == .paused, "3-2-1 중에 연 덮개 뒤에서 판이 다시 돈다")
        #expect(G.pauseOnOpen(isPlaying: true, pause: .none) == .paused)
        #expect(G.pauseOnOpen(isPlaying: true, pause: .paused) == nil, "이미 멈춘 판의 정지 감시를 다시 건다")
        #expect(G.pauseOnOpen(isPlaying: false, pause: .none) == nil, "시작 · 결과 카드를 얼린다")
        #expect(G.escapeClosesSheet(showsSheet: true, belongsToGame: true))
        #expect(!G.escapeClosesSheet(showsSheet: true, belongsToGame: false), "남의 창으로 간 ESC 를 덮개가 훔친다")
        #expect(!G.escapeClosesSheet(showsSheet: false, belongsToGame: true), "덮개가 없는데 ESC 를 먹는다 — 정지가 죽는다")
        #expect(!G.spaceReachesBoard(showsSheet: true) && G.spaceReachesBoard(showsSheet: false))
    }

    @Test("순위 덮개 배선: ESC 는 덮개 닫기가 정지 판정보다 먼저 · 스페이스는 덮개를 본 뒤 지뢰 칸 · 열기는 applyPause")
    func rankSheetWiring() throws {
        let panel = tkSquash(tkStripComments(try tkSource("MiniGamePanel.swift")))
        let install = try #require(panel.range(of: "private func installSpaceKey()"))
        let escape = try #require(panel.range(of: "onEscape: { eventWindow in", range: install.upperBound..<panel.endIndex))
        let sheet = try #require(panel.range(of: "if TankRankSheetGate.escapeClosesSheet( showsSheet: showsTankRanks,", range: escape.upperBound..<panel.endIndex))
        let gate = try #require(panel.range(of: "guard let next = pauseState.escaped(", range: escape.upperBound..<panel.endIndex))
        #expect(sheet.lowerBound < gate.lowerBound, "ESC 가 덮개보다 정지 재개를 먼저 본다 — 덮개 뒤에서 3-2-1")
        let between = String(panel[sheet.lowerBound..<gate.lowerBound])
        #expect(between.contains("MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: CheckMiniGameWindowController.shared.currentWindow)"))
        #expect(between.contains("showsTankRanks = false return true"))
        #expect(panel.contains("guard TankRankSheetGate.spaceReachesBoard(showsSheet: showsTankRanks) else { return } input.tankMineCount &+= 1"))
    }

    @Test("누름 걸쇠: 같은 누름의 끌기는 클릭이 아니고 · 뗌이 사라져도 다음 누름(다른 점)은 클릭이다(기준선: 옛 Bool 걸쇠는 놓친다)")
    func pressLatchSurvivesALostMouseUp() throws {
        var latch = TankPressLatch()
        let a = CGPoint(x: 100, y: 80), b = CGPoint(x: 140, y: 60)
        // (#expect 안에서 mutating 을 부르면 매크로가 값을 복사한다 — 결과를 먼저 받는다.)
        let first = latch.changed(start: a)
        let drag1 = latch.changed(start: a), drag2 = latch.changed(start: a)
        #expect(first, "첫 누름이 클릭이 아니다")
        #expect(!drag1 && !drag2, "끌기가 클릭으로 센다 — 누르고 있으면 연사")
        latch.ended()
        let again = latch.changed(start: a)
        #expect(again, "뗀 뒤 같은 자리 새 누름이 클릭이 아니다")
        // 뗌(onEnded)이 안 온 채 다음 누름.
        let lostUp = latch.changed(start: b)
        #expect(lostUp, "뗌을 잃은 뒤 다음 누름이 사라졌다")
        // 기준선 — 12-07 전의 걸쇠(onEnded 만 푼다)는 같은 순서에서 둘째 누름을 놓친다.
        var old = false
        func oldChanged() -> Bool { if old { return false }; old = true; return true }
        #expect(oldChanged() && !oldChanged(), "기준선 전제")
        // 잎 뷰가 이 걸쇠를 쓴다(옛 Bool 이 남아 있지 않다).
        let leaf = tkSquash(tkStripComments(try tkSource("MiniGameTank.swift")))
        #expect(leaf.contains("let isNewPress = next.changed(start: value.startLocation)"))
        #expect(leaf.contains(".onEnded { _ in press.ended() }"))
        #expect(!leaf.contains("pressLatched"))
    }

    @Test("그림 칸: 비율 그대로 칸 안 가운데(늘리지 않는다) · 바닥만 판을 덮는다 · 판 그리기의 모든 그림이 이 길로 · 포탑 회전축 = 그림 가운데")
    func spriteFit() throws {
        let cell = CGRect(x: 10, y: 20, width: 34, height: 34)
        #expect(TankSpriteFit.fit(CGSize(width: 68, height: 68), in: cell) == cell)
        // 세로 2배(검사는 0.4~2.5 를 받는다) — 늘리면 34×34 로 찌그러진다.
        let tall = TankSpriteFit.fit(CGSize(width: 68, height: 136), in: cell)
        #expect(tall == CGRect(x: 18.5, y: 20, width: 17, height: 34), "\(tall)")
        let wide = TankSpriteFit.fit(CGSize(width: 90, height: 45), in: cell)
        #expect(abs(wide.width - 34) < 0.001 && abs(wide.height - 17) < 0.001 && abs(wide.midY - cell.midY) < 0.001, "\(wide)")
        let board = CGRect(x: 17, y: 13, width: 442, height: 374)
        let floor = TankSpriteFit.fill(CGSize(width: 800, height: 800), in: board)
        #expect(floor.width >= board.width && floor.height >= board.height && floor.contains(board), "바닥에 틈: \(floor)")
        #expect(abs(floor.width - floor.height) < 0.001, "바닥 비율이 바뀌었다: \(floor)")
        #expect(TankSpriteFit.fit(.zero, in: cell) == cell && TankSpriteFit.fill(.zero, in: cell) == cell)
        // 판 그리기의 그림은 모두 이 길로 간다(한 곳이라도 칸에 그대로 늘리면 그 그림만 찌그러진다).
        let painter = try tkSource("MiniGameTank.swift").split(separator: "\n").filter { $0.contains("draw(Image(nsImage:") }
        #expect(painter.count >= 15)
        for line in painter {
            #expect(line.contains("TankSpriteFit."), "칸에 그대로 늘려 그린다: \(line)")
        }
        #expect(painter.filter { $0.contains("TankSpriteFit.fill(") }.count == 1 && painter.contains { $0.contains("nsImage: floor") && $0.contains(".fill(") })
        let leaf = tkSquash(tkStripComments(try tkSource("MiniGameTank.swift")))
        #expect(!leaf.contains("TankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s * 0.66"), "포탑 그림을 가운데 밖에서 돌린다")
        #expect(leaf.components(separatedBy: "TankSpriteFit.fit(img.size, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))").count - 1 == 2,
                "차체 · 포탑 그림이 같은 가운데 칸이 아니다")
    }

    @Test("막힌 카드: 이어하기 자리가 열린 계정이 막히면 '지금은 할 수 없어요' 한 칸이 폭을 다 쓴다(기준선: 안 막히면 둘)")
    func blockedCardDrawsOneButton() {
        let open = TankCardLayout.drawnButtons(checkpoint: 6, blocked: false)
        #expect(open.count == 2 && open.map(\.button) == [.fromStart, .fromCheckpoint])
        let shut = TankCardLayout.drawnButtons(checkpoint: 6, blocked: true)
        #expect(shut.count == 1, "막힌 카드에 반 폭 단추 + 빈 칸이 남는다")
        #expect(shut.first?.rect.width == TankCardLayout.size.width - TankCardLayout.sidePadding * 2)
        // 판정 표는 그대로다(막힌 카드의 클릭은 판을 안 켠다 — `blocked`).
        #expect(TankCardLayout.buttonRects(checkpoint: 6).count == 2)
    }

    @Test("그림 캐시: 200 이 쓰고 다음 요청은 조건부 · 못 쓰는 200 · 다른 400 · 5xx 는 그대로 · 400 not_found · 404 는 지우고 벡터로")
    func artCacheCycle() throws {
        let dir = CheckTestScratch.directory("tank-art-cache")
        let art = TankArt(cacheDirectory: dir, readsCache: true, usesNetwork: false, projectURL: URL(string: "https://example.invalid")!)
        // 기준선: 아직 아무것도 없다 — 벡터 · 조건 없는 요청.
        #expect(art.image(.hullMe) == nil)
        #expect(art.conditionalRequest(.hullMe).value(forHTTPHeaderField: "If-None-Match") == nil)
        let good = TankMacArtTests.png(width: 68, height: 68)
        #expect(art.absorb(kind: .hullMe, status: 200, data: good, etag: "\"e1\"", lastModified: "Mon, 07 Dec 2026 00:00:00 GMT") == .replace)
        #expect(art.image(.hullMe) != nil, "받은 그림을 안 쓴다")
        let request = art.conditionalRequest(.hullMe)
        #expect(request.value(forHTTPHeaderField: "If-None-Match") == "\"e1\"")
        #expect(request.value(forHTTPHeaderField: "If-Modified-Since") == "Mon, 07 Dec 2026 00:00:00 GMT")
        #expect(request.url?.absoluteString == "https://example.invalid/storage/v1/object/public/game-art/tank/hull_me@2x.png")
        // 그대로 두는 셋 — 앞 그림이 남는다.
        #expect(art.absorb(kind: .hullMe, status: 200, data: TankMacArtTests.png(width: 300, height: 20)) == .keep)
        #expect(art.absorb(kind: .hullMe, status: 400, data: Data(#"{"statusCode":"400","error":"InvalidJWT"}"#.utf8)) == .keep)
        #expect(art.absorb(kind: .hullMe, status: 502, data: Data()) == .keep)
        #expect(art.image(.hullMe) != nil && FileManager.default.fileExists(atPath: art.cacheFile(.hullMe).path), "그대로 둘 응답에 캐시를 잃었다")
        // Storage 의 '없는 개체'(400 + not_found) — 지우고 벡터로.
        let notFound = Data(#"{"statusCode":"404","error":"not_found","message":"Object not found"}"#.utf8)
        #expect(art.absorb(kind: .hullMe, status: 400, data: notFound) == .revert)
        #expect(art.image(.hullMe) == nil, "지운 그림을 계속 그린다")
        #expect(!FileManager.default.fileExists(atPath: art.cacheFile(.hullMe).path))
        #expect(art.conditionalRequest(.hullMe).value(forHTTPHeaderField: "If-None-Match") == nil, "지운 그림의 ETag 로 304 를 받아 영영 못 받는다")
        // 404 도 같다.
        #expect(art.absorb(kind: .shellMe, status: 200, data: TankMacArtTests.png(width: 24, height: 24)) == .replace)
        #expect(art.image(.shellMe) != nil)
        #expect(art.absorb(kind: .shellMe, status: 404, data: Data()) == .revert)
        #expect(art.image(.shellMe) == nil)
        // 크기 하한 · 상한(16 · 4096px).
        #expect(!TankArt.isAcceptable(pixelWidth: 15, pixelHeight: 15, kind: .shellMe) && TankArt.isAcceptable(pixelWidth: 16, pixelHeight: 16, kind: .shellMe))
        #expect(!TankArt.isAcceptable(pixelWidth: 4097, pixelHeight: 4097, kind: .floor))
    }

    @Test("점수 제출 실패 → 재시도: 5xx 면 인편으로 남고 '올리는 중' · 백오프 뒤 같은 토큰으로 한 번 더 · 붙으면 안내가 사라진다")
    func submitFailureIsRetried() async throws {
        let host = "tank-submit-retry.test"
        V0367AllTimeURLProtocol.script(host, path: "/rest/v1/rpc/minigame_start_round", game: "tank",
                                       [.init(status: 200, body: #"{"status":"ok","token":"tok-tank-retry"}"#)])
        V0367AllTimeURLProtocol.script(host, path: "/rest/v1/rpc/minigame_submit_score", game: "tank",
                                       [.init(status: 503, body: #"{"message":"upstream"}"#),
                                        .init(status: 200, body: #"{"status":"ok","best_score":1100500,"plays":1,"improved":true}"#)])
        let store = tkStore(host: host)
        store.miniGamePendingRetryDelays = [0.2]
        store.selectMiniGame(.tank)
        store.beginMiniGameRound(kind: .tank)
        #expect(await tkWait { store.hasUsableMiniGameToken(for: .tank) }, "tank 토큰을 못 받았다")
        let score = TankConst.score(clearedStage: 11, groupTicks: 600)
        store.recordMiniGameScore(kind: .tank, score: score)
        // 첫 제출이 5xx — 버리지 않고 남긴다.
        #expect(await tkWait(5) { V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").count >= 1 })
        #expect(await tkWait(5) { store.miniGameSubmitNotice == MiniGameSubmitCopy.pending }, "실패한 제출을 말하지 않는다: \(store.miniGameSubmitNotice ?? "nil")")
        // 백오프 뒤 다시 — 같은 토큰 · 같은 점수.
        #expect(await tkWait(10) { !store.hasMiniGamePendingSubmit(for: .tank) && store.miniGameSubmitNotice == nil },
                "다시 보내 붙지 않았다: \(store.miniGameSubmitNotice ?? "nil")")
        let submits = V0367AllTimeURLProtocol.calls(host, path: "/rest/v1/rpc/minigame_submit_score").filter { $0.game == "tank" }
        #expect(submits.count == 2, "제출 \(submits.count)번")
        for call in submits {
            let body = try #require(try JSONSerialization.jsonObject(with: Data(call.body.utf8)) as? [String: Any])
            #expect(body["p_token"] as? String == "tok-tank-retry" && body["p_score"] as? Int == score, "\(call.body)")
        }
        #expect(store.miniGameBest(.tank) >= score)
    }
}
