// 아잉 박치기 축구 1:1 되감기 — 장 부호화(파이썬 참조와 바이트 대조) · 세션 규칙 · 메모리 채널 · 상표.
//
// 기준(늘 초록이 되지 않게 비교 기준을 다르게 둔다):
//   · 장: 파이썬 `soccer/v2/wire/wire_codec.py`(고치지 않고 import)가 만든 글자 52장 + 모의망 실제 장 10장(`wire-golden-draft.json`)
//         ↔ Swift 부호기 · 풀기. 버리는 장은 '고치기 전 장은 받힌다'를 먼저 본 뒤 한 군데만 망가뜨려 잰다.
//   · 세션: 오프라인 기준 재생(엔진만, 보낸 입력으로)과 상태 · 지문 · 사슬 · 확정 사건을 견준다.
import Foundation
import Testing
import CheckCore

// MARK: - 장 부호화

@Suite("박치기 축구 1:1 — 장 부호화 v1(파이썬 참조와 바이트 대조 · 버리는 장)")
struct BumpSoccerLockstepWireTests {
    static let fixtures = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Tests/checkTests/Fixtures/bump-soccer", isDirectory: true)

    static func load(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: fixtures.appendingPathComponent(name))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func ints(_ any: Any?) -> [Int64] { (any as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.int64Value } }

    static func run(_ any: Any?) -> (start: Int64, end: Int64, values: [UInt16]) {
        let a = any as? [Any] ?? []
        let vals = (a.count > 2 ? a[2] as? [Any] : nil)?.compactMap { ($0 as? NSNumber)?.uint16Value } ?? []
        return ((a.first as? NSNumber)?.int64Value ?? -99, (a.count > 1 ? (a[1] as? NSNumber)?.int64Value : nil) ?? -99, vals)
    }

    @Test("파이썬 wire_codec 52장 — 풀린 값이 같고, 같은 입력(잘리기 전 포함)을 Swift 로 부호화하면 글자 바이트가 같다")
    func matchesPythonReference() throws {
        let doc = try Self.load("wire-python-cases.json")
        let cases = try #require(doc["cases"] as? [[String: Any]])
        #expect(cases.count == 52)
        var clipped = 0
        for c in cases {
            let id = c["id"] as? String ?? "?"
            let text = try #require(c["text"] as? String)
            guard case .success(let f) = LockstepWire.decode(text: text) else {
                Issue.record("\(id): 파이썬 글자를 못 풀었다")
                continue
            }
            let g0 = Self.run(c["g0"])
            let g1 = Self.run(c["g1"])
            #expect(f.side == (c["side"] as? NSNumber)?.int64Value && f.seq == (c["seq"] as? NSNumber)?.int64Value
                    && f.cur == (c["cur"] as? NSNumber)?.int64Value && f.lead10 == (c["m"] as? NSNumber)?.int64Value
                    && f.echo == (c["e"] as? NSNumber)?.int64Value && f.holdMs == (c["h"] as? NSNumber)?.int64Value, "\(id) 머리 칸")
            #expect(f.acks == Self.ints(c["a"]), "\(id) 받은 끝")
            #expect(f.held.start == g0.start && f.held.end == g0.end && f.held.values == g0.values, "\(id) 갈래 0")
            #expect(f.edge.start == g1.start && f.edge.end == g1.end && f.edge.values == g1.values, "\(id) 갈래 1")
            if let k = c["k"] as? [Any] {
                #expect(f.checkpoint?.tick == (k[0] as? NSNumber)?.int64Value && f.checkpoint.map { LockstepWire.hex16($0.fingerprint) } == k[1] as? String)
            } else {
                #expect(f.checkpoint == nil, "\(id) 체크포인트")
            }
            // 같은 값을 Swift 로 다시 부호화 = 같은 바이트.
            #expect(LockstepWire.encode(f) == text, "\(id): 다시 부호화한 글자가 다르다")
            // 잘리기 전 입력으로 부호화해도 같은 바이트(오래된 것부터 128칸).
            let in0 = c["in_g0"] as? [Any] ?? []
            let in1 = c["in_g1"] as? [Any] ?? []
            var raw = f
            raw.held = LockstepWireRun(start: (in0[0] as? NSNumber)?.int64Value ?? 0,
                                       values: (in0[1] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.uint16Value })
            raw.edge = LockstepWireRun(start: (in1[0] as? NSNumber)?.int64Value ?? 0,
                                       values: (in1[1] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.uint16Value })
            if raw.held.values.count > 128 || raw.edge.values.count > 128 { clipped += 1 }
            #expect(LockstepWire.encode(raw) == text, "\(id): 잘리기 전 입력의 부호화가 파이썬과 다르다")
            // 소켓 길(본문 객체 → JSON → 객체 → 장)도 같은 값.
            let data = try JSONSerialization.data(withJSONObject: LockstepWire.payload(raw))
            let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(LockstepWire.decode(payload: obj) == .success(f), "\(id): 본문 객체 길이 다르다")
            #expect(text.utf8.allSatisfy { $0 < 128 }, "\(id): ASCII 아님")
        }
        #expect(clipped >= 5, "128칸 넘는 입력이 \(clipped) 장뿐 — 자르기 대조가 공허하다")
    }

    @Test("모의망 실제 장 10장(wire-golden-draft) — 글자 → 값 · 값 → 글자")
    func matchesSimulatorDraftFrames() throws {
        let doc = try Self.load("wire-golden-draft.json")
        let frames = try #require(doc["frames"] as? [[String: Any]])
        #expect(frames.count == 10)
        for (i, fr) in frames.enumerated() {
            let text = try #require(fr["text"] as? String)
            guard case .success(let f) = LockstepWire.decode(text: text) else {
                Issue.record("장 \(i) 를 못 풀었다")
                continue
            }
            let g0 = Self.run(fr["g0_start_end_vals"])
            let g1 = Self.run(fr["g1_start_end_vals"])
            #expect(f.held.start == g0.start && f.held.end == g0.end && f.held.values == g0.values, "장 \(i) 갈래 0")
            #expect(f.edge.start == g1.start && f.edge.end == g1.end && f.edge.values == g1.values, "장 \(i) 갈래 1")
            #expect(f.acks == Self.ints(fr["acks"]), "장 \(i) 받은 끝")
            #expect(LockstepWire.encode(f) == text, "장 \(i) 다시 부호화")
        }
    }

    @Test("무작위 2,000장 왕복(글자 → 값 → 글자) · 오래된 것부터 128칸 · ASCII 만")
    func randomRoundTrip() {
        var r = SimRandom(77)
        for _ in 0..<2_000 {
            var v0: [UInt16] = []
            let n0 = Int(r.next() % 141)
            while v0.count < n0 { v0 += Array(repeating: UInt16(r.next() % 4), count: Int(1 + r.next() % 30)) }
            v0 = Array(v0.prefix(n0))
            let n1 = Int(r.next() % 141)
            let v1: [UInt16] = (0..<n1).map { _ in [0, 0, 0, 0, 1, 2, 3][Int(r.next() % 7)] }
            let f = LockstepWireFrame(side: Int64(r.next() % 2), seq: Int64(r.next() % 5_000) + 1, cur: Int64(r.next() % 12_000),
                                      lead10: Int64(r.next() % 600) - 300, echo: Int64(r.next() % 5_000) - 1, holdMs: Int64(r.next() % 400),
                                      acks: [Int64(r.next() % 9_000), Int64(r.next() % 9_000)],
                                      held: LockstepWireRun(start: Int64(r.next() % 9_000) + 1, values: v0),
                                      edge: LockstepWireRun(start: Int64(r.next() % 9_000) + 1, values: v1),
                                      checkpoint: r.next() % 3 == 0 ? LockstepCheckpoint(tick: 120 * Int64(1 + r.next() % 90), fingerprint: r.next()) : nil)
            let text = LockstepWire.encode(f)
            var want = f
            want.held = LockstepWire.clipped(f.held)
            want.edge = LockstepWire.clipped(f.edge)
            guard case .success(let back) = LockstepWire.decode(text: text) else {
                Issue.record("왕복 실패: \(text)")
                return
            }
            #expect(back == want)
            #expect(want.held.values == Array(f.held.values.prefix(128)) && want.held.start == f.held.start)
            #expect(text.utf8.allSatisfy { $0 < 128 } && !text.contains(" "))
        }
    }

    /// 기준 장(받힘) — 버림 시험은 이 글자를 한 군데만 바꾼다.
    static let good = #"{"v":1,"s":0,"q":19,"c":75,"m":24,"e":16,"h":0,"a":[67,71],"g":[[60,79,"2x6,0x3,1x11"],[64,83,"17:1"]],"k":[120,"00000000000000ff"]}"#

    static let rejects: [(String, LockstepWireRejection)] = [
        ("x", .notObject),
        ("[1,2]", .notObject),
        (good.replacingOccurrences(of: #""v":1"#, with: #""v":2"#), .version),
        (good.replacingOccurrences(of: #""v":1"#, with: #""v":"1""#), .version),
        (good.replacingOccurrences(of: #""v":1,"#, with: ""), .field),
        (good.replacingOccurrences(of: #""q":19"#, with: #""q":19.5"#), .field),
        (good.replacingOccurrences(of: #""q":19"#, with: #""q":"19""#), .field),
        (good.replacingOccurrences(of: #""s":0"#, with: #""s":true"#), .field),
        (good.replacingOccurrences(of: #""a":[67,71]"#, with: #""a":[67,71,3]"#), .field),
        (good.replacingOccurrences(of: #""c":75"#, with: #""c":1.0"#), .field),
        (good.replacingOccurrences(of: #""s":0"#, with: #""s":2"#), .range),
        (good.replacingOccurrences(of: #""e":16"#, with: #""e":-2"#), .range),
        (good.replacingOccurrences(of: #""h":0"#, with: #""h":-1"#), .range),
        (good.replacingOccurrences(of: #""c":75"#, with: #""c":2000000000000"#), .field),
        (good.replacingOccurrences(of: #"[60,79,"#, with: #"[0,19,"#), .runLength),
        (good.replacingOccurrences(of: #"[60,79,"2x6,0x3,1x11"]"#, with: #"[60,188,"2x129"]"#), .runLength),
        (good.replacingOccurrences(of: #"[64,83,"17:1"]"#, with: #"[64,62,""]"#), .runLength),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2x6,0x3,1x12""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""4x6,0x3,1x11""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2x6,0x3,1x10,1x1""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2x6,0x3,1x11,""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2x06,0x3,1x11""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2X6,0x3,1x11""#), .rle),
        (good.replacingOccurrences(of: #""2x6,0x3,1x11""#, with: #""2x6, 0x3,1x11""#), .rle),
        (good.replacingOccurrences(of: #""17:1""#, with: #""20:1""#), .sparse),
        (good.replacingOccurrences(of: #""17:1""#, with: #""17:0""#), .sparse),
        (good.replacingOccurrences(of: #""17:1""#, with: #""17:4""#), .sparse),
        (good.replacingOccurrences(of: #""17:1""#, with: #""3:1,2:2""#), .sparse),
        (good.replacingOccurrences(of: #""17:1""#, with: #""3:1,3:2""#), .sparse),
        (good.replacingOccurrences(of: #""17:1""#, with: #""-1:1""#), .sparse),
        (good.replacingOccurrences(of: #""00000000000000ff""#, with: #""00000000000000FF""#), .checkpoint),
        (good.replacingOccurrences(of: #""00000000000000ff""#, with: #""0000000000000ff""#), .checkpoint),
        (good.replacingOccurrences(of: #"[120,"#, with: #"[0,"#), .range),
        (good.replacingOccurrences(of: #""k":[120,"00000000000000ff"]"#, with: #""k":120"#), .field),
    ]

    @Test("버리는 장 34가지 — 기준 장은 받히고, 한 군데만 망가뜨린 장은 정해진 까닭으로 버린다 · 모르는 칸은 무시")
    func rejectsMalformedFrames() {
        guard case .success(let base) = LockstepWire.decode(text: Self.good) else {
            Issue.record("기준 장을 못 풀었다")
            return
        }
        #expect(base.held.values == [2, 2, 2, 2, 2, 2, 0, 0, 0] + Array(repeating: 1, count: 11))
        #expect(base.checkpoint == LockstepCheckpoint(tick: 120, fingerprint: 255))
        for (text, why) in Self.rejects {
            #expect(text != Self.good, "바꾸기가 안 먹었다: \(why)")
            #expect(LockstepWire.decode(text: text) == .failure(why), "\(text) → \(why)")
        }
        // 모르는 칸 · 키 순서 · 띄움은 받는다(뒷날 칸을 더해도 옛 앱이 읽는다).
        let extra = Self.good.replacingOccurrences(of: #"{"v":1,"#, with: #"{ "zz": [1, {"y": 2}], "v": 1, "#)
        #expect(LockstepWire.decode(text: extra) == .success(base))
    }
}

// MARK: - 세션

@Suite("박치기 축구 1:1 — 되감기 세션(입력 지연 · 되감기 · 멈춤 · 시간 맞추기 · 사슬 · 확정 사건 · 매끄럽게)")
struct BumpSoccerLockstepSessionTests {
    typealias Session = BumpSoccerDuelSession

    /// 보낸 입력으로 엔진만 돌린 기준(걸음 → 상태 · 체크포인트).
    static func reference(_ pair: LockstepPair, rules: BumpSoccerRules = SimNet.shortRules, upTo limit: Int64 = 200_000)
        -> (states: [BumpSoccerGame], checkpoints: [UInt64]) {
        var g = BumpSoccerGame.duel(rules: rules)
        var states = [g]
        var cps: [UInt64] = []
        var k: Int64 = 0
        while !g.isOver && k < limit {
            k += 1
            let l = Int(pair.a.localHeld.value(k)) | Int(pair.a.localEdge.value(k)) << 2
            let r = Int(pair.b.localHeld.value(k)) | Int(pair.b.localEdge.value(k)) << 2
            g.tick(inputL: BumpSoccerInput(bits: l), inputR: BumpSoccerInput(bits: r))
            states.append(g)
            if BumpSoccerChain.isCheckpoint(tick: k) { cps.append(g.fingerprint()) }
        }
        return (states, cps)
    }

    @Test("입력 지연 — 내가 걸음 k 에 누른 것은 갈래 0 이 k+D, 갈래 1 이 k+De 에 실리고 1…D · 1…De 는 0 으로 확정")
    func inputDelaysScheduleLocalInputs() {
        var s = Session(engine: .duel(rules: SimNet.shortRules), side: 0, config: .standard)
        #expect(s.localHeld.hi == 4 && s.localEdge.hi == 8 && s.remoteHeld.contig == 4 && s.remoteEdge.contig == 8)
        // 걸음 1 에서 오른쪽 + 차기, 그 뒤는 아무것도.
        s.frame(now: 1.0 / 120 + 0.0001) { k, _ in k == 1 ? LockstepTickInput(held: 2, edge: 2) : .none }
        #expect(s.tick == 1)
        #expect(s.localHeld.value(5) == 2 && s.localHeld.value(4) == 0, "갈래 0 은 1 + 4 걸음")
        #expect(s.localEdge.value(9) == 2 && s.localEdge.value(8) == 0, "갈래 1 은 1 + 8 걸음")
        #expect(s.upcomingEdges(seat: 0).map { $0.tick } == [9], "준비 동작: 내 차기가 걸음 9 에 온다")
        // 상대 장이 없으면 W(20) + 상대 확정 끝(4)까지만 간다.
        for i in 2...40 { s.frame(now: Double(i) / 60) { _, _ in .none } }
        #expect(s.tick == 4 + 20, "상대 입력 없이 간 걸음 \(s.tick)")
        #expect(s.confirmedTick == 4)
    }

    @Test("늦은 장 되감기 — 상대 장을 W 안에서 늦게 건네도 두 세션의 확정 상태가 걸음마다 기준 재생과 같다(합성 ==)")
    func lateFramesRollBackToTheReference() {
        var p = LockstepPair(script: LockstepScript.brawl(key: 11))
        p.delayAB = 0.09
        p.delayBA = 0.12
        var confirmedA: [Int64: BumpSoccerGame] = [:]
        var confirmedB: [Int64: BumpSoccerGame] = [:]
        for _ in 0..<(60 * 25) {
            p.step()
            confirmedA[p.a.confirmedTick] = p.a.confirmedState
            confirmedB[p.b.confirmedTick] = p.b.confirmedState
        }
        #expect(p.rollbacks > 50, "되감기가 \(p.rollbacks) 번뿐 — 늦은 장 시험이 공허하다")
        let ref = Self.reference(p)
        var compared = 0
        for (t, st) in confirmedA.merging(confirmedB, uniquingKeysWith: { a, _ in a }) where Int(t) < ref.states.count {
            #expect(st == ref.states[Int(t)], "걸음 \(t)")
            compared += 1
        }
        for (t, st) in confirmedB where Int(t) < ref.states.count { #expect(st == ref.states[Int(t)], "B 걸음 \(t)") }
        #expect(compared > 500)
    }

    @Test("판 끝 — 두 세션 최종 보고(지문 · 사슬 · 끝 걸음 · 승자 · 점수)가 기준 재생과 같고, 상대가 끝 걸음까지 받으면 끝")
    func finalReportMatchesReference() throws {
        var p = LockstepPair(script: LockstepScript.brawl(key: 3))
        p.delayAB = 0.05
        p.delayBA = 0.07
        p.runUntilDone()
        let fa = try #require(p.a.final)
        let fb = try #require(p.b.final)
        let ref = Self.reference(p)
        let end = try #require(ref.states.last)
        #expect(fa.endTick == end.tickNo && fb.endTick == end.tickNo)
        #expect(fa.fingerprint == end.fingerprint() && fb.fingerprint == end.fingerprint())
        #expect(fa.chain == BumpSoccerChain.of(ref.checkpoints) && fb.chain == fa.chain && fa.checkpointCount == ref.checkpoints.count)
        let ra = try #require(BumpSoccerDuelReport(fa))
        let rb = try #require(BumpSoccerDuelReport(fb))
        #expect(ra.agrees(with: rb) && ra.goalsL == end.goalsL && ra.goalsR == end.goalsR)
        #expect(ra.winnerSide == (end.winner == .left ? "L" : end.winner == .right ? "R" : "draw"))
        #expect(ra.reason == end.finish?.rawValue && ra.fingerprint.count == 16 && ra.chain == LockstepWire.hex16(fa.chain))
        #expect(p.a.isPeerCaughtUp && p.b.isPeerCaughtUp)
        // 늦음 p50 ≤ p95 이고 편도 50 · 70ms 근처(걸음 −D 기준 늦음 = 편도 − D·8.3ms 꼴 — 아주 크지 않다).
        let p50 = try #require(fa.lateP50)
        let p95 = try #require(fa.lateP95)
        #expect(p50 <= p95 && p95 < 20)
        // 서버 p_final 모양.
        let payload = ra.payload
        #expect(Set(payload.keys) == ["winner_side", "goals", "end_tick", "fp", "chain", "reason", "late_p50", "late_p95"])
        // 늦음만 다른 보고도 '같다'(서버는 늦음을 빼고 견준다). 지문 하나 다르면 다르다.
        #expect(ra.agrees(with: rb))
    }

    @Test("확정 사건 — '골!' 은 확정된 걸음에만 한 번씩, 걸음은 기준 재생의 골 걸음과 같다(되감기가 잦은 판)")
    func goalsAreAnnouncedOnlyWhenConfirmed() {
        var p = LockstepPair(script: LockstepScript.brawl(key: 3))
        p.delayAB = 0.11
        p.delayBA = 0.13
        p.runUntilDone()
        let ref = Self.reference(p)
        var goalTicks: [Int64] = []
        for (i, g) in ref.states.enumerated().dropFirst() where g.goalsL + g.goalsR > ref.states[i - 1].goalsL + ref.states[i - 1].goalsR {
            goalTicks.append(Int64(i))
        }
        #expect(!goalTicks.isEmpty, "골 없는 판 — 시험이 공허하다")
        for (name, log) in [("A", p.confirmedA), ("B", p.confirmedB)] {
            let goals = log.filter { $0.1.contains(.goalL) || $0.1.contains(.goalR) }.map { $0.0 }
            #expect(goals == goalTicks, "\(name) 확정 골 \(goals) · 기준 \(goalTicks)")
            let ticks = log.map { $0.0 }
            #expect(ticks == ticks.sorted() && Set(ticks).count == ticks.count, "\(name) 확정 사건이 걸음 순서가 아니거나 겹친다")
        }
        #expect(p.rollbacks > 20)
    }

    @Test("멈춤 · 시계 멈춤 — 상대 장이 끊기면 W 에서 서고 0.3초 작은 표시 · 1.5초 가림막, 다시 오면 '다시 시작' 뒤 따라잡기는 프레임당 4걸음 이하")
    func stallWaitLevelsAndResume() {
        var p = LockstepPair(script: LockstepScript.brawl(key: 5))
        p.delayAB = 0.03
        p.delayBA = 0.03
        p.run(seconds: 3)
        #expect(p.a.waitLevel(now: p.now) == .none)
        p.blockBA = true
        let cut = p.now
        var levels: [(Double, LockstepWaitLevel)] = []
        for _ in 0..<(60 * 3) {
            p.step()
            levels.append((p.now - cut, p.a.waitLevel(now: p.now)))
        }
        let firstHint = levels.first { $0.1 >= .hint }?.0 ?? 99
        let firstCurtain = levels.first { $0.1 == .curtain }?.0 ?? 99
        // W(20걸음 = 0.17초) + 마지막 장 지연만큼 간 뒤 서므로 표시는 (멈춤 시작 + 0.3 · 1.5초).
        #expect(firstHint > 0.3 && firstHint < 0.8, "작은 표시 \(firstHint)초")
        #expect(firstCurtain > 1.5 && firstCurtain < 2.0, "가림막 \(firstCurtain)초")
        #expect(p.a.tick - p.a.remoteContig == 20, "멈춘 자리: 확정 끝 + W")
        let stuckTick = p.a.tick
        p.blockBA = false
        var maxAdvance: Int64 = 0
        var prev = p.a.tick
        for _ in 0..<(60 * 2) {
            p.step()
            maxAdvance = max(maxAdvance, p.a.tick - prev)
            prev = p.a.tick
        }
        #expect(p.a.tick > stuckTick + 100, "다시 이어지지 않았다")
        #expect(maxAdvance <= 4, "따라잡기 폭주: 한 프레임 \(maxAdvance) 걸음")
        #expect(p.a.lastResumeAt != nil && p.a.waitLevel(now: p.now) == .none)
        // 3초 멈춤 동안 시계도 멈췄다: 다시 이어진 뒤 걸음이 벽시계(120/초)보다 약 2.8초 뒤처져 있다(폭주로 메우지 않음).
        let wall = Int64(p.now * 120)
        #expect(wall - p.a.tick > 250, "멈춘 동안 시계가 안 멈췄다(뒤처짐 \(wall - p.a.tick) 걸음)")
        // 상대 침묵 어림(L3 서버 식): 3초 언저리 침묵은 4초 안이라 0(틈을 그대로 세던 옛 어림은 3초 언저리).
        let away = p.a.awaySeconds(seat: 1, now: p.now)
        #expect(away == 0, "상대 자리 비움 어림 \(away) — 4초 안 침묵은 서버도 안 센다")
    }

    @Test("시간 맞추기 — 한 기기 시계가 0.2초(24걸음) 앞서도 앞선 쪽만 늦춰 두 걸음 차가 줄어든다(늦추지 않으면 앞선 쪽이 W 에 자주 선다)")
    func timeSyncSlowsTheLeader() {
        func run(sync: Bool) -> (gap: Int64, stalls: Int) {
            var cfg = LockstepConfig.standard
            if !sync { cfg.syncMaxSlowPerStep = 0 }
            var a = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 0, config: cfg)
            var b = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 1, config: cfg)
            var toA: [(LockstepWireFrame, Double)] = []
            var toB: [(LockstepWireFrame, Double)] = []
            var now = 0.0
            let script = LockstepScript.brawl(key: 9)
            var gaps: [Int64] = []
            for _ in 0..<(60 * 15) {
                now += 1.0 / 60
                let ia = toA.filter { $0.1 <= now }.map { $0.0 }
                toA.removeAll { $0.1 <= now }
                let ib = toB.filter { $0.1 <= now }.map { $0.0 }
                toB.removeAll { $0.1 <= now }
                // a 의 시계는 0.2초 앞선다.
                let oa = a.frame(now: now + 0.2, inbox: ia) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 0))) }
                let ob = b.frame(now: now, inbox: ib) { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 1))) }
                if let f = oa.outgoing { toB.append((f, now + 0.04)) }
                if let f = ob.outgoing { toA.append((f, now + 0.04)) }
                if now > 10 { gaps.append(a.tick - b.tick) }
            }
            return (gaps.reduce(0, +) / Int64(max(1, gaps.count)), a.stats.stallFrames)
        }
        let on = run(sync: true)
        let off = run(sync: false)
        #expect(on.gap < off.gap, "맞춘 뒤 차 \(on.gap) · 안 맞춘 차 \(off.gap)")
        #expect(on.gap <= 6, "맞춘 뒤에도 \(on.gap) 걸음 앞선다")
        #expect(on.stalls < off.stalls, "멈춘 프레임: 맞춤 \(on.stalls) · 안 맞춤 \(off.stalls)")
    }

    @Test("체크포인트 · desync — 정직한 장은 desync 없음, 지문 한 비트 다른 체크포인트를 받으면 그 걸음으로 desync · 하트비트 깃발")
    func checkpointMismatchRaisesDesync() {
        var p = LockstepPair(script: LockstepScript.brawl(key: 21))
        p.delayAB = 0.04
        p.delayBA = 0.04
        p.editBA = { $0.checkpoint = nil }   // b 의 체크포인트를 걷어 a 가 아직 상대 지문을 모르게
        p.run(seconds: 4)
        #expect(p.a.desyncTick == nil && p.b.desyncTick == nil)
        let mine = p.a.chainSoFar
        #expect(mine != nil && mine!.tick % 120 == 0 && mine!.tick >= 240)
        #expect(BumpSoccerDuelBeat(p.a).flag == nil && BumpSoccerDuelBeat(p.a).chain == mine.map { LockstepWire.hex16($0.chain) })
        // ① 받을 때 견줌: b 가 보낸 것처럼 꾸민 장 — 체크포인트 걸음 240 지문의 한 비트를 뒤집는다(나머지는 정직한 값).
        let ref = Self.reference(p, upTo: 240)
        let forged = LockstepWireFrame(side: 1, seq: 9_999, cur: p.b.tick, lead10: 0, echo: -1, holdMs: 0,
                                       acks: [p.b.remoteHeld.contig, p.b.remoteEdge.contig],
                                       held: LockstepWireRun(start: 1, values: []), edge: LockstepWireRun(start: 1, values: []),
                                       checkpoint: LockstepCheckpoint(tick: 240, fingerprint: ref.checkpoints[1] ^ 1))
        var honest = forged   // 기준선: 정직한 지문이면 desync 가 아니다.
        honest.checkpoint = LockstepCheckpoint(tick: 240, fingerprint: ref.checkpoints[1])
        var a2 = p.a
        a2.receive(honest, now: p.now)
        #expect(a2.desyncTick == nil, "정직한 체크포인트로 desync")
        var a3 = p.a
        a3.receive(forged, now: p.now)
        #expect(a3.desyncTick == 240)
        #expect(BumpSoccerDuelBeat(a3).flag == "desync")
        // ② 확정할 때 견줌: 아직 안 온 걸음의 틀린 지문을 먼저 받아 두면, 그 걸음을 확정하는 순간 desync.
        let future = (p.a.confirmedTick / 120 + 2) * 120
        var q = p   // 같은 판을 그대로 이어 가는 기준선(꾸민 장 없음)
        var wrong = forged
        wrong.checkpoint = LockstepCheckpoint(tick: future, fingerprint: 0x5EED)
        p.a.receive(wrong, now: p.now)
        p.run(seconds: 3)
        q.run(seconds: 3)
        #expect(q.a.confirmedTick > future && q.a.desyncTick == nil, "기준선 판이 그 걸음을 확정하지 못했거나 desync")
        #expect(p.a.desyncTick == future, "확정 때 견줌이 안 돌았다(\(String(describing: p.a.desyncTick)) · \(future))")
    }

    @Test("128칸 넘침 — 상대가 오래 받았다는 말이 없으면 오래된 것부터 128칸씩 보내고, 받는 쪽 이어진 끝이 늘 앞으로 간다")
    func overflowSendsOldestFirst() {
        // b 가 a 에게 '받은 끝'을 늘 0 으로 알리면 a 는 처음부터 다시 실어야 한다 — W 를 64 로 넓혀 128칸을 넘게 간다.
        var cfg2 = LockstepConfig.standard
        cfg2.rollbackMax = 64
        var a = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 0, config: cfg2)
        var b = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 1, config: cfg2)
        var now = 0.0
        var lastSent: LockstepWireFrame?
        for _ in 0..<(60 * 3) {
            now += 1.0 / 60
            let ob = b.frame(now: now) { _, _ in .none }
            var inbox: [LockstepWireFrame] = []
            if var f = ob.outgoing {
                f.acks = [0, 0]
                inbox.append(f)
            }
            let oa = a.frame(now: now, inbox: inbox) { _, _ in LockstepTickInput(held: 1, edge: 0) }
            if let f = oa.outgoing { lastSent = f }
        }
        let f = try? #require(lastSent)
        #expect(a.stats.overflowFrames > 0, "넘친 장이 없다")
        #expect(f?.held.start == 1 && f?.held.values.count == 128, "오래된 것부터 128칸이 아니다: \(f?.held.start ?? -1) \(f?.held.values.count ?? -1)")
        // 받는 쪽: 그 장(1…128)을 받으면 이어진 끝이 128 로 간다.
        if let f {
            b.receive(f, now: now)
            #expect(b.remoteHeld.contig >= 128)
        }
    }

    @Test("매끄럽게(L2) — 되감기로 생긴 공 어긋남은 1/60초마다 ×0.7, 따라붙기 거리를 넘으면 바로 옮기지 않고 ×0.3 으로 3~4프레임에 따라붙는다(엔진 값은 안 건드림)")
    func smoothingDecaysAndCatchesUpFast() {
        // 표준 값: 100pt 어긋남도 4프레임 뒤 1pt 아래 — '3~4프레임'.
        let std = LockstepConfig.standard
        #expect(std.smoothSnapPoints == 64 && std.smoothFastKeepPer60Hz == 0.3 && 100 * pow(std.smoothFastKeepPer60Hz, 4) < 1)
        // 따라붙기 거리를 12pt 로 낮춰 빠른 갈래를 밟게 한다(되감기 튐 최대가 64pt 를 넘는 판은 모의에서도 드물다). 4pt 면 어긋남이
        // 모두 빠른 갈래로만 가 ×0.7 갈래를 안 밟는다(core-review 잼: 4pt 빠름 37 · 보통 0 / 12pt 22 · 29 / 32pt 10 · 51).
        var cfg = LockstepConfig.standard
        cfg.smoothSnapPoints = 12
        var p = LockstepPair(config: cfg, script: LockstepScript.brawl(key: 13))
        p.delayAB = 0.12
        p.delayBA = 0.12
        var seenAfter: Double = 0
        var slowFrames = 0
        var fastFrames = 0
        for _ in 0..<(60 * 20) {
            let before = p.a.smoothOffsets.first.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() } ?? 0
            let fastBefore = p.a.smoothFast.first ?? false
            let rbBefore = p.a.stats.rollbacks
            p.step()
            let after = p.a.smoothOffsets.first.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() } ?? 0
            seenAfter = max(seenAfter, after)
            if p.a.stats.rollbacks == rbBefore && before > 1 {
                // 되감기 없는 프레임: 정확히 ×0.3(빠른 따라붙기) 또는 ×0.7.
                let k = fastBefore ? 0.3 : 0.7
                #expect(abs(after - before * k) < 1e-6 * max(1, before), "줄어듦 \(before) → \(after) (빠름 \(fastBefore))")
                if fastBefore { fastFrames += 1 } else { slowFrames += 1 }
                if fastBefore && after < cfg.smoothFastUntilPoints {
                    #expect(p.a.smoothFast.first == false, "1pt 아래인데 빠른 따라붙기가 안 끝났다")
                }
            }
        }
        // 옛 규칙(넘으면 0 으로 옮김)이면 프레임 끝 어긋남이 4pt 를 넘을 수 없다.
        #expect(seenAfter > cfg.smoothSnapPoints, "따라붙기 거리를 넘는 어긋남이 프레임 끝에 남지 않았다(바로 옮겼다) — 최대 \(seenAfter)")
        #expect(fastFrames > 0 && slowFrames > 0, "빠른 \(fastFrames) · 보통 \(slowFrames) 프레임 — 시험이 두 갈래를 다 안 밟았다")
    }

    @Test("보내기는 시간 기준 30Hz — 60Hz · 120Hz · 흔들리는 화면 모두 10초에 약 300장(프레임 둘에 하나로 짜면 120Hz 화면에서 600장)")
    func sendRateIsTimeBased() {
        for (fps, jitter) in [(60.0, 0.0), (120.0, 0.0), (60.0, 0.002), (144.0, 0.001)] {
            var s = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 0, config: .standard)
            var r = SimRandom(UInt64(fps))
            var sent = 0
            var t = 0.0
            while t < 10 {
                t += 1 / fps + (r.uniform() - 0.5) * jitter
                if s.frame(now: t, local: { _, _ in .none }).outgoing != nil { sent += 1 }
            }
            #expect(sent >= 296 && sent <= 302, "\(fps)Hz 화면(흔들림 \(jitter)): \(sent) 장")
        }
    }

    @Test("왕복 → D · De — 닫힌 정수 식이 '왕복/2 + 보내기 반 간격을 덮는 가장 작은 걸음 수'를 하나씩 찾은 값과 0…2000ms 모두 같다 · p90 · 느린 연결")
    func delaysMatchSimulatorFormula() {
        for rtt in Int64(0)...2_000 {
            // 모의 RA: need = ⌈(rtt/2 + 1000/30/2) / (1000/120)⌉ — 실수 대신 양변에 2·30·120 을 곱해 하나씩 찾는다.
            var need: Int64 = 0
            while need * 1_000 * 2 * 30 < (rtt * 30 + 1_000) * 120 { need += 1 }
            let d = min(max(need - 12, 4), 10)
            let got = LockstepDelays.choose(rttP90Ms: rtt)
            #expect(got.input == d && got.edge == d + 4, "왕복 \(rtt): \(got) · 찾은 값 \(d)")
        }
        // 손으로 푼 경계: 250ms → need 17(딱 맞음) → D5 · 251ms → 18 → D6 · 300 → 20 → D8 · 120 → 10 → D4 · 400 → 26 → D10(상한).
        let anchors: [(Int64, Int64)] = [(250, 5), (251, 6), (300, 8), (120, 4), (400, 10), (2_000, 10), (0, 4)]
        for (rtt, d) in anchors {
            let got = LockstepDelays.choose(rttP90Ms: rtt)
            #expect(got.input == d && got.edge == d + 4, "왕복 \(rtt): \(got)")
        }
        // p90: 모의 식 samples[int(0.9 n) − 1].
        #expect(LockstepDelays.p90([50, 10, 20, 30, 40, 60, 70, 80, 90, 1_000]) == 90)
        #expect(LockstepDelays.p90([7]) == 7 && LockstepDelays.p90([]) == nil)
        #expect(LockstepDelays.p90(Array(1...20).map { Int64($0) }) == 18)
        #expect(!LockstepDelays.isSlowLink(rttP90Ms: 300) && LockstepDelays.isSlowLink(rttP90Ms: 301))
    }

    @Test("판 행 값 → 설정 · 엔진 — 범위 밖 · 빠진 값은 nil(앱이 죽지 않고 준비를 거절) · 시작 시계 어림")
    func matchRowValidation() {
        #expect(LockstepConfig.matchRow(inputDelay: 4, edgeDelay: 8, rollbackMax: 20, sendHz: 30) == .standard)
        #expect(LockstepConfig.matchRow(inputDelay: 10, edgeDelay: 14, rollbackMax: 1, sendHz: 15) != nil)
        let bads: [(Int64?, Int64?, Int64?, Int64?)] = [(0, 8, 20, 30), (4, 3, 20, 30), (4, 8, 0, 30), (4, 8, 65, 30), (4, 8, 20, 0),
                                                        (4, 8, 20, 121), (nil, 8, 20, 30), (4, 41, 20, 30)]
        for bad in bads {
            #expect(LockstepConfig.matchRow(inputDelay: bad.0, edgeDelay: bad.1, rollbackMax: bad.2, sendHz: bad.3) == nil, "\(bad)")
        }
        #expect(BumpSoccerLockstep.newDuel(liveTicks: 7_200, goldenTicks: 3_600, winGoals: 5, introTicks: 60, goldenReset: true) == BumpSoccerGame.duel())
        #expect(BumpSoccerLockstep.newDuel(liveTicks: 0, goldenTicks: 3_600, winGoals: 5, introTicks: 60, goldenReset: true) == nil)
        #expect(BumpSoccerLockstep.session(seat: .right, rules: .duel, config: nil) == nil)
        #expect(BumpSoccerLockstep.session(seat: .right, rules: .duel, config: .standard)?.side == 1)
        // 시작 시계: 서버 now 10.000초를 왕복 0.2초 요청으로 로컬 500.000초에 받았다 → 받은 때 서버 ≈ 10.1초(반 왕복 뒤).
        // 시작 13.000초는 받은 때보다 2.9초 뒤 → 로컬 502.9초.
        let c = LockstepStartClock(startAtMs: 13_000, serverNowMs: 10_000, receivedAt: 500, roundTrip: 0.2)
        #expect(abs(c.seconds(localNow: 502.9)) < 1e-9 && abs(c.seconds(localNow: 500) + 2.9) < 1e-9)
    }

    @Test("입력 갈래 — 엔진 비트 16가지 ↔ 두 갈래(좌우 = &3 · 점프차기 = >>2) 왕복 · 자리 R 화면 뒤집기와 엮어도 엔진 방향")
    func inputStreamsRoundTrip() {
        for bits in 0..<16 {
            let t = BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: bits))
            #expect(Int(t.held) == bits & 3 && Int(t.edge) == bits >> 2)
            #expect(BumpSoccerLockstep.engineInput(t).bits == bits)
        }
        // R 자리: 화면 ←(왼쪽) = 엔진 오른쪽(2).
        let r = BumpSoccerLockstep.tickInput(BumpSoccerSeat.right.engineInput(screenLeft: true, screenRight: false, jump: true, kick: false))
        #expect(r == LockstepTickInput(held: 2, edge: 1))
    }

    @Test("남의 장 · 앞 한도 밖 입력은 무시 — 내 자리 장(되울림), 아주 먼 걸음 입력은 상태 · 확정을 안 바꾼다")
    func ignoresForeignAndFarFutureInput() {
        var s = BumpSoccerDuelSession(engine: .duel(rules: SimNet.shortRules), side: 0, config: .standard)
        s.frame(now: 0.2) { _, _ in .none }
        let before = s
        let mine = LockstepWireFrame(side: 0, seq: 1, cur: 10, lead10: 0, echo: -1, holdMs: 0, acks: [100, 100],
                                     held: LockstepWireRun(start: 5, values: [3, 3, 3]), edge: LockstepWireRun(start: 9, values: [3]))
        s.receive(mine, now: 0.21)
        #expect(s.stats.foreignFrames == 1 && s.remoteHeld == before.remoteHeld && s.localHeld.peerAck == 0)
        let far = LockstepWireFrame(side: 1, seq: 1, cur: 10, lead10: 0, echo: -1, holdMs: 0, acks: [0, 0],
                                    held: LockstepWireRun(start: 5_000_000, values: [1, 1]), edge: LockstepWireRun(start: 9, values: []))
        s.receive(far, now: 0.22)
        #expect(s.stats.beyondHorizon == 2 && s.remoteHeld.maxKnown == before.remoteHeld.maxKnown)
        // 받은 끝을 내가 정한 것보다 크게 우겨도 내 입력 끝까지만 믿는다(안 보낸 입력을 받았다고 치지 않음).
        let liar = LockstepWireFrame(side: 1, seq: 2, cur: 10, lead10: 0, echo: -1, holdMs: 0, acks: [1_000_000, 1_000_000],
                                     held: LockstepWireRun(start: 5, values: []), edge: LockstepWireRun(start: 9, values: []))
        s.receive(liar, now: 0.23)
        #expect(s.localHeld.peerAck == s.localHeld.hi && s.localEdge.peerAck == s.localEdge.hi)
    }

    @Test("상대 준비 동작 — 상대 새 누름이 효과 걸음보다 먼저 오면 upcomingEdges 로 보이고, 그 걸음을 지나면 사라진다")
    func peerWindUpIsVisibleBeforeEffect() {
        var p = LockstepPair(script: { t, seat in seat == 1 && t == 40 ? 8 : 0 })
        p.delayAB = 0.01
        p.delayBA = 0.01
        var sawAhead = false
        for _ in 0..<60 {
            p.step()
            let up = p.a.upcomingEdges(seat: 1)
            if up.contains(where: { $0.tick == 40 + 8 && $0.value == 2 }) && p.a.tick < 48 { sawAhead = true }
        }
        #expect(sawAhead, "상대 차기(걸음 48)가 미리 안 보였다")
        #expect(p.a.upcomingEdges(seat: 1).isEmpty && p.a.tick > 48)
    }
}

// MARK: - 채널

@Suite("박치기 축구 1:1 — 입력 채널(토픽 · Phoenix 봉투 해석 · 메모리 소켓)")
@MainActor
struct BumpSoccerLockstepChannelTests {
    static let matchID = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
    static var topic: String { BumpSoccerLockstep.topic(matchID: matchID)! }

    @Test("토픽 — ls:bump_soccer:<uuid 소문자>, 대문자 uuid · 꼬리 · 다른 게임 · poke: 는 안 연다")
    func topics() {
        #expect(Self.topic == "ls:bump_soccer:6f9619ff-8b86-d011-b42d-00c04fc964ff")
        #expect(LockstepTopic.isValid(Self.topic, game: "bump_soccer") && LockstepTopic.isValid(Self.topic))
        #expect(!LockstepTopic.isValid(Self.topic, game: "tank"))
        #expect(!LockstepTopic.isValid("ls:bump_soccer:6F9619FF-8B86-D011-B42D-00C04FC964FF"))
        #expect(!LockstepTopic.isValid(Self.topic + ":x") && !LockstepTopic.isValid("poke:" + Self.matchID.lowercased()))
        #expect(!LockstepTopic.isValid("ls:Bump:6f9619ff-8b86-d011-b42d-00c04fc964ff") && LockstepTopic.make(game: "bump_soccer", matchID: "x") == nil)
    }

    static func frame(_ side: Int64, seq: Int64) -> LockstepWireFrame {
        LockstepWireFrame(side: side, seq: seq, cur: 30, lead10: -3, echo: 4, holdMs: 12, acks: [20, 24],
                          held: LockstepWireRun(start: 21, values: [0, 1, 1, 2]), edge: LockstepWireRun(start: 25, values: [0, 0, 2]),
                          checkpoint: seq == 2 ? LockstepCheckpoint(tick: 120, fingerprint: 0xdead_beef) : nil)
    }

    @Test("메모리 소켓 — 조인 사건 · 보낸 장은 상대만 받는다(self:false) · 다른 토픽 · 닫힌 채널 · 깨진 본문 · 다른 이벤트")
    func memoryChannelDelivers() throws {
        let hub = MemoryLockstepHub()
        let a = MemoryLockstepChannel(hub: hub)
        let b = MemoryLockstepChannel(hub: hub)
        let other = MemoryLockstepChannel(hub: hub)
        var gotA: [LockstepChannelEvent] = []
        var gotB: [LockstepChannelEvent] = []
        var gotOther: [LockstepChannelEvent] = []
        a.onEvent = { gotA.append($0) }
        b.onEvent = { gotB.append($0) }
        other.onEvent = { gotOther.append($0) }
        let url = try #require(URL(string: "https://example.invalid"))
        a.connect(url: url, apiKey: "k", accessToken: "t", topic: Self.topic)
        b.connect(url: url, apiKey: "k", accessToken: "t", topic: Self.topic)
        other.connect(url: url, apiKey: "k", accessToken: "t",
                      topic: try #require(LockstepTopic.make(game: "bump_soccer", matchID: UUID().uuidString)))
        #expect(gotA == [.transport(.opened), .transport(.joined)] && gotB == gotA)
        gotA = []
        gotB = []
        gotOther = []
        a.send(Self.frame(0, seq: 1))
        a.send(Self.frame(0, seq: 2))
        hub.deliver()
        #expect(gotB == [.frame(Self.frame(0, seq: 1)), .frame(Self.frame(0, seq: 2))])
        #expect(gotA.isEmpty && gotOther.isEmpty)
        // 잃음: keep 이 거른 장은 안 온다.
        a.send(Self.frame(0, seq: 3))
        hub.deliver { _ in false }
        #expect(gotB.count == 2)
        // 대문자 uuid 토픽은 열지 않는다.
        let bad = MemoryLockstepChannel(hub: hub)
        var gotBad: [LockstepChannelEvent] = []
        bad.onEvent = { gotBad.append($0) }
        bad.connect(url: url, apiKey: "k", accessToken: "t", topic: "ls:bump_soccer:" + Self.matchID)
        #expect(gotBad == [.transport(.closed(code: nil))] && !bad.isJoined)
        bad.send(Self.frame(0, seq: 9))
        #expect(hub.inFlight.isEmpty, "닫힌 채널이 보냈다")
        // 끊은 뒤엔 못 받는다.
        b.disconnect()
        a.send(Self.frame(0, seq: 4))
        hub.deliver()
        #expect(gotB.count == 2 && hub.orphaned == 1, "끊은 뒤 받을 사람 없는 글자 1장(잃은 장은 세지 않는다)")
        // 해석: 깨진 본문 → rejected · 다른 이벤트 → nil · 다른 토픽 → nil · 조인 응답 → transport.
        let broken = RealtimeFrame.broadcast(channel: Self.topic, event: "in", payload: ["v": 1, "s": 0], ref: "2", joinRef: "1")
        #expect(LockstepChannelWire.event(text: broken, topic: Self.topic, joinRef: "1") == .rejected(.field))
        let otherEvent = RealtimeFrame.broadcast(channel: Self.topic, event: "ping", payload: ["x": 1], ref: "2", joinRef: "1")
        #expect(LockstepChannelWire.event(text: otherEvent, topic: Self.topic, joinRef: "1") == nil)
        let good = LockstepChannelWire.outgoingText(Self.frame(1, seq: 5), topic: Self.topic, ref: "3", joinRef: "1")
        #expect(LockstepChannelWire.event(text: good, topic: Self.topic, joinRef: "1") == .frame(Self.frame(1, seq: 5)))
        #expect(LockstepChannelWire.event(text: good, topic: "ls:bump_soccer:00000000-0000-0000-0000-000000000000", joinRef: "1") == nil)
        let reply = #"{"topic":"realtime:\#(Self.topic)","event":"phx_reply","payload":{"status":"ok","response":{}},"ref":"1"}"#
        #expect(LockstepChannelWire.event(text: reply, topic: Self.topic, joinRef: "1") == .transport(.joined))
        a.pushAccessToken("t2")
        #expect(a.lastToken == "t2")
    }

    @Test("메모리 소켓 위 두 세션 한 판 — 매 프레임 건넴 · 가끔 잃음 · 뒤바뀜에도 최종 보고가 같다")
    func sessionsOverMemoryChannel() throws {
        let hub = MemoryLockstepHub()
        let ca = MemoryLockstepChannel(hub: hub)
        let cb = MemoryLockstepChannel(hub: hub)
        var inboxA: [LockstepWireFrame] = []
        var inboxB: [LockstepWireFrame] = []
        ca.onEvent = { if case .frame(let f) = $0 { inboxA.append(f) } }
        cb.onEvent = { if case .frame(let f) = $0 { inboxB.append(f) } }
        let url = try #require(URL(string: "https://example.invalid"))
        ca.connect(url: url, apiKey: "k", accessToken: "t", topic: Self.topic)
        cb.connect(url: url, apiKey: "k", accessToken: "t", topic: Self.topic)
        let rules = BumpSoccerRules(liveTicks: 1_800, goldenTicks: 600, winGoals: 3, introTicks: 60, goldenReset: true)
        var a = try #require(BumpSoccerLockstep.session(seat: .left, rules: rules, config: .standard))
        var b = try #require(BumpSoccerLockstep.session(seat: .right, rules: rules, config: .standard))
        let script = LockstepScript.brawl(key: 31)
        var now = 0.0
        var r = SimRandom(5)
        var frameNo = 0
        while now < 120 && !(a.isPeerCaughtUp && b.isPeerCaughtUp) {
            now += 1.0 / 60
            frameNo += 1
            let ia = inboxA
            inboxA = []
            let ib = inboxB
            inboxB = []
            if let f = a.frame(now: now, inbox: ia, local: { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 0))) }).outgoing {
                ca.send(f)
            }
            if let f = b.frame(now: now, inbox: ib, local: { k, _ in BumpSoccerLockstep.tickInput(BumpSoccerInput(bits: script(k, 1))) }).outgoing {
                cb.send(f)
            }
            // 4프레임마다 건넴(편도 약 50ms) · 날고 있는 것 순서 뒤집기 · 7% 잃음.
            if frameNo % 4 == 0 {
                hub.reorderInFlight(Array(hub.inFlight.indices.reversed()))
                hub.deliver { _ in r.uniform() >= 0.07 }
            }
        }
        let fa = try #require(a.final)
        let fb = try #require(b.final)
        let ra = try #require(BumpSoccerDuelReport(fa))
        let rb = try #require(BumpSoccerDuelReport(fb))
        #expect(ra.agrees(with: rb))
        #expect(a.stats.rollbacks > 0 && hub.delivered > 100)
    }
}

// MARK: - 상표 · 소스

@Suite("박치기 축구 1:1 되감기 — 상표 · 소스 계약")
struct BumpSoccerLockstepSourceTests {
    static let files = [
        "Sources/CheckCore/LockstepSession.swift", "Sources/CheckCore/LockstepWire.swift", "Sources/CheckCore/LockstepChannel.swift",
        "Sources/CheckCore/BumpSoccerLockstep.swift", "Tests/checkTests/BumpSoccerLockstepTests.swift",
        "Tests/checkTests/BumpSoccerLockstepTestSupport.swift", "Tests/checkTests/BumpSoccerNetSimTests.swift",
        "Tests/checkTests/BumpSoccerLockstepEdgeTests.swift",
        "Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccerLockstep.swift",
        "Tests/checkTests/Fixtures/bump-soccer/wire-python-cases.json", "Tests/checkTests/Fixtures/bump-soccer/wire-golden-draft.json",
    ]

    @Test("상표 — 되감기 소스 · 시험 · 고정물에 금지어가 없다(훑기가 금지어를 잡는다는 기준선 먼저)")
    func noTrademarkWords() throws {
        #expect(BumpSoccerEngineTests.containsBanned("x " + BumpSoccerEngineTests.bannedWords[1]) != nil)
        for path in Self.files {
            let url = CheckCoreSourceLayout.repoRoot.appendingPathComponent(path)
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(text.count > 500, "\(path) 를 못 읽었다")
            #expect(BumpSoccerEngineTests.containsBanned(text) == nil, "\(path) 에 금지어")
        }
    }

    @Test("앱 쪽 세션 생성은 결함 칸을 안 쓴다 — 음성 대조 결함(LockstepFaults)은 시험에서만 켠다")
    func faultsStayOutOfAppCode() throws {
        #expect(LockstepConfig.standard.faults == .none)
        #expect(LockstepConfig.matchRow(inputDelay: 4, edgeDelay: 8, rollbackMax: 20, sendHz: 30)?.faults == LockstepFaults.none)
        // 기준선: 걷기가 결함 칸 쓰기를 실제로 찾는다.
        #expect(BumpSoccerEngineTests.strippedSwift("cfg.faults = LockstepFaults(disableRollback: true)").contains("faults ="))
        for dir in ["Sources/check", "Sources/CheckCore", "Sources/CheckMobileKit"] {
            let url = CheckCoreSourceLayout.repoRoot.appendingPathComponent(dir, isDirectory: true)
            let names = (try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []
            for n in names where n.hasSuffix(".swift") && n != "LockstepSession.swift" {
                let text = try String(contentsOf: url.appendingPathComponent(n), encoding: .utf8)
                guard text.contains("faults") || text.contains("LockstepFaults(") else { continue }
                let code = BumpSoccerEngineTests.strippedSwift(text)
                #expect(!code.contains(".faults =") && !code.contains("LockstepFaults("), "\(dir)/\(n) 가 결함 칸을 쓴다")
            }
        }
    }
}
