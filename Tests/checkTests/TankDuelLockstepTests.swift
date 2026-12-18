// 아잉 탱크 1:1 되감기 — 장 v2 · 입력 갈래 · 자리 돌리기 · 통신 값 · 두 기기 짝 돌리기(모의망 · 기준 재생 · 음성 대조).
import Foundation
import Testing
import CheckCore

@Suite("탱크 1:1 되감기 — 장 v2(갈래 0 값 0…8191) · 축구 v1 과 섞이지 않음")
struct TankDuelWireV2Tests {
    static func frame(_ held: [UInt16], _ edge: [UInt16], k: LockstepCheckpoint? = nil, v: Int64 = LockstepWireFrame.wideVersion)
        -> LockstepWireFrame {
        LockstepWireFrame(side: 1, seq: 9, cur: 120, lead10: -3, echo: 8, holdMs: 12, acks: [100, 102],
                          held: LockstepWireRun(start: 101, values: held), edge: LockstepWireRun(start: 103, values: edge), checkpoint: k,
                          wireVersion: v)
    }

    @Test("v2 장: 큰 값(8191 까지)이 글자를 거쳐 그대로 돌아오고, 글자는 v1 과 같은 모양에 \"v\":2")
    func roundTrip() throws {
        let held: [UInt16] = [0, 0, 4_096 + 37 * 16 + 1, 4_096 + 37 * 16 + 1, 4_096 + 37 * 16 + 1, 8_191, 3, 3]
        let edge: [UInt16] = [0, 1, 0, 0, 2, 3]
        let f = Self.frame(held, edge, k: LockstepCheckpoint(tick: 120, fingerprint: 0xdead_beef_0000_0001))
        let text = LockstepWire.encode(f)
        #expect(text == "{\"v\":2,\"s\":1,\"q\":9,\"c\":120,\"m\":-3,\"e\":8,\"h\":12,\"a\":[100,102],"
            + "\"g\":[[101,108,\"0x2,4689x3,8191,3x2\"],[103,108,\"1:1,4:2,5:3\"]],\"k\":[120,\"deadbeef00000001\"]}")
        let back = try #require(try? LockstepWire.decode(text: text, wireVersion: 2).get())
        #expect(back == f)
        #expect(back.wireVersion == 2)
    }

    @Test("판 가름: v2 채널은 v1 장을, v1 채널(축구)은 v2 장을 '판'으로 버린다 · v1 은 갈래 0 값 4 를 여전히 버린다")
    func versionsDoNotMix() {
        let v2 = LockstepWire.encode(Self.frame([5, 5], [0, 1]))
        let v1 = LockstepWire.encode(Self.frame([2, 2], [0, 1], v: LockstepWireFrame.version))
        #expect(LockstepWire.decode(text: v2, wireVersion: 1) == .failure(.version))
        #expect(LockstepWire.decode(text: v1, wireVersion: 2) == .failure(.version))
        #expect(LockstepWire.decode(text: v2) == .failure(.version), "기본(축구)은 v1 만")
        #expect((try? LockstepWire.decode(text: v1).get()) != nil)
        let v1Big = v1.replacingOccurrences(of: "\"2x2\"", with: "\"4x2\"")
        #expect(v1Big != v1)
        #expect(LockstepWire.decode(text: v1Big) == .failure(.rle), "v1 갈래 0 은 0…3")
        #expect(LockstepWire.decode(text: "{\"v\":3}", wireVersion: 3) == .failure(.version), "모르는 판은 버린다")
    }

    @Test("v2 버리는 장: 갈래 0 값 8192 · 앞 0 · 다섯 자리 · 갈래 1 값 4 · 음수")
    func rejects() {
        let good = LockstepWire.encode(Self.frame([7, 7, 7], [0, 0, 2]))
        #expect((try? LockstepWire.decode(text: good, wireVersion: 2).get()) != nil)
        let cases: [(String, String, LockstepWireRejection)] = [
            ("\"7x3\"", "\"8192x3\"", .rle), ("\"7x3\"", "\"07x3\"", .rle), ("\"7x3\"", "\"10000x3\"", .rle),
            ("\"2:2\"", "\"2:4\"", .sparse), ("\"7x3\"", "\"-7x3\"", .rle), ("\"7x3\"", "\"7,7\"", .rle),
        ]
        for (from, to, why) in cases {
            let bad = good.replacingOccurrences(of: from, with: to)
            #expect(bad != good, "\(from) 를 못 찾았다")
            #expect(LockstepWire.decode(text: bad, wireVersion: 2) == .failure(why), "\(to) → \(why)")
        }
    }

    @Test("세션: 다른 판 장은 받지 않는다(남의 장으로 센다) · 핑도 같은 판만")
    func sessionIgnoresOtherVersion() {
        var s = TankDuelSession(engine: TankDuelEngine(seed: 3), side: 0, config: TankDuelLockstep.standardConfig)
        var f = Self.frame([5], [0], v: LockstepWireFrame.version)
        f.side = 1
        s.receive(f, now: 0.1)
        #expect(s.stats.foreignFrames == 1)
        #expect(s.stats.framesReceived == 0)
        f.wireVersion = LockstepWireFrame.wideVersion
        s.receive(f, now: 0.2)
        #expect(s.stats.framesReceived == 1)
        var p = LockstepPinger(side: 0, wireVersion: 2)
        var other = LockstepPinger(side: 1)
        var ping = other.next(now: 0)!
        p.receive(ping, now: 0.05)
        #expect(p.startedAt == nil, "v1 핑을 탱크 핑으로 받았다")
        ping.wireVersion = 2
        p.receive(ping, now: 0.06)
        #expect(p.startedAt == 0.06)
        #expect(p.next(now: 0.1)?.wireVersion == 2)
    }
}

@Suite("탱크 1:1 되감기 — 입력 갈래 · 자리 돌리기 · 통신 값")
struct TankDuelLockstepAdapterTests {
    @Test("입력 → 두 갈래 → 입력: 이동 16 × 겨눔(없음 · 0 · 1 · 127 · 128 · 255) × 쏘기 × 지뢰 모두 그대로 · 갈래 0 ≤ 8191 · 갈래 1 ≤ 3")
    func inputSplit() {
        for move in 0..<16 {
            for aim in [nil, 0, 1, 127, 128, 255] as [Int?] {
                for fire in [false, true] {
                    for mine in [false, true] {
                        let i = TankDuelInput(move: move, aim: aim, fire: fire, mine: mine)
                        let t = TankDuelLockstep.tickInput(i)
                        #expect(t.held <= 8_191 && t.edge <= 3)
                        #expect(TankDuelLockstep.engineInput(t) == i)
                        #expect(Int(t.held) | Int(t.edge) << 13 == i.packed)
                    }
                }
            }
        }
        #expect(TankDuelLockstep.tickInput(.none) == .none, "아무것도 안 누르면 두 갈래 0 — 예측 기본값과 같다")
    }

    @Test("자리 돌리기: 자리 1 은 위↔아래 · 왼↔오른 · 방향 +128 · 칸 · 자리 180° — 두 번 돌리면 제자리, 자리 0 은 그대로")
    func seatRotation() {
        let s0 = TankDuelSeat(side: 0), s1 = TankDuelSeat(side: 1)
        #expect(s1.engineMove(screen: TankInput.up) == TankInput.down)
        #expect(s1.engineMove(screen: TankInput.left | TankInput.down) == TankInput.right | TankInput.up)
        #expect(s0.engineMove(screen: TankInput.left | TankInput.down) == TankInput.left | TankInput.down)
        for a in 0..<256 {
            #expect(s1.screenAim(engine: s1.engineAim(screen: a)) == a)
            #expect(s0.engineAim(screen: a) == a)
        }
        #expect(s1.engineAim(screen: 0) == 128)
        for i in 0..<TankConst.cellCount { #expect(s1.engineCell(screen: s1.engineCell(screen: i)) == i) }
        #expect(s1.screenX(engine: s1.screenX(engine: 1_234)) == 1_234)
        let i = s1.engineInput(screenMove: TankInput.up, screenAim: 10, fire: true, mine: false)
        #expect(i == TankDuelInput(move: TankInput.down, aim: 138, fire: true, mine: false))
    }

    @Test("자리 돌리기: 여섯 지도 모두 — 자리 1 화면의 내 탱크 · 상대 탱크 · 칸이 자리 0 화면과 똑같다(두 사람 다 왼쪽 아래에서 시작)")
    func bothSeatsSeeTheSameStart() {
        let s0 = TankDuelSeat(side: 0), s1 = TankDuelSeat(side: 1)
        for m in 0..<TankDuelMaps.all.count {
            let e = TankDuelEngine(seed: 1, mapIndex: m)
            let me0 = e.tanks[0], me1 = e.tanks[1]
            #expect(s1.screenX(engine: me1.x) == s0.screenX(engine: me0.x) && s1.screenY(engine: me1.y) == s0.screenY(engine: me0.y),
                    "지도 \(m): 자리 1 의 내 탱크 자리가 다르다")
            #expect(s1.screenAim(engine: me1.aim) == s0.screenAim(engine: me0.aim), "지도 \(m): 처음 포탑 방향이 다르다")
            for c in 0..<TankConst.cellCount {
                #expect(e.cells[s1.engineCell(screen: c)] == e.cells[s0.engineCell(screen: c)], "지도 \(m) 칸 \(c)")
            }
            #expect(s1.screenY(engine: me1.y) > TankConst.height / 2, "지도 \(m): 내 탱크가 아래쪽이 아니다")
        }
    }

    @Test("통신 값: D 2…5 · De D+2(60Hz · 20Hz · 깊이 6) · 판 행 → 설정(장 v2 · 60Hz · 체크포인트 60) · 범위 밖 nil · v1 설정은 세션 거절")
    func netValues() {
        let table: [(Int64, Int64)] = [(0, 2), (100, 2), (200, 2), (250, 3), (280, 4), (300, 5), (1_000, 5), (60_000, 5), (-5, 2)]
        for (rtt, d) in table {
            let got = TankDuelLockstep.delays(rttP90Ms: rtt)
            #expect(got.input == d && got.edge == d + 2, "왕복 \(rtt)ms → D \(got.input)(기대 \(d))")
        }
        let c = TankDuelLockstep.standardConfig
        #expect(c.wireVersion == 2 && c.tickHz == 60 && c.checkpointEvery == 60 && c.sendHz == 20 && c.rollbackMax == 10)
        #expect(c.inputDelay == 2 && c.edgeDelay == 4 && c.heldMax == 8_191 && c.edgeMax == 3)
        #expect(TankDuelLockstep.config(inputDelay: nil, edgeDelay: 4, rollbackMax: 10, sendHz: 20) == nil)
        #expect(TankDuelLockstep.config(inputDelay: 5, edgeDelay: 4, rollbackMax: 10, sendHz: 20) == nil)
        #expect(TankDuelLockstep.session(seat: TankDuelSeat(side: 0), seed: 1, rules: .standard, config: .standard) == nil,
                "축구 설정(v1)으로 탱크 세션을 열었다")
        #expect(TankDuelLockstep.session(seat: TankDuelSeat(side: 1), seed: 1, rules: .standard, config: c)?.side == 1)
        #expect(TankDuelLockstep.topic(matchID: "6F1C0A7E-1111-4222-8333-944455556666") == "ls:tank_duel:6f1c0a7e-1111-4222-8333-944455556666")
    }

    @Test("판 행 규칙: 지금 값 그대로면 standard · 하나라도 없거나 범위 밖이면 nil")
    func rulesRow() {
        let r = TankDuelRules.standard
        func row(_ f: (inout [Int64?]) -> Void = { _ in }) -> TankDuelRules? {
            var v: [Int64?] = r.values.map { Int64($0) }
            f(&v)
            return TankDuelLockstep.rules(targetScore: v[0], regulationTicks: v[1], overtimeTicks: v[2], startIntroTicks: v[3],
                                          pointTicks: v[4], respawnTicks: v[5], overtimeIntroTicks: v[6], turretStep: v[7],
                                          shellBounces: v[8], fireCool: v[9], maxShells: v[10])
        }
        #expect(row() == r)
        for i in 0..<11 { #expect(row { $0[i] = nil } == nil, "칸 \(i) 이 없어도 받았다") }
        #expect(row { $0[0] = 0 } == nil)
        #expect(row { $0[1] = 100 } == nil)
        #expect(row { $0[10] = 9 } == nil)
    }
}

@Suite("탱크 1:1 되감기 — 두 기기 짝 돌리기(모의망) · 기준 재생 · 음성 대조", .serialized)
struct TankDuelLockstepSimTests {
    @Test("모의망 여섯 조건 × 두 판(연습 상대끼리): 두 기기 끝 지문 · 사슬 · 최종 보고가 같고 기준 재생과 같다 · 되감기가 실제로 일어난다",
          arguments: ["L30", "L60_l5", "L100_l10", "T60", "ASYM", "L250_l10"])
    func pairedBots(_ cond: String) {
        var rolled = 0
        for seed: UInt64 in [11, 12] {
            let r = TankSimNet.run(cond, seed: seed)
            #expect(r.final0 != nil && r.final1 != nil, "\(cond)/\(seed): 판이 안 끝났다(\(r.wallSeconds)초)")
            #expect(r.fingerprintMatch, "\(cond)/\(seed): 끝 지문이 다르다")
            #expect(r.chainMatch, "\(cond)/\(seed): 사슬이 다르다")
            #expect(r.reportsAgree, "\(cond)/\(seed): 최종 보고가 다르다")
            #expect(r.d0.session.desyncTick == nil && r.d1.session.desyncTick == nil, "\(cond)/\(seed): 어긋남 깃발")
            #expect(r.d0.rejects == 0 && r.d1.rejects == 0)
            rolled += r.d0.session.stats.rollbacks + r.d1.session.stats.rollbacks
            let bytes = (r.d0.bytes + r.d1.bytes).max() ?? 0
            #expect(bytes < 1_200, "\(cond)/\(seed): 장 하나가 \(bytes) 바이트")
        }
        if cond != "L30" { #expect(rolled > 0, "\(cond): 되감기가 한 번도 없었다 — 시험이 되감기를 안 지난다") }
    }

    @Test("강제 대조: 확정 상태를 걸음마다 기준 재생 상태와 엔진 == 로 견준다(L100_l10 · 얼음 1.2초 · 소켓 닫힘)")
    func confirmedStatesEqualReference() {
        let r = TankSimNet.run("L100_l10", seed: 21, freeze: (device: 1, at: 6, length: 1.2, closed: true), recordConfirmed: true)
        #expect(r.fingerprintMatch && r.chainMatch)
        var checked = 0
        for (t, st) in r.d0.confirmedLog.merging(r.d1.confirmedLog, uniquingKeysWith: { a, _ in a }) {
            guard let ref = r.reference.states[t] else { continue }
            #expect(st.fingerprint == ref.fingerprint, "걸음 \(t) 확정 상태가 기준과 다르다")
            checked += 1
        }
        #expect(checked > 100)
    }

    @Test("음성 대조: 되감기를 끄면(예측을 그대로 굳힘) 두 기기가 갈라진다 — 검사가 실제로 갈라짐을 잡는다")
    func disablingRollbackDiverges() {
        var caught = 0
        for seed: UInt64 in [31, 32, 33] {
            let off = LockstepFaults(disableRollback: true)
            let r = TankSimNet.run("L100_l10", seed: seed, faults: (off, off))
            if !r.fingerprintMatch || !r.chainMatch || r.d0.session.desyncTick != nil || r.d1.session.desyncTick != nil { caught += 1 }
        }
        #expect(caught == 3, "되감기를 꺼도 같게 끝난 판이 있다(\(caught)/3) — 입력 예측이 늘 맞는 시험이다")
    }

    @Test("연장도 0점이면 비김 — 보고는 winner draw · reason golden(축구와 같은 규칙) · 점수 0:0 · 끝 걸음 = 세기 + 본 시간 + 연장 알림 + 연장")
    func overtimeDrawReport() throws {
        let rules = TankDuelRules(targetScore: 5, regulationTicks: 600, overtimeTicks: 300, startIntroTicks: 30)
        var p = TankLockstepPair(seed: 4, rules: rules, script: { _, _ in .none })
        p.delayAB = 0.03
        p.delayBA = 0.03
        p.runUntilDone()
        let r = try #require(p.a.final.flatMap(TankDuelReport.init))
        #expect(r.winnerSide == "draw" && r.reason == "golden" && r.scoreL == 0 && r.scoreR == 0)
        #expect(r.endTick == 30 + 600 + 90 + 300)
        #expect(r.payload["scores"] as? [Int64] == [0, 0])
    }

    @Test("대본 입력 짝(고정 지연 0 · 50/70 · 110/130ms): 두 기기 최종 보고가 같다 · 점수가 실제로 난다")
    func scriptedPairs() {
        for (ab, ba) in [(0.0, 0.0), (0.05, 0.07), (0.11, 0.13)] {
            var p = TankLockstepPair(seed: 5, script: TankDuelScript.brawl(key: 3))
            p.delayAB = ab
            p.delayBA = ba
            p.runUntilDone()
            let fa = p.a.final.flatMap(TankDuelReport.init), fb = p.b.final.flatMap(TankDuelReport.init)
            #expect(fa != nil && fb != nil && fa!.agrees(with: fb!), "\(ab)/\(ba): 보고가 다르다")
            #expect((fa?.scoreL ?? 0) + (fa?.scoreR ?? 0) > 0, "\(ab)/\(ba): 점수가 한 번도 안 났다 — 대본이 판을 안 지난다")
        }
    }
}
