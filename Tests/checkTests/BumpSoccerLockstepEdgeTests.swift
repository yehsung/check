// 아잉 박치기 축구 1:1 되감기 — 까다로운 검토(12-07)에서 더한 시험.
//
// 재는 것은 결과다(기준선을 따로 둔다):
//   · 멈춤 시계: 할 걸음이 없는 프레임(120Hz 타이머 · 144Hz 화면 · 흔들림 · 시간 맞추기가 늦춘 프레임)이 멈춤을 풀지 않는다 —
//     0.3초 표시 · 1.5초 가림막이 제때 뜨고 깜박이지 않는다. 60Hz(기준선)는 고치기 전에도 같았다.
//   · 자리 비움 어림: 연결 끊김과 앱 얼음이 겹쳐도 한 번만(부르는 순서와 무관) · 판 시작 앞은 안 셈 · 한 장도 안 온 상대는 시작부터.
//   · 오래 끊김: 들고 있는 칸이 판이 흐를 때는 늘고(기준선) 끊긴 10분 동안은 그대로.
//   · 거짓 앞섬: 늦추기는 0.5초에 3걸음 상한 — 정직한 짝(기준선)보다 뒤처지되 상한 안.
//   · 겹친 장 · 뒤바뀐 장: 끝 지문 · 사슬이 기준 재생과 같다. 사슬은 되감기가 잦은 판에서 체크포인트마다 기준 재생 앞부분과 같다.
import Foundation
import Testing
import CheckCore

@Suite("박치기 축구 1:1 되감기 — 검토 보강(멈춤 시계 · 자리 비움 · 오래 끊김 · 거짓 앞섬 · 겹친 장 · 사슬 앞부분)")
struct BumpSoccerLockstepEdgeTests {
    typealias Session = BumpSoccerDuelSession

    static func session(side: Int = 0) -> Session {
        Session(engine: .duel(rules: SimNet.shortRules), side: side, config: .standard)
    }

    /// 시계를 다 쓰는 판(30초 · 골로는 안 끝남) — 시간을 재는 시험이 판 끝(걸음이 서는 것)에 속지 않게.
    static let clockRules = BumpSoccerRules(liveTicks: 3_600, goldenTicks: 1_200, winGoals: 99, introTicks: 60, goldenReset: true)

    /// 보낸 입력으로 엔진만 돌린 기준(끝 상태 · 체크포인트 (걸음, 지문)).
    static func reference(_ a: Session, _ b: Session, rules: BumpSoccerRules = SimNet.shortRules)
        -> (game: BumpSoccerGame, checkpoints: [(tick: Int64, fp: UInt64)]) {
        var g = BumpSoccerGame.duel(rules: rules)
        var cps: [(tick: Int64, fp: UInt64)] = []
        var k: Int64 = 0
        while !g.isOver && k < 200_000 {
            k += 1
            let l = Int(a.localHeld.value(k)) | Int(a.localEdge.value(k)) << 2
            let r = Int(b.localHeld.value(k)) | Int(b.localEdge.value(k)) << 2
            g.tick(inputL: BumpSoccerInput(bits: l), inputR: BumpSoccerInput(bits: r))
            if BumpSoccerChain.isCheckpoint(tick: k) { cps.append((k, g.fingerprint())) }
        }
        return (g, cps)
    }

    // MARK: 멈춤 시계

    /// 상대 장 없이 한 세션만(걸음 24 = 확정 끝 4 + W 20 에서 선다). 멈춘 뒤 프레임마다 (멈춘 지 지난 초, 기다림 단계).
    static func soloStall(fps: Double, jitter: Double, seconds: Double) -> [(Double, LockstepWaitLevel)] {
        var s = session()
        var r = SimRandom(UInt64(fps * 1_000 + jitter * 1_000_000))
        var t = 0.0
        var stalledAt: Double?
        var levels: [(Double, LockstepWaitLevel)] = []
        while t < seconds {
            t += 1 / fps + (r.uniform() - 0.5) * jitter
            let o = s.frame(now: t) { _, _ in .none }
            if stalledAt == nil && o.stalled { stalledAt = t }
            if let a = stalledAt { levels.append((t - a, s.waitLevel(now: t))) }
        }
        return levels
    }

    @Test("고주사율 · 흔들리는 프레임 — 상대가 멈추면 0.3초 표시 · 1.5초 가림막이 제때 뜨고 가림막은 깜박이지 않는다(60Hz 기준선과 같게)")
    func stallClockSurvivesFramesWithoutDueTicks() {
        for (fps, jitter) in [(60.0, 0.0), (120.0, 0.0), (120.0, 0.002), (144.0, 0.0), (144.0, 0.001)] {
            let levels = Self.soloStall(fps: fps, jitter: jitter, seconds: 4)
            let hint = levels.first { $0.1 >= .hint }?.0
            let curtain = levels.first { $0.1 == .curtain }?.0
            #expect(hint.map { $0 >= 0.3 && $0 < 0.3 + 3 / fps + 0.005 } == true, "\(fps)Hz 흔들림 \(jitter): 작은 표시 \(String(describing: hint))초")
            #expect(curtain.map { $0 >= 1.5 && $0 < 1.5 + 3 / fps + 0.005 } == true, "\(fps)Hz 흔들림 \(jitter): 가림막 \(String(describing: curtain))초")
            if let c = curtain {
                let flicker = levels.filter { $0.0 > c && $0.1 != .curtain }.count
                #expect(flicker == 0, "\(fps)Hz 흔들림 \(jitter): 가림막이 뜬 뒤 \(flicker) 프레임 내려갔다")
            }
        }
    }

    @Test("한쪽만 막힘(a → b 끊김) — 두 화면 모두 가림막이 뜨고 끊긴 동안 내려가지 않는다(상대 장은 오는데 늦추기가 걸음을 줄인 프레임 포함) · 이어지면 같게 끝난다")
    func oneWayOutageCurtainsBothSides() throws {
        var p = LockstepPair(rules: Self.clockRules, script: LockstepScript.brawl(key: 45))
        p.delayAB = 0.03
        p.delayBA = 0.03
        p.run(seconds: 3)
        #expect(p.a.waitLevel(now: p.now) == .none && p.b.waitLevel(now: p.now) == .none)
        p.blockAB = true
        let cut = p.now
        var lateLevels: [(LockstepWaitLevel, LockstepWaitLevel)] = []
        let forwardBefore = p.a.stats.forwardTicks
        while p.now < cut + 4.5 {
            p.step()
            if p.now > cut + 2.3 { lateLevels.append((p.a.waitLevel(now: p.now), p.b.waitLevel(now: p.now))) }
        }
        #expect(!lateLevels.isEmpty)
        let aDown = lateLevels.filter { $0.0 != .curtain }.count
        let bDown = lateLevels.filter { $0.1 != .curtain }.count
        #expect(aDown == 0, "장을 받는 쪽(a)의 가림막이 \(aDown)/\(lateLevels.count) 프레임 내려갔다")
        #expect(bDown == 0, "장을 못 받는 쪽(b)의 가림막이 \(bDown)/\(lateLevels.count) 프레임 내려갔다")
        #expect(p.a.stats.forwardTicks - forwardBefore < 80, "끊긴 동안 a 가 \(p.a.stats.forwardTicks - forwardBefore) 걸음 갔다 — W 에서 서지 않았다")
        p.blockAB = false
        p.runUntilDone(maxSeconds: p.now + 120)
        let fa = try #require(p.a.final)
        let fb = try #require(p.b.final)
        let ref = Self.reference(p.a, p.b, rules: Self.clockRules)
        #expect(fa.fingerprint == ref.game.fingerprint() && fb.fingerprint == fa.fingerprint && fa.chain == fb.chain)
        #expect(p.a.lastResumeAt != nil && p.b.lastResumeAt != nil, "1.5초 넘는 멈춤이 풀렸는데 '다시 시작' 시각이 없다")
    }

    // MARK: 자리 비움

    static func peerFrame(seq: Int64, cur: Int64 = 0) -> LockstepWireFrame {
        LockstepWireFrame(side: 1, seq: seq, cur: cur, lead10: 0, echo: -1, holdMs: 0, acks: [4, 8],
                          held: LockstepWireRun(start: 5, values: []), edge: LockstepWireRun(start: 9, values: []))
    }

    @Test("자리 비움 어림(L3 — 서버 식: 4초 넘는 틈만 (틈 − 3초)) — 연결 끊김과 앱 얼음이 겹친 6초는 순서와 무관하게 한 틈(3초) · 판 시작 앞은 안 셈 · 한 장도 안 온 상대는 시작부터")
    func awayEstimateCountsOverlapOnce() {
        #expect(LockstepWaitLevel.serverAway(gap: 4) == 0 && LockstepWaitLevel.serverAway(gap: 4.5) == 1.5)
        // 5초에 연결이 끊기며 앱도 멈췄다가 11초에 돌아온다. ① 연결 알림 → 프레임 ② 프레임 → 연결 알림.
        var first = Self.session()
        var second = Self.session()
        for i in 1...300 {
            let t = Double(i) / 60
            first.frame(now: t) { _, _ in .none }
            second.frame(now: t) { _, _ in .none }
        }
        #expect(first.awaySeconds(seat: 0, now: 5) == 0, "기준선: 멀쩡한 5초에 내 자리 비움이 있다")
        first.setLink(up: false, at: 5)
        second.setLink(up: false, at: 5)
        #expect(first.awaySeconds(seat: 0, now: 7) == 0, "끊긴 지 2초(4초 안)는 서버도 안 센다")
        #expect(abs(first.awaySeconds(seat: 0, now: 10) - 2) < 1e-9, "끊긴 지 5초(진행 중) → 5 − 3")
        first.setLink(up: true, at: 11)
        first.frame(now: 11) { _, _ in .none }
        second.frame(now: 11) { _, _ in .none }
        second.setLink(up: true, at: 11)
        let a = first.awaySeconds(seat: 0, now: 11.5)
        let b = second.awaySeconds(seat: 0, now: 11.5)
        // 두 번 세면 3 + 3 = 6, 틈을 그대로 세면 6.
        #expect(abs(a - 3) < 1e-9 && abs(b - 3) < 1e-9, "겹친 6초: 연결 먼저 \(a)초 · 프레임 먼저 \(b)초")
        // 상대는 처음부터 한 장도 안 보냈다: 내가 끊기기 전 5초(→ 2초)는 상대 몫, 내가 끊긴 6초는 상대 몫이 아니다.
        let pa = first.awaySeconds(seat: 1, now: 11.5)
        let pb = second.awaySeconds(seat: 1, now: 11.5)
        #expect(abs(pa - 2) < 1e-9 && abs(pb - 2) < 1e-9, "상대 몫: 연결 먼저 \(pa)초 · 프레임 먼저 \(pb)초")

        // 판 시작 앞(카운트다운)의 끊김은 세지 않는다: −2초에 끊겨 6초에 이어짐 → 틈 6초 → 3초(−2초부터 세면 8 − 3 = 5).
        var c = Self.session()
        c.frame(now: -2.5) { _, _ in .none }
        c.setLink(up: false, at: -2)
        c.setLink(up: true, at: 6)
        #expect(abs(c.awaySeconds(seat: 0, now: 6.2) - 3) < 1e-9, "카운트다운 끊김을 셌다: \(c.awaySeconds(seat: 0, now: 6.2))")

        // 한 장도 안 온 상대: 판 시작부터 침묵(서버 greatest(last_seen_at, start_at) 꼴). 장이 오면 거기서 다시 잰다.
        var d = Self.session()
        for i in 1...300 { d.frame(now: Double(i) / 60) { _, _ in .none } }
        #expect(abs(d.awaySeconds(seat: 1, now: 5) - 2) < 1e-9, "안 온 상대 5초 → 2: \(d.awaySeconds(seat: 1, now: 5))")
        d.receive(Self.peerFrame(seq: 1), now: 5)
        #expect(abs(d.awaySeconds(seat: 1, now: 5.5) - 2) < 1e-9, "장이 온 뒤 0.5초는 침묵이 아니다")
        #expect(abs(d.awaySeconds(seat: 1, now: 8) - 2) < 1e-9, "다시 3초 침묵은 서버도 안 센다(4초 안)")
        #expect(abs(d.awaySeconds(seat: 1, now: 10) - 4) < 1e-9, "다시 5초 침묵 → 2 + 2")

        // 카운트다운 중에만 오고 끊긴 상대: −1초 장은 기준이 아니다(판 시작 0 부터) → 6초에 3초(−1초부터면 4초).
        var e = Self.session()
        e.frame(now: -1) { _, _ in .none }
        e.receive(Self.peerFrame(seq: 1), now: -1)
        #expect(abs(e.awaySeconds(seat: 1, now: 6) - 3) < 1e-9, "카운트다운 장 뒤 침묵: \(e.awaySeconds(seat: 1, now: 6))")
    }

    @Test("멈춘 동안 누름 버리기(L1) — 보이는 멈춤(0.3초 넘음) 프레임 끝에 새 누름(점프 · 차기)을 지우고 누르고 있기는 둔다 · 막히지 않은 0걸음 프레임과 표시 없는 짧은 멈춤은 누름을 남긴다")
    func pressesDuringStallAreDropped() {
        // 기준선: 막히지 않은 프레임에서 같은 시각을 다시 부르면 걸음이 0개 — 새 누름은 남아 다음 걸음에 나간다.
        var fresh = Self.session()
        var l0 = BumpSoccerInputLatch()
        fresh.frame(now: 1.0 / 60, seat: .left, latch: &l0)
        l0.pressJump()
        let idle = fresh.frame(now: 1.0 / 60, seat: .left, latch: &l0)
        #expect(idle.advanced == 0 && !idle.stalled && l0.pendingJump, "막히지 않은 0걸음 프레임이 누름을 지웠다")
        let go = fresh.frame(now: 2.0 / 60, seat: .left, latch: &l0)
        #expect(go.advanced > 0 && !l0.pendingJump, "다음 걸음에 누름이 안 나갔다")
        #expect(fresh.upcomingEdges(seat: 0).contains { $0.value & 1 != 0 }, "기준선: 점프가 내 새 누름 갈래에 실리지 않았다")

        // 상대 장이 한 장도 안 오면 W(20걸음)에서 선다. 선 지 0.3초 안(표시 없음)에 누른 점프는 남는다 — 사람이 멈춤을 못 봤다.
        var s = Self.session()
        var latch = BumpSoccerInputLatch()
        var t = 0.0
        var firstStall: Int?
        for i in 1...60 {
            t = Double(i) / 60
            if firstStall != nil && !latch.pendingJump { latch.pressJump() }
            let o = s.frame(now: t, seat: .left, latch: &latch)
            if firstStall == nil && o.stalled {
                firstStall = i
                #expect(s.waitLevel(now: t) == .none)
                latch.pressJump()
                let o2 = s.frame(now: t, seat: .left, latch: &latch)
                #expect(o2.stalled || o2.advanced == 0)
                #expect(latch.pendingJump, "표시 없는 짧은 멈춤(\(i) 프레임째)에 누름을 버렸다 — 사람은 멈춤을 못 봤다")
            }
            if let f = firstStall, s.waitLevel(now: t) != .none {
                #expect(!latch.pendingJump, "보이는 멈춤(\(i - f) 프레임째)인데 누름이 남았다")
            }
        }
        #expect(firstStall != nil, "1초 동안 한 번도 W 에 안 막혔다 — 시험이 공허하다")
        #expect(s.waitLevel(now: t) != .none, "1초 동안 상대 장이 없는데 안 섰다")
        latch.heldRight = true
        latch.pressJump()
        latch.pressKick()
        let out = s.frame(now: t + 1.0 / 60, seat: .left, latch: &latch)
        #expect(out.stalled && out.advanced == 0)
        #expect(!latch.pendingJump && !latch.pendingKick, "멈춘 프레임 끝에 새 누름이 남았다 — 풀린 직후 첫 걸음에 나간다")
        #expect(latch.heldRight, "누르고 있기까지 놓았다")
        #expect(!s.upcomingEdges(seat: 0).contains { $0.value != 0 }, "멈춘 동안 누른 것이 새 누름 갈래에 실렸다")
    }

    // MARK: 오래 끊김

    @Test("오래 끊김 10분 — 들고 있는 칸은 판이 흐를 땐 늘고(기준선) 끊긴 동안은 그대로 · 보내기는 시간 기준 30Hz · 이어지면 같게 끝난다")
    func longOutageKeepsMemoryFlat() throws {
        var p = LockstepPair(rules: Self.clockRules, script: LockstepScript.brawl(key: 41))
        p.delayAB = 0.04
        p.delayBA = 0.04
        p.run(seconds: 3)
        let at3 = p.a.retainedSlots
        p.run(seconds: 3)
        let at6 = p.a.retainedSlots
        #expect(at6 > at3 + 300, "기준선: 3초 더 흐르면 칸이 늘어야 한다(\(at3) → \(at6)) — 재는 값이 둔하면 아래 '그대로'가 공허하다")
        p.blockAB = true
        p.blockBA = true
        p.run(seconds: 10)
        let settled = (p.a.retainedSlots, p.b.retainedSlots)
        let sent10 = p.a.stats.framesSent
        let tick10 = (p.a.tick, p.b.tick)
        p.run(seconds: 590)
        #expect(p.a.retainedSlots == settled.0 && p.b.retainedSlots == settled.1,
                "끊긴 10분 동안 칸이 늘었다: a \(settled.0) → \(p.a.retainedSlots) · b \(settled.1) → \(p.b.retainedSlots)")
        #expect(p.a.tick == tick10.0 && p.b.tick == tick10.1, "끊겼는데 걸음이 갔다")
        let hz = Double(p.a.stats.framesSent - sent10) / 590
        #expect(hz > 29 && hz < 31, "끊긴 동안 보내기 \(hz)Hz")
        #expect(p.a.waitLevel(now: p.now) == .curtain && p.b.waitLevel(now: p.now) == .curtain)
        p.blockAB = false
        p.blockBA = false
        p.runUntilDone(maxSeconds: p.now + 200)
        let fa = try #require(p.a.final)
        let fb = try #require(p.b.final)
        let ref = Self.reference(p.a, p.b, rules: Self.clockRules)
        #expect(fa.fingerprint == ref.game.fingerprint() && fb.fingerprint == fa.fingerprint && fa.chain == fb.chain)
        #expect(fa.chain == BumpSoccerChain.of(ref.checkpoints.map { $0.fp }))
    }

    // MARK: 시간 맞추기

    @Test("거짓 앞섬 · 걸음 — 상대가 '한참 뒤처졌다'(m −10000 · c 0)고 우겨도 늦추기는 0.5초에 3걸음까지(10초에 66걸음 안) · 판은 같게 끝난다")
    func lyingLeadSlowsAtMostTheCap() throws {
        func run(lie: Bool) throws -> (lag: Int64, agree: Bool) {
            var p = LockstepPair(rules: Self.clockRules, script: LockstepScript.brawl(key: 43))
            p.delayAB = 0.03
            p.delayBA = 0.03
            if lie {
                p.editBA = { f in
                    f.lead10 = -10_000
                    f.cur = 0
                }
            }
            p.run(seconds: 10)
            #expect(p.a.final == nil, "판이 10초 안에 끝났다 — 뒤처짐을 못 잰다")
            let lag = Int64((p.now * 120).rounded(.down)) - p.a.tick
            p.runUntilDone()
            let fa = try #require(p.a.final)
            let fb = try #require(p.b.final)
            let ref = Self.reference(p.a, p.b, rules: Self.clockRules)
            return (lag, fa.fingerprint == fb.fingerprint && fa.chain == fb.chain && fa.fingerprint == ref.game.fingerprint())
        }
        let honest = try run(lie: false)
        let liar = try run(lie: true)
        #expect(honest.agree && liar.agree)
        #expect(honest.lag <= 20, "기준선: 정직한 짝인데 a 가 \(honest.lag) 걸음 뒤처졌다")
        #expect(liar.lag >= honest.lag + 25, "거짓 앞섬이 아무 효과가 없다(\(liar.lag) · 기준 \(honest.lag)) — 시험이 공허하다")
        #expect(liar.lag <= 66, "거짓 앞섬으로 10초에 \(liar.lag) 걸음 늦춰졌다(상한 0.5초에 3걸음 = 60 + 여유)")
    }

    // MARK: 겹친 장 · 뒤바뀐 장 · 사슬

    @Test("겹친 장 · 뒤바뀐 장 — 모든 장이 두 번(둘째는 0.1초 늦게) 오고 짝수 장이 다음 장보다 늦게 와도 끝 지문 · 사슬이 기준 재생과 같다")
    func duplicatedAndReorderedFrames() throws {
        var a = Self.session(side: 0)
        var b = Self.session(side: 1)
        var toA: [(LockstepWireFrame, Double)] = []
        var toB: [(LockstepWireFrame, Double)] = []
        let script = LockstepScript.brawl(key: 47)
        var now = 0.0
        func queue(_ f: LockstepWireFrame, _ q: inout [(LockstepWireFrame, Double)], at now: Double) {
            guard case .success(let g) = LockstepWire.decode(text: LockstepWire.encode(f)) else {
                Issue.record("장 왕복 실패")
                return
            }
            let base = now + 0.05 + (f.seq % 2 == 0 ? 0.045 : 0)   // 짝수 장은 다음(홀수) 장보다 늦게
            q.append((g, base))
            q.append((g, base + 0.1))                              // 같은 장 한 번 더
        }
        while now < 200 && !(a.isPeerCaughtUp && b.isPeerCaughtUp) {
            now += 1.0 / 60
            let ia = toA.filter { $0.1 <= now + 1e-9 }.sorted { $0.1 < $1.1 }.map { $0.0 }
            toA.removeAll { $0.1 <= now + 1e-9 }
            let ib = toB.filter { $0.1 <= now + 1e-9 }.sorted { $0.1 < $1.1 }.map { $0.0 }
            toB.removeAll { $0.1 <= now + 1e-9 }
            let oa = a.frame(now: now, inbox: ia) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 0))) }
            let ob = b.frame(now: now, inbox: ib) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 1))) }
            if let f = oa.outgoing { queue(f, &toB, at: now) }
            if let f = ob.outgoing { queue(f, &toA, at: now) }
        }
        let fa = try #require(a.final)
        let fb = try #require(b.final)
        let ref = Self.reference(a, b)
        #expect(fa.endTick == ref.game.tickNo && fb.endTick == ref.game.tickNo)
        #expect(fa.fingerprint == ref.game.fingerprint() && fb.fingerprint == fa.fingerprint)
        #expect(fa.chain == BumpSoccerChain.of(ref.checkpoints.map { $0.fp }) && fb.chain == fa.chain)
        #expect(a.desyncTick == nil && b.desyncTick == nil)
        // 겹침이 실제로 일어났다(늘 초록 막기): 받은 장이 상대가 보낸 장의 거의 두 배.
        #expect(a.stats.framesReceived * 10 >= b.stats.framesSent * 19, "a 받은 \(a.stats.framesReceived) · b 보낸 \(b.stats.framesSent)")
        #expect(a.stats.rollbacks > 10 && b.stats.rollbacks > 10)
    }

    @Test("사슬 앞부분 — 되감기가 잦은 판에서 체크포인트가 생길 때마다 지금까지의 사슬이 기준 재생의 같은 앞부분과 같다(되감기가 사슬을 안 흔든다)")
    func chainPrefixesSurviveRollbacks() throws {
        var p = LockstepPair(script: LockstepScript.brawl(key: 3))
        p.delayAB = 0.11
        p.delayBA = 0.13
        var seenA: [Int64: UInt64] = [:]
        var seenB: [Int64: UInt64] = [:]
        var changed = 0
        while p.now < 200 && !(p.a.isPeerCaughtUp && p.b.isPeerCaughtUp) {
            p.step()
            for (s, i) in [(p.a, 0), (p.b, 1)] {
                guard let c = s.chainSoFar else { continue }
                if i == 0 {
                    if let old = seenA[c.tick], old != c.chain { changed += 1 }
                    seenA[c.tick] = c.chain
                } else {
                    if let old = seenB[c.tick], old != c.chain { changed += 1 }
                    seenB[c.tick] = c.chain
                }
            }
        }
        #expect(p.rollbacks > 50, "되감기가 \(p.rollbacks) 번뿐 — 시험이 공허하다")
        #expect(changed == 0, "같은 체크포인트 걸음의 사슬 값이 프레임 사이에 \(changed) 번 바뀌었다")
        let ref = Self.reference(p.a, p.b)
        #expect(seenA.count >= 3 && seenA.count == seenB.count, "체크포인트 a \(seenA.count) · b \(seenB.count)")
        for (tick, chain) in seenA {
            let want = BumpSoccerChain.of(ref.checkpoints.filter { $0.tick <= tick }.map { $0.fp })
            #expect(chain == want, "a 걸음 \(tick) 사슬")
            #expect(seenB[tick] == want, "b 걸음 \(tick) 사슬")
        }
    }

    // MARK: 왕복 → D 큰 값

    @Test("왕복 → D — 아주 큰 · 음수 왕복도 앱이 죽지 않고 상한 · 하한(10/14 · 4/8)")
    func delaysClampExtremeRoundTrips() {
        for rtt in [Int64.max, Int64.max / 3, 1 << 40, 60_001, 1_000_000] {
            let c = LockstepDelays.choose(rttP90Ms: rtt)
            #expect(c.input == 10 && c.edge == 14, "왕복 \(rtt): \(c)")
        }
        for rtt in [Int64.min, -1, 0] {
            let c = LockstepDelays.choose(rttP90Ms: rtt)
            #expect(c.input == 4 && c.edge == 8, "왕복 \(rtt): \(c)")
        }
    }
}
