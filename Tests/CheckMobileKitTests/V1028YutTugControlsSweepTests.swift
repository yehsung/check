@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 〔12-21 · 손가락 길 훑기〕 폰 탱크 1:1 이 안 움직인 고장(이동 막대 누름이 코어에 닿지 않음)과 같은 종류가 다른 게임에도 있는지 본다 —
// "판 화면 손짓이 부르는 닫힘"을 그대로 따라 **앱의 진짜 스토어**(`GamesStore.context.yut` · `.tug`)를 부르고, 게임 상태가 사람이 기대한 대로 바뀌는지 잰다.
// (실제 손가락 터치 한 판은 `ios/UITests/AingCheckGamesControlsTouchTests.swift` — 이 묶음은 맥에서 화면 없이 도는 같은 길이다.)
//
// 윷놀이(`GamesYutTableView`) 닫힘:
//   · [윷 던지기] → `Task { await yut.throwSticks() }`(내 차례 · 던질 단계에서만 켜진 단추)
//   · 말 누름 → `GamesYutTapRule.tap(move, picked:)` — 첫 누름은 길만(.show), 같은 말 다시 = 옮김(.move) → `Task { await store.yut.choose(move) }`
//   · 고른 결과 = 쓸 수 있는 첫 결과(결과 알약을 누르면 그 결과)
// 줄다리기(`GamesTugMatchView`) 닫힘: [당기기] 닿는 순간 → `live`(판 중 · 판정 기다림 아님)일 때만 `_ = store.tug.press()`.

@MainActor
private enum YTRetention { static var harnesses: [GamesHarness] = [] }

/// 고정 씨앗 굴림(같은 판이 늘 같게).
private final class YTRoll {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed }
    func next(_ n: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(n))
    }
}

@MainActor
@Suite("윷놀이 · 줄다리기 폰 조작 — 판 화면 닫힘 그대로 한 판 끝까지(12-21 훑기)", .serialized)
struct V1028YutTugControlsSweepTests {
    @Test("윷 연습: 던지기 → 결과 고르기 → 말 두 번 누르기(길 → 옮김)로 컴퓨터와 한 판 끝까지 — 누를 때마다 내 말이 실제로 간다", arguments: [7, 21])
    func yutPracticeFullGame(seed: Int) async throws {
        let harness = GamesHarness(label: "yut-sweep-\(seed)")
        YTRetention.harnesses.append(harness)
        let yut = harness.games.yut
        let roll = YTRoll(UInt64(seed))
        yut.practiceRoll = { roll.next(16) }
        yut.practiceDelaySeconds = 3_600   // 컴퓨터는 시험이 한 걸음씩 둔다(작업 고리 없이)
        yut.startPractice()
        var throwsDone = 0
        var movesDone = 0
        var chipPicks = 0
        var botSteps = 0
        for _ in 0..<4_000 {
            guard let table = yut.table else { Issue.record("연습판이 없다"); return }
            if table.isFinished { break }
            let game = table.game
            if !table.isMyTurn {
                botSteps += 1
                _ = yut.practiceBotStep()
                continue
            }
            switch game.phase {
            case .throwing:
                let before = game
                await yut.throwSticks()
                throwsDone += 1
                let after = try #require(yut.table).game
                #expect(after != before, "[윷 던지기] 를 눌렀는데 판이 안 바뀌었다: \(before.phase) \(before.pending)")
            case .moving:
                let usable = table.legal.map(\.result)
                // 결과 알약: 둘 이상이면 짝수 번째 수에서 마지막 알약을 누른다(그 결과로 고른다), 아니면 쓸 수 있는 첫 결과.
                var selected = game.pending.first { usable.contains($0) }
                let distinct = Array(Set(game.pending.filter { usable.contains($0) }))
                if distinct.count > 1, movesDone % 2 == 0, let last = game.pending.last(where: { usable.contains($0) }) {
                    selected = last
                    chipPicks += 1
                }
                let moves = table.legal.filter { $0.result == selected }
                let move = try #require(moves.first, "고른 결과(\(String(describing: selected)))로 둘 수가 없다")
                // 첫 누름: 길만 보인다(옮기지 않는다).
                #expect(GamesYutTapRule.tap(move, picked: nil) == .show(move))
                // 같은 말 다시: 옮긴다.
                guard case .move(let chosen) = GamesYutTapRule.tap(move, picked: move) else {
                    Issue.record("같은 말을 다시 눌렀는데 옮기기가 아니다")
                    return
                }
                let mySide = table.mySide ?? 0
                let before = game.pieces[mySide][move.piece].pos
                await yut.choose(chosen)
                movesDone += 1
                let after = try #require(yut.table).game
                #expect(after.pieces[mySide][move.piece].pos != before || after.pieces[mySide][move.piece].isOut,
                        "말을 두 번 눌렀는데 그 말이 안 갔다: \(before) → \(after.pieces[mySide][move.piece].pos)")
            case .finished:
                break
            }
        }
        let table = try #require(yut.table)
        #expect(table.isFinished, "4000 수 안에 판이 안 끝났다(던지기 \(throwsDone) · 옮기기 \(movesDone) · 컴퓨터 \(botSteps))")
        #expect(throwsDone > 5 && movesDone > 5, "내 조작이 거의 안 먹었다(던지기 \(throwsDone) · 옮기기 \(movesDone))")
        print("[윷 연습 닫힘 길 · 씨앗 \(seed)] 던지기 \(throwsDone) · 옮기기 \(movesDone) · 결과 고르기 \(chipPicks) · 컴퓨터 \(botSteps) · 이긴 편 \(String(describing: table.game.winnerSide))")
    }

    /// 말 누름의 **뜻**(잡기 · 업기 · 빽도 · '나는' 참먹이 · 고르기 바꾸기)은 값 시험 `V1029YutStackTapRuleTests` 가 잰다(12-22 검토 ② —
    /// 예전 이 자리의 글자 시험은 빠진 조건 `isOnBoard(picked.to)` 을 그대로 박아 두어 고침을 막았다).
    /// 여기서는 판 화면(iOS 전용 · `#if os(iOS)` — 맥 스위트가 손짓을 못 돌린다)이 그 한 곳을 부르는 **배선**만 지킨다(주석은 걷고 본다).
    @Test("윷 판 화면 배선: 말 누름 → 누른 점이 도착 고리 안인가 → GamesYutTapRule.stackTap → 옮김(confirm) · 고르기(handle)")
    func yutStackTapWiring() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesYutMatch.swift").filter { !$0.isWhitespace }
        #expect(match.contains("onTapStack:tap(stack:inRing:)"), "말판 누름이 tap(stack:inRing:) 로 안 간다")
        #expect(match.contains("GamesYutTapRule.stackTap(stackPos:stack.pos,stackSide:stack.side,turnSide:game.turnSide,picked:picked,"),
                "말 누름이 GamesYutTapRule.stackTap 한 곳을 안 부른다")
        #expect(match.contains("case.confirm:confirm()") && match.contains("case.pick(letoutcome):handle(outcome)"),
                "stackTap 결과가 옮김 · 고르기로 안 이어진다")
        let board = try IntegrationContractTests.code("Sources/CheckCore/GamesYutBoard.swift").filter { !$0.isWhitespace }
        #expect(board.contains("onTapStack(stack,picked.map{g.ringContains(location,move:$0)})"), "말판이 누른 점의 고리 안 여부를 안 넘긴다")
    }

    @Test("줄다리기 연습: 3-2-1 동안은 [당기기]가 꺼져 있고(누름 0) · 판 중 박자마다 누르면 다 들어가 줄이 내 쪽으로 · 세 판 두 판 끝까지")
    func tugPracticeFullMatch() async throws {
        let harness = GamesHarness(label: "tug-sweep")
        YTRetention.harnesses.append(harness)
        let tug = harness.games.tug
        var up = 10_000.0
        tug.uptime = { up }
        tug.loopStepSeconds = 3_600   // 판 루프는 시험이 한 걸음씩(`tick`)
        tug.practiceSeed = { 0x5EED }
        tug.startPractice()

        /// 판 화면의 [당기기] 닫힘 그대로: 닿는 순간 `live` 일 때만 누른다.
        func fingerDown() -> Bool {
            let shot = tug.snapshot(at: tug.uptime())
            let live = shot.screen == .playing && !shot.waitingForResult
            return live ? tug.press() : false
        }

        #expect(tug.snapshot(at: up).screen == .countdown)
        #expect(!fingerDown(), "3-2-1 동안 [당기기]가 누름을 받았다")
        var accepted = 0
        var sawMyPull = false
        var rounds = 0
        for _ in 0..<5 {
            guard let match = tug.match, !match.isFinished, let start = tug.startUptime else { break }
            rounds += 1
            // 판 시작까지 간다(3-2-1 · 판 사이 쉼).
            up = max(up, start)
            tug.tick()
            #expect(tug.snapshot(at: up).screen == .playing, "판 시작 시각인데 판이 아니다")
            // 박자마다(박자 시각 + 20ms) 한 번 톡 — 사람이 박자에 맞춰 누른 것.
            for beat in TugRules.beatTimes {
                up = start + Double(beat + 20) / 1000
                if fingerDown() { accepted += 1 }
                tug.tick()
                if tug.snapshot(at: up).position > 0 { sawMyPull = true }
                if tug.match?.roundNo != match.roundNo || tug.match?.isFinished == true { break }
            }
            // 판 끝(20초)까지 흘려 판정.
            if tug.match?.roundNo == match.roundNo, tug.match?.isFinished == false {
                up = start + Double(TugRules.durationMs) / 1000 + 0.1
                tug.tick()
            }
        }
        let match = try #require(tug.match)
        #expect(match.isFinished, "세 판 두 판이 안 끝났다(판 \(rounds) · 결과 \(match.roundResults))")
        #expect(accepted >= 30, "박자마다 눌렀는데 받은 누름이 \(accepted) 뿐이다")
        #expect(sawMyPull, "박자에 맞춰 눌렀는데 줄이 한 번도 내 쪽으로 안 왔다")
        #expect(match.outcome == .win, "박자마다 다 맞췄는데 연습 컴퓨터(보통)에게 졌다: \(match.roundResults)")
        print("[줄다리기 연습 닫힘 길] 판 \(rounds) · 받은 누름 \(accepted) · 결과 \(match.roundResults) → \(String(describing: match.outcome))")
    }
}
