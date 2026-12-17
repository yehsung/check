@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

// 아이폰 1.0.27 · 12-18 — 오래 끊긴 뒤 사라진 미니게임 점수. 맥 짝은 `Tests/checkTests/V0409MiniGameOfflineSubmitTests.swift`(규칙 시험도 그쪽).
//
// 규칙은 코어 한 벌이다(`MiniGamePendingSubmit.deadline` · `ageOut(at:)` · `noteNetworkFailure` · `MiniGameSubmitText.dayPassed`):
//  · 인편의 수명 = 판이 끝난 KST 날의 끝(자정) · 30분을 넘긴 것은 토큰뿐이라 토큰만 버리고 새 토큰으로 올린다.
//  · `token_expired` 도 한 번은 되살린다 · 자정을 넘긴 인편은 버리고 한 줄을 한 번 말한다.
//  · 망이 돌아오면(`MobileAppModel.networkDidReturn`) 백오프를 풀고 바로 민다 — 앱 복귀와 같은 방아쇠다.
//
// ⚠️ 하네스 시계는 안 흐른다. 시간은 `clock.advance` 로만 흐르고, 백오프 타이머는 `hub.sleep` 을 문 앞에 세워 멈춘다(실제로 기다리지 않는다).

@Suite("폰 제출 인편 — 오래 끊긴 뒤")
@MainActor
struct GamesMiniGameOfflineSubmitTests {
    private static let ok = #"{"status":"ok","best_score":55,"plays":4,"improved":true}"#

    private func configure(_ harness: GamesHarness) {
        harness.server.setDefault("minigame_board", json: "[]")
        harness.server.setDefault("minigame_yesterday_winner", json: "[]")
        harness.server.setDefault("/rest/v1/profiles", json: #"[{"minigame_public":true}]"#)
        harness.server.setDefault("minigame_submit_score", json: Self.ok)
    }

    private func submits(_ harness: GamesHarness) -> [String] {
        harness.server.requests("minigame_submit_score").map(\.bodyText)
    }

    /// 백오프 타이머를 문 앞에 세워 둔다(실제로 기다리지 않고, 돌아오지도 않는다). 기다리라고 한 초를 적는다.
    private func parkTimers(_ harness: GamesHarness) -> (gate: BaseGate, delays: BaseLockedBox<[TimeInterval]>) {
        let gate = BaseGate()
        let delays = BaseLockedBox<[TimeInterval]>([])
        harness.hub.sleep = { seconds in
            delays.mutate { $0.append(seconds) }
            await gate.wait()
        }
        return (gate, delays)
    }

    /// 하네스 시계(2026-09-17 14:05 KST 에서 출발)를 그날의 KST 시각으로 옮긴다.
    private func moveClock(_ harness: GamesHarness, toKSTHour hour: Int, minute: Int, dayOffset: Int = 0) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let target = calendar.date(from: DateComponents(year: 2026, month: 9, day: 17 + dayOffset, hour: hour, minute: minute))!
        harness.clock.advance(target.timeIntervalSince(harness.clock.now))
    }

    @Test("① 4시간 끊긴 뒤 같은 KST 날에 망이 돌아오면 늙은 토큰을 버리고 새 토큰으로 올라간다 — 그 사이엔 두드리지 않는다")
    func aFourHourOutageStillUploadsTheSameDay() async throws {
        let harness = GamesHarness(label: "offline-4h")
        configure(harness)
        harness.server.enqueue("minigame_submit_score") { _ in .networkFailure() }
        let tokens = gamesServeRoundTokens(harness, prefix: "tok-4h")
        let (gate, delays) = parkTimers(harness)
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-4h-1" })
        harness.hub.recordScore(kind: .flappy, score: 13)
        #expect(await baseWaitUntil { submits(harness).count == 1 && delays.get().count == 1 }, "전제: 첫 제출이 망 실패로 백오프에 들어갔다")
        #expect(delays.get() == [2])
        #expect(harness.hub.pendingSubmit?.attempts == 1)

        harness.clock.advance(4 * 60 * 60)
        await harness.barrier()
        #expect(submits(harness).count == 1 && tokens.get() == ["tok-4h-1"], "망이 돌아오기 전에 두드렸다")
        harness.model.networkDidReturn()
        #expect(harness.hub.pendingSubmit?.token == nil, "30분 넘은 토큰을 그대로 들고 있다")
        #expect(await baseWaitUntil { submits(harness).count == 2 }, "망이 돌아왔는데 인편을 안 밀었다")
        #expect(submits(harness)[1].contains("tok-4h-2") && submits(harness)[1].contains(#""p_score":13"#), "\(submits(harness))")
        #expect(await baseWaitUntil { harness.hub.pendingSubmit == nil }, "올라갔는데 인편이 남았다")
        #expect(harness.hub.submitNotice == nil)
        #expect(harness.violations.isEmpty, "\(harness.violations)")
        gate.open()
        await harness.tearDown()
    }

    @Test("② 23:50 에 끝난 판이 00:10 에야 닿으면 버리고, 다음에 화면을 열 때 한 줄을 한 번만 말한다")
    func aRoundThatEndedBeforeMidnightIsDroppedAfterIt() async throws {
        let harness = GamesHarness(label: "offline-midnight")
        configure(harness)
        harness.server.setDefault("minigame_submit_score") { _ in .networkFailure() }
        let tokens = gamesServeRoundTokens(harness, prefix: "tok-mid")
        let (gate, _) = parkTimers(harness)
        moveClock(harness, toKSTHour: 23, minute: 50)
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-mid-1" })
        harness.hub.recordScore(kind: .flappy, score: 21)
        #expect(await baseWaitUntil { submits(harness).count == 1 })
        await harness.barrier()
        harness.hub.closeScreen(.flappy)

        moveClock(harness, toKSTHour: 0, minute: 10, dayOffset: 1)
        harness.model.networkDidReturn()
        #expect(harness.hub.pendingSubmits.isEmpty, "자정을 넘긴 판을 남겼다 — 다른 날 순위표에 들어간다")
        await harness.barrier()
        #expect(submits(harness).count == 1 && tokens.get() == ["tok-mid-1"], "버린 판으로 서버를 두드렸다")
        #expect(harness.storage.defaults.bool(forKey: GamesMiniGameHub.lostNoticeKey(userID: GamesHarness.userID)), "표식을 안 남겼다")
        harness.hub.openScreen(.flappy)
        #expect(harness.hub.submitNotice == GamesMiniGameText.submitDayPassed, "화면을 열었는데 잃은 판을 말하지 않았다")
        #expect(harness.hub.submitNotice == MiniGameSubmitText.dayPassed, "맥과 다른 글자다")
        harness.hub.closeScreen(.flappy)
        harness.hub.openScreen(.flappy)
        #expect(harness.hub.submitNotice == nil, "같은 일을 두 번 말했다")
        gate.open()
        await harness.tearDown()
    }

    @Test("③ `token_expired` 는 한 번 되살려 새 토큰으로 올린다(예전에는 지웠다)")
    func aTokenExpiredRefusalIsRecoveredOnce() async throws {
        let harness = GamesHarness(label: "offline-expired")
        configure(harness)
        harness.server.enqueue("minigame_submit_score") { _ in .json(#"{"status":"token_expired"}"#) }
        _ = gamesServeRoundTokens(harness, prefix: "tok-exp")
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-exp-1" })
        harness.hub.recordScore(kind: .flappy, score: 13)
        #expect(await baseWaitUntil { submits(harness).count == 2 }, "token_expired 에 점수를 버렸다: \(submits(harness))")
        #expect(submits(harness)[0].contains("tok-exp-1"))
        #expect(submits(harness)[1].contains("tok-exp-2") && submits(harness)[1].contains(#""p_score":13"#), "\(submits(harness))")
        #expect(await baseWaitUntil { harness.hub.pendingSubmit == nil })
        #expect(harness.hub.submitNotice == nil, "올라갔는데 문구가 남았다")
        await harness.tearDown()
    }

    @Test("④ 오래 끊긴 동안에도 인편이 든 게임의 `start_round` 는 나가지 않는다 · 토큰이 늙으면 인편 자신의 요청 하나만 나간다")
    func theInvariantHoldsThroughALongOutage() async throws {
        let harness = GamesHarness(label: "offline-invariant")
        configure(harness)
        harness.server.setDefault("minigame_submit_score") { _ in .networkFailure() }
        let tokens = gamesServeRoundTokens(harness, prefix: "tok-inv")
        let (gate, _) = parkTimers(harness)
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-inv-1" })
        harness.hub.recordScore(kind: .flappy, score: 3)
        #expect(await baseWaitUntil { submits(harness).count == 1 })
        await harness.barrier()

        // 10분 — 토큰은 아직 산다. 방아쇠를 전부 당긴다(선발급 · 판 시작 · 망 돌아옴 · 앱 복귀).
        harness.clock.advance(10 * 60)
        harness.hub.prefetchRoundToken(kind: .flappy)
        harness.hub.beginRound(kind: .flappy)
        harness.model.networkDidReturn()
        harness.model.sceneDidEnterBackground()
        harness.model.sceneDidBecomeActive()
        await harness.barrier()
        await harness.barrier()
        #expect(tokens.get() == ["tok-inv-1"], "인편의 토큰을 자기 손으로 죽였다: \(tokens.get())")
        #expect(harness.hub.pendingSubmit?.token == "tok-inv-1")

        // 40분 — 토큰이 늙었다. 방아쇠를 다 당겨도 나가는 것은 인편 자신의 토큰 요청 하나이고, 그 토큰은 인편이 받는다.
        harness.clock.advance(30 * 60)
        harness.hub.prefetchRoundToken(kind: .flappy)
        harness.hub.beginRound(kind: .flappy)
        harness.model.networkDidReturn()
        harness.model.sceneDidEnterBackground()
        harness.model.sceneDidBecomeActive()
        #expect(await baseWaitUntil { harness.hub.pendingSubmit?.token == "tok-inv-2" }, "늙은 토큰의 인편이 새 토큰을 못 받았다: \(tokens.get())")
        await harness.barrier()
        await harness.barrier()
        #expect(tokens.get() == ["tok-inv-1", "tok-inv-2"], "토큰 요청이 하나보다 많이 나갔다: \(tokens.get())")
        #expect(harness.hub.roundToken == nil, "인편이 받을 토큰이 살아 있는 판 칸으로 갔다")
        #expect(submits(harness).last?.contains("tok-inv-2") == true, "새 토큰으로 안 보냈다")
        gate.open()
        await harness.tearDown()
    }

    @Test("⑤ 끊긴 채 끝난 판(토큰도 못 받았다)은 앱을 껐다 켜도 남아 같은 날 올라간다")
    func thePendingSurvivesARestart() async throws {
        let first = GamesHarness(label: "offline-restart-1")
        configure(first)
        first.server.setDefault("minigame_start_round") { _ in .networkFailure() }
        let (gate, _) = parkTimers(first)
        await first.signIn()
        first.hub.openScreen(.flappy)
        first.hub.recordScore(kind: .flappy, score: 21)
        #expect(first.hub.pendingSubmit?.token == nil, "전제: 토큰 없이 끝난 판")
        #expect(await baseWaitUntil { (first.hub.pendingSubmit?.attempts ?? 0) >= 1 }, "토큰 요청 실패가 백오프에 안 들어갔다")
        await first.barrier()
        let saved = try #require(first.storage.defaults.data(forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID)),
                                 "인편이 디스크에 없다 — 종료가 점수를 삼킨다")
        gate.open()
        await first.tearDown()

        // 3시간 뒤 같은 계정으로 다시 켰다.
        let second = GamesHarness(label: "offline-restart-2")
        configure(second)
        second.clock.advance(3 * 60 * 60)
        second.storage.defaults.set(saved, forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID))
        _ = gamesServeRoundTokens(second, prefix: "tok-back")
        await second.signIn()
        #expect(await baseWaitUntil { submits(second).count == 1 }, "다시 켰는데 남은 점수를 안 올렸다")
        #expect(submits(second)[0].contains("tok-back-1") && submits(second)[0].contains(#""p_score":21"#), "\(submits(second))")
        #expect(await baseWaitUntil { second.hub.pendingSubmit == nil })
        #expect(second.storage.defaults.data(forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID)) == nil,
                "성공 뒤 디스크의 인편이 안 지워졌다")
        #expect(second.violations.isEmpty, "\(second.violations)")
        await second.tearDown()
    }
}
