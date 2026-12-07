// 원본: Sources/CheckCore/BumpSoccerAI.swift @ fbf6b878(feat/bump-soccer-1206 — K2: planMeet 19pt)
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

/*
 * 컴퓨터 상대(연습 전용, 결정적). 1:1 에서는 부르지 않는다(물리에 난수 없음).
 * · 컴퓨터는 사람과 같은 입력(왼 · 오 · 점프 · 차기)만 낸다. 다른 것은 속도 비율(≤ 100%)과 판단뿐.
 * · 오른쪽 기준으로 생각하고 왼쪽 자리면 x' = 292pt − x, vx' = −vx 로 뒤집은 뒤 출력 왼/오를 바꾼다.
 * · 난수를 굴리는 순서와 조건이 결정성의 일부다: 조건이 참일 때만 굴린다(왼쪽부터 단락 평가 — Kotlin `&&` 도 같다).
 *   순서 = 흔들림(닿음 번호가 바뀐 생각 걸음에만) → 쫓기(셋째 갈래일 때만) → 점프 → 골키퍼 점프 → 차기.
 * · E3: 단계 9 · 10(연습 '어려움')은 앞날 계획([decidePlan]). 난수 순서 = 흔들림 → 점프(머리로 받을 때만) → 차기(차기 자리에 들 때만).
 * · K2(12-07): 계획의 '우리 진영 · 다가오는 공' 맞받기 자리 = 내려앉는 x + 19pt([BumpSoccerAI.planMeet]).
 */

/** 연습 세기 셋 → 단계표 2 · 5 · 9. */
enum class BumpSoccerPracticeLevel(val rawValue: String, val rung: Int) {
    easy("easy", 2), normal("normal", 5), hard("hard", 9);

    companion object {
        fun of(raw: String?): BumpSoccerPracticeLevel? = entries.firstOrNull { it.rawValue == raw }
    }
}

/** 컴퓨터 한 자리의 상태(판 안 값). `rung` 0 = 사람 자리(꺼짐). */
class BumpSoccerAI(val rung: Long) {
    var err: Long = 0
    var seenSerial: Long = -1
    var target: Long = -1

    fun copy(): BumpSoccerAI = BumpSoccerAI(rung).also { it.err = err; it.seenSerial = seenSerial; it.target = target }

    override fun equals(other: Any?): Boolean =
        other is BumpSoccerAI && rung == other.rung && err == other.err && seenSerial == other.seenSerial && target == other.target

    override fun hashCode(): Int = ((rung * 31 + err) * 31 + target).hashCode()

    /** 단계표 한 줄(설계서 v0.1 §6.2). */
    data class Rung(val react: Long, val think: Long, val speedPct: Long, val jumpPm: Long, val kickPm: Long, val aimPt: Long, val pressPm: Long)

    class Land(val x: Long, val ticks: Long)

    class Cross(val y: Long, val ticks: Long)

    companion object {
        val table: List<Rung> = listOf(
            Rung(40, 16, 60, 250, 300, 40, 200),
            Rung(34, 14, 66, 330, 380, 34, 260),
            Rung(30, 12, 71, 410, 460, 29, 320),
            Rung(26, 11, 76, 490, 540, 24, 380),
            Rung(23, 10, 80, 560, 610, 20, 440),
            Rung(20, 9, 84, 630, 680, 16, 500),
            Rung(17, 8, 88, 700, 740, 13, 560),
            Rung(15, 8, 92, 760, 800, 10, 620),
            Rung(13, 7, 96, 820, 850, 8, 680),
            Rung(11, 6, 100, 880, 900, 6, 740),
        )

        const val home: Long = 224L * 256
        const val keepVX: Long = 200L
        const val keepLow: Long = 40L * 256
        const val keepHigh: Long = 108L * 256
        const val keepTicks: Long = 26L
        const val landHorizon: Long = 90L
        const val headY: Long = 44L * 256
        const val crossHorizon: Long = 60L

        const val planFrom: Long = 9L
        const val planThink: Long = 4L
        const val planGuard: Long = 180L * 256
        const val planHeadTicks: Long = 44L
        const val planHeadDY: Long = 6L * 256
        const val planKickTicks: Long = 8L
        /** K2 — 원형 판단은 10pt. */
        const val planMeet: Long = 19L * 256
        const val hopBehindLow: Long = -4L * 256
        const val hopBehindHigh: Long = 36L * 256
        const val hopBallY: Long = 40L * 256

        /** 공만 굴려 '내려오며 y ≤ 44pt' 첫 x 와 걸음. 없으면 90걸음째 x. */
        fun predictLand(start: BumpSoccerBall): Land {
            val b = start.copy()
            for (k in 1..landHorizon) {
                BumpSoccerGame.ballEnvironment(b)
                if (b.vy < 0 && b.y <= headY) return Land(b.x, k)
            }
            return Land(b.x, landHorizon)
        }

        /** 공만 굴려 x 선을 넘는 첫 걸음의 y. 60걸음 안에 못 넘으면 null. */
        fun predictCross(start: BumpSoccerBall, xLine: Long): Cross? {
            val b = start.copy()
            for (k in 1..crossHorizon) {
                BumpSoccerGame.ballEnvironment(b)
                if (b.x >= xLine) return Cross(b.y, k)
            }
            return null
        }
    }
}

/** 컴퓨터 자리(`side` 0 L · 1 R)의 이번 걸음 입력. 난수 · 흔들림 · 목표를 고친다. */
internal fun BumpSoccerGame.decideAI(side: Int): BumpSoccerInput {
    val k = BumpSoccerConst
    val ai = if (side == 0) aiL else aiR
    val rule = BumpSoccerAI.table[(ai.rung - 1).toInt()]
    val me = if (side == 0) bodyL else bodyR
    val mx = if (side == 1) me.x else k.fieldW - me.x
    var jump = false
    var kick = false
    if (ai.rung >= BumpSoccerAI.planFrom) {
        if (tickNo % BumpSoccerAI.planThink == 0L) {
            val plan = decidePlan(side, ai, rule)
            jump = plan and 1 != 0
            kick = plan and 2 != 0
        }
    } else if (tickNo % rule.think == 0L) {
        val slot = k.floorMod(tickNo - rule.react, BumpSoccerGame.HIST_SLOTS.toLong()).toInt() * 4
        var hx = hist[slot]
        val hy = hist[slot + 1]
        var hvx = hist[slot + 2]
        val hvy = hist[slot + 3]
        if (side == 0) {
            hx = k.fieldW - hx
            hvx = -hvx
        }
        val seen = BumpSoccerBall(hx, hy, hvx, hvy)
        var lx = BumpSoccerAI.predictLand(seen).x
        if (touchSerial != ai.seenSerial) {
            ai.seenSerial = touchSerial
            ai.err = (rng.roll(2 * rule.aimPt + 1) - rule.aimPt) * k.unit
        }
        lx += ai.err
        var t: Long = if (lx >= mx - k.pt(6)) {
            lx + k.pt(14)                   // 공이 내 뒤(우리 골 쪽)로 → 돌아가 막기
        } else if (lx > k.pt(146) || hvx > 0) {
            lx + k.pt(10)                   // 우리 진영 · 다가오는 공 → 앞으로 맞받기
        } else {
            if (rng.roll(1000) < rule.pressPm) lx + k.pt(12) else BumpSoccerAI.home
        }
        val keeper = hvx > BumpSoccerAI.keepVX && hx < mx
        if (keeper) t = maxOf(minOf(t, mx + k.pt(24)), mx - k.pt(10))
        ai.target = k.clamp(t, k.xMin, k.xMax)
        // 점프: 보이는 공이 머리 위로 지나갈 때 · 아니면 골키퍼 점프.
        val ddx = hx - mx
        val ddy = hy - me.y
        if (me.grounded && -k.pt(30) <= ddx && ddx <= k.pt(40) && k.pt(20) <= ddy && ddy <= k.pt(80) &&
            rng.roll(1000) < rule.jumpPm
        ) {
            jump = true
        } else if (keeper && me.grounded) {
            val cross = BumpSoccerAI.predictCross(seen, mx - k.bodyR - k.ballR)
            if (cross != null && BumpSoccerAI.keepLow <= cross.y && cross.y <= BumpSoccerAI.keepHigh &&
                cross.ticks <= BumpSoccerAI.keepTicks && rng.roll(1000) < rule.jumpPm
            ) {
                jump = true
            }
        }
        // 차기: 보이는 공이 차기 자리 가까이.
        val zx = mx - k.kickOffX
        val zy = me.y + k.kickOffY
        val kx = hx - zx
        val ky = hy - zy
        val reach = k.kickR + k.ballR + k.pt(4)
        if (kx * kx + ky * ky <= reach * reach && rng.roll(1000) < rule.kickPm) {
            kick = true
        }
    }
    var l = false
    var r = false
    if (ai.target >= 0) {
        if (ai.target < mx - k.pt(4)) {
            l = true
        } else if (ai.target > mx + k.pt(4)) {
            r = true
        }
    }
    if (side == 0) {
        val s = l
        l = r
        r = s
    }
    return BumpSoccerInput(left = l, right = r, jump = jump, kick = kick)
}

/** E3 앞날 계획(오른쪽 기준). 목표를 고치고 (점프 1 · 차기 2) 비트를 돌려준다. */
internal fun BumpSoccerGame.decidePlan(side: Int, ai: BumpSoccerAI, rule: BumpSoccerAI.Rung): Int {
    val k = BumpSoccerConst
    val a = BumpSoccerAI
    val me = if (side == 0) bodyL else bodyR
    val mx = if (side == 1) me.x else k.fieldW - me.x
    val mvx = if (side == 1) me.vx else -me.vx
    val slot = k.floorMod(tickNo - rule.react, BumpSoccerGame.HIST_SLOTS.toLong()).toInt() * 4
    val ball = BumpSoccerBall(hist[slot], hist[slot + 1], hist[slot + 2], hist[slot + 3])
    if (side == 0) {
        ball.x = k.fieldW - ball.x
        ball.vx = -ball.vx
    }
    // 늦게 본 공을 늦은 만큼 굴려 '지금' 을 어림한다.
    for (i in 0 until rule.react) BumpSoccerGame.ballEnvironment(ball)
    val now = ball.copy()
    val rs = k.bodyR + k.ballR
    val kr = k.kickR + k.ballR
    var landX = -1L
    var headLive = me.grounded
    var headHit = false
    var plainHit = false
    var hx = mx
    var hy = me.y
    var hvy = k.jumpV
    var zx = mx - k.kickOffX
    val zy = me.y + k.kickOffY
    var kickHit = false
    for (step in 1..a.landHorizon) {
        BumpSoccerGame.ballEnvironment(ball)
        if (landX < 0 && ball.vy < 0 && ball.y <= a.headY) landX = ball.x
        if (headLive && step <= a.planHeadTicks) {
            hvy -= k.bodyGravity
            hy += hvy
            if (hy < k.bodyR) {
                headLive = false
            } else {
                hx = k.clamp(hx + mvx, k.xMin, k.xMax)
                val dx = ball.x - hx
                val dy = ball.y - hy
                if (dx * dx + dy * dy < rs * rs && dy > a.planHeadDY) {
                    headHit = true
                    headLive = false
                } else {
                    val ey = ball.y - me.y
                    if (dx * dx + ey * ey < rs * rs) plainHit = true
                }
            }
        }
        if (!kickHit && step <= a.planKickTicks) {
            zx = k.clamp(zx + mvx, k.xMin - k.kickOffX, k.xMax - k.kickOffX)
            val ax = ball.x - zx
            val ay = ball.y - zy
            if (ax * ax + ay * ay <= kr * kr) kickHit = true
        }
    }
    if (landX < 0) landX = ball.x
    if (touchSerial != ai.seenSerial) {
        ai.seenSerial = touchSerial
        ai.err = (rng.roll(2 * rule.aimPt + 1) - rule.aimPt) * k.unit
    }
    val lx = landX + ai.err
    val t: Long = if (lx >= mx - k.pt(6)) {
        lx + k.pt(14)                   // 내 뒤(우리 골 쪽)로 → 돌아가 막기
    } else if (lx > k.pt(146) || now.vx > 0) {
        lx + a.planMeet                 // 우리 진영 · 다가오는 공 → 공이 몸 앞에 떨어지게 서서 맞받기(K2)
    } else {
        a.planGuard                     // 상대 진영 공 → 앞자리에서 기다림
    }
    ai.target = k.clamp(t, k.xMin, k.xMax)
    var jump = headHit && !plainHit && rng.roll(1000) < rule.jumpPm
    if (!jump && me.grounded) {
        val behind = now.x - mx
        if (a.hopBehindLow < behind && behind < a.hopBehindHigh && now.y < a.hopBallY && ai.target > mx + k.pt(4)) {
            jump = true
        }
    }
    val kick = kickHit && rng.roll(1000) < rule.kickPm
    return (if (jump) 1 else 0) or (if (kick) 2 else 0)
}
