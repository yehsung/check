import Foundation
import Testing
@testable import check
@testable import CheckCore

// 0.4.9 · 12-18 — 오래 끊긴 뒤 사라진 미니게임 점수(인계 `.claude/minigame-offline-1218/HANDOFF-minigame-offline-submit.md`).
//
// 대표 테트리스 446,568점(맥 0.4.6.1)이 서버가 4시간 멈춘 사이(12-14 19:35~23:37) 30분 수명에 걸려 버려졌다. 고친 규칙(앱만 · 서버 그대로):
//  · 인편의 수명 = 판이 끝난 **KST 날의 끝(자정)**. 그 안에서는 끊김이 아무리 길어도 버리지 않는다.
//  · 30분(서버 토큰 TTL)을 넘긴 것은 **토큰뿐**이다 — 토큰만 버리고 다시 이어지면 새 토큰을 받아 올린다(서버 시간 하한은 새 토큰부터).
//  · `token_expired` 응답도 한 번은 같은 길로 되살린다(예전에는 terminal 이라 지웠다).
//  · 자정을 넘긴 인편은 지금처럼 버리고 한 줄 알린다(`MiniGameSubmitText.dayPassed` — 아이폰과 같은 글자).
//  · 네트워크 실패 백오프는 끊김이 길수록 늘고(2 · 8 · 30 · 60 · 120 · 240 · 300초…), 깨어남 · 실시간 재연결은 그 기다림을 풀고 바로 민다.
//  · 검토(같은 날) 뒤: 보내기 바로 직전 자정 확인(깨어남 게이트 · 401 갱신 뒤 재시도) · 자정 30초 전 마지막 재시도 · 토큰은 29분에 늙었다고 봄 ·
//    새 토큰을 받으면 백오프 단계 0 · 자정 넘김 한 줄은 '올리는 중'이 덮지 않음.
//
// 시간은 **주입한 시계**(`WorkTimerStore.clock`)로만 흐른다 — 실제로 기다리지 않는다. 백오프 타이머는 `miniGamePendingRetryDelays = [60]` 으로
// 시험 안에서 끼어들지 않게 세워 두고, 방아쇠(깨어남)를 직접 당긴다. 조건 대기(`TestWait.until`)는 스텁 왕복이 닿기를 기다릴 뿐이다.
// 아이폰 짝은 `Tests/CheckMobileKitTests/GamesMiniGameOfflineSubmitTests.swift` 다.

private let mgoUserID = "00000000-0000-0000-0000-000000000409"
private let mgoOK = #"{"status":"ok","best_score":446568,"plays":1,"improved":true}"#
private func mgoToken(_ token: String) -> String { #"{"status":"ok","token":"\#(token)"}"# }

/// KST 벽시계 한 점(시험 기계의 시간대와 무관하다).
private func mgoKST(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
}

@MainActor
private func mgoStore(host: String, defaults: UserDefaults? = nil, at now: Date, function: String = #function) -> WorkTimerStore {
    V0339GateURLProtocol.reset(host: host)
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: V0339GateURLProtocol.session()
    )
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults ?? CheckTestScratch.defaults(host, function: function)
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: mgoUserID)
    store.miniGameKind = .tetris
    store.clock = { now }
    // 백오프 타이머가 시험 안에서 끼어들지 않게(첫 실패 60초 · 그 뒤 120 · 240 · 300초). 시간은 방아쇠로만 민다.
    store.miniGamePendingRetryDelays = [60]
    return store
}

@MainActor
private func mgoArm(_ store: WorkTimerStore, token: String, kind: MiniGameKind = .tetris, at issued: Date) {
    store.miniGameRoundToken = token
    store.miniGameRoundTokenKind = kind
    store.miniGameRoundTokenAt = issued
}

private func mgoHeld(_ host: String, _ path: String) -> Int { V0339GateURLProtocol.heldCount(host: host, containing: path) }
private func mgoCount(_ host: String, _ path: String) -> Int { V0339GateURLProtocol.count(host: host, containing: path) }
private func mgoSubmitTokens(_ host: String) -> [String] {
    V0339GateURLProtocol.bodies(host: host, containing: "minigame_submit_score").compactMap { $0["p_token"] as? String }
}
private func mgoStartGames(_ host: String) -> [String] {
    V0339GateURLProtocol.bodies(host: host, containing: "minigame_start_round").compactMap { $0["p_game"] as? String }
}

// MARK: - 코어 규칙(맥 · 아이폰이 같은 함수를 부른다)

@Suite("미니게임 인편 — 그 KST 날의 끝 · 늙은 토큰 · 늘어나는 백오프(코어)")
struct V0409MiniGameOfflineRulesTests {
    @Test("인편의 수명은 판이 끝난 KST 날의 다음 자정이다 — 시험 기계의 시간대와 무관하다")
    func theDeadlineIsTheNextKSTMidnight() {
        let midnight = mgoKST(2026, 12, 15, 0, 0)
        #expect(MiniGameSubmitRules.pendingDeadline(recordedAt: mgoKST(2026, 12, 14, 19, 31)) == midnight)
        #expect(MiniGameSubmitRules.pendingDeadline(recordedAt: mgoKST(2026, 12, 14, 23, 59, 59)) == midnight)
        #expect(MiniGameSubmitRules.pendingDeadline(recordedAt: mgoKST(2026, 12, 14, 0, 0)) == midnight, "자정에 끝난 판은 그 날의 판이다")
        #expect(MiniGameSubmitRules.pendingDeadline(recordedAt: midnight) == mgoKST(2026, 12, 16, 0, 0))
        // 토큰을 받았다고 수명이 바뀌지 않는다(예전에는 min(판 끝, 토큰 발급) + 30분).
        var entry = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 1, token: nil, tokenIssuedAt: nil,
                                          recordedAt: mgoKST(2026, 12, 14, 23, 50), attempts: 0)
        entry.attempts = 50
        entry.adopt(token: "t", at: mgoKST(2026, 12, 14, 23, 55))
        #expect(entry.deadline == midnight)
        // 서버에 닿아 토큰을 받았다 — 끊김의 실패 수(4시간이면 50 언저리)를 들고 가지 않는다(검토 nit-1). 첫 too_fast 는 2초다.
        #expect(entry.attempts == 0)
        entry.noteFailure(delays: MiniGameSubmitRules.retryDelays, at: mgoKST(2026, 12, 14, 23, 55))
        #expect(entry.nextRetryAt == mgoKST(2026, 12, 14, 23, 55, 2))
        // 보내기 직전 확인은 자정에서 던진다(맥 · 아이폰이 세션 재시도 닫힘 안에서 부른다 — 검토 important-2).
        #expect(throws: Never.self) { try entry.ensureSendable(at: mgoKST(2026, 12, 14, 23, 59, 59)) }
        #expect(throws: MiniGameSubmitRules.DayPassed()) { try entry.ensureSendable(at: midnight) }
        #expect(!entry.isExpired(at: mgoKST(2026, 12, 14, 23, 59, 59)))
        #expect(entry.isExpired(at: midnight))
    }

    @Test("ageOut: 날을 넘긴 인편은 지우고(토큰이 살아 있어도) · 30분 넘은 토큰은 토큰만 버린다 · 되살리기 표식과 백오프는 그대로")
    func ageOutDropsYesterdayAndDemotesStaleTokens() {
        let now = mgoKST(2026, 12, 14, 23, 50)
        let yesterday = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 1, token: "fresh", tokenIssuedAt: mgoKST(2026, 12, 13, 23, 59),
                                              recordedAt: mgoKST(2026, 12, 13, 23, 59), attempts: 0)
        var stale = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 446_568, token: "tok-A", tokenIssuedAt: mgoKST(2026, 12, 14, 19, 20),
                                          recordedAt: mgoKST(2026, 12, 14, 19, 31), attempts: 5)
        stale.nextRetryAt = now.addingTimeInterval(100)
        let waiting = MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 9, token: nil, tokenIssuedAt: nil,
                                            recordedAt: mgoKST(2026, 12, 14, 8, 0), attempts: 2)
        let young = MiniGamePendingSubmit(id: UUID(), kind: .crossy, score: 3, token: "young", tokenIssuedAt: now.addingTimeInterval(-28 * 60),
                                          recordedAt: now.addingTimeInterval(-60), attempts: 0)
        // 29분 30초 — 서버엔 아직 살아 있지만 닿을 땐 30분을 넘길 수 있다. 1분 일찍 늙었다고 본다(검토 nit-3).
        let nearlyStale = MiniGamePendingSubmit(id: UUID(), kind: .hill, score: 4, token: "nearly", tokenIssuedAt: now.addingTimeInterval(-(29 * 60 + 30)),
                                                recordedAt: now.addingTimeInterval(-60), attempts: 0)
        var pending = [yesterday, stale, waiting, young, nearlyStale]
        let aging = pending.ageOut(at: now)
        #expect(aging.expired.map(\.id) == [yesterday.id], "어제 판을 남겼다 — 서버가 오늘 날짜로 적는다")
        #expect(aging.demoted == 2)
        #expect(pending.map(\.score) == [446_568, 9, 3, 4], "같은 날 판을 버렸다")
        #expect(pending[0].token == nil && pending[0].tokenIssuedAt == nil, "30분 넘은 토큰을 들고 있다")
        #expect(pending[0].attempts == 5 && pending[0].nextRetryAt == now.addingTimeInterval(100), "시간이 한 일이 백오프를 되돌렸다 — 끊긴 채로 다시 2초부터 두드린다")
        #expect(!pending[0].recoveredFromDeadTokenOnce, "서버가 죽었다고 한 적이 없는데 되살리기 기회를 썼다")
        #expect(pending[2].token == "young", "28분 된 토큰을 버렸다")
        #expect(pending[3].token == nil, "29분 30초 된 토큰을 들고 있다 — 깨어남 게이트 · 갱신 왕복 뒤 서버엔 30분을 넘겨 닿는다")
        // 바뀐 것이 없으면 빈 결과(부르는 쪽이 영속을 건너뛴다).
        #expect(!pending.ageOut(at: now).changed)
    }

    @Test("네트워크 실패 백오프는 끊김이 길수록 늘어 5분에서 멈춘다 · `too_fast` 는 2 · 8 · 30 반복 그대로")
    func theNetworkBackoffGrowsAndCaps() {
        let delays = (1...9).map { MiniGameSubmitRules.networkRetryDelay(afterFailures: $0) }
        #expect(delays == [2, 8, 30, 60, 120, 240, 300, 300, 300], "\(delays)")
        // 시험이 줄여 잡은 표도 같은 모양으로 는다(끝 값부터 두 배 · 상한 300). 끝 값이 상한보다 크면 그 값을 반복한다.
        #expect((1...5).map { MiniGameSubmitRules.networkRetryDelay(afterFailures: $0, delays: [60]) } == [60, 120, 240, 300, 300])
        #expect((1...3).map { MiniGameSubmitRules.networkRetryDelay(afterFailures: $0, delays: [600]) } == [600, 600, 600])
        // 끝이 0 인 표(시험 주입)도 늘어나는 구간은 1초에서 출발한다 — 0 × 2 로 영영 쉼 없이 두드리지 않는다(검토 nit-7).
        #expect((1...4).map { MiniGameSubmitRules.networkRetryDelay(afterFailures: $0, delays: [0]) } == [0, 2, 4, 8])
        #expect(MiniGameSubmitRules.networkRetryDelay(afterFailures: 40, delays: [0]) == 300)
        // 4시간 끊김의 두드림 수 — 예전(30초 반복) 약 480번 → 약 50번.
        var elapsed: TimeInterval = 0
        var calls = 0
        while elapsed < 4 * 60 * 60 {
            calls += 1
            elapsed += MiniGameSubmitRules.networkRetryDelay(afterFailures: calls)
        }
        #expect(calls < 60, "4시간 동안 \(calls)번 두드린다")

        let now = Date(timeIntervalSince1970: 1_000)
        var entry = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 1, token: "t", tokenIssuedAt: now, recordedAt: now, attempts: 0)
        for _ in 0..<5 { entry.noteNetworkFailure(delays: MiniGameSubmitRules.retryDelays, at: now) }
        #expect(entry.nextRetryAt == now.addingTimeInterval(120))
        var fast = entry
        fast.attempts = 0
        for _ in 0..<5 { fast.noteFailure(delays: MiniGameSubmitRules.retryDelays, at: now) }
        #expect(fast.nextRetryAt == now.addingTimeInterval(30), "too_fast 백오프까지 늘었다 — 하한이 곧 넘는 판을 오래 세운다")
        // 깨어남 · 연결 회복은 기다림을 푼다(붙듦은 그대로).
        var list = [entry]
        list[0].heldUntilTrigger = true
        list.clearBackoff()
        #expect(list[0].nextRetryAt == nil && list[0].heldUntilTrigger)
        // 백오프 타이머는 인편의 수명(그 KST 날의 끝)을 넘겨 잡지 않는다 — 넘기면 **끝 30초 전**으로 당겨 마지막 한 번을 본다(검토 nit-2).
        var late = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 1, token: nil, tokenIssuedAt: nil,
                                         recordedAt: mgoKST(2026, 12, 14, 23, 50), attempts: 0)
        late.noteNetworkFailure(delays: [300], at: mgoKST(2026, 12, 14, 23, 57))
        #expect(late.nextRetryAt == mgoKST(2026, 12, 15, 0, 2))
        #expect([late].nextRetryDate(after: mgoKST(2026, 12, 14, 23, 57)) == mgoKST(2026, 12, 14, 23, 59, 30), "자정 앞 마지막 한 번을 안 잡았다")
        #expect([late].nextRetryDate(after: mgoKST(2026, 12, 14, 23, 59, 30)) == nil, "마지막 기회가 지났는데 또 잡았다")
        // 그 타이머가 돌아오면 당겨 잡은 인편의 기다림이 풀린다(맥 · 아이폰 타이머가 같은 함수로 푼다).
        var timers = [late]
        timers.releaseRetries(dueBy: mgoKST(2026, 12, 14, 23, 59, 29))
        #expect(timers[0].nextRetryAt != nil, "돌아오기 전에 풀었다")
        timers.releaseRetries(dueBy: mgoKST(2026, 12, 14, 23, 59, 30))
        #expect(timers[0].nextRetryAt == nil && timers.nextStep(for: .tetris, at: mgoKST(2026, 12, 14, 23, 59, 30)) == .requestToken,
                "마지막 기회에 돌아왔는데 인편이 여전히 기다린다")
        // 백오프가 끝 30초 전보다 이르면 그대로다.
        var early = late
        early.nextRetryAt = mgoKST(2026, 12, 14, 23, 58)
        #expect([early].nextRetryDate(after: mgoKST(2026, 12, 14, 23, 57)) == mgoKST(2026, 12, 14, 23, 58))
    }

    @Test("자정을 넘겨 버린 판의 한 줄은 맥 · 아이폰이 같은 글자다 — 복구를 약속하지 않는다")
    func theDayPassedLineIsShared() {
        #expect(MiniGameSubmitCopy.expired == MiniGameSubmitText.dayPassed)
        #expect(MiniGameSubmitText.dayPassed.hasPrefix("점수를 못 올렸어요"), "옛 문구 꼴을 벗어났다")
        #expect(!MiniGameSubmitText.dayPassed.contains("다시 해 주세요"))
        for leak in ["token_", "too_fast", "need_seconds", "elapsed_seconds"] {
            #expect(!MiniGameSubmitText.dayPassed.contains(leak))
        }
    }
}

// MARK: - 맥 스토어 — 다섯 장면

@MainActor
@Suite("미니게임 인편 — 오래 끊긴 뒤(맥)")
struct V0409MiniGameOfflineSubmitMacTests {
    /// ① 대표 순서 그대로: 19:20 에 받은 토큰으로 19:31 에 끝난 판 → 제출이 망 실패 → 4시간 넘게 아무것도 안 나가다가(두드리지 않는다)
    /// 23:50 에 다시 닿으면 30분 넘은 토큰은 버리고 **새 토큰으로** 올라간다.
    @Test("① 4시간 끊긴 뒤 같은 KST 날에 다시 닿으면 새 토큰으로 올라간다")
    func aFourHourOutageStillUploadsTheSameDay() async throws {
        let host = "v0409-mgo-4h"
        let ended = mgoKST(2026, 12, 14, 19, 31)
        let store = mgoStore(host: host, at: ended)
        mgoArm(store, token: "tok-A", at: mgoKST(2026, 12, 14, 19, 20))
        store.recordMiniGameScore(kind: .tetris, score: 446_568)
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 }, "전제: 제출이 나갔다")
        V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 1 }, "망 실패에 인편이 안 남았다")
        #expect(store.miniGamePendingSubmits.first?.nextRetryAt == ended.addingTimeInterval(60), "백오프가 주입 시계로 잡히지 않았다")
        #expect(store.miniGameSubmitNotice == MiniGameSubmitCopy.pending)

        // 4시간 19분 뒤(같은 날 23:50) 서버가 돌아온다 — 깨어남이 백오프를 풀고 민다.
        store.clock = { mgoKST(2026, 12, 14, 23, 50) }
        store.handleWake()
        #expect(store.miniGamePendingSubmits.map(\.score) == [446_568], "4시간 끊겼다고 점수를 버렸다")
        #expect(store.miniGamePendingSubmits.first?.token == nil, "30분 넘은 토큰을 그대로 들고 있다")
        #expect(await TestWait.until { mgoHeld(host, "minigame_start_round") == 1 }, "늙은 토큰을 버리고 새 토큰을 청하지 않았다")
        #expect(mgoSubmitTokens(host) == ["tok-A"], "30분 넘은 토큰으로 또 보냈다 — 서버가 token_expired 로 거절한다")
        V0339GateURLProtocol.release(host: host, containing: "minigame_start_round", json: mgoToken("tok-B"))
        #expect(await TestWait.until { mgoSubmitTokens(host) == ["tok-A", "tok-B"] }, "새 토큰으로 안 보냈다: \(mgoSubmitTokens(host))")
        #expect(V0339GateURLProtocol.bodies(host: host, containing: "minigame_submit_score").last?["p_score"] as? Int == 446_568)
        #expect(store.miniGameRoundToken == nil, "인편이 받을 토큰이 살아 있는 판 칸으로 갔다")
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: mgoOK)
        #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty && store.miniGameSubmitNotice == nil }, "올라갔는데 인편이나 문구가 남았다")
        #expect(store.defaults.data(forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID)) == nil, "성공 뒤 영속본이 남았다")
    }

    /// ② 23:50 에 끝난 판이 00:10 에야 닿는다 — 서버는 오늘(15일) 날짜로 적으므로 버리고 **한 번** 말한다. 아무 요청도 안 나간다.
    @Test("② 23:50 에 끝난 판이 00:10 에 닿으면 버리고 한 줄을 한 번만 말한다")
    func aRoundThatEndedBeforeMidnightIsDroppedAfterIt() async throws {
        // 창이 닫혀 있던 경우 — 표식을 남겨 다음에 창을 열 때 한 번 말한다.
        let host = "v0409-mgo-midnight"
        let store = mgoStore(host: host, at: mgoKST(2026, 12, 14, 23, 50))
        store.isMiniGamePanelVisible = false
        mgoArm(store, token: "tok-late", at: mgoKST(2026, 12, 14, 23, 45))
        store.recordMiniGameScore(kind: .tetris, score: 120_000)
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 })
        V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 1 })

        store.clock = { mgoKST(2026, 12, 15, 0, 10) }
        store.handleWake()
        #expect(store.miniGamePendingSubmits.isEmpty, "자정을 넘긴 판을 남겼다 — 다른 날 순위표에 들어간다")
        #expect(store.defaults.data(forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID)) == nil)
        #expect(mgoCount(host, "minigame_submit_score") == 1 && mgoCount(host, "minigame_start_round") == 0, "버린 판으로 서버를 두드렸다")
        #expect(store.miniGameSubmitNotice != MiniGameSubmitCopy.expired, "닫힌 창에 문구를 세웠다")
        #expect(store.defaults.bool(forKey: WorkTimerStore.miniGameLostNoticeKey(userID: mgoUserID)), "표식을 안 남겼다")
        store.showMiniGameLostNoticeIfAny()
        #expect(store.miniGameSubmitNotice == MiniGameSubmitText.dayPassed, "창을 열어도 사라진 점수를 말하지 않았다")
        store.miniGameSubmitNotice = nil
        store.showMiniGameLostNoticeIfAny()
        #expect(store.miniGameSubmitNotice == nil, "같은 손실을 두 번 말했다")

        // 창이 열려 있던 경우 — 그 자리에서 말한다.
        let openHost = "v0409-mgo-midnight-open"
        let open = mgoStore(host: openHost, at: mgoKST(2026, 12, 14, 23, 50))
        open.isMiniGamePanelVisible = true
        open.recordMiniGameScore(kind: .tetris, score: 5)   // 토큰 없이 끝난 판
        #expect(await TestWait.until { mgoHeld(openHost, "minigame_start_round") == 1 })
        V0339GateURLProtocol.fail(host: openHost, containing: "minigame_start_round")
        #expect(await TestWait.until { open.miniGamePendingSubmits.first?.attempts == 1 })
        open.clock = { mgoKST(2026, 12, 15, 0, 10) }
        open.handleWake()
        #expect(open.miniGamePendingSubmits.isEmpty)
        #expect(open.miniGameSubmitNotice == MiniGameSubmitText.dayPassed)
        #expect(!open.defaults.bool(forKey: WorkTimerStore.miniGameLostNoticeKey(userID: mgoUserID)), "말한 손실의 표식을 또 남겼다 — 두 번 말한다")
        #expect(mgoCount(openHost, "minigame_start_round") == 1)
    }

    /// ③ `token_expired` 는 한 번은 되살린다(토큰을 기다리는 인편 → 새 토큰 → 올라간다). 두 번째는 '판이 너무 오래 걸려'로 끝난다.
    @Test("③ token_expired 는 한 번 되살려 새 토큰으로 올리고, 두 번째는 놓아 준다")
    func aTokenExpiredRefusalIsRecoveredOnce() async throws {
        let host = "v0409-mgo-expired"
        let store = mgoStore(host: host, at: mgoKST(2026, 12, 14, 21, 0))
        mgoArm(store, token: "tok-old", at: mgoKST(2026, 12, 14, 20, 40))
        store.recordMiniGameScore(kind: .tetris, score: 77_000)
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 })
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: #"{"status":"token_expired"}"#)
        #expect(await TestWait.until { mgoHeld(host, "minigame_start_round") == 1 }, "token_expired 에 점수를 버렸다 — 새 토큰을 안 청한다")
        #expect(store.miniGamePendingSubmits.first?.recoveredFromDeadTokenOnce == true)
        #expect(store.miniGamePendingSubmits.first?.token == nil)
        #expect(store.miniGameSubmitNotice == MiniGameSubmitCopy.pending, "아직 올릴 수 있는데 못 올렸다고 말했다")
        V0339GateURLProtocol.release(host: host, containing: "minigame_start_round", json: mgoToken("tok-fresh"))
        #expect(await TestWait.until { mgoSubmitTokens(host) == ["tok-old", "tok-fresh"] }, "\(mgoSubmitTokens(host))")
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: mgoOK)
        #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty && store.miniGameSubmitNotice == nil })

        // 두 번째 — 되살린 인편이 또 token_expired 를 받는다(재시작을 넘어간 표식). 무한 왕복이 되지 않게 놓아 준다.
        let twiceHost = "v0409-mgo-expired-twice"
        let defaults = CheckTestScratch.defaults(twiceHost)
        let now = mgoKST(2026, 12, 14, 21, 0)
        let recovered = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 66, token: "tok-again", tokenIssuedAt: now,
                                              recordedAt: now, attempts: 0, recoveredFromDeadTokenOnce: true)
        defaults.set(try JSONEncoder().encode([recovered]), forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID))
        let twice = mgoStore(host: twiceHost, defaults: defaults, at: now)
        twice.retryMiniGamePendingSubmitIfAny()
        #expect(await TestWait.until { mgoHeld(twiceHost, "minigame_submit_score") == 1 })
        V0339GateURLProtocol.release(host: twiceHost, containing: "minigame_submit_score", json: #"{"status":"token_expired"}"#)
        #expect(await TestWait.until { twice.miniGamePendingSubmits.isEmpty }, "두 번째 token_expired 에도 붙들었다")
        #expect(twice.miniGameSubmitNotice == MiniGameSubmitCopy.tokenExpired)
        #expect(mgoSubmitTokens(twiceHost) == ["tok-again"])
    }

    /// ④ 불변식: 그 게임의 인편이 살아 있는 동안 그 게임의 `start_round` 는 나가지 않는다 — 끊김이 길어져도, 방아쇠를 다 당겨도.
    /// 30분이 지나 토큰이 늙으면 **인편 자신의** 토큰 요청 하나만 나간다(토큰을 기다리는 인편에 받아 주는 요청 — 불변식의 예외).
    @Test("④ 오래 끊긴 동안에도 인편이 든 게임의 판 토큰 요청은 나가지 않는다 · 늙은 토큰엔 인편의 요청 하나만")
    func theInvariantHoldsThroughALongOutage() async throws {
        let host = "v0409-mgo-invariant"
        let t0 = mgoKST(2026, 12, 14, 20, 0)
        let store = mgoStore(host: host, at: t0)
        store.miniGameKind = .flappy
        mgoArm(store, token: "tok-A", kind: .flappy, at: t0)
        store.recordMiniGameScore(kind: .flappy, score: 13)
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 })
        V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 1 })

        // 10분 뒤 — 토큰은 아직 산다. 방아쇠를 전부 당긴다: 제출은 같은 토큰으로 다시 나가도 판 토큰 요청은 없다.
        store.clock = { t0.addingTimeInterval(10 * 60) }
        store.prefetchMiniGameRoundToken(kind: .flappy)
        store.beginMiniGameRound(kind: .flappy)
        store.retryMiniGamePendingSubmitIfAny()
        store.handleWake()
        store.retryMiniGamePendingSubmitAfterReconnect()
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 }, "방아쇠에서 인편을 다시 안 보냈다")
        V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 2 && store.miniGameSubmittingKinds.isEmpty })
        #expect(mgoCount(host, "minigame_start_round") == 0, "인편이 살아 있는데 start_round 가 나갔다 — 서버가 tok-A 를 갈아 끼운다")
        #expect(Set(mgoSubmitTokens(host)) == ["tok-A"])

        // 40분 뒤 — 토큰이 늙었다. 방아쇠를 다 당겨도 나가는 것은 인편 자신의 토큰 요청 하나다.
        store.clock = { t0.addingTimeInterval(40 * 60) }
        store.prefetchMiniGameRoundToken(kind: .flappy)
        store.beginMiniGameRound(kind: .flappy)
        store.handleWake()
        store.retryMiniGamePendingSubmitAfterReconnect()
        #expect(await TestWait.until { mgoHeld(host, "minigame_start_round") == 1 }, "늙은 토큰의 인편이 새 토큰을 안 청한다")
        #expect(mgoCount(host, "minigame_start_round") == 1, "토큰 요청이 둘 이상 나갔다 — 앞 것의 응답이 버려진다")
        #expect(mgoStartGames(host) == ["flappy"])
        V0339GateURLProtocol.release(host: host, containing: "minigame_start_round", json: mgoToken("tok-B"))
        #expect(await TestWait.until { mgoSubmitTokens(host).last == "tok-B" }, "도착한 토큰이 인편으로 안 갔다")
        #expect(store.miniGameRoundToken == nil, "인편이 기다리는데 토큰이 살아 있는 판 칸으로 갔다")
        #expect(mgoCount(host, "minigame_start_round") == 1)
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: mgoOK)
        #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty })
        // 인편이 비워진 뒤에야 다음 판 토큰을 받는다.
        #expect(await TestWait.until { mgoCount(host, "minigame_start_round") == 2 }, "인편이 비었는데 다음 판 토큰을 안 받는다")
    }

    /// ⑤ 앱을 껐다 켜도 남는다 — 20:00 에 토큰 없이 끝난 판(토큰 요청도 망 실패)이 23:00 에 새로 켠 앱에서 올라간다. 백오프 단계도 남는다.
    @Test("⑤ 끊긴 채 끝난 판은 앱을 껐다 켜도 남아 같은 날 올라간다")
    func thePendingSurvivesARestart() async throws {
        let defaults = CheckTestScratch.defaults("v0409-mgo-restart")
        let firstHost = "v0409-mgo-restart-1"
        let first = mgoStore(host: firstHost, defaults: defaults, at: mgoKST(2026, 12, 14, 20, 0))
        first.recordMiniGameScore(kind: .tetris, score: 8_800)
        #expect(await TestWait.until { mgoHeld(firstHost, "minigame_start_round") == 1 }, "전제: 기다리는 점수를 위해 토큰을 청했다")
        V0339GateURLProtocol.fail(host: firstHost, containing: "minigame_start_round")
        #expect(await TestWait.until { first.miniGamePendingSubmits.first?.attempts == 1 })
        #expect(defaults.data(forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID)) != nil, "인편이 디스크에 없다 — 종료가 점수를 삼킨다")

        // 3시간 뒤 같은 계정으로 새로 켠 앱.
        let secondHost = "v0409-mgo-restart-2"
        let second = mgoStore(host: secondHost, defaults: defaults, at: mgoKST(2026, 12, 14, 23, 0))
        #expect(second.hasMiniGamePendingSubmit(for: .tetris), "재시작한 앱이 인편을 못 읽었다")
        #expect(second.miniGamePendingSubmits.first?.attempts == 1, "재시작이 백오프 단계를 0 으로 되돌렸다")
        #expect(second.miniGamePendingSubmits.first?.recordedAt == mgoKST(2026, 12, 14, 20, 0))
        second.handleWake()
        #expect(await TestWait.until { mgoHeld(secondHost, "minigame_start_round") == 1 }, "재시작 뒤 토큰을 안 청한다")
        V0339GateURLProtocol.release(host: secondHost, containing: "minigame_start_round", json: mgoToken("tok-R"))
        #expect(await TestWait.until { mgoSubmitTokens(secondHost) == ["tok-R"] })
        #expect(V0339GateURLProtocol.bodies(host: secondHost, containing: "minigame_submit_score").first?["p_score"] as? Int == 8_800)
        V0339GateURLProtocol.release(host: secondHost, containing: "minigame_submit_score", json: mgoOK)
        #expect(await TestWait.until { second.miniGamePendingSubmits.isEmpty })
        #expect(defaults.data(forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID)) == nil, "성공 뒤 디스크의 인편이 안 지워졌다")
    }
    /// ⑥ 스토어 수준의 망 실패 백오프(검토 nit-4) — 코어 함수만 재면 스토어가 too_fast 표(`noteFailure`)를 잘못 불러도 모른다.
    /// 끊긴 채로 다섯 번 실패하면 기다림이 60 · 120 · 240 · 300 · 300초로 늘고(시험 표 `[60]`), too_fast 는 그대로 60초다.
    /// 그 사이 맥에서 잦은 방아쇠(창 열기 · 앱 재활성화 — `retryMiniGamePendingSubmitIfAny()`)는 기다림을 풀지 않는다(두드리지 않는다).
    @Test("⑥ 스토어의 망 실패 백오프는 실패마다 늘어 5분에서 멈추고 · too_fast 는 그대로 · 그 사이 창 열기 · 재활성화는 기다림을 안 푼다")
    func theStoreBackoffGrowsDuringAnOutage() async throws {
        let host = "v0409-mgo-backoff"
        let t0 = mgoKST(2026, 12, 14, 20, 0)
        let store = mgoStore(host: host, at: t0)
        mgoArm(store, token: "tok-A", at: t0)
        store.recordMiniGameScore(kind: .tetris, score: 5_000)
        var waits: [TimeInterval] = []
        for round in 1...5 {
            #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 }, "\(round)번째 제출이 안 나갔다")
            V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
            #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == round && store.miniGameSubmittingKinds.isEmpty })
            let retryAt = try #require(store.miniGamePendingSubmits.first?.nextRetryAt, "망 실패에 백오프가 안 섰다")
            waits.append(retryAt.timeIntervalSince(t0))
            // 창 열기 · 앱 재활성화(잦다) — 기다림을 풀지 않으므로 이 인편은 지금 나가지 않는다.
            store.retryMiniGamePendingSubmitIfAny()
            store.retryMiniGamePendingSubmitIfAny()
            #expect(store.miniGamePendingSubmits.first?.nextRetryAt == retryAt, "창 열기 · 재활성화가 백오프를 풀었다 — 끊긴 채 창을 오가면 두드린다")
            #expect(store.miniGamePendingSubmits.nextStep(for: .tetris, at: t0) == .wait)
            #expect(store.miniGameSubmittingKinds.isEmpty, "백오프 중인데 제출을 띄웠다")
            // 깨어남(연결 회복)은 기다림을 풀고 민다 — 다음 실패를 만든다.
            store.retryMiniGamePendingSubmitAfterReconnect()
        }
        #expect(waits == [60, 120, 240, 300, 300], "스토어의 망 실패 백오프가 안 는다: \(waits)")
        // too_fast 는 고정 표 그대로(늘지 않는다 — 곧 하한을 넘는 판을 오래 세우지 않게).
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 })
        #expect(mgoCount(host, "minigame_submit_score") == 6, "깨어남 한 번에 제출 한 번이어야 한다 — 그 밖의 길이 두드렸다")
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: #"{"status":"too_fast"}"#)
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 6 && store.miniGameSubmittingKinds.isEmpty })
        #expect(store.miniGamePendingSubmits.first?.nextRetryAt == t0.addingTimeInterval(60), "too_fast 백오프까지 늘었다")
        #expect(mgoCount(host, "minigame_start_round") == 0, "인편이 살아 있는데 start_round 가 나갔다")
    }

    /// ⑦ 23:59:55 에 깨어나 밀기는 통과했는데(자정 전) 깨어남 게이트가 10초를 붙들어 00:00:05 에 보내게 되는 경우 — 보내지 않는다(검토 important-2).
    /// 확인은 세션 재시도 닫힘 **안**이라 401 갱신 뒤의 재시도도 같은 문을 지난다(아이폰 시험 ⑦이 그 길을 잰다).
    /// 기준선: 게이트가 자정 전에 열리면 그대로 나간다(이 시험이 보내기를 셀 줄 안다).
    @Test("⑦ 깨어남 게이트가 자정을 넘겨 열리면 보내지 않고 자정 넘김으로 버린다 — 서버엔 한 글자도 안 나간다")
    func aSendHeldPastMidnightIsDropped() async throws {
        for crosses in [true, false] {
            let host = crosses ? "v0409-mgo-gate-midnight" : "v0409-mgo-gate-before"
            let store = mgoStore(host: host, at: mgoKST(2026, 12, 14, 23, 59, 55))
            store.isMiniGamePanelVisible = true
            // 깨어남 게이트가 서 있다(망 결합을 기다리는 중). 시험이 연다.
            let gate = Task<Void, Never> { @MainActor in try? await Task.sleep(for: .seconds(3_600)) }
            store.wakeGateTask = gate
            mgoArm(store, token: "tok-gate", at: mgoKST(2026, 12, 14, 23, 50))
            store.recordMiniGameScore(kind: .tetris, score: 99_000)
            #expect(await TestWait.until { store.miniGameSubmittingKinds.contains(.tetris) }, "전제: 제출이 게이트 앞에서 기다린다")
            #expect(store.miniGamePendingSubmits.count == 1, "전제: 자정 전이라 밀기가 통과시켰다")
            let opensAt = crosses ? mgoKST(2026, 12, 15, 0, 0, 5) : mgoKST(2026, 12, 14, 23, 59, 58)
            store.clock = { opensAt }
            gate.cancel()
            if crosses {
                #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty && store.miniGameSubmittingKinds.isEmpty },
                        "자정을 넘겨 게이트가 열렸는데 인편이 남았다")
                #expect(mgoCount(host, "minigame_submit_score") == 0, "자정을 넘겨 보냈다 — 서버가 다른 날 순위표에 적는다")
                #expect(store.miniGameSubmitNotice == MiniGameSubmitText.dayPassed, "창이 열려 있는데 한 줄을 안 말했다")
                #expect(store.defaults.data(forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID)) == nil, "버린 인편이 디스크에 남았다")
            } else {
                #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 }, "기준선: 자정 전에 열린 게이트 뒤 제출이 안 나갔다")
                V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: mgoOK)
                #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty && store.miniGameSubmitNotice == nil })
            }
        }
    }

    /// ⑧ 00:10 — 어제 판을 버리며 세운 한 줄을 같은 밀기에서 오늘 판의 망 실패('올리는 중')가 곧바로 덮지 않는다(검토 nit-5). 다음 성공이 지운다.
    @Test("⑧ 자정 넘김 한 줄은 오늘 판의 '올리는 중'이 덮지 않는다 · 다음 성공이 지운다")
    func theDayPassedLineSurvivesTheNextFailure() async throws {
        let host = "v0409-mgo-daypassed-line"
        let defaults = CheckTestScratch.defaults(host)
        let now = mgoKST(2026, 12, 15, 0, 10)
        let yesterday = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 120_000, token: nil, tokenIssuedAt: nil,
                                              recordedAt: mgoKST(2026, 12, 14, 23, 50), attempts: 2)
        let today = MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 8_000, token: "tok-today", tokenIssuedAt: mgoKST(2026, 12, 15, 0, 5),
                                          recordedAt: mgoKST(2026, 12, 15, 0, 5), attempts: 0)
        defaults.set(try JSONEncoder().encode([yesterday, today]), forKey: WorkTimerStore.miniGamePendingKey(userID: mgoUserID))
        let store = mgoStore(host: host, defaults: defaults, at: now)
        store.isMiniGamePanelVisible = true
        store.handleWake()
        #expect(store.miniGamePendingSubmits.map(\.score) == [8_000], "어제 판을 남겼다")
        #expect(store.miniGameSubmitNotice == MiniGameSubmitText.dayPassed, "전제: 창이 열려 있어 그 자리에서 말했다")
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 }, "전제: 오늘 판을 보냈다")
        V0339GateURLProtocol.fail(host: host, containing: "minigame_submit_score")
        #expect(await TestWait.until { store.miniGamePendingSubmits.first?.attempts == 1 && store.miniGameSubmittingKinds.isEmpty })
        #expect(store.miniGameSubmitNotice == MiniGameSubmitText.dayPassed, "어제 판의 한 줄을 오늘 판의 '올리는 중'이 덮었다")
        store.handleWake()
        #expect(await TestWait.until { mgoHeld(host, "minigame_submit_score") == 1 })
        V0339GateURLProtocol.release(host: host, containing: "minigame_submit_score", json: mgoOK)
        #expect(await TestWait.until { store.miniGamePendingSubmits.isEmpty && store.miniGameSubmitNotice == nil }, "올라갔는데 지난 한 줄이 남았다")
    }
}
