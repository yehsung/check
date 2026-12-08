// 아잉 박치기 축구 1:1 되감기 — Swift 로 옮긴 모의망 시험(NET §2 · SPEC-v0.2 §11 '동기화').
//
// 재는 것은 **결과**다: 두 기기의 끝 지문 · 1초 사슬 · 끝 걸음이 오프라인 기준 재생(두 기기가 보낸 입력으로 엔진만 돌림)과 같은가.
// 음성 대조 셋(되감기 끔 · 늦은 입력 버림 · 500걸음 뒤집기)은 반드시 갈라져야 한다 — 같은 검사가 실제로 갈라짐을 잡는다는 기준선이다.
// 앱 코드(엔진 · `LockstepSession` · 장 부호화)를 그대로 쓰고, 모든 장은 글자로 만들었다 다시 풀어 건넨다.
// 느린 시험(판을 여럿 돌림) — 디버그 빌드 기준 시간은 각 시험 이름 옆 숫자가 아니라 시험 기록을 본다.
import Foundation
import Testing
import CheckCore

@Suite("박치기 축구 1:1 되감기 — 모의망(지연 · 잃음 · 순서 · 머리 막힘 · 얼음 · 소켓 닫힘 · 음성 대조)")
struct BumpSoccerNetSimTests {
    static let conditions = ["L30", "L30_l5", "L60_l5", "L60_l10b", "L100_l10", "L150_l10", "T30", "T60", "T100", "ASYM"]

    @Test("조건 열 가지 × 씨앗 둘(D 는 준비 핑 p90 으로) — 끝 지문 · 사슬 · 끝 걸음이 두 기기 · 기준 재생 모두 같다(되감기 · 멈춤이 실제로 일어난 판에서)")
    func conditionsAgree() {
        var report: [String] = []
        for name in Self.conditions {
            for seed in [UInt64(1), 2] {
                let r = SimNet.run(name, seed: seed, autoDelay: true)
                #expect(r.bothFinished, "\(name) 씨앗 \(seed): 판 끝이 확정되지 않았다(\(r.wallSeconds)초)")
                #expect(r.fingerprintMatch, "\(name) 씨앗 \(seed): 끝 지문이 다르다")
                #expect(r.chainMatch, "\(name) 씨앗 \(seed): 사슬이 다르다")
                #expect(r.d0.rejects == 0 && r.d1.rejects == 0, "\(name): 정직한 장을 버렸다")
                #expect(r.d0.session.desyncTick == nil && r.d1.session.desyncTick == nil, "\(name): 정직한 판에 desync")
                let s0 = r.d0.session.stats
                let s1 = r.d1.session.stats
                #expect(s0.maxRollbackDepth <= 20 && s1.maxRollbackDepth <= 20, "\(name): 되감기가 W 를 넘었다")
                #expect(s0.overflowFrames == 0 && s1.overflowFrames == 0, "\(name): 128칸 넘침")
                // 이 조건들은 모두 지연이 있어 예측이 틀린다 — 되감기가 0이면 시험이 되감기를 안 지난 것이다(늘 초록 막기).
                #expect(s0.rollbacks > 10 && s1.rollbacks > 10, "\(name): 되감기가 거의 없다(\(s0.rollbacks) · \(s1.rollbacks))")
                let frames = Double(s0.frames + s1.frames)
                let stallPct = 100 * Double(s0.stallFrames + s1.stallFrames) / frames
                report.append("\(name)/\(seed) D\(r.d0.session.config.inputDelay) 끝 \(r.reference.game.tickNo) 골 \(r.reference.game.goalsL):\(r.reference.game.goalsR) "
                              + "되감기 \(s0.rollbacks + s1.rollbacks) 최대 \(max(s0.maxRollbackDepth, s1.maxRollbackDepth)) "
                              + "멈춤 \(String(format: "%.2f", stallPct))% 공 튐 최대 \(String(format: "%.1f", max(s0.maxPop, s1.maxPop)))")
                if name == "L30" {
                    #expect(stallPct < 0.5, "L30 멈춘 프레임 \(stallPct)% — 모의 0%")
                }
                if name == "L150_l10" || name == "T100" {
                    #expect(stallPct > 1, "\(name) 멈춘 프레임 \(stallPct)% — 나쁜 망인데 멈춤이 없다(W 멈춤이 안 도는가)")
                }
            }
        }
        print("[netsim] " + report.joined(separator: "\n[netsim] "))
    }

    @Test("한쪽 얼음 0.5 · 5 · 12초 × 소켓 열림 · 닫힘 — 상대는 W 만큼 가서 서고, 돌아온 뒤 끝 지문 · 사슬이 같다")
    func freezeAndSocketClose() {
        for (length, closed) in [(0.5, false), (0.5, true), (5.0, false), (5.0, true), (12.0, true)] {
            let r = SimNet.run("L60_l5", seed: 3, freeze: (device: 1, at: 8, length: length, closed: closed))
            #expect(r.bothFinished && r.fingerprintMatch && r.chainMatch, "얼음 \(length)초 닫힘 \(closed): 갈라졌다")
            let other = r.d0.session.stats
            // 멀쩡한 쪽이 실제로 기다렸다(가장 긴 멈춤 ≈ 얼음 길이 − W 0.17초 + 지연) — 얼음이 안 걸린 시험은 늘 초록이다.
            #expect(other.longestStallSeconds > length - 0.25, "얼음 \(length)초인데 상대 가장 긴 멈춤 \(other.longestStallSeconds)초")
            if length >= 5 {
                // 따라잡기 폭주 없음: 돌아온 뒤에도 프레임당 4걸음 상한 · W 안 되감기.
                #expect(other.maxRollbackDepth <= 20 && r.d1.session.stats.maxRollbackDepth <= 20)
                // 자리 비움 어림(L3 서버 식 — 4초 넘는 틈만 (틈 − 3초)): 얼은 쪽은 자기 얼음을, 멀쩡한 쪽은 상대 침묵을 센다.
                let me = r.d1.session.awaySeconds(seat: 1, now: 0)
                let peer = r.d0.session.awaySeconds(seat: 1, now: 0)
                #expect(abs(me - (length - 3)) < 1.0, "얼은 기기의 내 자리 비움 어림 \(me)초 · 얼음 \(length)초 → 약 \(length - 3)초")
                #expect(abs(peer - (length - 3)) < 1.0, "상대 기기의 자리 비움 어림 \(peer)초 · 얼음 \(length)초 → 약 \(length - 3)초")
                // 얼은 쪽이 상대를 자리 비움으로 세면 안 된다(내가 얼었던 틈은 내 몫).
                let wrongBlame = r.d1.session.awaySeconds(seat: 0, now: 0)
                #expect(wrongBlame < 0.5, "얼은 기기가 멀쩡한 상대를 \(wrongBlame)초 자리 비움으로 셌다")
            }
        }
    }

    @Test("음성 대조 — 되감기 끔 · 4걸음보다 늦은 입력 버림 · 500걸음마다 보낸 것과 다른 값: 판마다 지문이나 사슬이 반드시 갈라진다")
    func negativeControlsDiverge() {
        let controls: [(String, LockstepFaults, LockstepFaults)] = [
            ("되감기 끔", LockstepFaults(disableRollback: true), LockstepFaults(disableRollback: true)),
            ("늦은 입력 버림", LockstepFaults(dropLateBeyond: 4), LockstepFaults(dropLateBeyond: 4)),
            ("500걸음 뒤집기", LockstepFaults(flipLocalEvery: 500), .none),
        ]
        for (name, f0, f1) in controls {
            for seed in [UInt64(1), 2, 3] {
                let r = SimNet.run("L60_l5", seed: seed, maxWallSeconds: 120, faults: (f0, f1))
                let caught = !(r.fingerprintMatch && r.chainMatch) || r.d0.session.desyncTick != nil || r.d1.session.desyncTick != nil
                #expect(caught, "\(name) 씨앗 \(seed): 결함이 있는데 지문 · 사슬 · 체크포인트가 모두 같다 — 검사가 갈라짐을 못 잡는다")
                if name == "500걸음 뒤집기" {
                    // 사슬이 끝 지문보다 먼저 잡는다(골 뒤 자리 되돌림이 어긋남을 지워도) — 판 중 1초 체크포인트로 곧바로 desync.
                    #expect(r.d0.session.desyncTick != nil || r.d1.session.desyncTick != nil, "뒤집기 씨앗 \(seed): 판 중 desync 를 못 냈다")
                }
                if name == "늦은 입력 버림" {
                    #expect(r.d0.session.stats.droppedLate + r.d1.session.stats.droppedLate > 0, "버린 입력이 없다 — 대조가 안 돌았다")
                }
            }
        }
    }

    @Test("되감기 직후 확정 상태 == 기준 재생 상태(합성 == — 지문 밖 칸 · 사건까지) · 확정 골은 기준 재생의 골 걸음과 하나하나 같다")
    func confirmedStatesEqualReferenceAndGoalsOnce() {
        for (name, seed) in [("L100_l10", UInt64(4)), ("T60", 5)] {
            let r = SimNet.run(name, seed: seed, recordConfirmed: true)
            #expect(r.fingerprintMatch && r.chainMatch)
            var compared = 0
            for dev in [r.d0, r.d1] {
                for (t, st) in dev.confirmedLog {
                    guard let want = r.reference.states[t] else { continue }
                    compared += 1
                    if st != want {
                        Issue.record("\(name): 걸음 \(t) 확정 상태가 기준 재생과 다르다")
                        break
                    }
                }
                let goals = dev.confirmedEvents.filter { $0.1.contains(.goalL) || $0.1.contains(.goalR) }.map { $0.0 }
                #expect(goals == r.reference.goalTicks, "\(name): 확정 골 걸음 \(goals) · 기준 \(r.reference.goalTicks)")
            }
            #expect(compared > 500, "견준 확정 상태가 \(compared) 개뿐")
            #expect(!r.reference.goalTicks.isEmpty, "골이 없는 판 — 골 확정 검사가 공허하다")
        }
    }

    @Test("1:1 본판 규칙(60초 · 연장) 한 판 · 120Hz 화면 대 60Hz 화면 — 최종 보고 다섯 값이 같고 보내기는 화면과 무관하게 30Hz")
    func fullDuelRulesAndMixedRefresh() throws {
        let r = SimNet.run("L60_l5", seed: 7, rules: .duel, fps: (120, 60))
        #expect(r.fingerprintMatch && r.chainMatch)
        let a = try #require(r.final0.flatMap(BumpSoccerDuelReport.init))
        let b = try #require(r.final1.flatMap(BumpSoccerDuelReport.init))
        #expect(a.agrees(with: b))
        #expect(a.endTick == r.reference.game.tickNo && a.goalsL == r.reference.game.goalsL && a.goalsR == r.reference.game.goalsR)
        // 보내기 빈도: 판 시간(초) × 30 근처. 120Hz 기기가 프레임 둘에 하나로 보내면 60Hz 가 된다(검토 지적).
        let seconds = r.wallSeconds
        for dev in [r.d0, r.d1] {
            let hz = Double(dev.session.stats.framesSent) / seconds
            #expect(hz > 28 && hz < 31, "보내기 \(hz)Hz")
        }
        // 장 크기(JSON 글자): 모의 중앙 108~119B · 최대 188B 근처.
        let bytes = (r.d0.bytes + r.d1.bytes).map(Double.init)
        #expect(SimNet.percentile(bytes, 50) < 160 && (bytes.max() ?? 0) < 400, "장 크기 중앙 \(SimNet.percentile(bytes, 50))")
    }

    /// 파이썬 모의(`soccer/v2/net/netsim.py` 를 고치지 않고 import — 검토 스크래치 `scratch-lockstep-review-a7d2/py/depth_ref.py`)로
    /// 같은 조건 · 같은 값(D4 · De8 · W20 · 30Hz, 자동 D 없음) 6판씩 잰 되감기 깊이(가까운 순위)와 멈춘 프레임. 파이썬은 사람 대역이
    /// 원형 컴퓨터라 판 내용은 다르다 — 깊이는 망 지연 · D · 보내기 간격이 정하므로 분포가 같아야 한다.
    static let pythonDepth: [(cond: String, p50: Int64, p95: Int64, stall: ClosedRange<Double>)] = [
        ("L30", 2, 5, 0...0.5),          // 파이썬 p50 2 · p95 5 · 최대 8 · 멈춤 0.0%
        ("L60_l5", 6, 10, 0...1),        // 6 · 10 · 18 · 0.01%
        ("L100_l10", 12, 18, 1...10),    // 12 · 18 · 20 · 4.42%
        ("T60", 7, 18, 5...25),          // 7 · 18 · 20 · 12.57%
    ]

    @Test("파이썬 모의와 같은 조건 · 같은 값 — 되감기 깊이 p50(±1) · p95(±2) · 최대 ≤ W · 멈춘 프레임 범위가 파이썬 기준과 같다")
    func rollbackDepthsMatchPythonSimulator() {
        var report: [String] = []
        for ref in Self.pythonDepth {
            var stats = LockstepStats()
            var frames = 0
            var stalls = 0
            for seed in UInt64(11)...16 {   // 파이썬과 같은 판 수(6) — Swift 대역 판이 짧아 되감기 수는 파이썬보다 적다
                let r = SimNet.run(ref.cond, seed: seed)
                #expect(r.fingerprintMatch && r.chainMatch, "\(ref.cond) 씨앗 \(seed): 갈라졌다")
                for s in [r.d0.session.stats, r.d1.session.stats] {
                    for (d, c) in s.rollbackDepthCounts.enumerated() {
                        if d >= stats.rollbackDepthCounts.count {
                            stats.rollbackDepthCounts += Array(repeating: 0, count: d - stats.rollbackDepthCounts.count + 1)
                        }
                        stats.rollbackDepthCounts[d] += c
                    }
                    stats.maxRollbackDepth = max(stats.maxRollbackDepth, s.maxRollbackDepth)
                    frames += s.frames
                    stalls += s.stallFrames
                }
            }
            let n = stats.rollbackDepthCounts.reduce(0, +)
            let p50 = stats.rollbackDepthPercentile(50) ?? -1
            let p95 = stats.rollbackDepthPercentile(95) ?? -1
            let stallPct = 100 * Double(stalls) / Double(max(frames, 1))
            report.append("\(ref.cond) 되감기 \(n) p50 \(p50)(파이썬 \(ref.p50)) p95 \(p95)(파이썬 \(ref.p95)) 최대 \(stats.maxRollbackDepth) 멈춤 \(String(format: "%.2f", stallPct))%")
            #expect(n > 500, "\(ref.cond): 되감기 \(n) 번 — 분포를 견주기에 적다")
            #expect(abs(p50 - ref.p50) <= 1, "\(ref.cond): 깊이 p50 \(p50) · 파이썬 \(ref.p50)")
            #expect(abs(p95 - ref.p95) <= 2, "\(ref.cond): 깊이 p95 \(p95) · 파이썬 \(ref.p95)")
            #expect(stats.maxRollbackDepth <= 20, "\(ref.cond): 최대 깊이 \(stats.maxRollbackDepth) > W")
            #expect(ref.stall.contains(stallPct), "\(ref.cond): 멈춘 프레임 \(stallPct)% · 파이썬 범위 \(ref.stall)")
        }
        print("[netsim-depth] " + report.joined(separator: "\n[netsim-depth] "))
    }

    @Test("사람 대역이 사람처럼 바꾼다(입력 바뀜 초당 3~30) — 대역이 가만히 있으면 되감기 시험이 공허하다")
    func proxyChangesInputsLikeAPerson() {
        let r = SimNet.run("L30", seed: 9)
        for dev in [r.d0, r.d1] {
            let perSecond = Double(dev.proxy.changes) / (Double(r.reference.game.tickNo) / 120)
            #expect(perSecond > 3 && perSecond < 30, "입력 바뀜 \(perSecond)/초")
        }
        #expect(r.reference.game.goalsL + r.reference.game.goalsR > 0, "대역끼리 골이 하나도 없다")
    }
}
