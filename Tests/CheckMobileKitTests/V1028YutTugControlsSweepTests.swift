@testable import CheckCore
import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

// 〔12-21 · 손가락 길 훑기〕 폰 탱크 1:1 이 안 움직인 고장(이동 막대 누름이 코어에 닿지 않음)과 같은 종류가 다른 게임에도 있는지 본다 —
// "판 화면 손짓이 부르는 닫힘"을 그대로 따라 **앱의 진짜 스토어**(`GamesStore.context.yut` · `.tug`)를 부르고, 게임 상태가 사람이 기대한 대로 바뀌는지 잰다.
// (실제 손가락 터치 한 판은 `ios/UITests/AingCheckGamesControlsTouchTests.swift` — 이 묶음은 맥에서 화면 없이 도는 같은 길이다.)
//
// 윷놀이(`GamesYutTableView`) 닫힘:
//   · [윷 던지기] → `Task { await yut.throwSticks() }`(내 차례 · 던질 단계에서만 켜진 단추)
//   · 말판 누름 → `GamesYutPickRule.tap` — 말 = 고르기(.pick), 잔상 = 옮김(.move) → `Task { await store.yut.choose(move) }`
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
    @Test("윷 연습: 던지기 → 말 누르기 → 갈 곳(잔상) 누르기로 컴퓨터와 한 판 끝까지 — 누를 때마다 내 말이 실제로 간다", arguments: [7, 21])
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
                // 고를 수 있는 말을 돌아가며 누르고, 보이는 잔상 가운데 하나를 누른다(짝수 번째 수는 마지막 잔상 — 나온 순서와 다르게).
                let legal = table.legal
                let sources = GamesYutPickRule.sources(legal: legal, in: game)
                let source = try #require(sources.sorted().dropFirst(movesDone % sources.count).first)
                let g = GamesYutGeometry(side: 360)
                func press(_ foot: CGPoint, picked: Int?) -> GamesYutPickRule.Tap {
                    GamesYutPickRule.tap(at: g.pieceCenter(foot), picked: picked, sources: sources,
                                         targets: GamesYutPickRule.targets(from: picked, legal: legal, in: game, geometry: g), geometry: g)
                }
                #expect(press(GamesYutPickRule.foot(of: source, geometry: g), picked: nil) == .pick(source))
                let targets = GamesYutPickRule.targets(from: source, legal: legal, in: game, geometry: g)
                let target = try #require(movesDone % 2 == 0 ? targets.last : targets.first, "고른 말이 갈 곳이 없다")
                guard case .move(let chosen) = press(target.foot, picked: source) else {
                    Issue.record("잔상을 눌렀는데 옮기기가 아니다: \(target)")
                    return
                }
                let move = chosen
                if chosen.result != game.pending.first { chipPicks += 1 }
                let mySide = table.mySide ?? 0
                let before = game.pieces[mySide][move.piece].pos
                await yut.choose(chosen)
                movesDone += 1
                let after = try #require(yut.table).game
                #expect(after.pieces[mySide][move.piece].pos != before || after.pieces[mySide][move.piece].isOut,
                        "잔상을 눌렀는데 그 말이 안 갔다: \(before) → \(after.pieces[mySide][move.piece].pos)")
            case .finished:
                break
            }
        }
        let table = try #require(yut.table)
        #expect(table.isFinished, "4000 수 안에 판이 안 끝났다(던지기 \(throwsDone) · 옮기기 \(movesDone) · 컴퓨터 \(botSteps))")
        #expect(throwsDone > 5 && movesDone > 5, "내 조작이 거의 안 먹었다(던지기 \(throwsDone) · 옮기기 \(movesDone))")
        print("[윷 연습 닫힘 길 · 씨앗 \(seed)] 던지기 \(throwsDone) · 옮기기 \(movesDone) · 결과 고르기 \(chipPicks) · 컴퓨터 \(botSteps) · 이긴 편 \(String(describing: table.game.winnerSide))")
    }

    /// 누름의 **뜻**은 값 시험 `V1030YutPickRuleTests` 가 잰다. 여기서는 판 화면(iOS 전용 — 맥 스위트가 손짓을 못 돌린다)의 **배선**만 지킨다.
    @Test("윷 판 화면 배선: 말판 누름 → GamesYutPickRule.tap → act → 스토어 옮기기")
    func yutPickWiring() throws {
        let match = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesYutMatch.swift").filter { !$0.isWhitespace }
        #expect(match.contains("onAct:act)"), "말판 누름이 act 로 안 간다")
        #expect(match.contains("case.move(letmove):picked=nilTask{awaitstore.yut.choose(move)}"), "잔상 누름이 스토어로 안 간다")
        #expect(match.contains("legal:!ready||throwing||table.isFinished?[]:moves"), "움직이는 동안에도 누름을 받는다")
        let board = try IntegrationContractTests.code("Sources/CheckCore/GamesYutBoard.swift").filter { !$0.isWhitespace }
        #expect(board.contains("onAct(GamesYutPickRule.tap(at:location,picked:pick,sources:sources,targets:targets,geometry:g))"))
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
