import Foundation
import Testing
@testable import check
@testable import CheckCore

// 박치기 축구 1:1 맥 — 까다로운 검토(12-07)가 잡은 결함 넷을 결과로 잰다(같은 가짜 서버 · 가상 시계 · 메모리 채널).
//  ① 내 최종 보고 뒤 앱을 다시 켜면 lost_state 기권이 나가 서버가 곧바로 상대 승으로 닫았다(이긴 판을 넘김).
//  ② 같은 실행에서 시작 시각을 늦게 알면(카운트다운 중 망이 몇 초 멎음) '다시 켜진 앱'으로 보고 기권했다.
//  ③ 판 전 상대가 앱을 다시 켜면 핑 번호가 1 부터 다시인데 내 메아리가 옛 큰 번호에 붙어 상대가 왕복을 못 쟀다(8초 뒤 표본 없음 — 12-07 K5 뒤로는 멀쩡한 연결에 느린 연결 경고가 뜬다).
//  ④ 계약 §6-4 '앱을 내릴 때는 away' — `reportAway()` 가 어디에도 안 꽂혀 있었다.
// 각 시험의 첫 줄 주석은 "없으면 어떤 결함이 초록으로 통과하는가" 다. 기준선은 같은 받침에서 값 하나만 다르다.

@MainActor
private func bsqPlaying(_ label: String, liveTicks: Int = 7_200)
    async throws -> (BSDServer, BSDClock, MemoryLockstepHub, BSDDelivery, BumpSoccerDuelStore, BumpSoccerDuelStore, String) {
    let clock = BSDClock()
    let server = BSDServer(clock: clock, liveTicks: liveTicks)
    let hub = MemoryLockstepHub()
    let net = BSDDelivery(hub: hub)
    let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(label)a")
    let (b, _, hostB) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(label)b")
    try await bsdAcceptedPair(server, a: a, b: b)
    let playing = await bsqSteps(server, clock, net, [a, b], steps: 30 * 8) { a.screen == .playing && b.screen == .playing }
    #expect(playing, "판까지 못 갔다 — \(a.screen)")
    return (server, clock, hub, net, a, b, hostB)
}

/// 1/30초씩 `until` 이 참이 될 때까지(참이면 시계를 더 밀지 않고 멈춘다).
@MainActor
@discardableResult
private func bsqSteps(_ server: BSDServer, _ clock: BSDClock, _ net: BSDDelivery, _ stores: [BumpSoccerDuelStore], steps: Int,
                      until: () -> Bool) async -> Bool {
    for _ in 0..<steps {
        for store in stores { store.tick() }
        net.step()
        await bsdSettle(server, stores)
        if until() { return true }
        clock.advance(1.0 / 30)
    }
    return until()
}

private func bsqKind(_ body: String) -> String? {
    ((try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any])?["p_kind"] as? String
}

@MainActor
@Suite("박치기 축구 1:1 검토 — 최종 보고 뒤 재시작 · 늦게 안 시작 · 재시작한 상대의 핑 · 잠들기 전 away", .serialized)
struct V04xxBumpSoccerDuelReviewTests {
    /// 없으면: 내 최종 보고(이겼을 수도 있다)가 서버에 있는데 다시 켠 앱이 lost_state 기권을 내 서버가 판정 전이라 곧바로 상대 승 `resign`
    /// 으로 닫는다 · 결과를 기다리는 화면이 '곧 시작해요' 다 · 기권 단추가 켜져 있다.
    @Test("내 최종 보고 뒤 앱을 다시 켬 → 기권 없이 결과만 기다림('결과 확인 중…' · 기권 꺼짐 · 세션 안 세움) → 상대 보고가 오면 그 판정 그대로")
    func restartAfterMyFinalWaitsForTheVerdict() async throws {
        let (server, clock, hub, net, a, b, hostB) = try await bsqPlaying("fin", liveTicks: 240)
        // B 의 최종 보고는 서버에 닿지 않는다(망 오류 흉내) — 서버에는 A 의 보고 하나만 남는다.
        let blockFinal = BSDBox(true)
        GomokuStubProtocol.register(host: hostB) { [server] rpc, body, _ in
            if blockFinal.value, rpc == "bump_soccer_report", bsqKind(body) == "final" {
                return GomokuStubProtocol.Reply(status: 503, body: "{}")
            }
            return server.handle(caller: bsdUserB, rpc: rpc, body: body)
        }
        let reported = await bsqSteps(server, clock, net, [a, b], steps: 30 * 40) {
            !server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "final").isEmpty
        }
        #expect(reported, "A 의 최종 보고가 안 나갔다")
        #expect(server.snapshot().match?.status == "active", "B 보고 없이 판이 닫혔다")
        // A 앱이 꺼졌다가 시작 5초를 넘겨 다시 켜진다.
        a.reset()
        clock.advance(6)
        let (revived, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "fin-revived")
        revived.isWindowVisible = true
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await bsdSettle(server, [revived])
        try await Task.sleep(for: .milliseconds(30))   // 기권 Task 가 떴다면 나갔을 시간
        await bsdSettle(server, [revived])
        let m = try #require(revived.match)
        #expect(m.meFinalSent && !m.isFinished)
        #expect(server.calls(bsdUserA, rpc: "bump_soccer_resign").isEmpty, "내 최종 보고 뒤 기권 — 서버가 곧바로 상대 승으로 닫는다")
        #expect(revived.session == nil, "걸음 0 부터 다시 굴리면 안 된다")
        #expect(revived.screen == .waiting)
        #expect(BumpSoccerDuelText.waitingLine(revived.match) == "결과 확인 중…")
        #expect(BumpSoccerDuelText.waitingSubline(revived.match) == "판이 끝났어요 · 결과가 곧 나와요", "아랫줄이 '…시작돼요' 다")
        #expect(!revived.canResign, "결과를 기다리는 판에 기권 단추가 켜져 있다")
        await revived.resign()
        #expect(server.calls(bsdUserA, rpc: "bump_soccer_resign").isEmpty, "단추를 우회한 기권도 스토어가 막아야 한다")
        // B 의 보고가 닿는다 → 두 보고가 같아 정산 · 다시 켠 A 는 판 조회로 결과를 받는다.
        blockFinal.value = false
        let settled = await bsqSteps(server, clock, net, [revived, b], steps: 30 * 10) {
            revived.match?.isFinished == true && b.match?.isFinished == true
        }
        #expect(settled, "결과를 못 받았다")
        let end = try #require(server.snapshot().match)
        #expect(["goals", "time", "golden"].contains(end.endReason ?? ""), "판정 — \(end.endReason ?? "-")")
        #expect(revived.match?.endReason != .resign && revived.match?.outcome != nil)
        #expect(revived.match?.outcome == b.match?.outcome.map { o -> BumpSoccerOutcome in o == .win ? .loss : (o == .loss ? .win : .draw) },
                "두 결과가 거울이 아니다")
        // ★ 기준선: 같은 판정 함수가 최종 보고만 빼면(다시 켜짐 · 시작 6초 뒤) 기권으로 간다.
        #expect(BumpSoccerDuelStore.lateStart(sinceStartMs: 6_000, sawPreStart: false, hadSession: false, finalSent: false) == .resign)
        // 기다림 줄 기준선: 같은 판에서 최종 보고 깃발만 끄면 '곧 시작해요'.
        var plain = m
        plain.meFinalSent = false
        #expect(BumpSoccerDuelText.waitingLine(plain) == BumpSoccerDuelText.getReady)
        #expect(BumpSoccerDuelText.waitingSubline(plain) == "받는사람님과 박치기 축구가 시작돼요")
        revived.reset()
        b.reset()
    }

    /// 없으면: 카운트다운 중 망이 몇 초 멎어 시작 시각을 늦게 안 앱이 '다시 켜진 앱'으로 판정돼 lost_state 기권 — 화면에는
    /// '앱이 다시 켜져 이번 판은 졌어요'. 같은 실행이라 판 상태를 잃지 않았고 상대는 걸음 0 부터 다시 보내 준다.
    @Test("같은 실행에서 시작 시각을 늦게 앎(시작 6초 뒤) → 기권 없이 세션을 세우고 판이 이어짐 — 다시 켠 앱이면 기권(기준선)")
    func lateStartInTheSameRunKeepsTheMatch() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock, liveTicks: 7_200)
        let hub = MemoryLockstepHub()
        let net = BSDDelivery(hub: hub)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "late-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "late-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        let readied = await bsqSteps(server, clock, net, [a, b], steps: 30 * 10) {
            server.calls(rpc: "bump_soccer_report", kind: "ready").count == 2
        }
        #expect(readied, "준비가 둘 다 안 나갔다")
        // 먼저 준비한 쪽은 시작 시각을 아직 모른다(다음 판 조회 · 초인종으로 안다).
        let late = try #require([a, b].first { $0.match?.startAtServerMs == nil }, "둘 다 시작 시각을 안다 — 이 시험이 늦게 앎을 못 만든다")
        let other = late === a ? b : a
        let lateUser = late === a ? bsdUserA : bsdUserB
        #expect(late.session == nil && other.session != nil)
        // 늦은 쪽의 망이 9초 멎는다(시작 3초 뒤 + 6초) — 그동안 아무 답도 못 받는다.
        clock.advance(9)
        await bsqSteps(server, clock, net, [late], steps: 30 * 2) {
            late.session != nil || !server.calls(lateUser, rpc: "bump_soccer_resign").isEmpty
        }
        try await Task.sleep(for: .milliseconds(30))
        await bsdSettle(server, [late, other])
        let start = try #require(server.snapshot().match?.startAt)
        let sinceStart = Double(clock.nowMs - start)
        #expect(sinceStart > BumpSoccerDuelStore.lostStateGraceSeconds * 1_000, "시작 뒤 여유 안 — 이 시험이 늦게 앎을 못 만든다(\(sinceStart))")
        #expect(server.calls(lateUser, rpc: "bump_soccer_resign").isEmpty, "같은 실행의 늦은 시작을 다시 켜진 앱으로 봤다")
        #expect(late.session != nil, "세션을 안 세웠다")
        // 판이 실제로 이어진다 — 두 확정 걸음이 앞으로 간다.
        let before = (late.session?.confirmedTick ?? 0, other.session?.confirmedTick ?? 0)
        let both = await bsqSteps(server, clock, net, [a, b], steps: 30 * 6) {
            late.screen == .playing && other.screen == .playing
                && (late.session?.confirmedTick ?? 0) > before.0 + 120 && (other.session?.confirmedTick ?? 0) > before.1 + 120
        }
        #expect(both, "판이 안 이어졌다 — \(late.screen) · \(other.screen)")
        #expect(server.snapshot().match?.status == "active")
        #expect(late.session?.desyncTick == nil && other.session?.desyncTick == nil, "어긋남")
        // ★ 기준선: 같은 늦음 · 같은 판정 함수에서 '이번 실행에서 시작 전을 봤다'만 빼면 기권이다.
        #expect(BumpSoccerDuelStore.lateStart(sinceStartMs: sinceStart, sawPreStart: true, hadSession: false, finalSent: false) == .start)
        #expect(BumpSoccerDuelStore.lateStart(sinceStartMs: sinceStart, sawPreStart: false, hadSession: false, finalSent: false) == .resign)
        a.reset()
        b.reset()
    }

    /// 없으면: 판정 표의 한 칸이 바뀌어도(세션을 세웠다가 잃은 판을 이어 감 · 여유 안의 재시작을 기권) 왕복 시험 둘은 그 칸을 안 지난다.
    @Test("늦은 시작 판정 표 — 최종 보고 뒤는 기다림 · 시작 전을 본 같은 실행은 세움 · 다시 켜짐/세션 잃음은 5초 넘으면 기권")
    func lateStartTable() {
        typealias S = BumpSoccerDuelStore
        let g = S.lostStateGraceSeconds * 1_000
        #expect(S.lateStart(sinceStartMs: g + 1, sawPreStart: false, hadSession: false, finalSent: false) == .resign)
        #expect(S.lateStart(sinceStartMs: g, sawPreStart: false, hadSession: false, finalSent: false) == .start)
        #expect(S.lateStart(sinceStartMs: 60_000, sawPreStart: true, hadSession: false, finalSent: false) == .start)
        #expect(S.lateStart(sinceStartMs: g + 1, sawPreStart: true, hadSession: true, finalSent: false) == .resign)
        #expect(S.lateStart(sinceStartMs: 60_000, sawPreStart: false, hadSession: false, finalSent: true) == .waitResult)
        #expect(S.lateStart(sinceStartMs: 60_000, sawPreStart: true, hadSession: true, finalSent: true) == .waitResult)
    }

    /// 없으면: 판 전 상대가 앱을 다시 켜면 내 메아리가 옛 큰 번호에 붙어 상대의 새 핑 표가 그 번호를 모른다 — 상대는 표본을 못 모으고
    /// 8초 뒤 표본 없음(`fallbackRTTMs` — 12-07 K5 로 느린 연결 쪽 값)으로 준비해 멀쩡한 연결에 느린 연결 경고가 뜬다. 옛 번호가 늦게
    /// 맞으면 0ms 표본까지 섞인다.
    @Test("판 전 상대가 앱을 다시 켬(핑 번호 1 부터) → 내 메아리가 새 번호를 따라가 상대가 3.5초 안에 10개(왕복 100ms 언저리 · 0 없음)")
    func pingerFollowsARestartedPeer() throws {
        func measure(peerRestarted: Bool) -> (samples: [Int64], rtt: Int64?) {
            var a = LockstepPinger(side: 0)
            var ab: [(at: Double, f: LockstepWireFrame)] = [], ba: [(at: Double, f: LockstepWireFrame)] = []
            let oneWay = 0.05
            var now = 0.0
            if peerRestarted {
                // 옛 B 와 3초 주고받음 — A 는 다 모아 느린 박자(0.25초)로 넘어갔고 옛 B 번호는 20 언저리까지 갔다.
                var old = LockstepPinger(side: 1)
                while now < 3 {
                    if let f = a.next(now: now) { ab.append((now + oneWay, f)) }
                    if let f = old.next(now: now) { ba.append((now + oneWay, f)) }
                    while let first = ab.first, first.at <= now { old.receive(first.f, now: now); ab.removeFirst() }
                    while let first = ba.first, first.at <= now { a.receive(first.f, now: now); ba.removeFirst() }
                    now += 0.005
                }
                #expect(a.isComplete && old.seq > 15)
                ab.removeAll()
                ba.removeAll()   // 옛 앱이 꺼지며 길 위의 장도 사라진다
            }
            // ★ 기준선(peerRestarted 거짓): 처음 만난 둘 — A 에게 옛 번호가 없다.
            var b = LockstepPinger(side: 1)
            let begin = now
            while now < begin + 3.5 {
                if let f = a.next(now: now) { ab.append((now + oneWay, f)) }
                if let f = b.next(now: now) { ba.append((now + oneWay, f)) }
                while let first = ab.first, first.at <= now { b.receive(first.f, now: now); ab.removeFirst() }
                while let first = ba.first, first.at <= now { a.receive(first.f, now: now); ba.removeFirst() }
                now += 0.005
            }
            return (b.samplesMs, b.readyRTT(now: now))
        }
        let fresh = measure(peerRestarted: false)
        #expect(fresh.samples.count >= LockstepPinger.samplesWanted, "★ 기준선: 처음 만난 상대도 3.5초에 10개를 못 모은다 — \(fresh.samples)")
        let restarted = measure(peerRestarted: true)
        #expect(restarted.samples.count >= LockstepPinger.samplesWanted, "다시 켠 상대가 표본을 못 모은다 — \(restarted.samples)")
        #expect(!restarted.samples.contains(0), "옛 번호 메아리가 0ms 표본을 만들었다 — \(restarted.samples)")
        let rtt = try #require(restarted.rtt)
        #expect(rtt >= 95 && rtt <= 115, "왕복 100ms 언저리여야 한다 — \(rtt)")
    }

    /// 없으면: 맥이 잠들어도 `away` 가 안 나가 서버는 하트비트 틈 셈(틈 − 3초)으로만 자리 비움을 센다 — 계약 §6-4 를 어긴 채
    /// `reportAway()` 는 죽은 코드로 남는다(배선 한 줄이 빠져도 스토어 시험은 초록).
    @Test("잠들기 직전 away → 서버가 그 시각부터 자리 비움을 전부 셈(6초 → 6초) · away 없는 상대는 틈 − 3초 · 배선은 willSleep 한 줄")
    func awayBeforeSleepCountsFromThatMoment() async throws {
        let (server, clock, _, net, a, b, _) = try await bsqPlaying("away")
        // 둘 다 방금 하트비트를 낸 때부터 잰다.
        let beats = (a.beatsSent, b.beatsSent)
        let beat = await bsqSteps(server, clock, net, [a, b], steps: 30 * 4) { a.beatsSent > beats.0 && b.beatsSent > beats.1 }
        #expect(beat)
        a.reportAway()
        await bsdSettle(server, [a, b])
        #expect(server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "away").count == 1)
        #expect(server.calls(bsdUserB, rpc: "bump_soccer_report", kind: "away").isEmpty)
        clock.advance(6)
        let after = (a.beatsSent, b.beatsSent)
        let woke = await bsqSteps(server, clock, net, [a, b], steps: 30 * 2) { a.beatsSent > after.0 && b.beatsSent > after.1 }
        #expect(woke)
        let m = try #require(server.snapshot().match)
        let awayA = m.players[bsdUserA]?.awayMs ?? -1, awayB = m.players[bsdUserB]?.awayMs ?? -1
        #expect(awayA >= 6_000 && awayA <= 6_200, "away 뒤 6초가 그대로 서지 않았다 — \(awayA)")
        // ★ 기준선: 같은 6초 · away 없음 → 틈 − 3초.
        #expect(awayB >= 3_000 && awayB <= awayA - 2_000, "기준선이 안 갈린다 — A \(awayA) · B \(awayB)")
        // 판 끝 · 세션 없는 스토어에서는 아무것도 안 낸다.
        let idle = BumpSoccerDuelStore()
        idle.reportAway()
        #expect(!idle.reportInFlight)
        // 배선: 잠들기 직전(handleSleep 이 근무 가드 앞에서 넣는 willSleep) 한 번.
        let realtime = V0317ShopTests.stripped(try V0317ShopTests.source("WorkTimerStoreRealtime.swift"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(realtime.contains("if case .willSleep = event { bumpSoccerDuel.reportAway() }"), "잠들기 전 away 배선이 없다")
        let owner = V0317ShopTests.stripped(try V0317ShopTests.source("WorkTimerStore.swift"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(owner.contains("func handleSleep(at date: Date = Date()) { realtimeApply(.willSleep, at: date) guard let sessionStart = startedAt"),
                "willSleep 사건이 근무 가드 뒤로 갔다 — 근무 안 하는 사람의 away 가 안 나간다")
        a.reset()
        b.reset()
    }

    /// 없으면: 패널이 스토어의 판단을 안 읽고 제 식(이 실행의 `finalSent` 만)으로 기권 단추 · 기다림 줄을 그려 다시 켠 앱에서 어긋난다.
    @Test("패널 배선: 기권 단추는 store.canResign · 기다림 줄은 BumpSoccerDuelText.waitingLine")
    func panelReadsTheStoreJudgement() throws {
        let panel = V0317ShopTests.stripped(try V0317ShopTests.source("BumpSoccerDuelPanel.swift"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        #expect(panel.contains("enabled: store.canResign)"))
        #expect(panel.contains("private var waitingLine: String { BumpSoccerDuelText.waitingLine(store.match) }"))
        #expect(panel.contains("if let subline = BumpSoccerDuelText.waitingSubline(store.match) { Text(subline)"))
        #expect(!panel.contains("enabled: !store.finalSent"), "옛 기권 조건이 남았다")
    }
}
