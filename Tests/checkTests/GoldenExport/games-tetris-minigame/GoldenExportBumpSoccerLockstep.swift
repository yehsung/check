// 원본: 없음 — 아잉 박치기 축구 1:1 되감기 골든 두 장(설계서 .claude/minigames-1206/soccer/v2/SPEC-v0.2.md §7.1 `wire.json` · NET §3.6).
// 원본 코드: Sources/CheckCore/LockstepWire.swift(장 부호화) · LockstepSession.swift(되감기 세션) · LockstepChannel.swift(토픽) ·
// BumpSoccerLockstep.swift(엔진 붙이기 · 최종 보고).
//
// 쓰는 곳: `contract/golden/bump-soccer/wire.json` · `lockstep.json` — `GoldenExportBumpSoccer.documents()` 가 열 장을 한꺼번에 비교 · 쓴다.
// · wire: 장 값 → 글자 바이트(파이썬 `soccer/v2/wire/wire_codec.py` 와 같은 바이트 — 손으로 짠 12장은 고정물 `wire-python-cases.json`
//   의 같은 id 와 글자가 같아야 한다: `BumpSoccerLockstepGoldenTests`) + 버리는 장 34가지의 까닭.
// · lockstep: 세션 상수 · 왕복 → D 표 · p90 · 토픽 · 판 행 값 검사 · 두 세션 짝 돌리기 다섯 판의 끝(지문 · 사슬 · 확정 골 걸음 ·
//   되감기 · 보낸 장 수). 안드로이드(Kotlin) 세션은 같은 짝 돌리기로 같은 숫자를 내야 한다(시간은 IEEE double 더하기 · 곱하기만).
import Foundation
import Testing
import CheckCore

extension GoldenExportBumpSoccer {
    static let lockstepGenerator = "Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccerLockstep.swift"
    /// xplat: 이 파일이 내는 두 장의 이름 글자 리터럴(golden-digest 생성 시험 판정 — `GoldenExportBumpSoccer.goldenNames` 와 짝).
    static let lockstepGoldenNames: [String] = ["bump-soccer/wire", "bump-soccer/lockstep"]

    /// K1 머리말 여덟 칸(생성기 = 이 파일).
    static func lockstepDocument(_ name: String, sources: [String], spec: [String: J], cases: [J]) -> J {
        .object([
            "golden": .string("bump-soccer/\(name)"), "schema": .int(1), "equivalence": .string("bit"),
            "generator": .string(lockstepGenerator), "swiftSources": .array(sources.map { .string($0) }),
            "platformSensitive": .bool(false), "spec": .object(spec), "cases": .array(cases),
        ])
    }

    static func digits(_ values: [UInt16]) -> J { .string(values.map { String($0) }.joined()) }

    static func pair(_ a: Int64, _ b: Int64) -> J { J.ints([a, b]) }

    // MARK: wire.json

    /// 손으로 짠 장(파이썬 고정물의 같은 id 와 같은 값 — 잘리기 전 입력).
    static func wireHandFrames() -> [(String, LockstepWireFrame)] {
        func f(_ side: Int64, _ seq: Int64, _ cur: Int64, _ m: Int64, _ e: Int64, _ h: Int64, _ g0: (Int64, [UInt16], Int64),
               _ g1: (Int64, [UInt16], Int64), _ k: LockstepCheckpoint? = nil) -> LockstepWireFrame {
            LockstepWireFrame(side: side, seq: seq, cur: cur, lead10: m, echo: e, holdMs: h, acks: [g0.2, g1.2],
                              held: LockstepWireRun(start: g0.0, values: g0.1), edge: LockstepWireRun(start: g1.0, values: g1.1), checkpoint: k)
        }
        let z: [UInt16] = []
        func rep(_ v: UInt16, _ n: Int) -> [UInt16] { Array(repeating: v, count: n) }
        return [
            ("empty-both", f(0, 1, 0, 0, -1, 0, (1, z, 0), (1, z, 0))),
            ("empty-mid", f(1, 7, 55, 3, 4, 12, (60, z, 59), (64, z, 63))),
            ("countdown-first", f(0, 1, 0, 0, -1, 0, (1, rep(0, 4), 4), (1, rep(0, 8), 8))),
            ("single", f(1, 12, 300, -5, 11, 9, (296, [3], 300), (300, [2], 304))),
            ("jump-kick-same", f(0, 40, 1_200, 14, 38, 17, (1_190, rep(2, 5) + rep(1, 3), 1_196), (1_194, [0, 0, 3, 0, 1, 2], 1_200))),
            ("alternating", f(0, 99, 2_400, 0, 98, 33, (2_390, Array([[UInt16]](repeating: [0, 1], count: 10).joined()), 2_400),
                              (2_394, Array([[UInt16]](repeating: [1, 0], count: 10).joined()), 2_404))),
            ("max-128", f(1, 500, 9_000, 200, 499, 0, (8_870, rep(1, 40) + rep(2, 40) + rep(0, 48), 8_990), (8_874, rep(0, 127) + [2], 8_994))),
            ("clip-oldest", f(0, 501, 9_100, -200, 500, 400, (8_900, rep(1, 60) + rep(3, 80), 8_990), (8_904, [1] + rep(0, 128) + [2], 8_994))),
            ("k-max", f(1, 31, 721, 7, 30, 16, (712, rep(2, 13), 717), (716, rep(0, 13), 721), LockstepCheckpoint(tick: 720, fingerprint: .max))),
            ("k-zero", f(0, 32, 724, -7, 31, 0, (716, rep(0, 13), 720), (720, rep(0, 12) + [1], 724), LockstepCheckpoint(tick: 720, fingerprint: 0))),
            ("k-mid", f(0, 64, 1_444, 25, 63, 41, (1_436, [1, 1, 2, 2, 0, 1, 1, 2, 2, 0], 1_440), (1_440, rep(0, 9) + [3], 1_444),
                        LockstepCheckpoint(tick: 1_440, fingerprint: 0x0123_4567_89ab_cdef))),
            ("big-numbers", f(1, 999_999, 72_000, -9_999, 999_998, 59_999, (71_990, [3, 3], 71_995), (71_994, [2, 0], 71_999),
                              LockstepCheckpoint(tick: 71_880, fingerprint: 0x8000_0000_0000_0001))),
        ]
    }

    /// 무작위 장(SplitMix64 씨앗 20261207 — 기기 밖 값이라 파이썬과 무관).
    static func wireRandomFrames() -> [(String, LockstepWireFrame)] {
        var r = SimRandom(20_261_207)
        return (0..<8).map { i in
            var v0: [UInt16] = []
            let n0 = Int(r.next() % 141)
            while v0.count < n0 { v0 += Array(repeating: UInt16(r.next() % 4), count: Int(1 + r.next() % 30)) }
            v0 = Array(v0.prefix(n0))
            let v1: [UInt16] = (0..<Int(r.next() % 60)).map { _ in [0, 0, 0, 0, 1, 2, 3][Int(r.next() % 7)] }
            let s0 = Int64(r.next() % 9_000) + 1
            let s1 = Int64(r.next() % 9_000) + 1
            let k = r.next() % 3 == 0 ? LockstepCheckpoint(tick: 120 * Int64(1 + r.next() % 90), fingerprint: r.next()) : nil
            let f = LockstepWireFrame(side: Int64(r.next() % 2), seq: Int64(r.next() % 5_000) + 1, cur: Int64(r.next() % 12_000),
                                      lead10: Int64(r.next() % 600) - 300, echo: Int64(r.next() % 5_000) - 1, holdMs: Int64(r.next() % 400),
                                      acks: [s0 - 1, s1 - 1], held: LockstepWireRun(start: s0, values: v0),
                                      edge: LockstepWireRun(start: s1, values: v1), checkpoint: k)
            return (String(format: "random-%02d", i), f)
        }
    }

    static func wireCase(_ id: String, _ f: LockstepWireFrame) -> J {
        let c0 = LockstepWire.clipped(f.held)
        let c1 = LockstepWire.clipped(f.edge)
        var fields: [String: J] = [
            "side": .int(f.side), "seq": .int(f.seq), "cur": .int(f.cur), "lead10": .int(f.lead10), "echo": .int(f.echo), "holdMs": .int(f.holdMs),
            "acks": pair(f.acks[0], f.acks[1]),
            "held": .object(["start": .int(f.held.start), "values": digits(f.held.values)]),
            "edge": .object(["start": .int(f.edge.start), "values": digits(f.edge.values)]),
            "clipped": .bool(c0 != f.held || c1 != f.edge),
            "text": .string(LockstepWire.encode(f)),
        ]
        if let k = f.checkpoint { fields["checkpoint"] = .object(["tick": .int(k.tick), "fp": .hex(k.fingerprint)]) }
        return obj(id, fields)
    }

    static func wireDoc() -> J {
        var cases = (wireHandFrames() + wireRandomFrames()).map { wireCase($0.0, $0.1) }
        for (i, r) in BumpSoccerLockstepWireTests.rejects.enumerated() {
            let why: String
            switch LockstepWire.decode(text: r.0) {
            case .success: why = "accepted"
            case .failure(let w): why = w.rawValue
            }
            cases.append(obj(String(format: "reject-%02d", i), ["text": .string(r.0), "reject": .string(why)]))
        }
        cases.append(obj("accept-unknown-keys", ["text": .string(BumpSoccerLockstepWireTests.good.replacingOccurrences(
            of: #"{"v":1,"#, with: #"{ "zz": [1, {"y": 2}], "v": 1, "#)), "reject": .string("accepted")]))
        return lockstepDocument("wire", sources: ["Sources/CheckCore/LockstepWire.swift"], spec: [
            "frame": .string("one JSON object per frame, event 'in' on topic ls:bump_soccer:<match uuid lowercase>. Keys in this order, no spaces: v (1), s (side 0 L / 1 R), q (seq), c (current tick), m (lead in ticks x10, rounded), e (last peer seq seen, -1 none), h (ms since that peer frame arrived), a ([contig of peer stream 0, contig of peer stream 1]), g ([[start0, end0, RLE], [start1, end1, sparse]]), then k ([tick, 16 lowercase hex]) only when a checkpoint is carried"),
            "streams": .string("stream 0 = held left/right (value 0..3: 1 left, 2 right) RLE 'v' or 'vxn' (n >= 2, no leading zero) joined by ','; stream 1 = new presses (1 jump, 2 kick, 3 both) sparse 'i:v' (i = offset from start ascending, v 1..3); an empty run has end = start - 1 and text ''"),
            "clip": .string("each stream carries at most 128 values: the OLDEST 128 from start (start stays, end = start + 127) — never the newest"),
            "decode": .string("strict: v must be integer 1; s 0/1; q,c >= 0; e >= -1; h >= 0; integers only (no floats, no booleans, |n| <= 2^40); a two integers >= 0; start >= 1; 0 <= length <= 128 and end - start + 1 == length; RLE values 0..3; sparse index ascending, value 1..3; k tick >= 1, fingerprint exactly 16 lowercase hex; unknown keys ignored. Reject reasons: notObject version field range runLength rle sparse checkpoint"),
            "cases": .string("frame cases: fields -> text (encode); decoding text gives the fields with runs clipped. reject cases: text -> reason ('accepted' = decodes)"),
        ], cases: cases)
    }

    // MARK: lockstep.json

    /// 짝 돌리기 판 하나.
    struct PairRun {
        let id: String
        let key: UInt64
        let delayABms: Int64
        let delayBAms: Int64
        /// b → a 를 막는 때(ms, [from, until)).
        var blockBA: (Int64, Int64)?
        /// a → b 를 막는 때(ms, [from, until)) — 한쪽만 막힘(장을 받는 쪽이 시간 맞추기로 걸음을 늦추는 프레임이 생긴다).
        var blockAB: (Int64, Int64)?
        var fps: Double = 60
        var config: LockstepConfig = .standard
    }

    static let pairRuns: [PairRun] = [
        PairRun(id: "pair-0ms", key: 3, delayABms: 0, delayBAms: 0),
        PairRun(id: "pair-50-70ms", key: 3, delayABms: 50, delayBAms: 70),
        PairRun(id: "pair-110-130ms", key: 3, delayABms: 110, delayBAms: 130),
        PairRun(id: "pair-block-1s", key: 5, delayABms: 30, delayBAms: 30, blockBA: (3_000, 4_000)),
        PairRun(id: "pair-120hz-d6", key: 7, delayABms: 80, delayBAms: 80, fps: 120,
                config: LockstepConfig(inputDelay: 6, edgeDelay: 10, rollbackMax: 20, sendHz: 30)),
        // 12-07 검토: 할 걸음이 없는 프레임(144Hz 화면 · 시간 맞추기가 늦춘 프레임)은 멈춤을 풀지 않는다 — 0.25초 시계 멈춤 · 가장 긴 멈춤이 이 규칙에 묶인다.
        PairRun(id: "pair-144hz-block-2s", key: 9, delayABms: 40, delayBAms: 40, blockBA: (3_000, 5_000), fps: 144),
        PairRun(id: "pair-oneway-ab-2s", key: 11, delayABms: 30, delayBAms: 30, blockAB: (3_000, 5_000)),
    ]

    static func runPair(_ p: PairRun) -> LockstepPair {
        var pair = LockstepPair(config: p.config, fps: p.fps, script: LockstepScript.brawl(key: p.key))
        pair.delayAB = Double(p.delayABms) / 1_000
        pair.delayBA = Double(p.delayBAms) / 1_000
        while pair.now < 200 && !(pair.a.isPeerCaughtUp && pair.b.isPeerCaughtUp) {
            if let b = p.blockBA { pair.blockBA = pair.now * 1_000 >= Double(b.0) && pair.now * 1_000 < Double(b.1) }
            if let b = p.blockAB { pair.blockAB = pair.now * 1_000 >= Double(b.0) && pair.now * 1_000 < Double(b.1) }
            pair.step()
        }
        return pair
    }

    static func pairCase(_ p: PairRun) -> J {
        let r = runPair(p)
        guard let fa = r.a.final, let fb = r.b.final, let ra = BumpSoccerDuelReport(fa), let rb = BumpSoccerDuelReport(fb) else {
            return obj(p.id, ["error": .string("did not finish")])
        }
        let goals = r.confirmedA.filter { $0.1.contains(.goalL) || $0.1.contains(.goalR) }.map { $0.0 }
        var input: [String: J] = [
            "scriptKey": .int(Int64(p.key)), "fps": .int(Int64(p.fps)), "delayMs": pair(p.delayABms, p.delayBAms),
            "net": J.ints([p.config.inputDelay, p.config.edgeDelay, p.config.rollbackMax, p.config.sendHz]),
        ]
        if let b = p.blockBA { input["blockBAms"] = pair(b.0, b.1) }
        if let b = p.blockAB { input["blockABms"] = pair(b.0, b.1) }
        let fields: [String: J] = [
            "input": .object(input),
            "endTick": .int(fa.endTick), "fp": .hex(fa.fingerprint), "chain": .hex(fa.chain), "checkpoints": .int(Int64(fa.checkpointCount)),
            "goals": pair(ra.goalsL, ra.goalsR), "winner": .string(ra.winnerSide), "reason": .string(ra.reason),
            "goalTicks": J.ints(goals),
            "bothAgree": .bool(ra.agrees(with: rb)),
            "rollbacks": pair(Int64(r.a.stats.rollbacks), Int64(r.b.stats.rollbacks)),
            "maxRollbackDepth": pair(r.a.stats.maxRollbackDepth, r.b.stats.maxRollbackDepth),
            "framesSent": pair(Int64(r.a.stats.framesSent), Int64(r.b.stats.framesSent)),
            "stallFrames": pair(Int64(r.a.stats.stallFrames), Int64(r.b.stats.stallFrames)),
            "longestStallMs": pair(Int64((r.a.stats.longestStallSeconds * 1_000).rounded()), Int64((r.b.stats.longestStallSeconds * 1_000).rounded())),
            "late": J.ints([fa.lateP50 ?? -1, fa.lateP95 ?? -1, fb.lateP50 ?? -1, fb.lateP95 ?? -1]),
        ]
        return obj(p.id, fields)
    }

    static func lockstepDoc() -> J {
        let s = LockstepConfig.standard
        var cases: [J] = [
            obj("config-standard", [
                "inputDelay": .int(s.inputDelay), "edgeDelay": .int(s.edgeDelay), "rollbackMax": .int(s.rollbackMax), "sendHz": .int(s.sendHz),
                "tickHz": .int(s.tickHz), "maxTicksPerFrame": .int(s.maxTicksPerFrame), "maxValuesPerRun": .int(Int64(s.maxValuesPerRun)),
                "checkpointEvery": .int(s.checkpointEvery), "checkpointRepeats": .int(Int64(s.checkpointRepeats)),
                "stallDilateMs": .int(Int64((s.stallDilateSeconds * 1_000).rounded())), "syncIntervalMs": .int(Int64((s.syncIntervalSeconds * 1_000).rounded())),
                "syncMaxSlowPerStep": .int(s.syncMaxSlowPerStep), "resyncGapTicks": .int(s.resyncGapTicks),
                "smoothKeepPer60HzPermille": .int(Int64((s.smoothKeepPer60Hz * 1_000).rounded())), "smoothSnapPoints": .int(Int64(s.smoothSnapPoints)),
                "smoothFastKeepPer60HzPermille": .int(Int64((s.smoothFastKeepPer60Hz * 1_000).rounded())),
                "smoothFastUntilPoints": .int(Int64(s.smoothFastUntilPoints)),
                "awayGapMs": .int(Int64((LockstepWaitLevel.awayGapSeconds * 1_000).rounded())),
                "awayGraceMs": .int(Int64((LockstepWaitLevel.awayGraceSeconds * 1_000).rounded())),
                "remoteHorizonTicks": .int(s.remoteHorizonTicks),
                "waitHintMs": .int(Int64((LockstepWaitLevel.hintSeconds * 1_000).rounded())),
                "waitCurtainMs": .int(Int64((LockstepWaitLevel.curtainSeconds * 1_000).rounded())),
            ]),
        ]
        let rtts: [Int64] = [0, 50, 100, 120, 121, 136, 137, 150, 200, 250, 280, 300, 301, 400, 500, 1_000, 5_000]
        let chosen = rtts.map { LockstepDelays.choose(rttP90Ms: $0) }
        cases.append(obj("delays", ["rttP90Ms": J.ints(rtts), "inputDelay": J.ints(chosen.map { $0.input }), "edgeDelay": J.ints(chosen.map { $0.edge }),
                                    "slowLink": .string(rtts.map { LockstepDelays.isSlowLink(rttP90Ms: $0) ? "1" : "0" }.joined())]))
        let p90s: [(String, [Int64])] = [("p90-one", [7]), ("p90-ten", [50, 10, 20, 30, 40, 60, 70, 80, 90, 1_000]),
                                         ("p90-twenty", (1...20).map { Int64($0) }), ("p90-five", [300, 20, 25, 30, 22])]
        for (id, xs) in p90s { cases.append(obj(id, ["samples": J.ints(xs), "p90": .int(LockstepDelays.p90(xs) ?? -1)])) }
        let topics: [(String, String, String)] = [
            ("topic-upper", "bump_soccer", "6F9619FF-8B86-D011-B42D-00C04FC964FF"),
            ("topic-lower", "bump_soccer", "6f9619ff-8b86-d011-b42d-00c04fc964ff"),
            ("topic-bad-id", "bump_soccer", "not-a-uuid"),
            ("topic-bad-game", "Bump", "6f9619ff-8b86-d011-b42d-00c04fc964ff"),
        ]
        for (id, game, match) in topics {
            cases.append(obj(id, ["game": .string(game), "matchID": .string(match), "topic": .string(LockstepTopic.make(game: game, matchID: match) ?? "")]))
        }
        let rows: [(String, [Int64?])] = [
            ("net-standard", [4, 8, 20, 30]), ("net-wide", [10, 14, 64, 120]), ("net-d0", [0, 8, 20, 30]), ("net-de-lt-d", [6, 5, 20, 30]),
            ("net-w65", [4, 8, 65, 30]), ("net-hz0", [4, 8, 20, 0]), ("net-missing", [4, nil, 20, 30]),
        ]
        for (id, v) in rows {
            let ok = LockstepConfig.matchRow(inputDelay: v[0], edgeDelay: v[1], rollbackMax: v[2], sendHz: v[3]) != nil
            cases.append(obj(id, ["row": .string(v.map { $0.map(String.init) ?? "null" }.joined(separator: " ")), "accepted": .bool(ok)]))
        }
        cases += pairRuns.map(pairCase)
        return lockstepDocument("lockstep", sources: ["Sources/CheckCore/LockstepSession.swift", "Sources/CheckCore/LockstepChannel.swift",
                                                     "Sources/CheckCore/BumpSoccerLockstep.swift"] + engineSources, spec: [
            "streams": .string("seat input bits (1 left, 2 right, 4 jump, 8 kick) split: stream 0 = bits & 3 at tick k + D (predict = last known value), stream 1 = bits >> 2 at tick k + De (predict = 0). Ticks 1..D and 1..De are 0 and known on both devices"),
            "session": .string("per frame: receive peer frames (store first-seen values; never drop late values; rollback to the earliest tick whose used peer value differs) -> rollback (restore state after k0-1, re-run to current tick) -> advance (target = floor(now*120) - slow; at most 4 ticks; stall when k - min(peer contig) > W; time sync every 0.5s: diff = (myLead - peerLead)/2, peerLead clamped to +-W, if diff >= 1 slow += min(int(diff), 3); a stall longer than 0.25s also slows the clock (slow += target - tick); if target - tick > 60, slow so target = tick + 2; a stall starts at the first frame whose due tick is blocked and ends only at a frame that advanced at least one tick — a frame with no tick due (high refresh rate, or time sync lowered the target) keeps the stall and its start time) -> confirm (ticks up to min(peer contig, tick): confirmed events, checkpoint at k % 120 == 0 and k <= endTick = fingerprint of state after k folded into the FNV-1a chain, final when the end tick is confirmed) -> send when now >= next send time - 0.5ms (next += 1/sendHz, or now + 1/sendHz after a gap)"),
            "frame": .string("each sent frame carries both streams from (peer ack + 1), oldest 128 values; acks = my contig per stream; k = latest checkpoint for 3 frames after it is made; e/h = last peer seq and ms since it arrived; m = round(10 * myLead) where myLead = tick - (peerCur + (now - peerCurAt + rtt/2) * 120), 0 before any rtt sample; rtt = 7/8 EMA of (now - sentAt[echo] - h/1000)"),
            "delays": .string("need = ceil((rttP90 * sendHz + 1000) * tickHz / (2000 * sendHz)); D = clamp(need - 12, 4, 10); De = D + 4; p90 = sorted[max(0, n*9/10 - 1)]; slow link when p90 > 300 ms"),
            "net-row": .string("state.net (input_delay, edge_delay, rollback_max, send_hz) accepted when D 1..30, De D..40, W 1..64, Hz 1..120; otherwise the device refuses to start"),
            "pair": .string("two sessions (seat 0 = a, seat 1 = b), rules practice-short (live 3600, golden 1200, first to 3, intro 60, golden reset), one shared clock now += 1/fps per step starting at 0; each step: hand over queued frames whose release <= now + 1e-9, run a.frame then b.frame with local input = script(k, seat) (bits split as above), queue each outgoing frame (encoded to text and decoded again) with release = now + delay; a blocked direction (blockBAms / blockABms, [from, until) in ms of now) drops its frames; stop when both sides are final and the peer acked the end tick on both streams"),
            "script": .string("brawl(key): seg = t / 9; r = mix64(key + 0x9E3779B97F4A7C15 * (2*seg + seat + 1)) (wrapping, SplitMix64 finalizer); dir = (r >> 16) & 1023: < 400 left(1), < 800 right(2), else none; on t % 9 == 0 add jump(4) if ((r >> 26) & 1023) < 250 and kick(8) if ((r >> 36) & 1023) < 350"),
            "outputs": .string("pair cases: end tick, end fingerprint, chain and checkpoint count (same on both devices = offline replay of the sent inputs), goals L R, winner, reason, confirmed goal ticks on a, and the session counters a b (rollbacks, deepest rollback, frames sent, stalled frames) plus late p50 p95 a then b (ticks, -1 = none) and the longest stall a b (ms, rounded from seconds = now at the ending frame - now at the stall start)"),
        ], cases: cases)
    }
}

@Suite("박치기 축구 1:1 되감기 골든 — 손으로 짠 장 12장이 파이썬 글자와 같다 · 짝 돌리기 판이 두 기기 같다")
struct BumpSoccerLockstepGoldenTests {
    @Test("wire 골든의 손으로 짠 12장 = 파이썬 wire_codec 고정물의 같은 id 글자(골든이 파이썬과 묶여 있다)")
    func handFramesMatchPythonFixture() throws {
        let doc = try BumpSoccerLockstepWireTests.load("wire-python-cases.json")
        let cases = try #require(doc["cases"] as? [[String: Any]])
        var py: [String: String] = [:]
        for c in cases { if let id = c["id"] as? String, let t = c["text"] as? String { py[id] = t } }
        let hand = GoldenExportBumpSoccer.wireHandFrames()
        #expect(hand.count == 12)
        for (id, f) in hand {
            let want = try #require(py[id], "\(id) 가 파이썬 고정물에 없다")
            #expect(LockstepWire.encode(f) == want, "\(id)")
        }
    }

    @Test("짝 돌리기 다섯 판 — 두 기기 최종 보고가 같고, 되감기 · 멈춤이 실제로 일어난 판이 있다")
    func pairRunsAgree() {
        var anyRollback = false
        var anyStall = false
        for p in GoldenExportBumpSoccer.pairRuns {
            let r = GoldenExportBumpSoccer.runPair(p)
            guard let fa = r.a.final, let fb = r.b.final, let ra = BumpSoccerDuelReport(fa), let rb = BumpSoccerDuelReport(fb) else {
                Issue.record("\(p.id): 끝나지 않았다")
                continue
            }
            #expect(ra.agrees(with: rb), "\(p.id)")
            if p.delayABms == 0 && p.delayBAms == 0 {
                #expect(r.a.stats.rollbacks == 0 && r.b.stats.rollbacks == 0, "지연 0 인데 되감기")
            }
            anyRollback = anyRollback || r.a.stats.rollbacks > 0
            anyStall = anyStall || r.a.stats.stallFrames > 0
        }
        #expect(anyRollback && anyStall)
    }
}
