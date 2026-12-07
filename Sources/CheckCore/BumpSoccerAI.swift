// MARK: - 아잉 박치기 축구 — 컴퓨터 상대(연습 전용, 결정적)
//
// 설계서 `soccer/SPEC-v0.1.md` §6 · 원형 `proto_engine.py` `AI.decide` 그대로다. 1:1 에서는 부르지 않는다(물리에 난수 없음).
// · 컴퓨터는 사람과 같은 입력(왼 · 오 · 점프 · 차기)만 낸다. 다른 것은 속도 비율(≤ 100%)과 판단뿐.
// · 판단은 판 안 값(`hist` · 목표 · 흔들림 · 난수 상태)만 쓴다 → 같은 씨앗 + 같은 입력 = 같은 판.
// · 오른쪽 기준으로 생각하고 왼쪽 자리면 x' = 292pt − x, vx' = −vx 로 뒤집은 뒤 출력 왼/오를 바꾼다.
// · **난수를 굴리는 순서와 조건이 결정성의 일부다**: 조건이 참일 때만 굴린다(왼쪽부터 단락 평가).
//   순서 = 흔들림(닿음 번호가 바뀐 생각 걸음에만) → 쫓기(셋째 갈래일 때만) → 점프 → 골키퍼 점프 → 차기.
// · 예측은 엔진의 공 환경 함수(`BumpSoccerGame.ballEnvironment`)를 **그대로** 부른다.
// · E3(12-07): 단계 9 · 10(연습 '어려움')은 원형 판단 대신 **앞날 계획**(`decidePlan`)을 쓴다 — 원형 판단은 늦게 본 공 자리를
//   그대로 믿어 뒤에서 오는 공을 제 골로 밀어 넣었다(렌더용 단순 봇에게 5:2). 계획은 같은 늦은 공을 늦은 만큼 앞으로 굴려
//   지금 자리를 어림하고, 그 앞날로 머리 받기 · 차기를 정한다. 단계 1~8 은 원형 그대로. 참조 `scratch-core-fix-*/py/ref03.py` `AI03`.
//   계획의 난수 순서 = 흔들림(닿음 번호가 바뀐 생각 걸음에만) → 점프(머리로 받을 때만) → 차기(차기 자리에 들 때만). 쫓기 난수는 없다.
// · K2(12-07 제품 결정 — '어려움'은 어떤 시험 봇에게도 '보통'보다 쉬우면 안 된다): 계획의 '우리 진영 · 다가오는 공' 맞받기 자리를
//   내려앉는 x 보다 10pt → 19pt 뒤(`planMeet`)로. 10pt 면 공이 몸 뒤쪽(우리 골 쪽)에 닿아 사람 흉내 봇이 '보통'보다 어려움을 더 자주
//   이겼다(2,000판 × 씨앗 셋: 보통 81 · 84 · 86‰ 대 어려움 107 · 100 · 110‰). 19pt 면 공이 몸 앞에 떨어져 맞받기가 앞으로 간다 —
//   시험 봇 열세 꼴 모두 어려움 ≤ 보통(사람 흉내 18 · 20 · 26‰). 15pt 는 점프 잦은 변형에서 어긋나고 16pt 는 빠듯해 고른 값이 17~22pt
//   고원 가운데다. 참조 `scratch-core-k2-*/py/ref04.py`.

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

    // MARK: 앞날 계획(E3 — 단계 9 · 10)
    /// 이 단계부터 계획을 쓴다.
    package static let planFrom: Int64 = 9
    /// 계획 간격(걸음).
    package static let planThink: Int64 = 4
    /// 상대 진영 공일 때 서는 자리(오른쪽 기준 180pt — 원형 224pt 보다 앞).
    package static let planGuard: Int64 = 180 * 256
    /// 지금 뛰면 몇 걸음 안에 머리로 받나 · 머리 받기로 치는 공 높이(몸 중심 위 6pt 넘게).
    package static let planHeadTicks: Int64 = 44
    package static let planHeadDY: Int64 = 6 * 256
    /// 지금 차면 몇 걸음 안에 차기 자리에 드나.
    package static let planKickTicks: Int64 = 8
    /// 우리 진영 · 다가오는 공일 때 서는 자리 = 내려앉는 x + 19pt(K2 — 원형 판단은 10pt). 공이 몸 앞에 떨어진다.
    package static let planMeet: Int64 = 19 * 256
    /// 우리 골 쪽 바로 뒤(−4pt ~ 36pt) 낮은 공(y < 40pt)을 밀어 넣지 않게 뛰어넘기.
    package static let hopBehindLow: Int64 = -4 * 256
    package static let hopBehindHigh: Int64 = 36 * 256
    package static let hopBallY: Int64 = 40 * 256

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
        if ai.rung >= BumpSoccerAI.planFrom {
            if tickNo % BumpSoccerAI.planThink == 0 {
                (jump, kick) = decidePlan(side: side, ai: &ai, rule: rule)
            }
        } else if tickNo % rule.think == 0 {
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

extension BumpSoccerGame {
    /// E3 앞날 계획(오른쪽 기준). 목표를 고치고 (점프, 차기)를 돌려준다. 걸음마다 한 번만 부른다(`planThink` 간격).
    mutating func decidePlan(side: Int, ai: inout BumpSoccerAI, rule: BumpSoccerAI.Rung) -> (jump: Bool, kick: Bool) {
        typealias K = BumpSoccerConst
        typealias A = BumpSoccerAI
        let me = side == 0 ? bodyL : bodyR
        let mx = side == 1 ? me.x : K.fieldW - me.x
        let mvx = side == 1 ? me.vx : -me.vx
        let slot = Int(K.floorMod(tickNo - rule.react, Int64(Self.histSlots))) * 4
        var ball = BumpSoccerBall(x: hist[slot], y: hist[slot + 1], vx: hist[slot + 2], vy: hist[slot + 3])
        if side == 0 {
            ball.x = K.fieldW - ball.x
            ball.vx = -ball.vx
        }
        // 늦게 본 공을 늦은 만큼 굴려 '지금' 을 어림한다.
        for _ in 0..<rule.react { Self.ballEnvironment(&ball) }
        let now = ball
        // 앞날 90걸음 한 번에: 내려앉는 x · 뛰면 머리로 받나(그 전에 서 있어도 몸에 닿나) · 차면 차기 자리에 드나.
        let rs = K.bodyR + K.ballR
        let kr = K.kickR + K.ballR
        var landX: Int64 = -1
        var headLive = me.grounded
        var headHit = false
        var plainHit = false
        var hx = mx
        var hy = me.y
        var hvy = K.jumpV
        var zx = mx - K.kickOffX
        let zy = me.y + K.kickOffY
        var kickHit = false
        for k in 1...A.landHorizon {
            Self.ballEnvironment(&ball)
            if landX < 0 && ball.vy < 0 && ball.y <= A.headY { landX = ball.x }
            if headLive && k <= A.planHeadTicks {
                hvy -= K.bodyGravity
                hy += hvy
                if hy < K.bodyR {
                    headLive = false
                } else {
                    hx = K.clamp(hx + mvx, K.xMin, K.xMax)
                    let dx = ball.x - hx
                    let dy = ball.y - hy
                    if dx * dx + dy * dy < rs * rs && dy > A.planHeadDY {
                        headHit = true
                        headLive = false
                    } else {
                        let ey = ball.y - me.y
                        if dx * dx + ey * ey < rs * rs { plainHit = true }
                    }
                }
            }
            if !kickHit && k <= A.planKickTicks {
                zx = K.clamp(zx + mvx, K.xMin - K.kickOffX, K.xMax - K.kickOffX)
                let ax = ball.x - zx
                let ay = ball.y - zy
                if ax * ax + ay * ay <= kr * kr { kickHit = true }
            }
        }
        if landX < 0 { landX = ball.x }
        if touchSerial != ai.seenSerial {
            ai.seenSerial = touchSerial
            ai.err = (rng.roll(2 * rule.aimPt + 1) - rule.aimPt) * K.unit
        }
        let lx = landX + ai.err
        var t: Int64
        if lx >= mx - K.pt(6) {
            t = lx + K.pt(14)                   // 내 뒤(우리 골 쪽)로 → 돌아가 막기
        } else if lx > K.pt(146) || now.vx > 0 {
            t = lx + A.planMeet                 // 우리 진영 · 다가오는 공 → 공이 몸 앞에 떨어지게 서서 맞받기(K2)
        } else {
            t = A.planGuard                     // 상대 진영 공 → 앞자리에서 기다림
        }
        ai.target = K.clamp(t, K.xMin, K.xMax)
        var jump = headHit && !plainHit && rng.roll(1000) < rule.jumpPm
        if !jump && me.grounded {
            let behind = now.x - mx
            if A.hopBehindLow < behind && behind < A.hopBehindHigh && now.y < A.hopBallY && ai.target > mx + K.pt(4) {
                jump = true
            }
        }
        let kick = kickHit && rng.roll(1000) < rule.kickPm
        return (jump, kick)
    }
}
