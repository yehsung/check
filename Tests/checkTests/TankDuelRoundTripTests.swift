import Foundation
import Testing
@testable import check
@testable import CheckCore

// 아잉 탱크 1:1 — **가짜 서버(계약 계산) + 진짜 스토어 둘 + 메모리 입력 채널** 왕복(메모 stub-tests-hide-roundtrip-bugs).
//
// 스텁 시험은 서버가 무엇을 적는지 모른다: 첫 보고 = 준비 · 둘째 준비의 큰 왕복으로 D 와 느린 연결 · 두 최종 보고 대조 · 15초 자리 비움 ·
// '다음 호출이 닫는다'(§6-6). 그래서 여기 서버는 그 규칙을 계산하고, 두 사람의 진짜 스토어가 같은 가상 시계 위에서 핑 → 준비 → 3-2-1 →
// 되감기 판(메모리 허브로 장을 주고받음 — 늦음 걸음 조절) → 최종 보고 → 결과까지 간다. 본 시간은 서버가 10초로 준다(state.rules — 앱 상수
// 아님 · 계약 §2). 판 결과가 엔진 시험과 같아야 한다는 것은 엔진 갈래 몫이고, 여기서 재는 것은 "두 앱이 서버의 답을 믿고 끝까지 같은 판을
// 두는가"다.

@MainActor
private func bsrRun(_ server: TDDServer, _ clock: TDDClock, _ net: TDDDelivery, _ stores: [TankDuelStore],
                    steps: Int, bots: Bool = true, fires: [Bool] = [true, true], active: ((Int) -> [Bool])? = nil,
                    each: ((Int) -> Void)? = nil, until: (() -> Bool)? = nil) async {
    for step in 0..<steps {
        let on = active?(step) ?? Array(repeating: true, count: stores.count)
        for (i, store) in stores.enumerated() where on[i] {
            if bots { tddBot(store, step: step, fires: fires[min(i, fires.count - 1)]) }
            store.tick()
        }
        net.step()
        await tddSettle(server, stores)
        each?(step)
        if let until, until() { return }
        clock.advance(1.0 / 30)
    }
}

@MainActor
@Suite("탱크 1:1 왕복 — 가짜 서버(계약 계산) + 진짜 스토어 둘 + 메모리 입력 채널", .serialized)
struct V04xxTankDuelRoundTripTests {
    /// 없으면(스텁만 있으면 초록으로 지나가는 결함):
    ///  · 두 앱이 다른 판을 두면(자리 뒤집기 · 입력 지연 값 · 받은 장 순서) 최종 보고가 갈려 판이 모두 무효가 된다.
    ///  · '맞힘 띠'를 예측 상태에서 띄우면 되감기로 사라질 맞음을 보여 준다(계약 §6-5 — 확정 뒤에만).
    ///  · 마지막 최종 보고를 낸 쪽이 판 조회를 안 하면 결과를 영영 못 받는다(§6-6 — 동시 보고면 다음 호출이 닫는다).
    @Test("신청 → 수락 → 핑 · 준비 → 3-2-1 → 판(장 늦음 2걸음 · 되감기) → 같은 최종 보고 둘 → 정산 — 두 앱 · 서버가 같은 결과")
    func fullMatchSettlesWhenBothFinalsAgree() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub, lag: 2)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "fa")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "fb")
        var finishedA = 0, finishedB = 0, startedA = 0, invitesB = 0, holding: [Bool] = []
        a.onMatchFinished = { finishedA += 1 }
        b.onMatchFinished = { finishedB += 1 }
        a.onMatchStarted = { _ in startedA += 1 }
        b.onInviteArrived = { _ in invitesB += 1 }
        a.onHoldingActivityChange = { holding.append($0) }
        try await tddAcceptedPair(server, a: a, b: b)
        #expect(invitesB == 1 && startedA == 1)
        // 씨앗이 홀수 → 받은 사람(B)이 왼쪽 · 신청자(A)가 오른쪽 — A 화면은 뒤집힌다.
        #expect(a.match?.seat == .right && b.match?.seat == .left)
        #expect(a.screen == .waiting && b.screen == .waiting && a.session == nil)
        #expect(a.framesJoined && b.framesJoined, "판 채널에 붙어야 핑을 한다")
        #expect(holding == [true], "이 기기가 두는 진행 판 — App Nap 을 붙든다")

        var goalChecks = 0, earlyFlash = 0, predictedAhead = 0, sawCountdown = false
        var flashes: [Int64] = []
        // A 는 쏘지 않는다(B 가 맞혀 점수가 나게 — 점수가 나야 '맞힘 띠는 확정 뒤' 를 잰다). 둘 다 움직이고 겨누므로 되감기는 그대로 돈다.
        await bsrRun(server, clock, net, [a, b], steps: 30 * 60, fires: [false, true], each: { _ in
            for s in [a, b] {
                guard let session = s.session else { continue }
                if s.screen == .countdown { sawCountdown = true }
                let p = session.engine, c = session.confirmedState
                if p.scores[0] + p.scores[1] > c.scores[0] + c.scores[1] { predictedAhead += 1 }
                if let g = s.pointFlash {
                    goalChecks += 1
                    if g.tick > session.confirmedTick { earlyFlash += 1 }
                    if s === a, flashes.last != g.tick { flashes.append(g.tick) }
                }
            }
        }, until: { a.match?.isFinished == true && b.match?.isFinished == true })

        let m = try #require(server.snapshot().match)
        #expect(m.status == "finished", "서버 판이 안 닫혔다 — \(m.status)")
        #expect(["target", "time", "golden"].contains(m.endReason ?? ""), "정상 판정이어야 한다 — \(m.endReason ?? "-")")
        // 준비: 첫 보고 = 준비 한 번씩 · 왕복은 늦음 2걸음 × 2 언저리(느린 연결 아님).
        for user in [tddUserA, tddUserB] {
            let readies = server.calls(user, rpc: "tank_duel_report", kind: "ready")
            #expect(readies.count == 1, "준비 보고는 한 번 — \(readies.count)")
            let rtt = (readies.first?.args["p_rtt_ms"] as? Int) ?? -1
            #expect(rtt >= 100 && rtt <= 300, "핑 p90 \(rtt)ms — 늦음 2걸음 왕복이면 133ms 언저리")
            #expect((readies.first?.args["p_platform"] as? String) == "mac")
        }
        #expect(m.delay?.d == 2 && m.delay?.de == 4, "왕복 133ms 언저리 = D 2(하한) · De 4")
        #expect(sawCountdown, "3-2-1 을 거쳐야 한다")
        // 두 엔진이 같은 판을 두었다 — 최종 지문 · 사슬 · 끝 걸음이 같고, 서버도 같다고 보았다.
        let fa = try #require(a.session?.final), fb = try #require(b.session?.final)
        #expect(fa.fingerprint == fb.fingerprint && fa.endTick == fb.endTick && fa.chain == fb.chain)
        let goals = try #require(m.goals)
        #expect(goals.l == a.session?.confirmedState.scores[0] && goals.r == a.session?.confirmedState.scores[1])
        // A 는 오른쪽 — 내 점수 = R. 두 앱의 결과가 서로 거울이다.
        let ma = try #require(a.match), mb = try #require(b.match)
        #expect(ma.myFinalGoals == Int64(goals.r) && ma.theirFinalGoals == Int64(goals.l))
        #expect(mb.myFinalGoals == Int64(goals.l))
        switch (ma.outcome, mb.outcome) {
        case (.win, .loss), (.loss, .win), (.draw, .draw): break
        default: Issue.record("두 결과가 거울이 아니다 — \(String(describing: ma.outcome)) · \(String(describing: mb.outcome))")
        }
        #expect(finishedA == 1 && finishedB == 1, "판 끝 알림(미션)은 한 번씩")
        #expect(holding == [true, false], "판이 끝나면 App Nap 을 놓는다 — \(holding)")
        // 하트비트: 3초마다 · 판 중 가장 긴 틈이 15초 패와 멀다.
        for user in [tddUserA, tddUserB] {
            let p = try #require(m.players[user])
            #expect(p.beats >= 3, "하트비트가 너무 적다 — \(p.beats)")
            #expect(p.maxGap <= 3_400, "하트비트 틈 \(p.maxGap)ms")
            #expect(p.awayMs == 0)
        }
        // '맞힘 띠'는 확정 걸음 뒤에만. ★ 기준선: 예측 상태가 확정보다 점수가 앞선 프레임이 실제로 있었다(늦음 2걸음 — 되감기 판).
        #expect(goals.l + goals.r > 0, "점수가 하나도 안 났다 — 시험 봇이 못 맞힌다")
        #expect(goalChecks > 0 && earlyFlash == 0, "확정 전 맞힘 띠 — \(earlyFlash)/\(goalChecks)")
        #expect(predictedAhead > 0, "★ 기준선: 예측이 확정보다 앞선 점수가 없었다 — 이 시험은 '확정 뒤에만'을 못 가른다")
        #expect(flashes.count == goals.l + goals.r, "맞힘 띠는 점수마다 한 번 — \(flashes.count) · 점수 \(goals.l + goals.r)")
        // 최종 보고는 한 번씩(같은 끝) · 나중에 낸 쪽도 판 조회로 결과를 받았다.
        #expect(server.calls(tddUserA, rpc: "tank_duel_report", kind: "final").count == 1)
        #expect(server.calls(tddUserB, rpc: "tank_duel_report", kind: "final").count == 1)
        // 최종 보고 몸(계약 §4.5 p_final): 여덟 칸 · 늦음 둘은 값 또는 null · 소문자 16진 16자.
        let body = try #require(server.calls(tddUserA, rpc: "tank_duel_report", kind: "final").first?.args["p_final"] as? [String: Any])
        #expect(Set(body.keys) == ["winner_side", "scores", "end_tick", "fp", "chain", "reason", "late_p50", "late_p95"], "\(body.keys)")
        let fp = (body["fp"] as? String) ?? ""
        #expect(fp.count == 16 && fp == fp.lowercased() && fp.allSatisfy(\.isHexDigit))
        #expect((body["scores"] as? [Int]) == [goals.l, goals.r])
        #expect(a.screen == .finished && b.screen == .finished && !a.takesKeys)
        #expect(hub.delivered > 100)
        // 결과 카드: 정산된 판돈 0 판 — 아랫줄 '판돈 없는 판 · 전적에 남아요'(RULES §3.1) · 점수 밑 상대 이름표는 '상대'(연습 '컴퓨터' 아님).
        for s in [a, b] {
            let result = try #require(TankDuelStage.scene(store: s, now: clock.up).result)
            #expect(result.footnote == "판돈 없는 판 · 전적에 남아요" && result.theirsCaption == "상대" && result.headline == nil)
        }
    }

    /// 없으면: 두 앱의 최종 보고가 갈렸는데 앱이 '이겼어요'를 띄우거나 미션을 센다(무효 판은 전적 · 미션에 안 센다).
    @Test("두 최종 보고가 다름(B 지문을 서버가 바꿔 적음) → void_dispute — 두 앱 모두 무효 · 미션 안 셈 · 결과 카드 '무효'")
    func differentFinalsVoidTheMatch() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock)
        server.tamperFinalOf = tddUserB
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "da")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "db")
        var finished = 0
        a.onMatchFinished = { finished += 1 }
        b.onMatchFinished = { finished += 1 }
        try await tddAcceptedPair(server, a: a, b: b)
        await bsrRun(server, clock, net, [a, b], steps: 30 * 60,
                     until: { a.match?.isFinished == true && b.match?.isFinished == true })
        let m = try #require(server.snapshot().match)
        #expect(m.endReason == "void_dispute", "\(m.endReason ?? "-")")
        for s in [a, b] {
            let match = try #require(s.match)
            #expect(match.isVoid && match.rubyDelta == 0 && match.endReason == .voidDispute)
            let scene = TankDuelStage.scene(store: s, now: clock.up)
            #expect(scene.result?.headline == TankDuelText.voidHeadline)
            // 아랫줄은 까닭 줄과 겹치지 않는다(판돈 0 무효 — '전적에 남지 않아요'는 까닭 줄이 이미 말함) · 점수 밑 이름표는 '상대'.
            #expect(scene.result?.footnote == "판돈 없는 판이에요")
            #expect(scene.result?.theirsCaption == "상대")
            #expect(scene.result?.reason == "판이 무효가 됐어요 · 전적에 남지 않아요")
        }
        #expect(finished == 0, "무효 판은 미션을 새로 읽지 않는다")
        // ★ 기준선: 두 엔진은 같은 판을 두었다(지문이 같다) — 갈린 것은 서버에 적힌 B 의 보고뿐이다.
        #expect(a.session?.final?.fingerprint == b.session?.final?.fingerprint)
    }

    /// 없으면: 상대 앱이 사라져도 판이 멈춘 채 3분 상한까지 가거나(가림막 없이), 남은 쪽이 보고를 멈춰 같이 진다.
    @Test("자리 비움: 판 중 B 앱이 사라짐 → A 는 두 화면 멈춤 가림막(N초가 줄어듦) → B 마지막 하트비트 + 18초에 disconnect · A 승")
    func awayFifteenSecondsLoses() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock, liveTicks: 5_400)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "aa")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "ab")
        try await tddAcceptedPair(server, a: a, b: b)
        var goneStep: Int?
        var levels: [LockstepWaitLevel] = []
        var curtain: [Int] = []
        var levelBeforeGone: LockstepWaitLevel?
        var curtainOwner: [Bool] = []
        await bsrRun(server, clock, net, [a, b], steps: 30 * 60, active: { step in
            if goneStep == nil, let t = a.matchSeconds(at: clock.up), t > 5 { goneStep = step }
            return [true, goneStep == nil]
        }, each: { step in
            guard let gone = goneStep, a.match?.isFinished == false else { return }
            if step == gone { levelBeforeGone = a.waitLevel }
            levels.append(a.waitLevel)
            if a.waitLevel == .curtain {
                curtainOwner.append(a.curtainIsMine)
                if (step - gone) % 15 == 0 { curtain.append(a.curtainSeconds(at: clock.up)) }
            }
        }, until: { a.match?.isFinished == true })
        let m = try #require(server.snapshot().match)
        #expect(m.endReason == "disconnect" && m.winner == tddUserA, "\(m.endReason ?? "-") · \(m.winner ?? "-")")
        let lastB = try #require(m.players[tddUserB]?.lastSeen), end = try #require(m.finishedAt)
        #expect(end - lastB >= 18_000 && end - lastB <= 21_200, "B 마지막 보고 + 18초(간격 − 3초 = 15초) 언저리 — \(end - lastB)ms")
        #expect(a.match?.outcome == .win && a.match?.endReason == .disconnect)
        #expect(levelBeforeGone == LockstepWaitLevel.none, "★ 기준선: B 가 사라지기 전엔 가림막이 없다")
        #expect(levels.contains(.curtain), "B 가 사라졌는데 가림막이 안 섰다")
        #expect(curtain.count >= 20, "가림막 N 을 잰 횟수 \(curtain.count)")
        #expect(curtain == curtain.sorted(by: >), "가림막 N 이 줄기만 해야 한다 — \(curtain)")
        // 줄기 시작한 뒤에는 서버 답(3초마다) 사이에도 1초씩 줄어든다 — 0.5초마다 잰 값에 같은 숫자가 4번(2초) 넘게 이어지면
        // 서버 답마다 3씩 뛰는 계단이다(처음 15 는 틈 4초까지 셈이 없어 그대로 — 서버 식).
        let falling = Array(curtain.drop(while: { $0 == 15 }))
        var run = 1, longest = falling.isEmpty ? 0 : 1
        for i in falling.indices.dropFirst() { run = falling[i] == falling[i - 1] ? run + 1 : 1; longest = max(longest, run) }
        #expect(falling.count >= 10 && longest <= 3, "가림막 N 이 서버 답마다 계단으로 뛴다(같은 숫자 \(longest)번 연속 · 0.5초 간격) — \(curtain)")
        // 처음엔 15초 언저리(틈 4초까지는 0 — 서버 식) · 끝에는 0~2(판정 중).
        #expect((12...15).contains(curtain.first ?? -1), "처음 N \(curtain.first ?? -1)초 — \(curtain)")
        #expect((curtain.last ?? 99) <= 2, "마지막 N \(curtain.last ?? -1)초 — \(curtain)")
        // A 는 멈춘 판에서도 하트비트를 3초마다 냈다(남은 쪽이 같이 지지 않게).
        #expect((m.players[tddUserA]?.maxGap ?? .max) <= 3_400)
        #expect(!curtainOwner.isEmpty && !curtainOwner.contains(true), "가림막 까닭은 상대 연결이다(내 채널은 붙어 있다)")
    }

    /// 없으면: 느린 연결에서 앱이 바로 판을 열거나(무효가 잦음), [계속]을 한쪽만 눌러도 시작하거나, 카드가 영영 안 닫힌다.
    @Test("느린 연결(장 늦음 7걸음 — 왕복 > 300ms): 두 화면 카드 → A [계속] → B 화면 '상대 계속' → B [계속] → 3-2-1 · 판 → A 기권 → B 승")
    func slowLinkNeedsBothToContinue() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub, lag: 7)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "sa")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "sb")
        try await tddAcceptedPair(server, a: a, b: b)
        await bsrRun(server, clock, net, [a, b], steps: 30 * 6, bots: false,
                     until: { a.screen == .slowLink && b.screen == .slowLink })
        #expect(a.screen == .slowLink && b.screen == .slowLink, "느린 연결 카드가 안 섰다 — \(a.screen) · \(b.screen)")
        let rtt = try #require(a.match?.slowLink?.rttMs)
        #expect(rtt > 300, "서버 큰 왕복 \(rtt)ms")
        #expect((a.readyRTTMs ?? 0) > 300 && (b.readyRTTMs ?? 0) > 300)
        #expect(server.snapshot().match?.startAt == nil)

        a.answerSlowLink(continuePlay: true)
        await tddSettle(server, [a, b])
        #expect(a.slowAnswer == true && server.snapshot().match?.players[tddUserA]?.slow == "ok")
        a.answerSlowLink(continuePlay: false)   // 두 번째 누름은 버린다
        await tddSettle(server, [a, b])
        #expect(server.calls(tddUserA, rpc: "tank_duel_report", kind: "slow_no").isEmpty)
        // B 는 1초 조회로 상대 답을 본다 — 아직 시작 안 함(한쪽만 [계속]).
        await bsrRun(server, clock, net, [a, b], steps: 40, bots: false, until: { b.match?.slowLink?.opponent == "ok" })
        #expect(b.match?.slowLink?.opponent == "ok" && b.screen == .slowLink)
        #expect(server.snapshot().match?.startAt == nil, "★ 기준선: 한쪽 [계속]만으로는 시작하지 않는다")
        b.answerSlowLink(continuePlay: true)
        await bsrRun(server, clock, net, [a, b], steps: 60, bots: false,
                     until: { a.screen == .countdown && b.screen == .countdown })
        #expect(a.screen == .countdown && b.screen == .countdown)
        #expect(server.snapshot().match?.slowOK == true)
        await bsrRun(server, clock, net, [a, b], steps: 30 * 4)
        #expect(a.screen == .playing)
        await a.resign()
        await bsrRun(server, clock, net, [a, b], steps: 30 * 4, until: { b.match?.isFinished == true })
        #expect(a.match?.outcome == .loss && b.match?.outcome == .win && b.match?.endReason == .resign)
    }

    @Test("느린 연결에서 B [그만두기] → slow_link 비김 · 판돈 그대로 · 결과 줄 '연결이 느려 판을 시작하지 않았어요'")
    func slowLinkQuitEndsWithoutPlay() async throws {
        let clock = TDDClock()
        let server = TDDServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub, lag: 7)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "qa")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "qb")
        try await tddAcceptedPair(server, a: a, b: b)
        await bsrRun(server, clock, net, [a, b], steps: 30 * 6, bots: false, until: { b.screen == .slowLink })
        b.answerSlowLink(continuePlay: false)
        await bsrRun(server, clock, net, [a, b], steps: 60, bots: false,
                     until: { a.match?.isFinished == true && b.match?.isFinished == true })
        for s in [a, b] {
            let match = try #require(s.match)
            #expect(match.endReason == .slowLink && match.outcome == .draw && match.rubyDelta == 0)
            let scene = TankDuelStage.scene(store: s, now: clock.up)
            #expect(scene.result?.reason == "연결이 느려 판을 시작하지 않았어요")
        }
        #expect(a.session == nil, "판이 서지 않았다")
    }
}
