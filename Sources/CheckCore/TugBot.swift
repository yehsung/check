import Foundation

// 아잉 줄다리기 연습판 컴퓨터(대표 #d_xuZ8pQuBpRUh ④ "컴퓨터와 연습 · 세기 셋") — 서버 없음 · 전적 · 루비 없음.
// 박자마다 확률로 누르고, 어긋남은 정규분포(박스-뮬러)로 흩는다. 씨앗 난수라 같은 씨앗이면 같은 판(시험이 잰다).

package nonisolated enum TugBotLevel: String, CaseIterable, Sendable, Equatable {
    case easy, normal, hard

    /// 박자를 누를 확률 · 어긋남 표준편차(ms) · 한 번 더 누를(미끄러질) 확률.
    package var hitChance: Double { switch self { case .easy: 0.72; case .normal: 0.86; case .hard: 0.95 } }
    package var spreadMs: Double { switch self { case .easy: 125; case .normal: 80; case .hard: 45 } }
    package var slipChance: Double { switch self { case .easy: 0.10; case .normal: 0.05; case .hard: 0.02 } }
}

/// 작은 씨앗 난수(SplitMix64) — 기기 · 판 번호와 무관하게 같은 씨앗이면 같은 수열.
package nonisolated struct TugRandom: Sendable, Equatable {
    private var state: UInt64

    package init(seed: UInt64) { state = seed }

    package mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// [0, 1).
    package mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    package mutating func gaussian() -> Double {
        let u1 = max(unit(), 1e-12)
        let u2 = unit()
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }
}

package nonisolated enum TugBot {
    /// 한 판 내내 누를 시각(판 시작 기준 ms, 오름차순). 각 누름은 제 박자 창 안에 머문다.
    package static func presses(level: TugBotLevel, seed: UInt64) -> [Int] {
        var rng = TugRandom(seed: seed)
        var out: [Int] = []
        for k in 0..<TugRules.beats {
            let low = TugRules.bound(k - 1) + 1
            let high = TugRules.bound(k)
            let t = TugRules.beatTimes[k]
            if rng.unit() < level.hitChance {
                let off = Int((rng.gaussian() * level.spreadMs).rounded())
                out.append(min(high, max(low, t + off)))
                if rng.unit() < level.slipChance {
                    let extra = Int((rng.gaussian() * 150).rounded())
                    out.append(min(high, max(low, t + extra)))
                }
            }
        }
        return out.sorted()
    }
}
