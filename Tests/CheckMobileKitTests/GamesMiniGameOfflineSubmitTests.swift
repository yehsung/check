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
//  · 실시간 조인 따라잡기(`.catchUp`)도 같은 방아쇠다 — 와이파이는 그대로인데 서버만 내려갔던 끊김은 망 돌아옴이 못 잡는다(검토 important-1).
//  · 보내기 바로 직전에 자정을 다시 잰다(`ensureSendable` — 401 갱신 뒤 재시도 포함 · 검토 important-2).
//
// ⚠️ 하네스 시계는 안 흐른다. 시간은 `clock.advance` 로만 흐르고, 백오프 타이머는 `hub.sleep` 을 문 앞에 세워 멈추거나(`parkTimers`)
//    기다리라고 한 초만큼 시계를 밀고 곧바로 돌린다(`driveTimers`) — 실제로 기다리지 않는다.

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

    /// 백오프 타이머를 **돌린다** — `allowance` 가 남은 동안은 기다리라고 한 초만큼 시계를 밀고 곧바로 돌아온다(실제로 기다리지 않는다).
    /// 다 쓰면 문 앞에 선다. 기다리라고 한 초를 전부 적는다. 취소된 타이머는 시계를 밀지 않는다(돌아오자마자 스스로 접는다).
    private func driveTimers(_ harness: GamesHarness, allowance: BaseLockedBox<Int>)
        -> (gate: BaseGate, delays: BaseLockedBox<[TimeInterval]>) {
        let gate = BaseGate()
        let delays = BaseLockedBox<[TimeInterval]>([])
        let clock = harness.clock
        harness.hub.sleep = { seconds in
            if Task.isCancelled { return }
            delays.mutate { $0.append(seconds) }
            var runs = false
            allowance.mutate { left in
                if left > 0 { left -= 1; runs = true }
            }
            if runs {
                clock.advance(seconds)
                return
            }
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

    /// 대표 순서 그대로(서버만 4시간 멈춤): 망 실패마다 백오프가 **는다**(타이머를 실제로 돌려 잰다 — 2 · 8 · 30 · 60 · 120 · 240 · 300초,
    /// 예전 30초 반복이면 같은 760초에 두드림이 더 많다). 같은 날 망이 돌아오면 늙은 토큰을 버리고 새 토큰으로 올라간다 —
    /// 새 토큰을 받으면 백오프 단계가 0 이라 첫 `too_fast` 는 2초다(검토 nit-1 · 예전엔 30초).
    @Test("① 4시간 끊긴 뒤 같은 KST 날에 망이 돌아오면 늙은 토큰을 버리고 새 토큰으로 올라간다 — 그 사이 백오프는 5분까지 는다")
    func aFourHourOutageStillUploadsTheSameDay() async throws {
        let harness = GamesHarness(label: "offline-4h")
        configure(harness)
        harness.server.setDefault("minigame_submit_score") { _ in .networkFailure() }
        let tokens = gamesServeRoundTokens(harness, prefix: "tok-4h")
        let allowance = BaseLockedBox(7)
        let (gate, delays) = driveTimers(harness, allowance: allowance)
        await harness.signIn()
        harness.hub.openScreen(.flappy)
        #expect(await baseWaitUntil { harness.hub.roundToken == "tok-4h-1" })
        let ended = harness.clock.now
        harness.hub.recordScore(kind: .flappy, score: 13)

        // 끊긴 동안: 타이머가 일곱 번 돌고(시계가 그만큼 흐른다) 여덟 번째에서 문 앞에 선다.
        #expect(await baseWaitUntil { delays.get().count == 8 && submits(harness).count == 8 }, "끊긴 동안 타이머가 안 돌았다: \(delays.get())")
        #expect(delays.get() == [2, 8, 30, 60, 120, 240, 300, 300], "스토어의 망 실패 백오프가 안 는다(too_fast 표를 쓰면 2 · 8 · 30 · 30 …): \(delays.get())")
        #expect(abs(harness.clock.now.timeIntervalSince(ended) - 760) < 0.001, "타이머가 기다리라고 한 만큼만 시간이 흘러야 한다")
        #expect(submits(harness).allSatisfy { $0.contains("tok-4h-1") } && tokens.get() == ["tok-4h-1"],
                "끊긴 동안 토큰을 새로 청했다: \(tokens.get())")
        #expect(harness.hub.pendingSubmit?.attempts == 8)

        // 4시간 — 타이머는 문 앞(5분 간격으로 약 50번 두드릴 자리)이고, 그 밖의 길은 두드리지 않는다.
        harness.clock.advance(4 * 60 * 60)
        await harness.barrier()
        #expect(submits(harness).count == 8, "망이 돌아오기 전에 타이머 밖의 길이 두드렸다")

        // 같은 날 서버가 돌아온다. 새 토큰의 첫 제출은 하한에 걸려 too_fast — 백오프가 0 단계부터라 2초 뒤 다시 보낸다.
        harness.server.setDefault("minigame_submit_score", json: Self.ok)
        harness.server.enqueue("minigame_submit_score") { _ in .json(#"{"status":"too_fast"}"#) }
        allowance.mutate { $0 = 1 }
        harness.model.networkDidReturn()
        #expect(harness.hub.pendingSubmit?.token == nil, "30분 넘은 토큰을 그대로 들고 있다")
        #expect(await baseWaitUntil { submits(harness).count == 10 }, "망이 돌아왔는데 인편을 끝까지 안 밀었다: \(submits(harness).count)")
        // 셋째 토큰은 인편이 비워진 뒤 다음 판 몫으로 미리 받는 것이다(제출 꼬리의 선발급) — 인편이 든 동안 나간 요청은 인편 자신의 하나뿐.
        #expect(Array(tokens.get().prefix(2)) == ["tok-4h-1", "tok-4h-2"], "\(tokens.get())")
        #expect(submits(harness)[8].contains("tok-4h-2") && submits(harness)[9].contains("tok-4h-2") && submits(harness)[9].contains(#""p_score":13"#),
                "\(submits(harness).suffix(2))")
        #expect(delays.get().count == 9 && delays.get()[8] == 2,
                "새 토큰을 받고도 끊김의 실패 수가 남아 too_fast 를 오래 기다렸다: \(delays.get())")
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
    /// 대표의 경우를 아이폰에서: 와이파이는 붙어 있고 **서버만** 내려갔다 — 망 돌아옴(`networkDidReturn`)은 오지 않는다. 서버가 돌아오면 실시간
    /// 소켓이 다시 붙고(조인 따라잡기 `.catchUp`) 그것이 인편을 민다(맥 `WorkTimerStoreRealtime` 의 같은 자리 · 검토 important-1).
    @Test("⑥ 서버만 내려갔다 돌아오면 실시간 조인 따라잡기가 백오프를 풀고 민다 · 러너 칸을 떼면 0건")
    func aRealtimeRejoinPushesThePending() async throws {
        for wired in [true, false] {
            let transport = BaseFakeTransport()
            let harness = GamesHarness(label: wired ? "offline-join" : "offline-join-bare", transport: transport)
            configure(harness)
            harness.model.realtime.coalesceSeconds = 3_600
            harness.server.enqueue("minigame_submit_score") { _ in .networkFailure() }
            _ = gamesServeRoundTokens(harness, prefix: "tok-join")
            let (gate, delays) = parkTimers(harness)
            await harness.signIn()
            #expect(await baseWaitUntil { !transport.connects.isEmpty }, "전제: 실시간이 붙으러 갔다")
            if !wired { harness.model.realtime.miniGames = nil }
            #expect(wired == (harness.model.realtime.miniGames === harness.hub), "러너의 미니게임 칸이 비었거나 딴 인스턴스다")
            harness.hub.openScreen(.flappy)
            #expect(await baseWaitUntil { harness.hub.roundToken == "tok-join-1" })
            harness.hub.recordScore(kind: .flappy, score: 13)
            #expect(await baseWaitUntil { submits(harness).count == 1 && delays.get().count == 1 }, "전제: 첫 제출이 망 실패로 백오프에 들어갔다")

            // 20분 — 서버가 돌아왔다. 소켓이 다시 붙는다(망 경로는 내내 그대로라 networkDidReturn 은 없다).
            harness.clock.advance(20 * 60)
            await harness.barrier()
            #expect(submits(harness).count == 1)
            transport.emit(.joined)
            #expect(harness.model.realtime.effectLog.contains(.catchUp), "조인이 따라잡기 effect 를 안 냈다")
            if wired {
                #expect(await baseWaitUntil { submits(harness).count == 2 }, "서버에 다시 닿았는데(조인) 인편을 안 밀었다 — 백오프 타이머까지 기다린다")
                #expect(submits(harness)[1].contains("tok-join-1"), "\(submits(harness))")
                #expect(await baseWaitUntil { harness.hub.pendingSubmit == nil }, "올라갔는데 인편이 남았다")
            } else {
                await harness.barrier()
                await harness.barrier()
                #expect(submits(harness).count == 1, "기준선이 안 갈린다 — 러너 칸 말고 다른 길이 같은 제출을 낸다")
                #expect(harness.hub.pendingSubmit != nil)
            }
            gate.open()
            await harness.tearDown()
        }
    }

    /// 401 → 세션 갱신 왕복 사이에 자정이 지나면 **갱신 뒤 재시도**도 보내지 않는다 — 서버가 받은 날(새 날)로 적기 때문이다(검토 important-2).
    /// 기준선: 갱신이 자정 전에 끝나면 그 재시도는 그대로 나간다(이 시험이 갱신 뒤 재시도를 셀 줄 안다).
    @Test("⑦ 401 갱신 왕복이 자정을 넘기면 갱신 뒤 재시도도 보내지 않고 자정 넘김으로 버린다")
    func aRefreshThatCrossesMidnightDoesNotSend() async throws {
        for crosses in [true, false] {
            let harness = GamesHarness(label: crosses ? "offline-refresh-midnight" : "offline-refresh-before")
            configure(harness)
            let (gate, _) = parkTimers(harness)
            moveClock(harness, toKSTHour: 23, minute: 59)
            _ = gamesServeRoundTokens(harness, prefix: "tok-ref")
            await harness.signIn()
            harness.hub.openScreen(.flappy)
            #expect(await baseWaitUntil { harness.hub.roundToken == "tok-ref-1" })
            // 제출이 401 을 받는다 → 세션 갱신 왕복(그 사이 시계가 흐른다: 90초면 00:00:30 · 10초면 23:59:10).
            let clock = harness.clock
            let fresh = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(48 * 3600), subject: GamesHarness.userID)
            let step: TimeInterval = crosses ? 90 : 10
            harness.server.setDefault("/auth/v1/token") { _ in
                clock.advance(step)
                return BaseStub.authResponse(access: fresh, refresh: "r-games-2", userID: GamesHarness.userID)
            }
            harness.server.enqueue("minigame_submit_score") { _ in BaseStub.jwtExpired }
            harness.hub.recordScore(kind: .flappy, score: 13)
            #expect(await baseWaitUntil { harness.hub.pendingSubmits.isEmpty }, "인편이 안 비었다(crosses=\(crosses))")
            await harness.barrier()
            #expect(harness.model.session.isSignedIn, "전제: 갱신은 그대로 됐다")
            if crosses {
                #expect(submits(harness).count == 1, "갱신 뒤 자정을 넘겨 보냈다 — 서버가 다른 날 순위표에 적는다: \(submits(harness))")
                #expect(harness.hub.submitNotice == GamesMiniGameText.submitDayPassed, "화면이 열려 있는데 한 줄을 안 말했다")
            } else {
                #expect(submits(harness).count == 2, "기준선: 자정 전 갱신 뒤 재시도가 안 나갔다: \(submits(harness))")
                #expect(harness.hub.submitNotice == nil)
            }
            gate.open()
            await harness.tearDown()
        }
    }

    /// 00:10 — 어제 판을 버리며 세운 한 줄을 **같은 밀기에서** 오늘 판의 망 실패('올리는 중')가 곧바로 덮으면 사용자는 그 한 줄을 영영 못 본다
    /// (검토 nit-5). 그 줄은 다음 성공이 지운다.
    @Test("⑧ 자정 넘김 한 줄은 오늘 판의 '올리는 중'이 덮지 않는다 · 다음 성공이 지운다")
    func theDayPassedLineSurvivesTheNextFailure() async throws {
        let harness = GamesHarness(label: "offline-daypassed-line")
        configure(harness)
        harness.server.setDefault("minigame_submit_score") { _ in .networkFailure() }
        let (gate, _) = parkTimers(harness)
        moveClock(harness, toKSTHour: 0, minute: 10, dayOffset: 1)
        let now = harness.clock.now
        let yesterday = MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 21, token: nil, tokenIssuedAt: nil,
                                              recordedAt: now.addingTimeInterval(-20 * 60), attempts: 1)
        let today = MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 8, token: "tok-today", tokenIssuedAt: now.addingTimeInterval(-60),
                                          recordedAt: now.addingTimeInterval(-60), attempts: 0)
        harness.storage.defaults.set(try JSONEncoder().encode([yesterday, today]), forKey: GamesMiniGameHub.pendingKey(userID: GamesHarness.userID))
        await harness.signIn()
        #expect(await baseWaitUntil { (harness.hub.pendingSubmit?.attempts ?? 0) >= 1 }, "전제: 오늘 판이 망 실패로 남았다")
        #expect(harness.hub.pendingSubmits.map(\.score) == [8], "어제 판을 남겼다")
        let sent = submits(harness).count
        harness.hub.openScreen(.flappy)
        #expect(harness.hub.submitNotice == GamesMiniGameText.submitDayPassed, "전제: 화면을 열자 어제 판을 말했다")
        // 화면 열기의 밀기가 오늘 판을 다시 보내고 또 망 실패를 받는다.
        #expect(await baseWaitUntil { submits(harness).count > sent && (harness.hub.pendingSubmit?.attempts ?? 0) > 1 }, "전제: 오늘 판을 다시 보냈다")
        await harness.barrier()
        #expect(harness.hub.submitNotice == GamesMiniGameText.submitDayPassed, "어제 판의 한 줄을 오늘 판의 '올리는 중'이 덮었다")
        harness.server.setDefault("minigame_submit_score", json: Self.ok)
        harness.model.networkDidReturn()
        #expect(await baseWaitUntil { harness.hub.pendingSubmit == nil }, "망이 돌아왔는데 오늘 판이 안 올라갔다")
        #expect(harness.hub.submitNotice == nil, "올라갔는데 지난 한 줄이 남았다")
        gate.open()
        await harness.tearDown()
    }
}
