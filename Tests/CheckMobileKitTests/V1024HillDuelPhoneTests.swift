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
        // 순서 늦은 장(seq 4 — 이미 본 번호)은 더 먼 거리를 실어도 버린다. ★ 기준선: 새 번호(seq 7)는 받는다.
        let before = store.snapshot(at: clock.up).opponentDistance
        store.applyFrame(HillDuelFrame(seq: 4, tick: 900, xCentimeters: 90_000, yCentimeters: 0, angle4096: 0, distance: 900, status: .running))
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
        #expect(harness.games.badgeCount == (open ? 1 : 0), "탭 배지 \(harness.games.badgeCount) — 문을 따르지 않는다")
    }

    /// 없으면: 앱을 내린 사이 손가락의 놓음이 안 와 가속이 판 끝까지 밟힌다 · 돌아와서 15초 침묵으로 이미 끝난 판을 그린다.
    @Test("앱 내림 → 페달 놓기 · 돌아옴 → 판 상태를 곧바로 다시 묻는다(기준선: 판이 없으면 묻지 않는다)", arguments: [true, false])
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

    @Test("한 사람 한 판: 언덕 1:1 판이 흐르면 다른 1:1 입구가 '1:1 언덕 드라이브 대결 중' 으로 막힌다(기준선: 판 없으면 안 막힘)")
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
        // 다른 여덟 입구(오목 · 체스 · 테트리스 · 큐브 · 뒤집기 · 길건너 · 알까기 · 마작) **모두**가 언덕 판을 본다 — 위 셋은 값으로, 나머지는 소스로
        // (주석을 걷은 코드 · 마지막 줄 꼴). ★ 기준선: 자기 입구 `hillDuelEntryBlock` 은 언덕 줄이 없다(자기를 막지 않는다).
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesStore.swift").filter { !$0.isWhitespace }
        #expect(code.components(separatedBy: "returnhasLiveHillDuelMatch?.hillDuel:nil").count - 1 == 8, "여덟 입구 중 언덕 1:1 판을 안 보는 곳이 있다")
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
}
