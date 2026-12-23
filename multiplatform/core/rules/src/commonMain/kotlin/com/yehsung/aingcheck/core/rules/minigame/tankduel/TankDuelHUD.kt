// 원본: Sources/CheckCore/TankDuelHUD.swift · TankDuelPicture.swift(screenView) @ games/tank-duel-3dev-1218
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankFx

/*
 * 아잉 탱크 1:1 — 판 화면 위 띠 한 장(정보 덜기 규칙 #r_eoxzJ: '나 2 : 3 상대' · 남은 시간 · 연장 표시뿐).
 * 엔진에서 화면에 보이는 값만 뽑은 값. 포탄 남은 수 · 지뢰는 내 탱크 옆 작은 점 둘로만 그린다.
 */
data class TankDuelHUD(
    val phase: TankDuelPhase,
    val mySlot: Int,
    var myScore: Int,
    var theirScore: Int,
    /** 지금 시간 칸에서 남은 초(올림). */
    val secondsLeft: Int,
    val overtime: Boolean,
    /** 지금 더 쏠 수 있는 포탄 수. */
    val shellsLeft: Int,
    /** 쏜 뒤 다음 발을 채우는 중(1초). */
    val reloading: Boolean,
    /** 지뢰를 놓을 수 있나. */
    val mineReady: Boolean,
    /** 판 가운데 큰 글자(세기 · 1점 · 맞음 · 연장 · 결과). */
    var banner: String?,
    var outcome: Outcome?,
    /** 결과 아래 한 줄(끝난 까닭). */
    var resultLine: String?,
) {
    enum class Outcome { win, lose, draw }

    /** '나 2 : 3 상대'. */
    val scoreText: String get() = "나 $myScore : $theirScore 상대"

    /** '1:05' · 연장이면 '연장 0:12'. */
    val clockText: String
        get() {
            val s = maxOf(0, secondsLeft)
            val t = "${s / 60}:${if (s % 60 < 10) "0" else ""}${s % 60}"
            return if (overtime) "연장 $t" else t
        }

    companion object {
        fun of(e: TankDuelEngine, mySlot: Int): TankDuelHUD {
            val me = if (mySlot == 1) 1 else 0
            var banner: String? = null
            var outcome: Outcome? = null
            var resultLine: String? = null
            when (e.phase) {
                TankDuelPhase.intro -> banner = when (e.intro) {
                    TankDuelIntro.start -> "${(e.phaseLeft + TankConst.ticksPerSecond - 1) / TankConst.ticksPerSecond}"
                    TankDuelIntro.respawn -> null
                    TankDuelIntro.overtime -> "연장 ${e.rules.overtimeTicks / TankConst.ticksPerSecond}초 · 먼저 맞히면 이겨요"
                }
                TankDuelPhase.playing -> banner = null
                TankDuelPhase.point -> banner = pointText(e.lastPoint, me)
                TankDuelPhase.finished -> e.result?.let { r ->
                    outcome = if (r.winner == null) Outcome.draw else if (r.winner == me) Outcome.win else Outcome.lose
                    banner = when (outcome) {
                        Outcome.win -> "이겼어요"
                        Outcome.lose -> "졌어요"
                        else -> "비겼어요"
                    }
                    resultLine = endText(r, me, e.rules)
                }
            }
            return TankDuelHUD(
                phase = e.phase, mySlot = me, myScore = e.scores[me], theirScore = e.scores[1 - me],
                secondsLeft = (e.ticksLeft + TankConst.ticksPerSecond - 1) / TankConst.ticksPerSecond, overtime = e.overtime,
                shellsLeft = maxOf(0, e.rules.maxShells - e.ownShells(me)), reloading = e.tanks[me].cool > 0,
                mineReady = e.mines.none { !it.dead && it.owner == me }, banner = banner, outcome = outcome, resultLine = resultLine,
            )
        }

        fun pointText(p: TankDuelPoint?, me: Int): String? {
            if (p == null) return null
            val scorer = p.scorer ?: return "같이 맞았어요 · 점수 없음"
            val them = 1 - me
            if (scorer == me) {
                if (!p.selfInflicted[them]) return "맞혔어요 · 1점"
                return if (p.selfMine[them]) "상대가 자기 지뢰에 맞았어요 · 1점" else "상대가 자기 탄에 맞았어요 · 1점"
            }
            if (!p.selfInflicted[me]) return "맞았어요"
            return if (p.selfMine[me]) "내 지뢰에 맞았어요" else "내 탄에 맞았어요"
        }

        fun endText(r: TankDuelResult, me: Int, rules: TankDuelRules): String {
            val score = "${r.scores[me]} : ${r.scores[1 - me]}"
            return when (r.end) {
                TankDuelEnd.target -> "${rules.targetScore}점 먼저 · $score"
                TankDuelEnd.time -> "시간 끝 · $score"
                TankDuelEnd.golden -> if (r.winner == me) "연장에서 먼저 맞혔어요" else "연장에서 먼저 맞았어요"
                TankDuelEnd.draw -> "연장도 0점이라 비겼어요"
                TankDuelEnd.resign -> if (r.winner == me) "상대가 그만뒀어요" else "그만뒀어요"
            }
        }
    }
}

/**
 * 화면 방향 사본 — [rotated] 면 판을 180° 돌린 모습(칸 · 탱크 · 포탄 · 지뢰 · 연출 자리 · 포탑 · 이동 방향).
 * **그리기 전용**이다: 걸음을 돌리거나 지문 · 판정에 쓰지 않는다(안 돌리면 그대로 돌려준다).
 */
fun TankDuelEngine.screenView(rotated: Boolean): TankDuelEngine {
    if (!rotated) return this
    val v = copy()
    val w = TankConst.width
    val h = TankConst.height
    fun aim(a: Int) = (a + 128) and 255
    fun move(m: Int): Int {
        var e = 0
        if (m and 1 != 0) e = e or 2
        if (m and 2 != 0) e = e or 1
        if (m and 4 != 0) e = e or 8
        if (m and 8 != 0) e = e or 4
        return e
    }
    v.cells = cells.reversedArray()
    for ((i, t) in tanks.withIndex()) {
        v.tanks[i].x = w - t.x
        v.tanks[i].y = h - t.y
        v.tanks[i].aim = aim(t.aim)
        v.tanks[i].aimTarget = aim(t.aimTarget)
        v.tanks[i].facing = move(t.facing)
    }
    for ((i, s) in shells.withIndex()) {
        v.shells[i].x = w - s.x
        v.shells[i].y = h - s.y
        v.shells[i].vx = -s.vx
        v.shells[i].vy = -s.vy
    }
    for ((i, m) in mines.withIndex()) {
        v.mines[i].x = w - m.x
        v.mines[i].y = h - m.y
    }
    v.fx = fx.mapTo(mutableListOf()) { TankFx(it.kind, w - it.x, h - it.y) }
    return v
}
