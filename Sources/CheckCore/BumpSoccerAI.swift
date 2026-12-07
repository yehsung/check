// MARK: - 아잉 박치기 축구 — 컴퓨터 상대(연습 전용, 결정적)
//
// 설계서 `soccer/SPEC-v0.1.md` §6 · 원형 `proto_engine.py` `AI.decide` 그대로다. 1:1 에서는 부르지 않는다(물리에 난수 없음).
// · 컴퓨터는 사람과 같은 입력(왼 · 오 · 점프 · 차기)만 낸다. 다른 것은 속도 비율(≤ 100%)과 판단뿐.
// · 판단은 판 안 값(`hist` · 목표 · 흔들림 · 난수 상태)만 쓴다 → 같은 씨앗 + 같은 입력 = 같은 판.
// · 오른쪽 기준으로 생각하고 왼쪽 자리면 x' = 292pt − x, vx' = −vx 로 뒤집은 뒤 출력 왼/오를 바꾼다.
// · **난수를 굴리는 순서와 조건이 결정성의 일부다**: 조건이 참일 때만 굴린다(왼쪽부터 단락 평가).
//   순서 = 흔들림(닿음 번호가 바뀐 생각 걸음에만) → 쫓기(셋째 갈래일 때만) → 점프 → 골키퍼 점프 → 차기.
// · 예측은 엔진의 공 환경 함수(`BumpSoccerGame.ballEnvironment`)를 **그대로** 부른다.

/// 연습 세기 셋 → 단계표 2 · 5 · 9(RULES §3).
package enum BumpSoccerPracticeLevel: String, CaseIterable, Sendable {
    case easy
    case normal
    case hard

    package var rung: Int {
        switch self {
        case .easy: return 2
        case .normal: return 5
        case .hard: return 9
        }
    }
}

/// 컴퓨터 한 자리의 상태(판 안 값). `rung` 0 = 사람 자리(꺼짐).
package struct BumpSoccerAI: Equatable, Hashable, Sendable {
    /// 단계 1…10(판 설정 — 상태 칸 아님). 0 = 꺼짐.
    package let rung: Int64
    /// 조준 흔들림(u) — 닿음 번호가 바뀐 생각 걸음에 새로 굴린다.
    package var err: Int64 = 0
    /// 마지막으로 본 닿음 번호(−1 = 아직 없음).
    package var seenSerial: Int64 = -1
    /// 가려는 x(u). −1 = 아직 생각 안 함.
    package var target: Int64 = -1

    package init(rung: Int64) { self.rung = rung }

    /// 단계표 한 줄(설계서 v0.1 §6.2).
    package struct Rung: Equatable, Sendable {
        /// 반응 늦음(걸음) — `hist[(걸음 − react) mod 64]` 를 본다.
        package let react: Int64
        /// 생각 간격(걸음).
        package let think: Int64
        package let speedPct: Int64
        /// 점프 ‰ · 차기 ‰.
        package let jumpPm: Int64
        package let kickPm: Int64
        /// 조준 흔들림(pt).
        package let aimPt: Int64
        /// 상대 진영 공 쫓기 ‰.
        package let pressPm: Int64
    }

    package static let table: [Rung] = [
        Rung(react: 40, think: 16, speedPct: 60, jumpPm: 250, kickPm: 300, aimPt: 40, pressPm: 200),
        Rung(react: 34, think: 14, speedPct: 66, jumpPm: 330, kickPm: 380, aimPt: 34, pressPm: 260),
        Rung(react: 30, think: 12, speedPct: 71, jumpPm: 410, kickPm: 460, aimPt: 29, pressPm: 320),
        Rung(react: 26, think: 11, speedPct: 76, jumpPm: 490, kickPm: 540, aimPt: 24, pressPm: 380),
        Rung(react: 23, think: 10, speedPct: 80, jumpPm: 560, kickPm: 610, aimPt: 20, pressPm: 440),
        Rung(react: 20, think: 9, speedPct: 84, jumpPm: 630, kickPm: 680, aimPt: 16, pressPm: 500),
        Rung(react: 17, think: 8, speedPct: 88, jumpPm: 700, kickPm: 740, aimPt: 13, pressPm: 560),
        Rung(react: 15, think: 8, speedPct: 92, jumpPm: 760, kickPm: 800, aimPt: 10, pressPm: 620),
        Rung(react: 13, think: 7, speedPct: 96, jumpPm: 820, kickPm: 850, aimPt: 8, pressPm: 680),
        Rung(react: 11, think: 6, speedPct: 100, jumpPm: 880, kickPm: 900, aimPt: 6, pressPm: 740),
    ]

    // MARK: 판단 상수(pt 는 u 로)
    /// 상대 진영 공일 때 돌아가 서는 자리(오른쪽 기준 224pt).
    package static let home: Int64 = 224 * 256
    /// 골키퍼 판단: 우리 골로 오는 빠른 공(vx > 200u, 오른쪽 기준).
    package static let keepVX: Int64 = 200
    package static let keepLow: Int64 = 40 * 256
    package static let keepHigh: Int64 = 108 * 256
    package static let keepTicks: Int64 = 26
    /// 예측 깊이 · 머리 높이.
    package static let landHorizon: Int64 = 90
    package static let headY: Int64 = 44 * 256
    package static let crossHorizon: Int64 = 60

    /// 공만 굴려 '내려오며 y ≤ 44pt' 첫 x 와 걸음. 없으면 90걸음째 x.
    package static func predictLand(_ start: BumpSoccerBall) -> (x: Int64, ticks: Int64) {
        var b = start
        for k in 1...landHorizon {
            BumpSoccerGame.ballEnvironment(&b)
            if b.vy < 0 && b.y <= headY { return (b.x, k) }
        }
        return (b.x, landHorizon)
    }

    /// 공만 굴려 x 선을 넘는 첫 걸음의 y. 60걸음 안에 못 넘으면 nil.
    package static func predictCross(_ start: BumpSoccerBall, xLine: Int64) -> (y: Int64, ticks: Int64)? {
        var b = start
        for k in 1...crossHorizon {
            BumpSoccerGame.ballEnvironment(&b)
            if b.x >= xLine { return (b.y, k) }
        }
        return nil
    }
}

extension BumpSoccerGame {
    /// 컴퓨터 자리(`side` 0 L · 1 R)의 이번 걸음 입력. 난수 · 흔들림 · 목표를 고친다.
    mutating func decideAI(side: Int) -> BumpSoccerInput {
        typealias K = BumpSoccerConst
        var ai = side == 0 ? aiL : aiR
        let rule = BumpSoccerAI.table[Int(ai.rung) - 1]
        let me = side == 0 ? bodyL : bodyR
        // 오른쪽 기준 좌표.
        let mx = side == 1 ? me.x : K.fieldW - me.x
        var jump = false
        var kick = false
        if tickNo % rule.think == 0 {
            let slot = Int(K.floorMod(tickNo - rule.react, Int64(Self.histSlots))) * 4
            var hx = hist[slot]
            let hy = hist[slot + 1]
            var hvx = hist[slot + 2]
            let hvy = hist[slot + 3]
            if side == 0 {
                hx = K.fieldW - hx
                hvx = -hvx
            }
            let seen = BumpSoccerBall(x: hx, y: hy, vx: hvx, vy: hvy)
            var lx = BumpSoccerAI.predictLand(seen).x
            if touchSerial != ai.seenSerial {
                ai.seenSerial = touchSerial
                ai.err = (rng.roll(2 * rule.aimPt + 1) - rule.aimPt) * K.unit
            }
            lx += ai.err
            var t: Int64
            if lx >= mx - K.pt(6) {
                t = lx + K.pt(14)                   // 공이 내 뒤(우리 골 쪽)로 → 돌아가 막기
            } else if lx > K.pt(146) || hvx > 0 {
                t = lx + K.pt(10)                   // 우리 진영 · 다가오는 공 → 앞으로 맞받기
            } else {
                t = rng.roll(1000) < rule.pressPm ? lx + K.pt(12) : BumpSoccerAI.home
            }
            let keeper = hvx > BumpSoccerAI.keepVX && hx < mx
            if keeper { t = max(min(t, mx + K.pt(24)), mx - K.pt(10)) }
            ai.target = K.clamp(t, K.xMin, K.xMax)
            // 점프: 보이는 공이 머리 위로 지나갈 때 · 아니면 골키퍼 점프.
            let ddx = hx - mx
            let ddy = hy - me.y
            if me.grounded && -K.pt(30) <= ddx && ddx <= K.pt(40) && K.pt(20) <= ddy && ddy <= K.pt(80)
                && rng.roll(1000) < rule.jumpPm {
                jump = true
            } else if keeper && me.grounded {
                if let cross = BumpSoccerAI.predictCross(seen, xLine: mx - K.bodyR - K.ballR),
                   BumpSoccerAI.keepLow <= cross.y && cross.y <= BumpSoccerAI.keepHigh && cross.ticks <= BumpSoccerAI.keepTicks,
                   rng.roll(1000) < rule.jumpPm {
                    jump = true
                }
            }
            // 차기: 보이는 공이 차기 자리 가까이.
            let zx = mx - K.kickOffX
            let zy = me.y + K.kickOffY
            let kx = hx - zx
            let ky = hy - zy
            let reach = K.kickR + K.ballR + K.pt(4)
            if kx * kx + ky * ky <= reach * reach && rng.roll(1000) < rule.kickPm {
                kick = true
            }
        }
        var l = false
        var r = false
        if ai.target >= 0 {
            if ai.target < mx - K.pt(4) {
                l = true
            } else if ai.target > mx + K.pt(4) {
                r = true
            }
        }
        if side == 0 { swap(&l, &r) }
        if side == 0 { aiL = ai } else { aiR = ai }
        return BumpSoccerInput(left: l, right: r, jump: jump, kick: kick)
    }
}
