import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 아잉 언덕 드라이브 1:1 — 폰 규칙 시험(가지 ios-hill-1206 · 대표 #d_BUsrA9tavC4Q · 계약 CONTRACT-hill-duel.md).
//
// 맥 1:1 검토(bb540cd4)가 찾은 열 가지 규칙을 **폰 시험 스택**(MobileStubURLProtocol · 붙잡기 BaseHold · 진짜 코어 스토어)에서 결과로 잰다:
//   (1) §6-5 끝 뒤 finished 까지 1~2초마다 state  (2) 멎은 보고 3초 뒤 놓기 · 늦은 옛 답 버리기  (3) 방송 살아 있으면 3초 · 아니면 1초
//   (4) frames null → 채널 닫기 · 다시 오면 열기  (5) 문 닫힘 → 입구 · 받은 신청 · 배지까지 숨김(폰 앱 모델)  (6) 판 상태 묻기는 하나만
//   (7) 새 판이 앞 판 페달을 내림  (8) 토큰 바뀌면 방송 채널 토큰도  (9) 유령 250ms 늦춘 보간 · 순서 늦은 장 버림 · 1초 끊기면 흐리게 + 글자
//   (10) 출발은 start_at 에 action() 으로만 · 출발 전 누름은 페달 값만.
// 그리고 폰 배선: 앱 내림 → 페달 놓기 · 돌아오면 판 상태 다시 묻기 · 한 사람 한 판 입구 막기 · 미션 줄 '맥에서' 빼기 · 타일 짧은 이름.
// ★ 단언마다 값 하나만 바꾼 기준선을 둔다(같은 입력만 비교하면 영원히 초록).

@MainActor
private func hdpPump(_ store: HillDuelStore) async {
    _ = await baseWaitUntil { !store.reportInFlight }
    _ = await baseWaitUntil { store.statePollSentUptime == nil }
}

@MainActor
@Suite("언덕 1:1 폰 — 코어 규칙 열 가지(결과로)", .serialized)
struct V1024HillDuelPhoneRuleTests {
    // MARK: (1) 계약 §6-5

    /// 없으면: 상대 보고와 같은 순간에 낸 끝 보고는 서버가 판을 못 닫고 active 로 돌려준다 — 초인종만 기다리면 결과가 1분 늦는다.
    @Test("(1) §6-5: 끝 보고가 active 로 돌아오면 finished 까지 1~2초마다 state — 닫히면 멈춘다", arguments: ["goal", "time"])
    func overlappedEndKeepsAsking(kind: String) async throws {
        let clock = HDPClock()
        let start = clock.wallMs
        let goalM = kind == "goal" ? 25 : 1_000
        let limitS = kind == "time" ? 6 : 180
        let closeAt = 4   // 다섯째 state 에서야 닫힌다
        let book = HDPBook()
        let (store, server, _) = hdpMake("overlap-\(kind)", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        let reply: GamesStubServer.Responder = { request in
            let rpc = request.rpcName ?? ""
            let index = book.index(rpc)
            if rpc == "hill_duel_report" {
                book.note(seq: hdpInt(request.bodyText, "p_seq") ?? 0, dist: hdpInt(request.bodyText, "p_dist_m") ?? 0, goalM: goalM)
            }
            let s = book.snapshot()
            let closed = rpc == "hill_duel_state" && index >= closeAt
            return .json(hdpAction(state: hdpStateJSON(
                status: closed ? "finished" : "active", nowMs: start, startMs: start, meSeq: s.seq, meDist: s.dist,
                meGoalMs: s.goal ? start + 1 : nil, result: closed ? "challenger_win" : nil, winner: closed ? hdpMe : nil,
                reason: closed ? kind : nil, finalMe: closed ? s.dist : nil, finalOp: closed ? 0 : nil, frames: !closed,
                goalM: goalM, limitS: limitS)))
        }
        server.setDefault("hill_duel_report", reply)
        server.setDefault("hill_duel_state", reply)
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: start, startMs: start, goalM: goalM, limitS: limitS)))
        store.pedal(gas: true, down: true)
        var endedAt: Double?
        var finishedAt: Double?
        var reportsAfterEnd: Int?
        var t = 0.0
        while t < 40, finishedAt == nil || t < (finishedAt ?? 0) + 3 {
            store.tick()
            await hdpPump(store)
            if endedAt == nil, store.game?.endReason != nil { endedAt = t }
            if let e = endedAt, reportsAfterEnd == nil, t >= e + 0.5 { reportsAfterEnd = server.requests("hill_duel_report").count }
            if finishedAt == nil, store.match?.isFinished == true { finishedAt = t }
            clock.advance(0.05)
            t += 0.05
        }
        let ended = try #require(endedAt, "엔진이 끝나지 않았다")
        let finished = try #require(finishedAt, "판이 끝나지 않았다 — active 를 받고 묻기를 멈췄다")
        #expect(store.match?.outcome == .win && store.match?.endReason == (kind == "goal" ? .goal : .time))
        // 다섯 번(넷 active · 다섯째 finished) — 닫힌 뒤 3초 동안 더 묻지 않았다.
        #expect(server.requests("hill_duel_state").count == closeAt + 1, "state \(server.requests("hill_duel_state").count)번")
        // 1~2초마다: 끝에서 4~8.5초 안에 닫힌다. ★ 기준선: 걸음마다(0.05초) 물었다면 0.3초 안에 닫혔다.
        #expect((3.5...8.5).contains(finished - ended), "끝 뒤 \(finished - ended)초에 닫혔다")
        let settled = try #require(reportsAfterEnd)
        #expect(server.requests("hill_duel_report").count == settled, "끝 보고가 적힌 뒤에도 보고를 냈다")
    }

    // MARK: (2) 멎은 보고

    /// 없으면: 멎은 보고 하나(망 바뀜 · 반쯤 열린 연결)가 그동안 모든 보고를 막아 서버가 15초 침묵 패를 낸다.
    @Test("(2) 멎은 보고: 2.9초엔 기다리고 3.1초에 놓고 새로 낸다 · 늦게 온 옛 답은 나가 있는 새 보고의 자리를 풀지 않는다")
    func stalledReportIsAbandoned() async throws {
        let clock = HDPClock()
        let start = clock.wallMs - 10_000
        let (store, server, _) = hdpMake("stall", clock: clock)
        defer { BaseHoldURLProtocol.uninstall(host: server.host); MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_report") { request in
            .json(hdpAction(state: hdpStateJSON(nowMs: 1_800_000_000_000, startMs: start, meSeq: hdpInt(request.bodyText, "p_seq") ?? 0)))
        }
        let first = BaseHold.rpc("hill_duel_report", host: server.host)
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: 5)))
        store.tick()
        #expect(await first.waitHeld(1))
        #expect(store.reportInFlight)
        clock.advance(2.9)
        store.tick()
        await baseBarrier(store.host!.service)
        #expect(first.held == 1 && server.requests("hill_duel_report").isEmpty && store.reportInFlight,
                "★ 기준선: 3초 전엔 나가 있는 보고를 기다린다")
        clock.advance(0.2)
        store.tick()
        #expect(await baseWaitUntil { server.requests("hill_duel_report").count == 1 }, "멎은 보고를 놓고 새 보고를 냈어야 한다")
        _ = await baseWaitUntil { !store.reportInFlight }
        #expect(store.match?.mySeq == 7 && !store.connectionTrouble, "새 보고 seq 7 이 적혔다 · 멎음 한 번은 연결 문제가 아니다")
        // 셋째 보고를 붙잡아 둔 채 첫 보고의 늦은 답을 흘린다.
        let third = BaseHold.rpc("hill_duel_report", host: server.host)
        clock.advance(1.1)
        store.tick()
        #expect(await third.waitHeld(1))
        #expect(await first.releaseAndWaitDelivered())
        await baseBarrier(store.host!.service)
        #expect(store.reportInFlight, "늦게 온 첫 보고의 답이 셋째 보고의 자리를 풀었다")
        #expect(store.match?.mySeq == 7, "늦은 옛 답(seq 6)이 판을 되돌렸다")
        #expect(await third.releaseAndWaitDelivered())
        _ = await baseWaitUntil { !store.reportInFlight }
        let seqs = server.requests("hill_duel_report").compactMap { hdpInt($0.bodyText, "p_seq") }.sorted()
        #expect(seqs == [6, 7, 8], "놓은 뒤 새 보고는 다음 seq — \(seqs)")
        #expect(store.match?.mySeq == 8)
    }

    // MARK: (3) 보고 박자

    /// 없으면: 거리가 안 늘면 보고를 멈춰 15초 침묵 = 패 · 방송이 끊겼는데 3초 박자로 남아 상대 막대가 늦는다.
    @Test("(3) 보고 박자: 방송 없으면 1초 · 붙었고 유령이 살아 있으면 3초 · 유령이 1초 넘게 끊기면 다시 1초")
    func reportCadenceFollowsBroadcastHealth() async throws {
        let clock = HDPClock()
        let start = clock.wallMs - 1_000
        let (store, server, _) = hdpMake("cadence", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_report") { request in
            .json(hdpAction(state: hdpStateJSON(nowMs: 1_800_000_000_000, startMs: start, meSeq: hdpInt(request.bodyText, "p_seq") ?? 0)))
        }
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start)))
        var ghostSeq = 0
        func run(seconds: Double, ghost: Bool = false) async {
            var t = 0.0
            while t < seconds - 0.0001 {
                if ghost, Int((t * 10).rounded()) % 2 == 0 {
                    ghostSeq += 1
                    store.receiveFrameEvent(.frame(hdpFrame(seq: ghostSeq, tick: ghostSeq * 24)))
                }
                store.tick()
                await hdpPump(store)
                clock.advance(0.1)
                t += 0.1
            }
        }
        await run(seconds: 6)
        let plain = server.requests("hill_duel_report").count
        #expect((5...7).contains(plain), "방송 없으면 1초마다 — 6초에 \(plain)번")
        store.receiveFrameEvent(.transport(.joined))
        await run(seconds: 9, ghost: true)
        let healthy = server.requests("hill_duel_report").count - plain
        #expect((2...4).contains(healthy), "방송이 살아 있으면 3초마다 — 9초에 \(healthy)번")
        // ★ 대조: 같은 채널이 붙은 채 상대 프레임만 1초 넘게 끊겼다 → 다시 1초.
        await run(seconds: 6)
        let broken = server.requests("hill_duel_report").count - plain - healthy
        #expect(store.framesJoined && !store.broadcastHealthy(at: clock.up))
        #expect((5...7).contains(broken), "유령이 끊기면 1초마다 — 6초에 \(broken)번")
        let seqs = server.requests("hill_duel_report").compactMap { hdpInt($0.bodyText, "p_seq") }
        #expect(seqs == seqs.sorted() && Set(seqs).count == seqs.count, "seq 는 늘기만 한다")
        #expect(store.game?.score == 0, "페달을 안 밟았다 — 거리 0 인데도 보냈다")
    }

    // MARK: (4) 방송 스위치

    @Test("(4) frames null → 채널을 닫고 1초 박자로 · 다시 오면 연다(기준선: 켜진 채 온 state 는 그대로)")
    func framesNullClosesChannel() throws {
        let clock = HDPClock()
        let spy = HDPSpyChannel()
        let (store, server, _) = hdpMake("frames-null", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.makeFrameChannel = { spy }
        let start = clock.wallMs - 5_000
        func state(seq: Int, frames: Bool) throws -> HillDuelStatePayload {
            try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, frames: frames))
        }
        store.applyState(try state(seq: 3, frames: true))
        #expect(spy.connects.map(\.topic) == ["hill_duel:\(hdpMatch)"])
        store.receiveFrameEvent(.transport(.joined))
        store.receiveFrameEvent(.frame(hdpFrame(seq: 1, tick: 600)))
        #expect(store.broadcastHealthy(at: clock.up))
        store.applyState(try state(seq: 4, frames: true))
        #expect(spy.disconnects == 0 && store.framesJoined && spy.connects.count == 1, "★ 기준선: 켜진 채면 그대로 둔다")
        store.applyState(try state(seq: 5, frames: false))
        #expect(spy.disconnects == 1 && store.frameTopicOpen == nil && !store.framesJoined, "방송이 꺼졌는데 채널이 남았다")
        #expect(!store.broadcastHealthy(at: clock.up), "닫혔으니 보고는 1초 박자로 돌아간다")
        store.applyState(try state(seq: 6, frames: true))
        #expect(spy.connects.count == 2, "방송이 다시 켜지면 다시 연다")
    }

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥 · 아이폰도 같은 자리): 정책이 방송 토픽을 거절해도 보고 응답마다 `applyState` 가 채널을 다시
    /// 열어 1초마다 소켓을 새로 붙였다 거절당한다(방송이 없으니 보고가 1초 박자 — 3분 판 내내 180번 · 폰은 배터리 · 데이터). 같은 판 ·
    /// 같은 토큰이면 다시 열지 않고, 로그인 토큰이 바뀌거나 서버가 방송을 껐다 켜면 한 번 더 열어 본다. 끊김은 잇달아 세 번까지만 다시 열고,
    /// 붙으면 다시 센다.
    @Test("(4b) 방송 거절 · 잇단 실패 셋이면 접는다 — 보고 응답이 다시 열지 않는다 · 새 토큰 · 방송 껐다 켬이면 다시 연다 · 붙으면 실패 수를 다시 센다")
    func rejectedBroadcastStaysClosedUntilTheTokenOrTheSwitchChanges() async throws {
        let clock = HDPClock()
        let spy = HDPSpyChannel()
        let (store, server, host) = hdpMake("frames-giveup", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.makeFrameChannel = { spy }
        let start = clock.wallMs - 5_000
        func state(_ seq: Int, frames: Bool = true) throws -> HillDuelStatePayload {
            try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, frames: frames))
        }
        let unauthorized = HillDuelFrameChannelEvent.transport(.joinRejected(.unauthorized))
        store.applyState(try state(3))
        #expect(spy.connects.count == 1)
        store.receiveFrameEvent(unauthorized)
        #expect(store.frameTopicOpen == nil)
        for seq in 4...8 { store.applyState(try state(seq)) }   // 보고 응답 다섯 번(1초 박자)
        #expect(spy.connects.count == 1, "거절당한 방송을 보고 응답마다 다시 열었다 — \(spy.connects.count)번")
        #expect(!store.broadcastHealthy(at: clock.up), "방송이 없으니 보고는 1초 박자")
        // 토큰이 바뀌면 한 번 더 열어 본다(거절이 옛 토큰 탓일 수 있다).
        host.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: hdpMe)
        store.applyState(try state(9))
        #expect(spy.connects.map(\.token) == ["access-token-1", "access-token-2"], "새 토큰으로 다시 열어야 한다 — \(spy.connects.map(\.token))")
        store.receiveFrameEvent(unauthorized)
        store.applyState(try state(10))
        store.applyState(try state(11))
        #expect(spy.connects.count == 2, "같은 토큰으로 또 열었다")
        // 서버가 방송을 껐다가(frames null) 다시 켜면 연다(계약 §7).
        store.applyState(try state(12, frames: false))
        #expect(spy.connects.count == 2)
        store.applyState(try state(13))
        #expect(spy.connects.count == 3, "서버가 방송을 다시 켰는데 열지 않았다")
        // 새 판이면 풀린다 — 앞 판에서 같은 토큰으로 접었어도 판이 끝나면 접은 표를 버려, 다음 판의 방송은 연다(같은 토큰 그대로).
        store.receiveFrameEvent(unauthorized)
        store.applyState(try state(14))
        #expect(spy.connects.count == 3, "같은 토큰으로 또 열었다")
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(status: "finished", nowMs: clock.wallMs, startMs: start,
                                                                              meSeq: 15, result: "draw", reason: "time", frames: false)))
        #expect(store.framesGaveUpToken == nil, "끝난 판이 접은 표를 들고 있다")
        let nextMatch = "bbbbbbbb-0000-4000-8000-0000000000bb"
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000, meSeq: 1,
                                                                              matchID: nextMatch)))
        #expect(spy.connects.count == 4 && spy.connects.last?.topic == "hill_duel:\(nextMatch)",
                "새 판인데 방송을 열지 않았다 — \(spy.connects.map(\.topic))")

        // ★ 기준선: 끊김(closed)은 잠깐 뒤 다시 연다 — 붙으면 실패 수를 다시 세어, 잇달아 세 번 실패해야 접는다.
        let flakySpy = HDPSpyChannel()
        let (flaky, flakyServer, _) = hdpMake("frames-flaky", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: flakyServer.host) }
        flaky.makeFrameChannel = { flakySpy }
        flaky.frameRetryDelaySeconds = 0.01
        flaky.applyState(try state(3))
        for round in 1...4 {
            flaky.receiveFrameEvent(.transport(.joined))
            flaky.receiveFrameEvent(.transport(.closed(code: nil)))
            #expect(await baseWaitUntil { flakySpy.connects.count == round + 1 }, "붙었다 끊긴 뒤 다시 열지 않았다(\(round)번째)")
        }
        #expect(flakySpy.connects.count == 5, "붙었다 끊기기 네 번 — 매번 다시 열어야 한다(붙으면 다시 센다)")
        flaky.receiveFrameEvent(.transport(.joined))
        for round in 1...3 {
            flaky.receiveFrameEvent(.transport(.closed(code: nil)))
            #expect(await baseWaitUntil { flakySpy.connects.count == 5 + round }, "잇단 끊김 \(round)번째를 다시 열지 않았다")
        }
        flaky.receiveFrameEvent(.transport(.closed(code: nil)))
        await baseYield(turns: 8)
        #expect(flakySpy.connects.count == 8, "붙지 못한 채 잇단 끊김은 세 번까지만 다시 연다 — \(flakySpy.connects.count)번")
        #expect(flaky.framesGaveUpToken != nil)
        flaky.applyState(try state(4))
        #expect(flakySpy.connects.count == 8, "접은 방송을 보고 응답이 다시 열었다")
    }

    // MARK: (6) 판 상태 묻기는 하나만

    /// 없으면: 망이 멎으면 1초마다 state 가 쌓여 수십 개가 한꺼번에 돌아온다.
    @Test("(6) 판 상태 묻기는 한 번에 하나 — 나가 있는 동안(3초 전) 새로 안 낸다 · 기준선: 답이 오면 1초 뒤 다음을 낸다")
    func onlyOneStatePollInFlight() async throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("one-poll", clock: clock)
        defer { BaseHoldURLProtocol.uninstall(host: server.host); MobileStubURLProtocol.unregister(host: server.host) }
        // 둘 다 준비는 했지만 시작 시각이 아직 없다 — 판 루프가 1초마다 state 로 시작을 기다린다.
        let waiting = hdpStateJSON(nowMs: clock.wallMs, startMs: nil, meReady: true, opReady: false)
        server.setDefault("hill_duel_state") { _ in .json(hdpAction(state: waiting)) }
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, waiting))
        let hold = BaseHold.rpc("hill_duel_state", host: server.host, limit: 1)
        store.tick()
        #expect(await hold.waitHeld(1))
        for _ in 0..<25 {   // 2.5초 — 1초 박자가 둘 지났다
            clock.advance(0.1)
            store.tick()
        }
        await baseBarrier(store.host!.service)
        #expect(hold.held == 1 && server.requests("hill_duel_state").isEmpty, "나가 있는 조회 위에 또 냈다")
        #expect(await hold.releaseAndWaitDelivered())
        _ = await baseWaitUntil { store.statePollSentUptime == nil }
        // ★ 기준선: 답이 돌아온 뒤에는 1초 박자로 다음 조회가 나간다.
        for _ in 0..<12 {
            clock.advance(0.1)
            store.tick()
            await hdpPump(store)
        }
        #expect(server.requests("hill_duel_state").count >= 2, "답이 온 뒤에도 묻지 않았다 — \(server.requests("hill_duel_state").count)")
    }

    // MARK: (7) 새 판은 앞 판 페달을 내린다

    @Test("(7) 새 판: 앞 판 끝을 못 받은 채 다른 판이 오면 밟힌 가속이 새 판 엔진으로 옮겨 가지 않는다(기준선: 새 판에서 다시 밟으면 간다)")
    func newMatchReleasesPedals() throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("new-match", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        let firstStart = clock.wallMs - 2_000
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: firstStart)))
        store.pedal(gas: true, down: true)
        #expect(store.gasHeld, "앞 판에서 가속을 밟았다")
        // 앞 판의 끝(finished)을 이 기기가 못 받았다(앱을 내린 사이 닫혔다) — 그 사이 새 신청을 받아 **다른 판의 state 가 곧바로** 온다.
        // 손가락은 아직 가속 위다(놓음이 안 왔다). 판 끝이 페달을 놓는 길(endedUptime · finished)은 이 순서에선 지나가지 않는다.
        let secondID = "bbbbbbbb-0000-4000-8000-0000000000bb"
        let secondStart = clock.wallMs + 1_000
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: secondStart, matchID: secondID)))
        #expect(store.match?.id == secondID && !store.gasHeld && store.game?.gasHeld == false, "새 판이 앞 판 가속을 물려받았다")
        clock.advance(3)
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.score == 0, "손 안 댄 새 판이 굴렀다 — \(store.game?.score ?? -1) m")
        // ★ 기준선: 새 판에서 다시 밟으면 간다.
        store.pedal(gas: true, down: true)
        clock.advance(3)
        store.catchUpEngine(at: clock.up)
        #expect((store.game?.score ?? 0) > 0)
    }

    // MARK: (8) 토큰 갱신

    @Test("(8) 로그인 토큰이 바뀌면 다음 방송 장 앞에 채널 토큰도 바꾼다(기준선: 안 바뀌면 안 보낸다)")
    func tokenChangePushesToChannel() throws {
        let clock = HDPClock()
        let spy = HDPSpyChannel()
        let (store, server, host) = hdpMake("token", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_report") { _ in .json(hdpAction()) }
        store.makeFrameChannel = { spy }
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 1_000)))
        #expect(spy.connects.first?.token == "access-token-1")
        store.receiveFrameEvent(.transport(.joined))
        for _ in 0..<10 { clock.advance(0.1); store.tick() }
        #expect(spy.sent >= 3 && spy.pushedTokens.isEmpty, "★ 기준선: 같은 토큰이면 밀어 넣지 않는다(장 \(spy.sent))")
        host.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: hdpMe)
        for _ in 0..<5 { clock.advance(0.1); store.tick() }
        #expect(spy.pushedTokens == ["access-token-2"], "바뀐 토큰을 한 번만 밀어 넣어야 한다 — \(spy.pushedTokens)")
        #expect(store.frameAccessToken == "access-token-2")
    }

    // MARK: (9) 유령

    @Test("(9) 유령: 250ms(30걸음) 늦춘 자리를 두 장 사이로 보간 · 순서 늦은 장은 버린다 · 1초 끊기면 흐리게 + '연결 확인 중'")
    func ghostDelayInterpolationAndStale() throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("ghost", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 10_000,
                                                                              frames: false)))
        // 0.2초마다 한 장(24걸음) — 600 · 624 · … · 720.
        for i in 0..<6 {
            store.applyFrame(hdpFrame(seq: i + 1, tick: 600 + 24 * i))
            if i < 5 { clock.advance(0.2) }
        }
        store.advanceGhost(at: clock.up)
        let pose = try #require(store.ghost.pose())
        // 머리 = 최신 720 − 30 = 690 → 672(67.2 m)와 696(69.6 m) 사이 69.0 m. ★ 기준선: 늦추지 않으면 72.0 m · 보간 없으면 67.2/69.6.
        #expect(abs(pose.x - 69.0) < 0.001, "유령 x \(pose.x) — 250ms 늦춘 보간이 아니다")
        #expect(pose.x < Double(hdpFrame(seq: 6, tick: 720).xCentimeters) / 100)
        // 순서 늦은 장(seq 4 — 이미 본 번호 · 걸음 648 도 최신 720 보다 뒤)은 더 먼 거리를 실어도 버린다. ★ 기준선: 새 번호(seq 7)는 받는다.
        // (번호가 작아도 걸음이 앞선 장은 받는다 — 다시 켠 상대 · 아래 (9b).)
        let before = store.snapshot(at: clock.up).opponentDistance
        store.applyFrame(HillDuelFrame(seq: 4, tick: 648, xCentimeters: 90_000, yCentimeters: 0, angle4096: 0, distance: 900, status: .running))
        #expect(store.snapshot(at: clock.up).opponentDistance == before && store.ghost.lastSeq == 6, "늦은 장을 받았다")
        store.applyFrame(hdpFrame(seq: 7, tick: 744, distance: 300))
        #expect(store.snapshot(at: clock.up).opponentDistance == 300 && store.ghost.lastSeq == 7)
        // 흐리게: 0.9초는 살아 있음 · 1.1초는 끊김 — 글자 겹이 '연결 확인 중'을 낸다.
        clock.advance(0.9)
        var shot = store.snapshot(at: clock.up)
        #expect(!shot.ghostStale && GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false) == .none)
        clock.advance(0.2)
        shot = store.snapshot(at: clock.up)
        #expect(shot.ghostStale)
        #expect(GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false)
                == .pills([.init(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning)]))
        #expect(GamesHillDuelPalette.ghostAlpha(stale: true) == 0.2 && GamesHillDuelPalette.ghostAlpha(stale: false) == 0.38)
        #expect(GamesHillDuelPalette.ghost == GamesHillRGB(hex: 0xFFC978))
    }

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥 · 아이폰도 같은 자리): 상대 앱이 판 중에 죽었다 다시 켜지면 방송 번호(`u`)가 1 부터 다시 센다 —
    /// 번호만 보는 유령은 새 번호가 앞 번호를 넘을 때까지 모든 장을 버려 남은 판 내내 '연결 확인 중'에 멈춘다. 걸음이 앞선 장은 번호가 작아도
    /// 받는다. 순서 늦은 장(한 앱의 번호 · 걸음은 같이 는다)은 걸음이 뒤라 그대로 버린다.
    @Test("(9b) 다시 켠 상대: 번호가 1 부터여도 걸음이 앞선 장은 받아 '연결 확인 중'이 풀린다 — 뒤 걸음 · 같은 걸음의 낮은 번호 · 앞 프로세스의 늦은 장은 버린다")
    func ghostTakesARestartedSendersFrames() throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("ghost-restart", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 60_000,
                                                                              frames: false)))
        /// 한 장을 넣고, 유령이 받았는지(최신 장이 바로 그 장인지).
        func take(_ frame: HillDuelFrame) -> Bool {
            store.applyFrame(frame)
            return store.ghost.latest == frame
        }
        // 앞 프로세스: 60초(7,200걸음) · 번호 300 까지 보내고 죽었다.
        #expect(take(hdpFrame(seq: 299, tick: 7_176)))
        clock.advance(0.2)
        #expect(take(hdpFrame(seq: 300, tick: 7_200)))
        // 다시 켠 앱이 엔진을 출발부터 따라잡는 동안의 장(걸음이 뒤)은 버린다 — 유령은 끊긴 채.
        clock.advance(2.8)
        #expect(!take(hdpFrame(seq: 1, tick: 2_400)), "따라잡는 중인 뒤 걸음 장을 받았다")
        var shot = store.snapshot(at: clock.up)
        #expect(shot.ghostStale && GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false)
                == .pills([.init(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning)]))
        // 걸음이 앞선 장은 번호가 작아도 받는다.
        clock.advance(0.2)
        #expect(take(hdpFrame(seq: 2, tick: 7_560)), "다시 켠 상대의 앞선 걸음 장을 버렸다")
        clock.advance(0.2)
        #expect(take(hdpFrame(seq: 3, tick: 7_584)))
        shot = store.snapshot(at: clock.up)
        #expect(!shot.ghostStale && GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false) == .none,
                "유령이 '연결 확인 중'에서 풀려야 한다")
        #expect(store.ghost.lastSeq == 3, "번호표는 다시 켠 앱의 번호로 이어 간다")
        // 그 뒤로도 순서 늦은 장은 버린다 — 새 앱의 늦은 장(번호 · 걸음 둘 다 뒤) · 앞 프로세스의 늦은 장(번호는 커도 걸음이 뒤).
        #expect(!take(hdpFrame(seq: 2, tick: 7_560)))
        #expect(!take(hdpFrame(seq: 301, tick: 7_224)), "앞 프로세스의 늦게 온 장을 받았다")
        // ★ 기준선: 같은 걸음에 번호만 작은 장은 여전히 버린다(받는 것은 걸음이 앞설 때뿐).
        #expect(!take(hdpFrame(seq: 1, tick: 7_584)))
        #expect(take(hdpFrame(seq: 4, tick: 7_584)), "끝난 엔진(걸음 멈춤)의 다음 번호 장은 받는다")
    }

    /// 없으면(12-07 검토 F1 · 맥 같은 코어): 상대가 결승 · 커피 끝을 내면 그쪽 방송은 끝난 뒤 1초만 오고 멎는다 — 아직 달리는 내 판에
    /// 유령이 흐려지고 '연결 확인 중'이 뜬다. 끝난 상대는 끊김이 아니다: 겹 없음 · 유령은 끝 장 자리 · 판 아래 칩 '상대 결승/커피 끝'.
    /// 끝 장을 놓쳐 마지막 장이 '달림'이어도 서버 state 의 상대 끝(goal_at · out_at)이 먼저다.
    @Test("(9c) 상대 끝: 방송이 멎어도 '연결 확인 중' 없음 · 유령은 끝 자리 · 칩(기준선: 마지막 장이 달림이면 '연결 확인 중')",
          arguments: [HillGame.DuelStatus.finished, .outOfCoffee])
    func opponentDoneIsNotAConnectionProblem(status: HillGame.DuelStatus) throws {
        let clock = HDPClock()
        let label = status == .finished ? "done-goal" : "done-out"
        let (store, server, _) = hdpMake(label, clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 60_000,
                                                                              frames: false)))
        store.applyFrame(hdpFrame(seq: 1, tick: 7_000))
        clock.advance(0.2)
        store.applyFrame(hdpFrame(seq: 2, tick: 7_024, status: status))
        clock.advance(1.5)
        let model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        #expect(store.ghost.isStale(at: clock.up), "유령 장부는 1초 넘게 멎었다")
        #expect(model.shot.hasGhost && !model.shot.ghostStale && model.shot.opponentStatus == status)
        #expect(model.overlay == .none, "끝난 상대인데 겹이 섰다: \(model.overlay)")
        #expect(model.opponentStatusLine == "상대 " + (status == .finished ? "결승" : "커피 끝"), "판 아래 상대 칩")
        #expect(HillDuelNoticeText.ghostChip(model.shot.opponentStatus) == (status == .finished ? "결승" : "커피 끝"), "유령 이름표 칩")
        #expect(model.ghost?.status == status && model.ghost?.x == 702.4, "유령이 끝 장 자리에 서지 않았다")

        // ★ 기준선: 같은 흐름에 마지막 장이 달림이면 끊김 — '연결 확인 중' · 칩 없음.
        let (running, runningServer, _) = hdpMake(label + "-baseline", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: runningServer.host) }
        running.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 60_000,
                                                                                frames: false)))
        running.applyFrame(hdpFrame(seq: 1, tick: 7_000))
        clock.advance(0.2)
        running.applyFrame(hdpFrame(seq: 2, tick: 7_024))
        clock.advance(1.5)
        let cut = GamesHillDuelMatchModel.make(running, now: clock.up, myCharacter: nil)
        #expect(cut.shot.ghostStale && cut.opponentStatusLine == nil && HillDuelNoticeText.ghostChip(cut.shot.opponentStatus) == nil)
        #expect(cut.overlay == .pills([.init(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning)]))

        // 서버 끝이 먼저: 끝 장을 놓쳐 마지막 장이 달림인데 state 가 상대 끝을 싣는다 → 겹 없음 · 칩.
        let at = clock.wallMs - 1_000
        running.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 62_000, opGoalMs: status == .finished ? at : nil,
            opOutMs: status == .outOfCoffee ? at : nil, frames: false)))
        let told = GamesHillDuelMatchModel.make(running, now: clock.up, myCharacter: nil)
        #expect(told.shot.opponentStatus == status && told.overlay == .none, "서버가 상대 끝을 실었는데 '연결 확인 중'")
    }

    /// 경계(12-07 검토 F1 · 맥 같은 코어): 상대 결승 직후 **늦게 온 옛 장**('달림' · 끝 장보다 앞 걸음)은 버려진다. **늦게 온 옛 state**
    /// (같은 내 seq · 상대 끝 칸 없음)도 서버에 선 상대 결승을 지우지 않는다 — 끝 장을 놓친 판에서 지우면 '연결 확인 중'이 다시 떴다.
    /// ★ 기준선: 상대 끝을 알기 전 같은 멎음은 '연결 확인 중'이다.
    @Test("(9d) 상대 끝 경계: 늦게 온 옛 장 · 옛 state 가 끝을 되돌리지 않는다(기준선: 끝을 알기 전 멎음은 '연결 확인 중')")
    func opponentDoneSurvivesLateOldFrameAndState() throws {
        let clock = HDPClock()
        let start = clock.wallMs - 60_000
        let trouble = GamesHillDuelOverlay.pills([.init(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning)])
        func state(seq: Int, goal: Bool, out: Bool = false) throws -> HillDuelStatePayload {
            try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, opDist: 990,
                                                                  opGoalMs: goal ? clock.wallMs - 500 : nil,
                                                                  opOutMs: out ? clock.wallMs - 500 : nil, frames: false))
        }
        // (가) 늦게 온 옛 장.
        let (store, server, _) = hdpMake("done-late-frame", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try state(seq: 3, goal: false))
        store.applyFrame(hdpFrame(seq: 1, tick: 7_000))
        store.applyFrame(hdpFrame(seq: 3, tick: 7_024, status: .finished))
        clock.advance(1.5)
        store.applyFrame(hdpFrame(seq: 2, tick: 7_012))
        let late = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        #expect(store.ghost.latest?.status == .finished && store.ghost.isStale(at: clock.up), "늦게 온 옛 장이 최신 장 · 도착 시각을 바꿨다")
        #expect(late.shot.opponentStatus == .finished && late.overlay == .none, "늦게 온 옛 '달림' 장으로 '연결 확인 중'")
        #expect(late.ghost?.distance == 702, "유령이 끝 장 자리를 떠났다")

        // (나) 늦게 온 옛 state — 끝 장을 놓친 판(마지막 장 '달림').
        let (missed, missedServer, _) = hdpMake("done-late-state", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: missedServer.host) }
        missed.applyState(try state(seq: 3, goal: false))
        missed.applyFrame(hdpFrame(seq: 1, tick: 7_000))
        missed.applyFrame(hdpFrame(seq: 2, tick: 7_012))
        clock.advance(1.5)
        #expect(GamesHillDuelMatchModel.make(missed, now: clock.up, myCharacter: nil).overlay == trouble,
                "★ 기준선: 상대 끝을 알기 전 1.5초 멎음은 '연결 확인 중'")
        missed.applyState(try state(seq: 4, goal: true))
        #expect(GamesHillDuelMatchModel.make(missed, now: clock.up, myCharacter: nil).overlay == .none)
        missed.applyState(try state(seq: 4, goal: false))      // 늦게 온 옛 state
        let after = GamesHillDuelMatchModel.make(missed, now: clock.up, myCharacter: nil)
        #expect(missed.match?.opponentGoal == true, "늦게 온 옛 state 가 서버에 선 상대 결승을 지웠다")
        #expect(after.shot.opponentStatus == .finished && after.overlay == .none && after.opponentStatusLine == "상대 결승",
                "늦게 온 옛 state 로 '연결 확인 중'이 다시 떴다: \(after.overlay)")

        // (다) 상대 커피 끝도 같다(out_at — 결승과 다른 칸이라 따로 든다 · 12-07 결정 G5 · 맥 9c0a5c82). 안드로이드 검토(999383cb):
        // 이 칸의 앞 값 들기만 빼도 세 기기 시험이 모두 초록이었다(결승만 쟀다).
        let (ranOut, ranOutServer, _) = hdpMake("done-late-state-out", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: ranOutServer.host) }
        ranOut.applyState(try state(seq: 3, goal: false))
        ranOut.applyFrame(hdpFrame(seq: 1, tick: 7_000))
        ranOut.applyFrame(hdpFrame(seq: 2, tick: 7_012))
        clock.advance(1.5)
        #expect(GamesHillDuelMatchModel.make(ranOut, now: clock.up, myCharacter: nil).overlay == trouble,
                "★ 기준선: 상대 커피 끝을 알기 전 1.5초 멎음은 '연결 확인 중'")
        ranOut.applyState(try state(seq: 4, goal: false, out: true))      // 보고 응답이 상대 커피 끝을 싣는다
        #expect(GamesHillDuelMatchModel.make(ranOut, now: clock.up, myCharacter: nil).overlay == .none)
        ranOut.applyState(try state(seq: 4, goal: false))                 // 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)
        let outAfter = GamesHillDuelMatchModel.make(ranOut, now: clock.up, myCharacter: nil)
        #expect(ranOut.match?.opponentOut == true, "늦게 온 옛 state 가 서버에 선 상대 커피 끝을 지웠다")
        #expect(outAfter.shot.opponentStatus == .outOfCoffee && outAfter.overlay == .none && outAfter.opponentStatusLine == "상대 커피 끝",
                "늦게 온 옛 state 로 상대 커피 끝이 '연결 확인 중'이 됐다: \(outAfter.overlay)")
        // 같은 판 안에서만 든다 — 새 판은 앞 판의 상대 커피 끝을 들고 오지 않는다.
        ranOut.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 5_000, frames: false, matchID: "dddddddd-0000-4000-8000-0000000000d2")))
        #expect(ranOut.match?.opponentOut == false, "새 판이 앞 판의 상대 커피 끝을 들고 왔다")
        ranOut.reset()
    }

    /// 경계(12-07 검토 F1): 상대 커피 끝으로 방송이 멎은 것은 끊김이 아니지만, **내 쪽이 진짜로 끊기면**(보고 두 번 연달아 실패) '연결 확인 중'은
    /// 선다 — 유령은 흐리지 않고(상대 끝) 알약은 보고 실패가 낸다. ★ 기준선: 보고 한 번 실패는 아직 띄우지 않는다.
    @Test("(9e) 상대 커피 끝 뒤 진짜 끊김: 내 보고가 두 번 연달아 실패하면 '연결 확인 중'(유령은 안 흐림 · 기준선: 한 번 실패는 아직)")
    func opponentOutThenMyReportsFail() async throws {
        let clock = HDPClock()
        let start = clock.wallMs - 30_000
        let (store, server, _) = hdpMake("done-out-cut", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        server.setDefault("hill_duel_report", json: "{\"message\": \"boom\"}", status: 500)
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: 5, opDist: 420,
                                                                              opOutMs: clock.wallMs - 2_000, frames: false)))
        store.applyFrame(hdpFrame(seq: 1, tick: 3_000, status: .outOfCoffee, distance: 420))
        clock.advance(1.5)
        let quiet = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        #expect(!quiet.shot.ghostStale && quiet.overlay == .none && quiet.opponentStatusLine == "상대 커피 끝", "상대 커피 끝 멎음은 끊김이 아니다")
        store.tick()
        #expect(await baseWaitUntil { server.requests("hill_duel_report").count == 1 && !store.reportInFlight })
        #expect(!store.connectionTrouble, "★ 기준선: 한 번 실패는 아직 띄우지 않는다")
        clock.advance(1.1)
        store.tick()
        #expect(await baseWaitUntil { server.requests("hill_duel_report").count == 2 && !store.reportInFlight })
        let cut = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        #expect(store.connectionTrouble && !cut.shot.ghostStale, "상대 커피 끝 유령은 흐리지 않고 알림은 보고 실패가 낸다")
        #expect(cut.overlay == .pills([.init(title: HillDuelNoticeText.connectionTrouble, subtitle: nil, tone: .warning)]),
                "내 보고가 두 번 연달아 실패했는데 '연결 확인 중'이 안 선다: \(cut.overlay)")
    }

    /// 경계 — 판 끝(12-07 검토 F1): 3분이 되면 상대 앱도 끝나 1초 방송하고 멎는다. 판정이 닫힐 때까지 유령을 흐리지 않는다(겹은 '판정 중'만).
    /// ★ 기준선: 같은 1.5초 멎음이 3분 전(2:58)이면 '연결 확인 중'이다.
    @Test("(9f) 판 끝: 3분이 지나 방송이 멎어도 유령을 흐리지 않는다 · 겹은 판정 기다림만(기준선: 3분 전 같은 멎음은 '연결 확인 중')")
    func timeUpSilenceIsNotStale() throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("timeup-quiet", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 177_000,
                                                                              opDist: 640, frames: false)))
        let perSecond = HillGame.stepsPerSecond
        store.applyFrame(hdpFrame(seq: 1, tick: 177 * perSecond, distance: 640))
        clock.advance(1.5)                                       // 178.5초
        let before = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        #expect(before.shot.ghostStale, "★ 기준선: 3분 전 1.5초 멎음은 끊김이다")
        // 상대는 180초에 끝나 1초 더 보내고(181초까지) 멎는다.
        var seq = 1
        for t in stride(from: 179.0, through: 181.0, by: 0.5) {
            clock.advance(t - (clock.up - (store.startUptime ?? clock.up)))
            seq += 1
            store.applyFrame(hdpFrame(seq: seq, tick: Int(min(t, 180) * Double(perSecond)), distance: 640))
        }
        clock.advance(1.5)                                       // 182.5초
        var model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        for _ in 0..<120 where store.game?.endReason == nil { model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil) }
        #expect(store.ghost.isStale(at: clock.up) && store.game?.endReason != nil && model.shot.waitingForResult)
        #expect(!model.shot.ghostStale, "3분 끝 뒤 판정을 기다리는데 유령을 흐린다")
        if case .pills(let pills) = model.overlay {
            #expect(pills.count == 1 && pills[0].subtitle == HillDuelNoticeText.judging, "겹이 판정 기다림 하나가 아니다: \(pills)")
        } else {
            Issue.record("판정 기다림 알약이 없다: \(model.overlay)")
        }
    }

    // MARK: (11) 판 끝 멈춤 · (12) 다시 켠 판 — 12-07 결정 G1 · G2(맥 9c0a5c82 와 같은 코어)

    /// G1: 결과 카드가 뜨면 뒤의 판 그림 · 남은 시간이 멈춘다 — 폰 판 화면이 매 장 부르는 길(`GamesHillDuelMatchModel.make` — 엔진 ·
    /// 유령을 `now` 로 민다)을 끝난 뒤 3초 흘려도 엔진 걸음 · 남은 시간 · 유령 머리 · 한 장이 그대로다(유령도 안 흐린다).
    /// ★ 기준선: 끝나기 전 같은 3초는 엔진 360걸음 · 남은 시간 3초 · 유령 머리가 간다.
    @Test("(11) 판 끝: 결과 카드 뒤 엔진 · 남은 시간 · 유령 · 한 장이 멈춘다(기준선: 끝나기 전 같은 3초는 간다)")
    func finishedMatchFreezesTheBoard() throws {
        let clock = HDPClock()
        let start = clock.wallMs
        let (store, server, _) = hdpMake("freeze", clock: clock)
        defer { store.reset(); MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: start, startMs: start, stake: 5, frames: false)))
        store.pedal(gas: true, down: true)
        var seq = 0
        var model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        /// 0.2초 걸음 — 상대 방송 한 장(`feeds`) · 화면 한 장(엔진 · 유령 밀기).
        func run(_ seconds: Double, feeds: Bool = true) {
            for _ in 0..<Int((seconds / 0.2).rounded()) {
                clock.advance(0.2)
                if feeds {
                    seq += 1
                    store.applyFrame(hdpFrame(seq: seq, tick: seq * 24))
                }
                model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
            }
        }
        run(5)
        let tick0 = try #require(store.game?.tick), head0 = try #require(store.ghost.playhead)
        let left0 = try #require(model.shot.remainingSeconds)
        run(3)   // ★ 기준선
        let tick1 = try #require(store.game?.tick), head1 = try #require(store.ghost.playhead)
        let shot1 = model.shot
        #expect(tick1 - tick0 == 360 && shot1.remainingSeconds == left0 - 3 && head1 > head0, "★ 기준선: 끝나기 전 3초는 간다")
        #expect((store.game?.score ?? 0) > 0, "가속을 밟았다")

        // 서버 결과: 상대 기권 — 판이 끝났다(결과 카드). 상대 앱은 닫혀 방송이 멎는다.
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: start, stake: 5, meSeq: 9, meDist: shot1.myDistance,
            opDist: shot1.opponentDistance, result: "challenger_win", winner: hdpMe, reason: "resign", finalMe: shot1.myDistance,
            finalOp: shot1.opponentDistance, frames: false)))
        let done = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        let pose = try #require(store.game?.pose), score = store.game?.score
        #expect(done.shot.screen == .finished)
        run(3, feeds: false)
        #expect(store.game?.tick == tick1 && store.game?.pose == pose && store.game?.score == score,
                "결과 카드 뒤에서 엔진이 굴렀다 — \(tick1) → \(store.game?.tick ?? -1)걸음")
        #expect(store.ghost.playhead == head1, "결과 카드 뒤에서 유령 머리가 움직였다")
        #expect(model.shot.remainingSeconds == done.shot.remainingSeconds, "결과 카드 뒤 남은 시간이 흘렀다")
        #expect(model.shot == done.shot && model.ghost == done.ghost, "끝난 뒤 3초에 한 장이 바뀌었다(유령 흐림 · 시계 · 거리)")
    }

    /// G2: 출발 30초가 지난 판에서 앱을 다시 켜면 새 엔진은 출발선에서 손 뗀 채 따라잡다 커피가 떨어져, 판이 다시 켠 자리(서버 거리)에서
    /// 끝난다 — 규칙은 그대로, 판정 알약 · 결과 까닭이 '커피가 떨어졌어요' 대신 '앱을 다시 켜서 이 판은 여기서 멈췄어요'(세 기기 같은 글).
    /// ★ 기준선 넷: (가) 처음부터 이 앱이 둔 판의 30초 커피 끝은 커피 글 그대로. (나) 출발 20초에 다시 켠 판도 커피 글 그대로(손에 쥔 10초).
    /// (다) 내 커피 끝 · 결승이 서버에 굳은 뒤 다시 켠 판은 다시 켬이 아니다(안드로이드 기준선 (다)와 같은 뜻). (라) 이 앱이 보고를 낸 뒤 지은 엔진도 아니다.
    @Test("(12) 다시 켠 판: 출발 30초 뒤 다시 켜면 판정 알약 · 결과 까닭이 '앱을 다시 켜서…' · 서버 거리 그대로(기준선: 처음부터 둔 판 · 20초에 다시 켠 판 · 이미 끝난 판 · 이 앱이 낸 판)")
    func relaunchPastCoffeeStopsWithRelaunchLine() throws {
        let clock = HDPClock()
        let relaunch = "앱을 다시 켜서 이 판은 여기서 멈췄어요"
        #expect(HillDuelNoticeText.relaunchStopped == relaunch, "세 기기 같은 글")
        var hosts: [String] = []
        var stores: [HillDuelStore] = []
        defer {
            for store in stores { store.reset() }
            for host in hosts { MobileStubURLProtocol.unregister(host: host) }
        }
        func make(_ label: String) -> HillDuelStore {
            let (store, server, _) = hdpMake(label, clock: clock)
            hosts.append(server.host)
            stores.append(store)
            return store
        }
        func pill(_ title: String) -> GamesHillDuelOverlay {
            .pills([.init(title: title, subtitle: HillDuelNoticeText.judging, tone: .plain)])
        }
        // 출발 40초에 다시 켠 앱 — 서버에는 앞 앱이 적은 내 거리 120 m · seq 9 · 준비.
        let revived = make("relaunch-40")
        let startR = clock.wallMs - 40_000
        revived.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: startR, stake: 5, meSeq: 9, meDist: 120, opDist: 300, frames: false)))
        #expect(revived.resumedAtTick == 4_800, "'다시 켬' 표시 = 다시 켠 순간이 출발 뒤 40초(4,800걸음) — \(revived.resumedAtTick ?? -1)")
        var model = GamesHillDuelMatchModel.make(revived, now: clock.up, myCharacter: nil)
        for _ in 0..<30 { model = GamesHillDuelMatchModel.make(revived, now: clock.up, myCharacter: nil) }
        #expect(revived.game?.endReason == .outOfCoffee && model.shot.screen == .playing && model.shot.waitingForResult)
        #expect(model.shot.stoppedByRelaunch, "다시 켠 엔진이 따라잡는 사이 커피가 떨어졌는데 다시 켠 자리에서 멈춘 판으로 안 본다")
        #expect(model.shot.myDistance == 120, "서버 거리 그대로 — \(model.shot.myDistance)")
        #expect(model.overlay == pill(relaunch), "판정 알약이 다시 켬 글이 아니다: \(model.overlay)")
        // 결과(둘 다 커피 끝 — fuel): 까닭도 같은 글 · 거리는 서버 최종.
        revived.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startR, stake: 5, meSeq: 10, meDist: 120, opDist: 300,
            meOutMs: clock.wallMs - 500, opOutMs: clock.wallMs - 200, result: "opponent_win", winner: hdpPeer, reason: "fuel",
            finalMe: 120, finalOp: 300, frames: false)))
        let done = GamesHillDuelMatchModel.make(revived, now: clock.up, myCharacter: nil)
        #expect(done.shot.screen == .finished && done.shot.stoppedByRelaunch && done.shot.myDistance == 120 && done.endReason == .fuel)
        #expect(HillDuelNoticeText.reasonText(.fuel, won: false, stoppedByRelaunch: done.shot.stoppedByRelaunch) == relaunch)
        #expect(HillDuelNoticeText.reasonText(.goal, won: false, stoppedByRelaunch: true) == "상대가 먼저 결승에 닿았어요")

        // ★ (가) 처음부터 이 앱이 둔 판: 엔진을 먼저 만들고(준비 전) → 준비 · 출발 → 손 안 대고 30초에 커피 끝.
        let fresh = make("relaunch-fresh")
        fresh.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: nil, meReady: false, opReady: false, meSeq: 0, frames: false)))
        #expect(fresh.game != nil && fresh.resumedAtTick == nil, "처음 받은 판에 '다시 켬' 표시가 섰다")
        fresh.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs, frames: false)))
        #expect(fresh.resumedAtTick == nil, "준비 뒤 state 가 '다시 켬' 표시를 세웠다")
        clock.advance(31)
        var freshModel = GamesHillDuelMatchModel.make(fresh, now: clock.up, myCharacter: nil)
        for _ in 0..<20 { freshModel = GamesHillDuelMatchModel.make(fresh, now: clock.up, myCharacter: nil) }
        #expect(fresh.game?.endReason == .outOfCoffee && freshModel.shot.waitingForResult && !freshModel.shot.stoppedByRelaunch)
        #expect(freshModel.overlay == pill(HillDuelNoticeText.outOfCoffee), "처음부터 둔 판의 커피 끝 알약: \(freshModel.overlay)")

        // ★ (나) 출발 20초에 다시 켠 판 — 다시 켠 뒤 10초는 손에 쥐었다.
        let early = make("relaunch-20")
        early.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 20_000, meSeq: 9, meDist: 80, frames: false)))
        #expect(early.resumedAtTick == 2_400)
        for _ in 0..<15 { _ = GamesHillDuelMatchModel.make(early, now: clock.up, myCharacter: nil) }
        #expect(early.game?.endReason == nil, "다시 켠 순간(20초)엔 아직 커피가 있다")
        clock.advance(11)
        var earlyModel = GamesHillDuelMatchModel.make(early, now: clock.up, myCharacter: nil)
        for _ in 0..<10 { earlyModel = GamesHillDuelMatchModel.make(early, now: clock.up, myCharacter: nil) }
        #expect(early.game?.endReason == .outOfCoffee && earlyModel.shot.waitingForResult && !earlyModel.shot.stoppedByRelaunch,
                "다시 켠 뒤 제 손으로 달린 판의 커피 끝을 '다시 켜서 멈춤'으로 그린다")
        #expect(earlyModel.overlay == pill(HillDuelNoticeText.outOfCoffee))

        // ★ (다) 내 판이 서버에서 이미 끝난 뒤 다시 켠 앱(12-07 애플 검토 — 안드로이드 `resumedRun` 기준선 (다)와 같은 뜻): 앞 앱이 출발 31초에
        // 커피가 정말 떨어져 `p_out` 을 적었다. 출발 40초에 다시 켜도 다시 켠 자리에서 멈춘 판이 아니다 — 커피 글 그대로(알약 · 결과 까닭).
        let spent = make("relaunch-after-out")
        let startS = clock.wallMs - 40_000
        spent.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: startS, stake: 5, meSeq: 12, meDist: 150, opDist: 300, meOutMs: clock.wallMs - 9_000,
            frames: false)))
        #expect(spent.game != nil && spent.resumedAtTick == nil, "서버에 이미 굳은 내 커피 끝을 다시 켬으로 봤다")
        var spentModel = GamesHillDuelMatchModel.make(spent, now: clock.up, myCharacter: nil)
        for _ in 0..<30 { spentModel = GamesHillDuelMatchModel.make(spent, now: clock.up, myCharacter: nil) }
        #expect(spent.game?.endReason == .outOfCoffee && spentModel.shot.waitingForResult && !spentModel.shot.stoppedByRelaunch)
        #expect(spentModel.overlay == pill(HillDuelNoticeText.outOfCoffee), "이미 끝난 판을 다시 켰는데 '앱을 다시 켜서…'라 한다: \(spentModel.overlay)")
        spent.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startS, stake: 5, meSeq: 12, meDist: 150, opDist: 300,
            meOutMs: clock.wallMs - 9_000, opOutMs: clock.wallMs - 200, result: "opponent_win", winner: hdpPeer, reason: "fuel",
            finalMe: 150, finalOp: 300, frames: false)))
        let spentDone = GamesHillDuelMatchModel.make(spent, now: clock.up, myCharacter: nil)
        #expect(spentDone.shot.screen == .finished && !spentDone.shot.stoppedByRelaunch && spentDone.endReason == .fuel)
        #expect(HillDuelNoticeText.reasonText(.fuel, won: false, stoppedByRelaunch: spentDone.shot.stoppedByRelaunch)
                == "둘 다 커피가 떨어져 더 멀리 간 쪽이 이겨요")
        // 내 결승이 서버에 굳은 뒤 다시 켠 앱도 같다(다시 켬 표시 없음).
        let arrived = make("relaunch-after-goal")
        arrived.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: startS, meSeq: 14, meDist: 1_000, opDist: 300, meGoalMs: clock.wallMs - 3_000, frames: false)))
        #expect(arrived.game != nil && arrived.resumedAtTick == nil, "서버에 이미 굳은 내 결승을 다시 켬으로 봤다")

        // ★ (라) 이 앱이 이 판에 보고(준비)를 이미 낸 뒤 엔진을 지은 판 — 같은 앱이라 다시 켬이 아니다(보고 번호를 이 앱이 잇는다).
        let sent = make("relaunch-sent")
        sent.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: nil, seed: "null", meReady: false, opReady: false, meSeq: 0, frames: false)))
        #expect(sent.match != nil && sent.game == nil, "판 번호(seed)를 모르면 엔진을 아직 안 짓는다")
        sent.lastSentSeq = 1   // 이 앱이 준비(seq 1)를 냈다(`sendReport` 가 적는 값)
        sent.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 40_000, meSeq: 1, meDist: 0, frames: false)))
        #expect(sent.game != nil && sent.resumedAtTick == nil, "이 앱이 이미 보고를 낸 판에 '다시 켬' 표시가 섰다")
    }

    // MARK: (10) 출발

    @Test("(10) 3-2-1: start_at 전에는 엔진이 안 구르고 페달은 값만 · start_at 에 action() · 그 뒤 벽시계만큼(기준선: 안 밟으면 0 m)")
    func countdownThenStartAtServerTime() throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("countdown", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.isWindowVisible = true
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000)))
        var shot = store.snapshot(at: clock.up)
        #expect(shot.screen == .countdown && GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false) == .countdown("3"))
        #expect(store.acceptsPedals)
        store.pedal(gas: true, down: true)
        clock.advance(2.5)
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.phase == .ready && store.game?.tick == 0 && store.gasHeld, "출발 전에는 값만 쥔다")
        shot = store.snapshot(at: clock.up)
        #expect(GamesHillDuelOverlay.resolve(shot: shot, otherDevice: false, connectionTrouble: false) == .countdown("1"))
        clock.advance(0.5 + 2.0)
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.tick == 240 && (store.game?.score ?? 0) > 0, "출발 뒤 2초 = 240걸음 · 3-2-1 에 밟은 가속을 들었다")
        let (idle, idleServer, _) = hdpMake("countdown-idle", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: idleServer.host) }
        idle.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000)))
        clock.advance(5)
        idle.catchUpEngine(at: clock.up)
        #expect(idle.game?.tick == 240 && idle.game?.score == 0)
    }
}

// MARK: - 폰 배선(앱 모델)

@MainActor
private func hdpSignedIn(_ label: String, door: Int = 1, incoming: Bool = false) async -> GamesHarness {
    let harness = GamesHarness(label: label)
    let nowMs = Double(harness.serverNowMs)
    harness.server.setDefault(HillDuelWire.iosDoorRPC, json: "\(door)")
    harness.server.setDefault(HillDuelWire.doorRPC, json: "1")
    harness.server.setDefault("hill_duel_lobby") { _ in
        .json(hdpLobbyJSON(nowMs: nowMs, users: false,
                           incoming: incoming ? [(id: "cccccccc-0000-4000-8000-0000000000cc", from: hdpPeer, name: "구름빵",
                                                  expires: nowMs + 60_000)] : []))
    }
    await harness.signIn()
    return harness
}

@MainActor
@Suite("언덕 1:1 폰 — 앱 배선(문 · 배지 · 내림/돌아옴 · 입구 막기)", .serialized)
struct V1024HillDuelPhoneWiringTests {
    /// 없으면: 폰이 맥 문을 읽어 맥 build 숫자와 아이폰 build 를 견준다 · 문이 닫혔는데 받은 신청 · 탭 배지가 남는다.
    @Test("(5) 문: 폰은 아이폰 문을 읽는다 · 닫혀 있으면 받은 신청 · 탭 배지가 0(기준선: 열리면 1)", arguments: [false, true])
    func doorGatesInvitesAndBadge(open: Bool) async throws {
        let harness = await hdpSignedIn("door-\(open)", door: open ? 1 : 2, incoming: true)
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        await duel.refreshDoor(force: true)
        await duel.loadLobby(users: false)
        #expect(harness.server.requests(HillDuelWire.iosDoorRPC).count >= 1, "아이폰 문을 안 읽었다")
        #expect(harness.server.requests(HillDuelWire.doorRPC).isEmpty, "폰이 맥 문을 읽었다")
        #expect(duel.lobby?.me?.incoming?.count == 1, "로비에는 신청이 왔다(숨김은 문이 한다)")
        #expect(duel.doorOpen == open)
        #expect(duel.visibleInvites.count == (open ? 1 : 0))
        // 다른 게임 신청은 없다(스텁 로비가 비었다) — 탭 배지는 언덕 신청 한 장뿐이고, 문이 닫히면 0.
        // 〔12-12 내림〕 내린 동안은 문이 열려도 배지에 세지 않는다(`GamesTakedown`).
        #expect(harness.games.badgeCount == (open && !GamesTakedown.hides(GameBlockKey.hill) ? 1 : 0), "탭 배지 \(harness.games.badgeCount) — 문을 따르지 않는다")
    }

    /// 없으면: 앱을 내린 사이 손가락의 놓음이 안 와 가속이 판 끝까지 밟힌다 · 돌아와서 15초 침묵으로 이미 끝난 판을 그린다.
    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown` · `V1025NewThreeTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("앱 내림 → 페달 놓기 · 돌아옴 → 판 상태를 곧바로 다시 묻는다(기준선: 판이 없으면 묻지 않는다)", .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)),
          arguments: [true, false])
    func backgroundReleasesAndReturnRequeries(hasMatch: Bool) async throws {
        let harness = await hdpSignedIn("bg-\(hasMatch)")
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        var up = 7_000.0
        duel.uptime = { up }
        let nowMs = Double(harness.serverNowMs)
        harness.server.setDefault("hill_duel_state") { _ in .json(hdpAction(state: hdpStateJSON(nowMs: nowMs, startMs: nowMs - 2_000, me: GamesHarness.userID))) }
        if hasMatch {
            duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, startMs: nowMs - 2_000, me: GamesHarness.userID)))
            duel.pedal(gas: true, down: true)
            #expect(duel.gasHeld, "판 중 가속을 밟았다")
        }
        harness.model.sceneWillResignActive()
        #expect(!duel.gasHeld && duel.game?.gasHeld != true, "앱이 비활성으로 가도 가속이 밟혀 있다")
        harness.model.sceneDidEnterBackground()
        up += 20
        harness.clock.advance(20)
        let before = harness.server.requests("hill_duel_state").count
        harness.model.sceneDidBecomeActive()
        if hasMatch {
            #expect(await baseWaitUntil { harness.server.requests("hill_duel_state").count > before }, "돌아와서 판 상태를 안 물었다")
        } else {
            await harness.barrier()
            #expect(harness.server.requests("hill_duel_state").count == before, "★ 기준선: 판이 없으면 묻지 않는다")
        }
    }

    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown` · `V1025NewThreeTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("한 사람 한 판: 언덕 1:1 판이 흐르면 다른 1:1 입구가 '1:1 언덕 드라이브 대결 중' 으로 막힌다(기준선: 판 없으면 안 막힘)",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)))
    func liveMatchBlocksOtherEntries() async throws {
        let harness = await hdpSignedIn("busy")
        defer { Task { await harness.tearDown() } }
        let games = harness.games
        #expect(games.gomokuEntryBlock == nil && games.crossyDuelEntryBlock == nil && !games.hasLiveHillDuelMatch)
        let nowMs = Double(harness.serverNowMs)
        harness.model.hillDuel.applyState(try hdpDecode(HillDuelStatePayload.self,
                                                        hdpStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, me: GamesHarness.userID)))
        #expect(games.hasLiveHillDuelMatch)
        #expect(games.gomokuEntryBlock == .hillDuel && games.crossyDuelEntryBlock == .hillDuel && games.mahjongEntryBlock == .hillDuel)
        #expect(games.hillDuelEntryBlock == nil, "자기 입구는 막지 않는다(로비로 돌아가 판을 본다)")
        #expect(ChessPhoneText.busyTitle(.hillDuel) == "1:1 언덕 드라이브 대결 중이에요")
        #expect(games.wantsIdleTimerDisabled, "판 중 화면 꺼짐을 막지 않는다")
        // 다른 열한 입구(오목 · 체스 · 테트리스 · 큐브 · 뒤집기 · 길건너 · 알까기 · 마작 · 윷놀이 · 줄다리기 · 박치기 축구 1:1 — 1.0.25) **모두**가 언덕 판을 본다 —
        // 위 셋은 값으로, 나머지는 소스로(주석을 걷은 코드 · if 꼴 또는 마지막 줄 꼴 — 박치기 축구가 언덕 뒤에 붙어 열 곳은 if 꼴, 축구 입구만 마지막 줄 꼴이다).
        // ★ 기준선: 자기 입구 `hillDuelEntryBlock` 은 언덕 줄이 없다(자기를 막지 않는다).
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesStore.swift").filter { !$0.isWhitespace }
        let hillIf = code.components(separatedBy: "ifhasLiveHillDuelMatch{return.hillDuel}").count - 1
        let hillReturn = code.components(separatedBy: "returnhasLiveHillDuelMatch?.hillDuel:nil").count - 1
        // 〔1.0.28 다시 엶〕 1.0.27 에 아잉 탱크 1:1 입구가 붙어 열둘(내려 둔 동안 이 시험이 쉬어 못 고쳤다).
        #expect(hillIf + hillReturn == 12, "열두 입구 중 언덕 1:1 판을 안 보는 곳이 있다(\(hillIf) + \(hillReturn))")
        #expect(games.yutEntryBlock == .hillDuel && games.tugEntryBlock == .hillDuel, "윷놀이 · 줄다리기 입구도 언덕 판을 본다")
        let own = try #require(code.range(of: "packagevarhillDuelEntryBlock:GamesBusyGame?{"))
        let rest = code[own.upperBound...]
        let ownBody = rest[..<(rest.range(of: "packagevar")?.lowerBound ?? rest.endIndex)]
        #expect(!ownBody.contains("hasLiveHillDuelMatch") && ownBody.contains("hasLiveMahjongSeat"))
    }

    @Test("미션 줄: 'hill' 은 폰이 하는 게임 — 서버가 '맥에서 할 수 있어요'를 실어도 비운다(기준선: 폰에 없는 게임은 남긴다)")
    func missionCaptionDropsMacFirstForHill() {
        #expect(MeText.phonePlayableMacFirstGames.contains("hill"))
        #expect(MeText.dailyMissionCaption(game: "hill", detail: "맥에서 할 수 있어요") == "")
        #expect(MeText.dailyMissionCaption(game: "hill_duel_future", detail: "맥에서 할 수 있어요") == "맥에서 할 수 있어요")
    }

    @Test("실시간: 'hill_duel' 초인종은 언덕 갈래로 가고 대기방 숨도 깨운다(기준선: 메시지 신호는 아니다)")
    func signalRouting() {
        #expect(MobileRealtimeRunner.isDuelRoomGameSignal(.hillDuelSignal))
        #expect(!MobileRealtimeRunner.isDuelRoomGameSignal(.drain))
        #expect(RealtimeLinkConstants.hillDuelBroadcastEvent == HillDuelWire.broadcastEvent)
    }

    // MARK: - 검토 고침(12-07)

    /// 없으면: 수락된 판이 앱이 뒤에 있는 동안 서면(`onMatchStarted` 는 판마다 **한 번**) 돌아와도 판 화면이 끝내 안 서서
    /// 준비 보고가 안 나가고 준비 30초 뒤 no_show 로 닫힌다 — 사용자는 수락된 줄도 모른다.
    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown` · `V1025NewThreeTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("뒤에 있는 동안 선 판: 돌아오면 판 화면을 한 장 쌓는다(기준선: 다른 기기 판 · 그사이 끝난 판은 안 쌓는다)",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)), arguments: ["this", "other", "endedWhileAway"])
    func matchStartedInBackgroundPresentsOnReturn(kind: String) async throws {
        let harness = await hdpSignedIn("bg-start-\(kind)")
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        let games = harness.games
        let router = harness.model.router
        let nowMs = Double(harness.serverNowMs)
        let device = kind == "other" ? "other" : "this"
        let active = hdpStateJSON(nowMs: nowMs, meReady: false, opReady: false, meSeq: 0, myDevice: device, me: GamesHarness.userID)
        let ended = hdpStateJSON(status: "finished", nowMs: nowMs, opReady: false, result: "void", reason: "no_show", myDevice: device,
                                 me: GamesHarness.userID)
        let served = kind == "endedWhileAway" ? ended : active
        harness.server.setDefault("hill_duel_state") { _ in .json(hdpAction(state: served)) }
        router.selectedTab = .me
        harness.model.sceneWillResignActive()
        harness.model.sceneDidEnterBackground()
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, active))
        #expect(duel.match?.id == hdpMatch && duel.holdsActivity == (device == "this"))
        #expect(router.selectedTab == .me && router.path(for: .games).isEmpty, "뒤에 있는데 화면을 쌓았다")
        if kind == "endedWhileAway" {
            duel.applyState(try hdpDecode(HillDuelStatePayload.self, ended))
            #expect(duel.match?.isFinished == true)
        }
        harness.model.sceneDidBecomeActive()
        await harness.barrier()
        if kind == "this" {
            #expect(router.selectedTab == .games && router.path(for: .games).count == 1, "돌아왔는데 판 화면이 안 섰다 — 준비 30초를 흘린다")
            games.hillDuelScreenDidAppear()
            #expect(await baseWaitUntil { harness.server.requests("hill_duel_report").contains { $0.bodyText.contains(hdpMatch) } },
                    "화면이 섰는데 준비 보고가 안 나갔다")
            // 한 번 더 내렸다 올려도 화면은 한 장(미뤄 둔 판은 한 번만 쌓는다).
            harness.model.sceneWillResignActive()
            harness.model.sceneDidEnterBackground()
            harness.model.sceneDidBecomeActive()
            await harness.barrier()
            #expect(router.path(for: .games).count == 1, "돌아올 때마다 화면을 또 쌓았다")
        } else {
            #expect(router.selectedTab == .me && router.path(for: .games).isEmpty,
                    kind == "other" ? "같은 계정 다른 기기의 판이 폰 화면을 끌어 올렸다" : "그사이 끝난 판의 화면을 쌓았다")
        }
    }

    /// 없으면: 판 중에 문이 닫히면(되돌리기 §11) 진행 중 판은 끝까지 가는데 게임 탭 카드가 숨어, 판 화면을 떠난 사람이 돌아갈 입구가 없다.
    @Test("문이 닫혀도 이 기기 판이 흐르는 동안은 게임 탭 카드가 남는다(기준선: 판 없음 · 다른 기기 판 · 끝난 판이면 숨는다 · 신청 · 배지는 계속 0)")
    func closedDoorKeepsCardDuringOwnMatch() async throws {
        let harness = await hdpSignedIn("door-live", door: 2, incoming: true)
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        let games = harness.games
        await duel.refreshDoor(force: true)
        await duel.loadLobby(users: false)
        #expect(!duel.doorOpen && !games.showsHillDuelCard, "★ 기준선: 문이 닫혔고 판이 없으면 숨는다")
        let nowMs = Double(harness.serverNowMs)
        let other = "dddddddd-0000-4000-8000-0000000000dd"
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, startMs: nowMs, myDevice: "other", matchID: other,
                                                                              me: GamesHarness.userID)))
        #expect(duel.match?.otherDevice == true && !games.showsHillDuelCard, "같은 계정 다른 기기 판인데 폰 카드가 섰다")
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, startMs: nowMs, me: GamesHarness.userID)))
        #expect(duel.match?.id == hdpMatch && games.showsHillDuelCard, "이 기기 판이 흐르는데 카드가 숨었다 — 판으로 돌아갈 입구가 없다")
        #expect(duel.visibleInvites.isEmpty && games.badgeCount == 0, "문이 닫혔는데 받은 신청 · 배지가 보인다")
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: nowMs, startMs: nowMs - 60_000, result: "challenger_win", winner: GamesHarness.userID, reason: "goal",
            me: GamesHarness.userID)))
        #expect(duel.match?.isFinished == true && !games.showsHillDuelCard, "끝난 판인데 닫힌 문의 카드가 남았다")
    }

    /// 없으면: 상대 준비를 기다리는 동안 가속에 손가락을 대고 있으면(코어가 그 누름을 버린다) 3-2-1 · 출발 뒤에도 차가 안 간다 —
    /// 손가락은 '누름'을 다시 내지 않는다(맥 키는 되풀이된다). 떼었다 다시 대야 간다.
    @Test("기다림 중 대고 있던 손가락: 3-2-1 이 되면 가속이 들어가 출발과 함께 간다(기준선: 뗀 손가락 · 놓은 페달은 안 들어간다)",
          arguments: [true, false])
    func heldFingerCarriesIntoCountdown(keepHolding: Bool) async throws {
        let harness = await hdpSignedIn("held-\(keepHolding)")
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        let games = harness.games
        var up = 5_000.0
        duel.uptime = { up }
        let nowMs = Double(harness.serverNowMs)
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, opReady: false, me: GamesHarness.userID)))
        #expect(duel.screen == .waiting && !duel.acceptsPedals)
        games.setHillDuelPedal(.gas, pressed: true)
        #expect(!duel.gasHeld, "전제: 듣지 않는 동안의 누름은 코어가 버린다")
        games.syncHillDuelPedals()
        #expect(!duel.gasHeld, "듣지 않는데 다시 눌렀다")
        if !keepHolding { games.setHillDuelPedal(.gas, pressed: false) }
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: nowMs, startMs: nowMs + 3_000, me: GamesHarness.userID)))
        #expect(duel.screen == .countdown && duel.acceptsPedals)
        games.syncHillDuelPedals()
        #expect(duel.gasHeld == keepHolding, keepHolding ? "대고 있던 손가락이 3-2-1 에 안 들어갔다" : "뗀 손가락이 다시 눌렸다")
        up += 5
        duel.catchUpEngine(at: up)
        let moved = (duel.game?.score ?? 0) > 0
        #expect(moved == keepHolding, "출발 2초 뒤 거리 \(duel.game?.score ?? -1) m")
        // 놓기(앱 비활성 · 페달 줄 사라짐)는 쥔 값도 지운다 — 다음 장의 맞추기가 되살리지 않는다.
        games.releaseHillDuelPedals()
        games.syncHillDuelPedals()
        #expect(!duel.gasHeld && games.hillDuelHeldPedals.isEmpty, "놓은 페달이 다시 눌렸다")
    }

    /// 없으면: 결과를 보는 동안 온 다시 하기 신청을 수락할 길이 판 화면에 없다(탭 막대가 숨었다) · 수락이 화면을 또 쌓는다.
    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown` · `V1025NewThreeTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("결과 뒤 다시 하기: 끝난 판 화면에서 수락하면 같은 화면이 새 판으로 넘어가 준비 보고를 낸다(화면은 한 장 · 기준선: 수락 전엔 끝난 판)",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)))
    func rematchFromResultKeepsOneScreen() async throws {
        let harness = await hdpSignedIn("rematch")
        defer { Task { await harness.tearDown() } }
        let duel = harness.model.hillDuel
        let games = harness.games
        let router = harness.model.router
        let nowMs = Double(harness.serverNowMs)
        let second = "dddddddd-0000-4000-8000-0000000000dd"
        router.selectedTab = .me
        let firstActive = hdpStateJSON(nowMs: nowMs, startMs: nowMs - 10_000, me: GamesHarness.userID)
        harness.server.setDefault("hill_duel_state") { _ in .json(hdpAction(state: firstActive)) }
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, firstActive))
        #expect(router.selectedTab == .games && router.path(for: .games).count == 1, "판이 섰는데 화면을 안 쌓았다")
        games.hillDuelScreenDidAppear()
        let firstDone = hdpStateJSON(status: "finished", nowMs: nowMs, startMs: nowMs - 90_000, stake: 3, result: "challenger_win",
                                     winner: GamesHarness.userID, reason: "goal", finalMe: 1_000, finalOp: 800, frames: false,
                                     me: GamesHarness.userID)
        let secondReady = hdpStateJSON(nowMs: nowMs, meReady: false, opReady: true, meSeq: 0, matchID: second, me: GamesHarness.userID)
        harness.server.setDefault("hill_duel_state") { request in
            .json(hdpAction(state: request.bodyText.contains(second) ? secondReady : firstDone))
        }
        harness.server.setDefault("hill_duel_lobby") { _ in
            .json(hdpLobbyJSON(nowMs: nowMs, users: false, incoming: [(id: second, from: hdpPeer, name: "구름빵", expires: nowMs + 60_000)]))
        }
        duel.applyState(try hdpDecode(HillDuelStatePayload.self, firstDone))
        await duel.loadLobby(users: false)
        #expect(duel.match?.isFinished == true && duel.match?.id == hdpMatch, "★ 기준선: 수락 전엔 끝난 판")
        #expect(duel.visibleInvites.map(\.matchId) == [second], "결과를 보는 동안 온 신청이 안 보인다")
        #expect(games.hillDuelEntryBlock == nil, "끝난 판이 수락을 막는다")
        let reportsBefore = harness.server.requests("hill_duel_report").count
        harness.server.setDefault("hill_duel_respond", json: hdpAction("ok"))
        harness.server.setDefault("hill_duel_lobby") { _ in .json(hdpLobbyJSON(nowMs: nowMs, users: false, active: second)) }
        await duel.respond(matchID: second, accept: true)
        #expect(await baseWaitUntil { duel.match?.id == second }, "수락한 새 판으로 안 넘어갔다")
        #expect(duel.match?.isFinished == false && games.isHillDuelScreenVisible)
        #expect(router.selectedTab == .games && router.path(for: .games).count == 1, "수락이 판 화면을 또 쌓았다(\(router.path(for: .games).count)장)")
        #expect(await baseWaitUntil {
            harness.server.requests("hill_duel_report").dropFirst(reportsBefore).contains { $0.bodyText.contains(second) }
        }, "새 판의 준비 보고가 안 나갔다 — no_show 로 진다")
    }

    /// 없으면: 같은 계정 다른 기기(맥) 판인데 폰 겹이 '곧 출발해요'라고 한다 — 다른 기기 판은 폰에 엔진이 없어 판 내내 이 겹이다.
    @Test("다른 기기 판 겹: 제목만(곧 출발 문구 없음) · 기준선: 이 기기 기다림은 '곧 출발해요'", arguments: ["this", "other"])
    func otherDeviceOverlayHasNoGetReady(device: String) throws {
        let clock = HDPClock()
        let (store, server, _) = hdpMake("overlay-\(device)", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: device == "other" ? clock.wallMs - 20_000 : nil,
                                                                               opReady: device == "other", myDevice: device)))
        let model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
        guard case .waiting(let title, let subtitle) = model.overlay else { Issue.record("기다림 겹이 아니다: \(model.overlay)"); return }
        if device == "other" {
            #expect(title == HillDuelNoticeText.otherDevice && subtitle == nil, "다른 기기 판 겹: \(title) / \(subtitle ?? "-")")
        } else {
            #expect(title == HillDuelNoticeText.waitingReady && subtitle == HillDuelNoticeText.getReady)
        }
    }

    /// 판 중 머리(진행 카드 윗줄)의 판돈 칩 낱말 — 맥 판 머리 칩과 같은 말(12-07 검토 F3).
    @Test("판 중 머리 판돈 칩: 맥 머리 칩과 같은 말 '판돈 5 · 이기면 +5' · 판돈 0 이면 없다 · 판 모델이 판의 판돈을 싣는다")
    func stakeChipText() throws {
        #expect(GamesHillDuelText.stakeChip(5) == "판돈 5 · 이기면 +5")
        #expect(GamesHillDuelText.stakeChip(5) == HillDuelNoticeText.stakeChip(5), "맥 머리 칩과 같은 말")
        #expect(GamesHillDuelText.stakeChip(0) == nil, "판돈 0 이면 칩이 없다(맥은 '판돈 없이' — 폰은 숨김)")
        // 그룹 판(판돈 고르기 [0,3,5,10] — 계약 §2)도 같은 칸(`state.stake`)이라 같은 규칙: 3 이면 칩 · 0 이면 없음(12-07 검토).
        #expect(GamesHillDuelText.stakeChip(3) == "판돈 3 · 이기면 +3" && GamesHillDuelText.stakeChip(10) == "판돈 10 · 이기면 +10")
        let clock = HDPClock()
        let (store, server, _) = hdpMake("stake-chip", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: server.host) }
        store.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 1_000, stake: 10,
                                                                              frames: false)))
        #expect(GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil).stake == 10)
        // ★ 기준선: 판돈 없는 판은 0.
        let (free, freeServer, _) = hdpMake("stake-chip-free", clock: clock)
        defer { MobileStubURLProtocol.unregister(host: freeServer.host) }
        free.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 1_000, stake: 0,
                                                                             frames: false)))
        #expect(GamesHillDuelMatchModel.make(free, now: clock.up, myCharacter: nil).stake == 0)
    }

    /// 상대 상태 칩 낱말 — 맥 상대 카드 상태 줄과 같은 낱말. 달리는 중 · 모름은 칩이 없다(차이는 진행 카드가 말한다).
    @Test("상대 상태 칩: 넘어짐 · 커피 끝 · 결승은 '상대 …' · 달리는 중 · 모름은 없음")
    func opponentStatusChipWords() {
        #expect(GamesHillDuelText.opponentStatusLine(.respawning) == "상대 넘어짐 · 쉬는 중")
        #expect(GamesHillDuelText.opponentStatusLine(.outOfCoffee) == "상대 커피 끝")
        #expect(GamesHillDuelText.opponentStatusLine(.finished) == "상대 결승")
        #expect(GamesHillDuelText.opponentStatusLine(.running) == nil && GamesHillDuelText.opponentStatusLine(nil) == nil)
    }

    /// 폰에서만 서는 판 화면(`#if os(iOS)`)의 배선 — 맥 스위트는 그 화면을 못 그리므로 주석을 걷은 소스로 본다(값은 위 시험들이 잰다).
    @Test("판 화면 배선(소스): 페달은 스토어로 · 매 장 쥔 페달 맞추기 · 끝난 판은 그림 시계 멈춤 · 끝난 판 밑 받은 신청 · 탭 카드는 showsHillDuelCard")
    func phoneScreenWiringSource() throws {
        let screen = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHillDuelScreen.swift").filter { !$0.isWhitespace }
        #expect(screen.contains("store.setHillDuelPedal(pedal,pressed:pressed)") && !screen.contains("duel.pedal(gas:"),
                "페달이 스토어를 건너 코어로 바로 간다 — 쥔 손가락을 모른다")
        #expect(screen.contains("store.syncHillDuelPedals()"))
        #expect(screen.contains("TimelineView(.animation(paused:finished))"))
        #expect(screen.contains("ifmodel.shot.screen==.finished{rematchInvites}"))
        #expect(screen.contains("GamesHillDuelMatchColumn("), "판 화면이 렌더 시험과 다른 배치를 쓴다")
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3) — 칸도 같은 문(`showsHillDuelCard`)을 본다.
        let hub = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubTiles.swift").filter { !$0.isWhitespace }
        #expect(hub.contains("case\"hill.duel\":guardshowsHillDuelCardelse{returnnil}") && !hub.contains("hillDuel.doorOpen"),
                "게임 고르기 칸이 문만 본다 — 판 중에 문이 닫히면 판으로 돌아갈 입구가 없다")
    }
}

// MARK: - 12-07 결정 H1 · H3 · H4 · H5 · H7(맥 feat/hill-drive-1206 와 같은 코어 — 공용 Swift 코어 글자까지 같음)

@MainActor
@Suite("언덕 1:1 폰 — 12-07 결정 H1 · H3 · H4 · H5 · H7(받은 · 보낸 신청 글 · 판 시계 · 3분 뒤 다시 켬)", .serialized)
struct V1024HillDuelDecisionTests {
    /// 없으면(H1 · H5): 받은 신청 카드 글이 기기마다 달랐다 — 이 카드(아이폰)의 글이 세 기기 기준이고, 맥 로비 카드도 같은 코어 함수
    /// (`HillDuelNoticeText.incomingTitle` · `inviteDetail`)로 쓴다. 판돈 없는 신청의 둘째 줄은 다른 대결 게임과 같게 '판돈 없이 · 42초 남음'
    /// (H5 — 앞 물결의 '42초 남음'만을 바꿈).
    /// ★ 기준선: 판돈 있는 신청은 '판돈 5루비 · 이기면 +5 · 42초 남음'.
    @Test("H1 · H5 받은 신청 카드: '구름빵님의 신청' / '판돈 5루비 · 이기면 +5 · 42초 남음' · 판돈 0 은 '판돈 없이 · 42초 남음'(기준선: 판돈 있는 카드)")
    func incomingCardText() throws {
        let now = 1_800_000_000_000.0
        func card(stake: Int) throws -> GamesHillDuelInviteCard<EmptyView> {
            let lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
                nowMs: now, incoming: [(id: "bbbbbbbb-0000-4000-8000-0000000000bb", from: hdpPeer, name: "구름빵", expires: now + 41_200)],
                incomingStake: stake))
            let row = try #require(lobby.me?.incoming?.first)
            return GamesHillDuelInviteCard(row: row, serverNowMs: now, canAccept: true, isWorking: false, avatar: EmptyView(),
                                           onAccept: {}, onDecline: {})
        }
        let paid = try card(stake: 5), free = try card(stake: 0)
        #expect(paid.title == "구름빵님의 신청" && paid.detail == "판돈 5루비 · 이기면 +5 · 42초 남음",
                "★ 기준선: 판돈 있는 신청 — \(paid.title) / \(paid.detail)")
        #expect(free.title == "구름빵님의 신청" && free.detail == "판돈 없이 · 42초 남음", "판돈 없는 신청의 둘째 줄(H5): \(free.detail)")
        // 맥 로비 카드(`HillDuelIncomingCard`)와 같은 코어 한 곳 — 공용 코어 파일이 맥 · 아이폰 글자까지 같다.
        #expect(paid.title == HillDuelNoticeText.incomingTitle("구름빵")
                && paid.detail == HillDuelNoticeText.inviteDetail(stake: 5, expiresAtMs: now + 41_200, serverNowMs: now))
    }

    /// 없으면(H7): 보낸 신청 줄의 판돈 글이 기기마다 달랐다(맥 '3루비' · 안드로이드 '3루비 · 51초 남음') — 이 줄(아이폰)의 꼴
    /// '판돈 3루비 · 이기면 +3 · 51초 남음'(판돈 없으면 '판돈 없이 · 51초 남음')이 세 기기 기준이고, 글은 받은 신청 카드와 같은 코어 한 줄
    /// (`HillDuelNoticeText.inviteDetail`)이다. 창 밖 받은 신청 글(H6 — 맥 팝오버 배너 · 안드로이드 칩 · 알림)도 같은 코어의
    /// '구름빵님의 1:1 언덕 드라이브 신청' / 판돈 한 줄이다(폰에는 창 밖 신청 배너 · 알림이 없다 — 게임 탭 카드 칩 '받은 신청 1' 뿐).
    /// ★ 기준선: 만료 시각을 모르는 줄은 판돈 한 줄만.
    @Test("H7 보낸 신청 줄: '판돈 3루비 · 이기면 +3 · 51초 남음' · 판돈 0 은 '판돈 없이 · 51초 남음' · H6 창 밖 글(기준선: 만료 모르면 판돈 줄만)")
    func outgoingRowText() throws {
        let now = 1_800_000_000_000.0
        let lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
            nowMs: now, outgoing: (id: "cccccccc-0000-4000-8000-0000000000cc", to: "00000000-0000-4000-8000-000000000003", expires: now + 50_200)))
        var row = try #require(lobby.me?.outgoing)
        func line(_ row: HillDuelInviteRow) -> GamesHillDuelOutgoingRow<EmptyView> {
            GamesHillDuelOutgoingRow(row: row, serverNowMs: now, isWorking: false, avatar: EmptyView(), onCancel: {})
        }
        #expect(line(row).title == "초코칩님의 대답을 기다려요" && line(row).detail == "판돈 3루비 · 이기면 +3 · 51초 남음",
                "보낸 신청 줄: \(line(row).detail)")
        row.stake = 0
        #expect(line(row).detail == "판돈 없이 · 51초 남음", "판돈 없는 보낸 신청 줄: \(line(row).detail)")
        row.expiresAtMs = nil
        #expect(line(row).detail == "판돈 없이", "★ 기준선: 만료 시각을 모르면 판돈 줄만")
        #expect(HillDuelNoticeText.inviteTitle(name: "구름빵") == "구름빵님의 1:1 언덕 드라이브 신청"
                && HillDuelNoticeText.inviteSubtitle(stake: 5) == "판돈 5루비 · 이기면 +5" && HillDuelNoticeText.inviteSubtitle(stake: 0) == "판돈 없이")
        #expect(HillDuelNoticeText.dotReason == "1:1 언덕 드라이브 신청" && GamesHillDuelText.title == HillDuelNoticeText.title,
                "창 밖 글의 게임 이름이 폰 게임 탭 카드 이름과 다르다")
    }

    /// 없으면(H3): 판 화면 '남은 시간'이 엔진 걸음을 따라 내 판이 먼저 끝나면(커피 끝) · 다시 켠 엔진이 따라잡다 멈추면 그 자리에 섰다 —
    /// 상대는 아직 달리는데 시계가 2:30 언저리에 멈춰 있었다. 판 화면이 매 장 부르는 길(`GamesHillDuelMatchModel.make`)의 시계 글자로 잰다.
    /// 끝난 판은 판이 끝난 서버 시각(finished_at)의 값으로 선다(G1) — 받은 시각이 아니다 · 3분 끝이면 0:00.
    /// ★ 기준선: 같은 장면의 엔진 남은 시간(`duelTicksLeft`)은 커피 끝 자리(2:30 언저리)에 서서 안 움직인다.
    @Test("H3 판 시계: 내 판이 먼저 끝나도 · 다시 켠 판도 시계가 흐른다 · 끝난 판은 끝난 시각의 값(기준선: 엔진 시계는 커피 끝 자리에 선다)")
    func phoneClockFollowsTheMatchClock() throws {
        let clock = HDPClock()
        var hosts: [String] = []
        var stores: [HillDuelStore] = []
        defer {
            for store in stores { store.reset() }
            for host in hosts { MobileStubURLProtocol.unregister(host: host) }
        }
        func make(_ label: String) -> HillDuelStore {
            let (store, server, _) = hdpMake(label, clock: clock)
            hosts.append(server.host)
            stores.append(store)
            return store
        }
        func screen(_ store: HillDuelStore, frames: Int = 1) -> (model: GamesHillDuelMatchModel, clock: String) {
            var model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil)
            for _ in 1..<max(1, frames) { model = GamesHillDuelMatchModel.make(store, now: clock.up, myCharacter: nil) }
            return (model, GamesHillDuelText.clock(model.shot.remainingSeconds, finished: model.shot.screen == .finished))
        }
        func engineLeft(_ store: HillDuelStore) -> Int? {
            store.game?.duelTicksLeft.map { Int((Double($0) / Double(HillGame.stepsPerSecond)).rounded(.up)) }
        }
        // (가) 처음부터 이 앱이 둔 판 — 손 안 대고 30초에 커피 끝(내 판 끝) · 상대는 아직 달린다.
        let mine = make("h3-mine")
        mine.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: nil, meReady: false, opReady: false, meSeq: 0, frames: false)))
        #expect(screen(mine).clock == "3:00", "출발 전 시계")
        mine.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs, frames: false)))
        #expect(mine.resumedAtTick == nil)
        clock.advance(40)
        let at40 = screen(mine, frames: 25)
        #expect(mine.game?.endReason == .outOfCoffee && at40.model.shot.waitingForResult, "내 판이 커피 끝으로 먼저 끝난 장면이어야 한다")
        let stuck = try #require(engineLeft(mine))
        #expect(stuck >= 148 && stuck <= 151, "★ 기준선: 엔진 시계는 커피 끝(30초 언저리)에 서 있다 — \(stuck)")
        #expect(at40.clock == "2:20", "내 판이 먼저 끝나도 판 시계는 흐른다 — \(at40.clock)")
        clock.advance(20)
        #expect(screen(mine).clock == "2:00" && engineLeft(mine) == stuck, "상대가 달리는 동안 20초가 흘렀다")

        // (나) 다시 켠 판 — 출발 40초에 켜져 엔진이 따라잡다 30초에 커피가 떨어진다(G2 장면).
        let revived = make("h3-revived")
        revived.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 40_000, meSeq: 9, meDist: 120, opDist: 300, frames: false)))
        let back = screen(revived, frames: 30)
        #expect(back.model.shot.stoppedByRelaunch && back.clock == "2:20", "다시 켠 판의 시계 — \(back.clock)")
        #expect(engineLeft(revived) == stuck, "★ 기준선: 다시 켠 엔진 시계는 커피 끝 자리")
        clock.advance(5)
        #expect(screen(revived).clock == "2:15")

        // (다) 끝난 판 — 상대가 출발 70.4초에 결승, 이 앱은 72초에 결과를 받았다: 끝난 서버 시각의 시계 1:50(받은 시각이면 1:48).
        let won = make("h3-finished")
        let startW = clock.wallMs - 72_000
        won.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs - 1_600, startMs: startW, opDist: 600, frames: false)))
        won.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startW, meSeq: 30, meDist: 600, opDist: 1_000, opGoalMs: startW + 70_400,
            result: "opponent_win", winner: hdpPeer, reason: "goal", finalMe: 600, finalOp: 1_000, frames: false, finishedMs: startW + 70_400)))
        let done = screen(won)
        #expect(done.model.shot.screen == .finished && done.clock == "1:50", "끝난 시각의 시계가 아니다 — \(done.clock)")
        clock.advance(5)
        #expect(screen(won).clock == "1:50", "결과 카드 뒤 시계가 흘렀다(G1)")

        // (라) 3분 끝 판(time — 끝 + 3초 유예 뒤 닫힘) → 0:00.
        let timed = make("h3-time")
        let startT = clock.wallMs - 185_000
        timed.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startT, meSeq: 90, meDist: 640, opDist: 700, result: "opponent_win",
            winner: hdpPeer, reason: "time", finalMe: 640, finalOp: 700, frames: false, finishedMs: startT + 183_200)))
        #expect(screen(timed).clock == "0:00")
    }

    /// 없으면(H4): 3분이 지나 판정을 기다리는 사이 앱을 다시 켜면 다시 켠 엔진이 따라잡다 커피가 떨어져 판정 알약이 '앱을 다시 켜서
    /// 이 판은 여기서 멈췄어요'(G2 글)였다 — 내 판은 다시 켜기 전에 3분으로 끝났다. 알약은 3분 끝 글 · 시계 0:00 · 따라잡기 전 첫 장부터.
    /// ★ 기준선: 2:59 에 다시 켠 판(3분 전)은 G2 글 그대로.
    @Test("H4 3분 뒤 다시 켠 앱: 판정 알약은 '3분 끝! 판정을 기다려요' · 시계 0:00(기준선: 2:59 에 다시 켠 판은 '앱을 다시 켜서…')")
    func relaunchAfterTimeUpPill() throws {
        let clock = HDPClock()
        func pill(_ title: String) -> GamesHillDuelOverlay {
            .pills([.init(title: title, subtitle: HillDuelNoticeText.judging, tone: .plain)])
        }
        let (late, lateServer, _) = hdpMake("h4-181", clock: clock)
        defer { late.reset(); MobileStubURLProtocol.unregister(host: lateServer.host) }
        late.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 181_000, meSeq: 60, meDist: 640, opDist: 700, frames: false)))
        #expect(late.resumedAtTick == 21_720, "다시 켠 순간 = 출발 뒤 181초 — \(late.resumedAtTick ?? -1)")
        let first = GamesHillDuelMatchModel.make(late, now: clock.up, myCharacter: nil)   // 첫 장 — 엔진은 아직 따라잡는 중
        #expect(first.shot.screen == .playing && first.shot.waitingForResult && first.overlay == pill("3분 끝! 판정을 기다려요"),
                "따라잡기 전 첫 장: \(first.overlay)")
        var model = first
        for _ in 0..<30 { model = GamesHillDuelMatchModel.make(late, now: clock.up, myCharacter: nil) }
        #expect(late.game?.endReason == .outOfCoffee, "다시 켠 엔진이 따라잡다 커피가 떨어진 장면이어야 한다")
        #expect(model.shot.relaunchedAfterTimeUp && !model.shot.stoppedByRelaunch && model.shot.myDistance == 640)
        #expect(model.overlay == pill(HillDuelNoticeText.timeUpLine), "3분 뒤 다시 켠 앱의 판정 알약: \(model.overlay)")
        #expect(GamesHillDuelText.clock(model.shot.remainingSeconds, finished: false) == "0:00")

        // ★ 기준선: 2:59 에 다시 켠 판 — 3분 전이라 다시 켠 자리에서 멈춘 판(G2 글) · 시계 0:01.
        let (early, earlyServer, _) = hdpMake("h4-179", clock: clock)
        defer { early.reset(); MobileStubURLProtocol.unregister(host: earlyServer.host) }
        early.applyState(try hdpDecode(HillDuelStatePayload.self, hdpStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 179_000, meSeq: 60, meDist: 640, opDist: 700, frames: false)))
        var before = GamesHillDuelMatchModel.make(early, now: clock.up, myCharacter: nil)
        for _ in 0..<30 { before = GamesHillDuelMatchModel.make(early, now: clock.up, myCharacter: nil) }
        #expect(early.resumedAtTick == 21_480 && before.shot.stoppedByRelaunch && !before.shot.relaunchedAfterTimeUp)
        #expect(before.overlay == pill(HillDuelNoticeText.relaunchStopped), "★ 기준선: \(before.overlay)")
        #expect(GamesHillDuelText.clock(before.shot.remainingSeconds, finished: false) == "0:01")
    }
}
