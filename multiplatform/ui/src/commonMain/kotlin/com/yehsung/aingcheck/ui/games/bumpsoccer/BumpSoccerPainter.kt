// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerPainter.swift(ios-soccer-1206 작업 중) ← 맥 Sources/check/BumpSoccerPainter.swift @ 8da3fc60
//
// 판 그리기(논리 판 292×302). 맥 @ 4a04683c 와 같은 순서 · 같은 수치다: 하늘 → 골대(그물 · 뒤 기둥 · 크로스바) → 그림자 → 아잉 둘 →
// 골대 앞 조각(경기장 쪽 기둥 · 크로스바 끝 캡 — 12-07 K5, 골문 입구의 아잉 몸이 기둥 뒤로 들어가 보이게) → 공 꼬리 → 공(늘 앞 — 기둥에 가리지 않는다)
// → 효과 → 골! → 머리 띠 → 나 ▼ · 시작 · 연장 · 3-2-1 → 결과 카드.
// 그림이 없으면(받기 전 · 시험) 같은 자리에 벡터로 그린다. 판 안 색은 시안 고정 — 어두운 · 밝은 모드가 같다(바깥 칸만 모드 색).
// ⚠️ 짧은 글자에 그라데이션 없음 · 불투명도를 이징으로 깎지 않음(메모리 short-text-kills-gradients · easing-must-not-drive-opacity).
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPhase
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerEffect
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerEndReason
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerNoticeText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPhoneText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPose
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeRun
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeText
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** 판 위 색(시안 그대로 — 맥 BumpSoccerInk · 아이폰 GamesSoccerInk 와 같은 값). */
object BumpSoccerInk {
    val me = Color(0xFFBAA3FF)
    val opponent = Color(0xFFFFC978)
    val ink = Color(0xFF3B2A7A)
    val popFill = Color(0xFFFFF8EA)
    val popStroke = Color(0xFF7B5BEA)
    val popLip = Color(0xFF4B33B5)
    val navy = Color(0xFF1E2142)
    val dim = Color(0xFF191A33)
    val golden = Color(0xFFD97A1E)
    val win = Color(0xFF59E0A1)
    val loss = Color(0xFFFF7375)
    val draw = Color(0xFF94ADCC)
}

/** 판 한 장의 그릴 거리(엔진 밖 · 실수). 연습 구동에서 뽑고, 시험은 직접 만든다. */
data class BumpSoccerScene(
    val backdrop: BumpSoccerBackdrop,
    val pose: BumpSoccerPose,
    val ballVX: Double = 0.0,
    val ballVY: Double = 0.0,
    val leftKicking: Boolean = false,
    val rightKicking: Boolean = false,
    val leftAirborne: Boolean = false,
    val rightAirborne: Boolean = false,
    val tick: Long = 0,
    val phase: BumpSoccerPhase = BumpSoccerPhase.live,
    val phaseLeft: Long = 0,
    val introTicks: Long = BumpSoccerRules.practice.introTicks,
    val goal: Goal? = null,
    val goldenSince: Long? = null,
    val effects: List<BumpSoccerEffect> = emptyList(),
    val myGoals: Long = 0,
    val theirGoals: Long = 0,
    val clockText: String = "1:00",
    val clockIsGolden: Boolean = false,
    val chipText: String = "",
    val introCaption: String = "",
    val showsMeMarker: Boolean = false,
    val countdownDigit: Int? = null,
    val result: Result? = null,
    /** 1:1 — 점수를 모른다(판 세션 없음 · 내 최종 보고 뒤 다시 켠 앱 · 다른 기기 판): 점수판 · 시계 자리 '—'(12-07 K5 · 아이폰 scoreUnknown). */
    val scoreUnknown: Boolean = false,
) {
    data class Goal(val scorer: Int, val own: Boolean, val since: Long)

    /**
     * 결과 카드. [headline] = 무효 같은 바꿔 쓸 머리(없으면 승패) · [theirsCaption] = 점수 밑 상대 이름표(없으면 연습 '컴퓨터') ·
     * [hidesScore] = 판이 열리지 않은 끝(준비 안 함 · 느린 연결 — 점수 줄 없이, 빈칸도 두지 않는다 · RULES §2.13).
     */
    data class Result(
        val outcome: BumpSoccerOutcome, val mine: Long, val theirs: Long, val reason: String, val footnote: String,
        val headline: String? = null, val theirsCaption: String? = null, val hidesScore: Boolean = false,
    )

    companion object {
        fun of(run: BumpSoccerPracticeRun, paused: Boolean = false): BumpSoccerScene {
            val game = run.game
            val perSecond = BumpSoccerConst.tickHz.toDouble() / BumpSoccerConst.unit.toDouble()
            val since = game.ticksSinceGoal
            val outcome = run.outcome
            return BumpSoccerScene(
                backdrop = BumpSoccerBackdrop.practice(run.level), pose = run.pose,
                ballVX = game.ball.vx * perSecond, ballVY = game.ball.vy * perSecond,
                leftKicking = game.bodyL.kickT > 0, rightKicking = game.bodyR.kickT > 0,
                leftAirborne = !game.bodyL.grounded, rightAirborne = !game.bodyR.grounded,
                tick = game.tickNo, phase = game.phase, phaseLeft = game.phaseLeft, introTicks = game.rules.introTicks,
                goal = if (since != null && game.lastGoalSide >= 0) Goal(game.lastGoalSide.toInt(), game.lastGoalOwn, since) else null,
                goldenSince = if (game.phase == BumpSoccerPhase.goldenFreeze) run.goldenTick?.let { game.tickNo - it } else null,
                effects = run.liveEffects, myGoals = run.myGoals, theirGoals = run.theirGoals,
                clockText = BumpSoccerPhoneText.clock(game.secondsLeft, game.golden), clockIsGolden = game.golden,
                chipText = BumpSoccerNoticeText.practiceChip(run.level), introCaption = BumpSoccerPracticeText.introCaption(run.level),
                showsMeMarker = run.showsMeMarker && !paused, countdownDigit = run.countdownDigit,
                result = if (run.isFinished && outcome != null) Result(
                    outcome, run.myGoals, run.theirGoals,
                    BumpSoccerNoticeText.endReason(game.finish?.let { BumpSoccerEndReason.of(it) }, outcome, rules = game.rules),
                    BumpSoccerPracticeText.resultFootnote,
                ) else null,
            )
        }
    }
}

/** 판 위 아잉 두 장(나 = 미니게임 공통 옆모습 · 상대 = 같은 그림을 살구로 다시 칠해 좌우 뒤집음). 없으면 벡터. */
data class BumpSoccerPlayers(val me: ImageBitmap? = null) {
    companion object {
        val vector = BumpSoccerPlayers()

        /** 연보라 아잉 → 살구(밝기는 살리고 색만 바꾼다). */
        val apricotFilter: ColorFilter = ColorFilter.colorMatrix(
            ColorMatrix(
                floatArrayOf(
                    0.36f, 0.62f, 0.14f, 0f, 0f,
                    0.27f, 0.48f, 0.10f, 0f, 0f,
                    0.17f, 0.30f, 0.06f, 0f, 0f,
                    0f, 0f, 0f, 1f, 0f,
                ),
            ),
        )
    }
}

object BumpSoccerPainter {
    /** 결과 카드 높이(보통 · 점수 줄 숨김)와 가운데 y — 논리 판 좌표. */
    const val RESULT_H = 172f
    const val RESULT_COMPACT_H = 112f
    const val RESULT_CENTER_Y = 162f
    const val LOGICAL_W = 292f
    const val LOGICAL_H = 302f
    private const val GROUND_Y = 272f
    private const val AING_BOX = 44f
    private const val BALL_D = 17f
    private const val GOAL_X = -6.8f
    private const val GOAL_TOP = 195.7f
    private const val GOAL_H = 79.3f
    private const val BOARD_W = 124f

    private fun screenY(engineY: Double): Float = GROUND_Y - engineY.toFloat()

    private fun goalRect(): Rect = Rect(Offset(GOAL_X, GOAL_TOP), Size(GOAL_H / (240f / 102f), GOAL_H))

    /** 글자 그리기 재료(그리기 바깥에서 기억해 둔 측정기 · 글꼴). */
    class Pen(val measurer: TextMeasurer, val font: FontFamily?)

    fun DrawScope.paintSoccer(scene: BumpSoccerScene, sprites: BumpSoccerSprites, players: BumpSoccerPlayers, pen: Pen) {
        val s = min(size.width / LOGICAL_W, size.height / LOGICAL_H)
        val dx = (size.width - LOGICAL_W * s) / 2
        val dy = (size.height - LOGICAL_H * s) / 2
        withTransform({
            translate(dx, dy)
            scale(s, s, pivot = Offset.Zero)
            clipRect(0f, 0f, LOGICAL_W, LOGICAL_H)
        }) {
            sky(scene.backdrop, sprites.sky)
            goals(sprites.goal, scene)
            shadows(scene)
            drawPlayers(scene, players)
            goalFronts(sprites.goal)
            ballTrail(scene)
            ball(scene, sprites.ball)
            effects(scene, sprites, pen)
            goalShow(scene, sprites, pen)
            header(scene, sprites.board, pen)
            overlays(scene, pen)
            scene.result?.let { resultCard(it, sprites.goalBurst, pen) }
        }
    }

    private fun DrawScope.image(picture: ImageBitmap, rect: Rect, filter: ColorFilter? = null) {
        withTransform({
            translate(rect.left, rect.top)
            scale(rect.width / picture.width, rect.height / picture.height, pivot = Offset.Zero)
        }) { drawImage(picture, colorFilter = filter) }
    }

    // MARK: 하늘

    private class SkyColors(val top: Color, val bottom: Color, val band: Color, val grass: Color)

    private fun skyColors(backdrop: BumpSoccerBackdrop): SkyColors = when (backdrop) {
        BumpSoccerBackdrop.morning -> SkyColors(Color(0.42f, 0.74f, 0.86f), Color(0.80f, 0.93f, 0.88f), Color(0.98f, 0.92f, 0.78f), Color(0.36f, 0.66f, 0.30f))
        BumpSoccerBackdrop.dusk -> SkyColors(Color(0.17f, 0.19f, 0.45f), Color(0.39f, 0.35f, 0.70f), Color(0.93f, 0.62f, 0.66f), Color(0.27f, 0.55f, 0.24f))
        BumpSoccerBackdrop.night -> SkyColors(Color(0.04f, 0.06f, 0.17f), Color(0.14f, 0.18f, 0.38f), Color(0.36f, 0.42f, 0.70f), Color(0.16f, 0.38f, 0.20f))
    }

    private fun DrawScope.sky(backdrop: BumpSoccerBackdrop, picture: ImageBitmap?) {
        if (picture != null) {
            image(picture, Rect(0f, 0f, LOGICAL_W, LOGICAL_H))
            return
        }
        val c = skyColors(backdrop)
        drawRect(Brush.verticalGradient(listOf(c.top, c.bottom), startY = 0f, endY = 236f), size = Size(LOGICAL_W, LOGICAL_H))
        drawRect(c.band.copy(alpha = 0.55f), Offset(0f, 196f), Size(292f, 18f))
        if (backdrop != BumpSoccerBackdrop.morning) {
            val stars = listOf(18 to 48, 72 to 40, 131 to 62, 203 to 44, 262 to 70, 44 to 96, 238 to 112)
            for ((i, star) in stars.withIndex()) {
                val r = if (i % 2 == 0) 1.1f else 0.8f
                drawCircle(Color.White.copy(alpha = if (backdrop == BumpSoccerBackdrop.night) 0.8f else 0.45f), r, Offset(star.first.toFloat(), star.second.toFloat()))
            }
        }
        val city = Color(0.30f, 0.33f, 0.62f).copy(alpha = if (backdrop == BumpSoccerBackdrop.morning) 0.35f else 0.85f)
        for ((x, w, h) in listOf(Triple(0f, 30f, 52f), Triple(34f, 22f, 34f), Triple(60f, 40f, 46f), Triple(106f, 26f, 30f), Triple(136f, 44f, 40f),
            Triple(184f, 24f, 28f), Triple(212f, 38f, 50f), Triple(254f, 38f, 42f))) {
            drawRoundRect(city, Offset(x, 230f - h), Size(w, h + 6f), CornerRadius(3f))
        }
        drawRect(Color(0.55f, 0.60f, 0.85f), Offset(0f, 226f), Size(292f, 4f))
        drawRect(c.grass, Offset(0f, 230f), Size(292f, 72f))
        for (i in 0 until 12 step 2) drawRect(Color.White.copy(alpha = 0.05f), Offset(i * 292f / 12f, 236f), Size(292f / 12f, 66f))
        drawRect(Color.White.copy(alpha = 0.18f), Offset(0f, 271f), Size(292f, 1.5f))
    }

    // MARK: 골대

    private inline fun DrawScope.mirrored(side: Int, block: DrawScope.() -> Unit) {
        if (side == 1) scale(-1f, 1f, pivot = Offset(146f, 0f)) { block() } else block()
    }

    private fun DrawScope.goals(picture: ImageBitmap?, scene: BumpSoccerScene) {
        for (side in 0..1) mirrored(side) {
            val back = Path().apply { moveTo(3f, 201f); lineTo(23f, 201f); lineTo(23f, 274f); lineTo(-6f, 274f); close() }
            val shade = Color(0.23f, 0.18f, 0.43f)
            drawPath(back, Brush.horizontalGradient(listOf(shade.copy(alpha = 0.30f), shade.copy(alpha = 0.06f)), startX = -6f, endX = 23f))
            drawOval(Color.Black.copy(alpha = 0.18f), Offset(12f - 21f, 275.5f - 3.2f), Size(42f, 6.4f))
            if (picture != null) image(picture, goalRect()) else vectorGoal()
        }
        val goal = scene.goal
        if (goal != null && goal.since < 48) {
            val x = if (goal.scorer == 0) 268f else 24f
            drawOval(
                Brush.radialGradient(listOf(Color(1f, 0.96f, 0.84f).copy(alpha = 0.9f), Color(1f, 0.91f, 0.66f).copy(alpha = 0f)), Offset(x, 236f), 40f),
                Offset(x - 16f, 196f), Size(32f, 80f),
            )
        }
    }

    private fun DrawScope.vectorGoal() {
        drawRect(Color.Black.copy(alpha = 0.20f), Offset(0f, 202f), Size(24f, 70f))
        clipRect(0f, 202f, 24f, 272f) {
            for (k in -14 until 20) {
                val x0 = k * 6f
                drawLine(Color.White.copy(alpha = 0.20f), Offset(x0, 202f), Offset(x0 + 70f, 272f), 0.7f)
                drawLine(Color.White.copy(alpha = 0.20f), Offset(x0 + 70f, 202f), Offset(x0, 272f), 0.7f)
            }
        }
        // 경기장 쪽 기둥은 몸 앞([goalFronts])에서만 그린다(두 번 그리면 반투명 점선이 진해진다).
        drawRoundRect(Color(0.91f, 0.89f, 1f), Offset(-4f, 196f), Size(31f, 6f), CornerRadius(3f))
    }

    /**
     * 받은 골대 그림에서 앞 조각이 차지하는 자리(왼쪽 골대 · 논리 pt). [0] 기둥 + 아래 캡(전체 높이) · [1] 크로스바 끝 캡 —
     * 맥 `frontPieceRects` 그대로(시안 goal2 102×240 의 기둥 열 x 82~ · 캡 y ~24 를 잰 값).
     */
    fun frontPieceRects(): List<Rect> {
        val g = goalRect()
        val post = Rect(Offset(g.left + g.width * (82f / 102f), g.top), Size(g.width * (20f / 102f), g.height))
        val cap = Rect(Offset(g.left + g.width * (77f / 102f), g.top), Size(g.width * (25f / 102f), g.height * (24f / 240f)))
        return listOf(post, cap)
    }

    /**
     * 골대 앞 조각(경기장 쪽 기둥 · 크로스바 끝 캡) — **몸 뒤에 한 번 더**(12-07 K5). 골문 입구에 선 아잉이가 기둥 앞에 겹쳐 보이지 않게
     * 기둥이 몸을 가린다. 공은 그 뒤에 그려 늘 보인다. 받은 그림이면 같은 그림을 앞 조각 자리로 잘라 다시, 벡터면 기둥 · 끝 캡만.
     */
    private fun DrawScope.goalFronts(picture: ImageBitmap?) {
        for (side in 0..1) mirrored(side) {
            if (picture != null) {
                val region = Path().apply { for (r in frontPieceRects()) addRect(r) }
                clipPath(region) { image(picture, goalRect()) }
            } else {
                vectorGoalFront()
            }
        }
    }

    private fun DrawScope.vectorGoalFront() {
        drawLine(Color.White.copy(alpha = 0.55f), Offset(24f, 205f), Offset(24f, 272f), 1.2f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3f, 3f)))
        // 크로스바 끝 캡(바 오른쪽 끝 8pt).
        drawRoundRect(Color(0.91f, 0.89f, 1f), Offset(19f, 196f), Size(8f, 6f), CornerRadius(3f))
    }

    // MARK: 그림자 · 선수

    private fun DrawScope.shadows(scene: BumpSoccerScene) {
        val p = scene.pose
        val r = BumpSoccerConst.bodyR.toDouble() / BumpSoccerConst.unit
        shadow(p.leftX, p.leftY - r, 15f)
        shadow(p.rightX, p.rightY - r, 15f)
        shadow(p.ballX, p.ballY - 8, 8f)
    }

    private fun DrawScope.shadow(x: Double, height: Double, width: Float) {
        val k = max(0.35, 1 - height / 120).toFloat()
        val rx = width * 1.15f * k
        val ry = 3.6f * k
        drawOval(Color(0.12f, 0.23f, 0.13f).copy(alpha = 0.5f * k), Offset(x.toFloat() - rx, 274f - ry), Size(rx * 2, ry * 2))
    }

    /** 몸 하나의 늘임(가로, 세로) — 골 먹음 납작 → 뽀잉 · 점프 늘임(맥과 같은 식). */
    private fun squash(side: Int, scene: BumpSoccerScene, airborne: Boolean): Pair<Float, Float> {
        val goal = scene.goal
        if (goal != null && goal.scorer != side) {
            val t = goal.since.toDouble()
            if (t < 24) return (1.30 - 0.10 * (1 - t / 24)).toFloat() to (0.62 + 0.14 * (1 - t / 24)).toFloat()
            if (t < 54) {
                val k = (t - 24) / 30
                val sy = if (k < 0.5) 0.62 + (1.12 - 0.62) * (k / 0.5) else 1.12 - 0.12 * ((k - 0.5) / 0.5)
                return (1 + (1 - sy) * 0.6).toFloat() to sy.toFloat()
            }
            return 1f to 1f
        }
        return if (airborne) 0.96f to 1.05f else 1f to 1f
    }

    private fun DrawScope.drawPlayers(scene: BumpSoccerScene, players: BumpSoccerPlayers) {
        val p = scene.pose
        body(1, p.rightX, p.rightY, scene.rightKicking, scene.rightAirborne, players.me, BumpSoccerPlayers.apricotFilter, BumpSoccerInk.opponent, scene)
        body(0, p.leftX, p.leftY, scene.leftKicking, scene.leftAirborne, players.me, null, BumpSoccerInk.me, scene)
    }

    private fun DrawScope.body(
        side: Int, x: Double, y: Double, kicking: Boolean, airborne: Boolean, picture: ImageBitmap?, filter: ColorFilter?, tint: Color, scene: BumpSoccerScene,
    ) {
        val goal = scene.goal
        val hop = if (goal != null && goal.scorer == side && goal.since < 72) abs(sin(goal.since / 36.0 * PI * 2)).toFloat() * 5f else 0f
        val (sx, sy) = squash(side, scene, airborne)
        val bottom = AING_BOX / 2 - 2
        val pivot = AING_BOX / 2 - 3
        withTransform({
            translate(x.toFloat(), screenY(y) - hop)
            scale(sx, sy, pivot = Offset(0f, bottom))
            if (kicking) rotate(if (side == 0) 14f else -14f, pivot = Offset(0f, pivot))
            if (side == 1) scale(-1f, 1f, pivot = Offset.Zero)
        }) {
            if (picture != null) image(picture, Rect(-AING_BOX / 2, -AING_BOX / 2, AING_BOX / 2, AING_BOX / 2), filter) else vectorAing(tint)
        }
    }

    /** 그림 없는 아잉(타원 몸 · 눈 둘 · 볼터치 — 오른쪽을 봄). */
    private fun DrawScope.vectorAing(tint: Color) {
        drawOval(tint, Offset(-17f, -16f), Size(34f, 34f))
        drawOval(Color.White.copy(alpha = 0.18f), Offset(-17f, -16f), Size(34f, 14f))
        for (ex in listOf(3f, 11f)) {
            drawOval(Color(0.15f, 0.12f, 0.25f), Offset(ex - 2.4f, -4f), Size(4.8f, 6f))
            drawOval(Color.White, Offset(ex - 1f, -3.2f), Size(1.8f, 1.8f))
        }
        drawOval(Color(1f, 0.55f, 0.65f).copy(alpha = 0.7f), Offset(10f, 4f), Size(6f, 3f))
    }

    // MARK: 공

    private fun DrawScope.ballTrail(scene: BumpSoccerScene) {
        val speed = sqrt(scene.ballVX * scene.ballVX + scene.ballVY * scene.ballVY)
        if (speed <= 300 || scene.phase != BumpSoccerPhase.live) return
        val ux = scene.ballVX / speed
        val uy = -scene.ballVY / speed
        val bx = scene.pose.ballX.toFloat()
        val by = screenY(scene.pose.ballY)
        for ((dist, r, o) in listOf(Triple(23.0, 4.2f, 0.26f), Triple(16.0, 5.2f, 0.42f), Triple(8.5, 6.4f, 0.6f))) {
            drawCircle(Color.White.copy(alpha = o), r, Offset(bx - (ux * dist).toFloat(), by - (uy * dist).toFloat()))
        }
    }

    private fun DrawScope.ball(scene: BumpSoccerScene, picture: ImageBitmap?) {
        val d = BALL_D
        val bx = scene.pose.ballX.toFloat()
        val by = screenY(scene.pose.ballY)
        translate(bx, by) {
            rotate((scene.pose.ballX / (PI * d) * 360).toFloat(), pivot = Offset.Zero) {
                if (picture != null) image(picture, Rect(-d / 2, -d / 2, d / 2, d / 2)) else vectorBall(d)
            }
            drawCircle(
                Brush.radialGradient(
                    0f to Color.White.copy(alpha = 0.42f), 0.35f to Color.White.copy(alpha = 0f),
                    0.78f to Color(0.17f, 0.14f, 0.36f).copy(alpha = 0f), 1f to Color(0.17f, 0.14f, 0.36f).copy(alpha = 0.30f),
                    center = Offset(-d * 0.16f, -d * 0.22f), radius = d * 0.75f,
                ),
                d / 2 - 0.4f, Offset.Zero,
            )
        }
    }

    private fun DrawScope.vectorBall(d: Float) {
        val r = d / 2
        drawCircle(Color(0.97f, 0.96f, 1f), r, Offset.Zero)
        val pent = Path()
        for (k in 0 until 5) {
            val a = (-90.0 + 72.0 * k) * PI / 180
            val x = cos(a).toFloat() * r * 0.38f
            val y = sin(a).toFloat() * r * 0.38f
            if (k == 0) pent.moveTo(x, y) else pent.lineTo(x, y)
        }
        pent.close()
        drawPath(pent, Color(0.29f, 0.31f, 0.42f))
        drawCircle(Color(0.29f, 0.31f, 0.42f).copy(alpha = 0.6f), r, Offset.Zero, style = Stroke(0.8f))
    }

    // MARK: 효과

    private fun DrawScope.place(picture: ImageBitmap?, aspect: Float, width: Float, at: Offset, rotation: Float, anchorX: Float = 0.5f, anchorY: Float = 0.5f,
                                fallback: DrawScope.(Rect) -> Unit) {
        val h = width * aspect
        translate(at.x, at.y) {
            rotate(rotation, pivot = Offset.Zero) {
                val rect = Rect(Offset(-width * anchorX, -h * anchorY), Size(width, h))
                if (picture != null) image(picture, rect) else fallback(rect)
            }
        }
    }

    private fun DrawScope.effects(scene: BumpSoccerScene, sprites: BumpSoccerSprites, pen: Pen) {
        for (fx in scene.effects) {
            val x = fx.x.toFloat()
            val y = screenY(fx.y)
            when (fx.kind) {
                BumpSoccerEffect.Kind.kick -> place(sprites.kick, 119f / 128f, 24f, Offset(x, y), 0f) { rect ->
                    for (k in 0 until 8) {
                        val a = k * PI / 4
                        val c = rect.center
                        drawLine(Color(1f, 0.9f, 0.4f), Offset(c.x + cos(a).toFloat() * 4, c.y + sin(a).toFloat() * 4),
                            Offset(c.x + cos(a).toFloat() * 10, c.y + sin(a).toFloat() * 10), 2f, StrokeCap.Round)
                    }
                }
                BumpSoccerEffect.Kind.pong -> place(sprites.pong, 88f / 128f, 28f, Offset(x, y), -fx.degrees.toFloat(), 0.665f, 0.497f) { rect ->
                    val c = Offset(rect.left + rect.width * 0.665f, rect.top + rect.height * 0.497f)
                    drawCircle(Color.White.copy(alpha = 0.85f), 8.5f, c, style = Stroke(1.6f))
                    drawCircle(Color(1f, 0.95f, 0.7f).copy(alpha = 0.5f), 13f, c, style = Stroke(1f))
                }
                BumpSoccerEffect.Kind.knock -> place(sprites.dizzy, 82f / 128f, 30f, Offset(x, y - 8), 0f) { rect -> starTriplet(rect, pen) }
            }
        }
    }

    private fun DrawScope.starTriplet(rect: Rect, pen: Pen) {
        for ((i, dx) in listOf(-9f, 0f, 9f).withIndex()) {
            text(pen, "✦", Offset(rect.center.x + dx, rect.center.y + if (i == 1) -3f else 1f), 8f, FontWeight.Bold, Color(1f, 0.86f, 0.35f))
        }
    }

    // MARK: 골! · 연장! · 시작!

    private fun DrawScope.goalShow(scene: BumpSoccerScene, sprites: BumpSoccerSprites, pen: Pen) {
        val goal = scene.goal ?: return
        if (scene.result != null) return
        val conceded = 1 - goal.scorer
        val cx = (if (conceded == 0) scene.pose.leftX else scene.pose.rightX).toFloat()
        val cy = screenY(if (conceded == 0) scene.pose.leftY else scene.pose.rightY)
        if (goal.since < 60) place(sprites.dizzy, 82f / 128f, 30f, Offset(cx, cy - 20), 0f) { rect -> starTriplet(rect, pen) }
        if (goal.since in 24..79) pop(pen, BumpSoccerPracticeText.boing, 12.5f, Offset(cx - 4, cy - 36))
        val grow = min(1.0, 0.7 + 0.3 * goal.since / 10.0).toFloat()
        place(sprites.goalBurst, 1f, 132f * grow, Offset(146f, 142f), 0f) { rect ->
            val colors = listOf(BumpSoccerInk.me, BumpSoccerInk.opponent, Color(1f, 0.88f, 0.45f), BumpSoccerInk.popFill)
            for (k in 0 until 16) {
                val a = k / 16.0 * 2 * PI
                val r = rect.width * 0.40f
                val d = if (k % 2 == 0) 7f else 5f
                drawCircle(colors[k % 4], d / 2, Offset(rect.center.x + cos(a).toFloat() * r, rect.center.y + sin(a).toFloat() * r))
            }
        }
        pop(pen, if (goal.own) BumpSoccerPracticeText.ownGoal else BumpSoccerPracticeText.goal, if (goal.own) 24f else 30f * grow, Offset(146f, 146f))
    }

    /** 가운데에 글자 하나(논리 pt 크기). */
    private fun DrawScope.text(pen: Pen, value: String, center: Offset, size: Float, weight: FontWeight, color: Color, anchorLeading: Boolean = false) {
        val layout = pen.measurer.measure(value, TextStyle(fontSize = (size / density / fontScale).sp, fontWeight = weight, fontFamily = pen.font, color = color))
        val w = layout.size.width.toFloat()
        val h = layout.size.height.toFloat()
        drawText(layout, topLeft = Offset(if (anchorLeading) center.x else center.x - w / 2, center.y - h / 2))
    }

    /** 판 위 글자 효과 말투: 굵은 글꼴 · 크림 채움 · 굵은 연보라 테 · 아래 입술(단색). */
    private fun DrawScope.pop(pen: Pen, value: String, size: Float, at: Offset) {
        val sw = max(1.6f, size * 0.085f)
        val lipY = size * 0.07f
        for (k in 0 until 8) {
            val a = k * PI / 4
            text(pen, value, Offset(at.x + cos(a).toFloat() * sw, at.y + lipY + sin(a).toFloat() * sw), size, FontWeight.Black, BumpSoccerInk.popLip)
        }
        for (k in 0 until 8) {
            val a = k * PI / 4
            text(pen, value, Offset(at.x + cos(a).toFloat() * sw, at.y + sin(a).toFloat() * sw), size, FontWeight.Black, BumpSoccerInk.popStroke)
        }
        text(pen, value, at, size, FontWeight.Black, BumpSoccerInk.popFill)
    }

    // MARK: 머리 띠

    private fun DrawScope.header(scene: BumpSoccerScene, board: ImageBitmap?, pen: Pen) {
        val bh = BOARD_W * 117f / 420f
        val boardRect = Rect(Offset(146f - BOARD_W / 2, 2f), Size(BOARD_W, bh))
        if (board != null) image(board, boardRect) else {
            drawRoundRect(Color(0.98f, 0.96f, 1f), boardRect.topLeft, boardRect.size, CornerRadius(10f))
            drawRoundRect(BumpSoccerInk.me, boardRect.topLeft, boardRect.size, CornerRadius(10f), style = Stroke(1.4f))
            drawRoundRect(Color(0.08f, 0.08f, 0.16f), Offset(boardRect.left + 6, boardRect.top + 5), Size(boardRect.width - 12, boardRect.height - 10), CornerRadius(7f))
        }
        val cy = 2f + bh * (0.154f + 0.848f) / 2
        for ((dx, color) in listOf(-33f to BumpSoccerInk.me, 33f to BumpSoccerInk.opponent)) {
            drawCircle(color, 4.4f, Offset(146f + dx, cy))
            drawCircle(Color.White.copy(alpha = 0.6f), 4.4f, Offset(146f + dx, cy), style = Stroke(0.8f))
        }
        text(pen, if (scene.scoreUnknown) "—" else "${scene.myGoals}", Offset(135f, cy), 18f, FontWeight.Black, Color.White)
        text(pen, ":", Offset(146f, cy - 1), 14f, FontWeight.Black, Color.White.copy(alpha = 0.55f))
        text(pen, if (scene.scoreUnknown) "—" else "${scene.theirGoals}", Offset(157f, cy), 18f, FontWeight.Black, Color.White)
        if (scene.chipText.isNotEmpty()) chip(pen, scene.chipText, 6f, chipWidth(scene.chipText, 10f), 10f, BumpSoccerInk.ink)
        val golden = scene.clockIsGolden && !scene.scoreUnknown
        val cw = if (golden) 62f else 40f
        chip(pen, if (scene.scoreUnknown) "—" else scene.clockText, 286f - cw, cw, 11.5f, if (golden) BumpSoccerInk.golden else BumpSoccerInk.ink)
    }

    /** 한글 한 자 ≈ 글자 크기 · 그 밖 ≈ 0.55배 + 양옆 여백 14(시안 '연습 · 보통' = 66). */
    fun chipWidth(value: String, size: Float): Float {
        val w = value.sumOf { ch -> if (ch.code in 0xAC00..0xD7A3) size.toDouble() else size * 0.55 }
        return kotlin.math.round(w + 14).toFloat()
    }

    private fun DrawScope.chip(pen: Pen, value: String, x: Float, width: Float, fontSize: Float, ink: Color) {
        val top = 8f
        drawRoundRect(Color(0.56f, 0.47f, 0.88f).copy(alpha = 0.55f), Offset(x, top + 1.6f), Size(width, 18f), CornerRadius(9f))
        drawRoundRect(Brush.verticalGradient(listOf(Color.White, Color(0.93f, 0.90f, 1f)), startY = top, endY = top + 18f), Offset(x, top), Size(width, 18f), CornerRadius(9f))
        drawRoundRect(Color(0.80f, 0.74f, 1f), Offset(x, top), Size(width, 18f), CornerRadius(9f), style = Stroke(0.8f))
        drawRoundRect(Color.White.copy(alpha = 0.8f), Offset(x + 7, top + 1.6f), Size(width - 14, 4f), CornerRadius(2f))
        text(pen, value, Offset(x + width / 2, top + 9f), fontSize, FontWeight.Black, ink)
    }

    // MARK: 나 ▼ · 시작 · 연장 · 3-2-1

    private fun DrawScope.overlays(scene: BumpSoccerScene, pen: Pen) {
        if (scene.showsMeMarker && scene.result == null) {
            val x = scene.pose.leftX.toFloat()
            val top = screenY(scene.pose.leftY) - AING_BOX / 2 - 4
            text(pen, BumpSoccerPracticeText.meShort, Offset(x, top - 13), 10f, FontWeight.Black, BumpSoccerInk.me)
            drawPath(Path().apply { moveTo(x - 4.5f, top - 6); lineTo(x + 4.5f, top - 6); lineTo(x, top); close() }, BumpSoccerInk.me)
        }
        if (scene.phase == BumpSoccerPhase.intro && scene.result == null) {
            if (scene.phaseLeft <= 60) {
                pop(pen, BumpSoccerPracticeText.start, 26f, Offset(146f, 140f))
            } else if (scene.introCaption.isNotEmpty()) {
                text(pen, scene.introCaption, Offset(146f, 290f), 10.5f, FontWeight.Bold, Color.White.copy(alpha = 0.9f))
            }
        }
        if (scene.goldenSince != null && scene.result == null) pop(pen, BumpSoccerPracticeText.golden, 26f, Offset(146f, 140f))
        val digit = scene.countdownDigit
        if (digit != null && scene.result == null) {
            drawRect(BumpSoccerInk.dim.copy(alpha = 0.45f), size = Size(LOGICAL_W, LOGICAL_H))
            pop(pen, "$digit", 72f, Offset(146f, 150f))
        }
    }

    // MARK: 결과 카드(점수가 주인공)

    private fun DrawScope.resultCard(result: BumpSoccerScene.Result, burst: ImageBitmap?, pen: Pen) {
        drawRect(BumpSoccerInk.dim.copy(alpha = 0.62f), size = Size(LOGICAL_W, LOGICAL_H))
        val x = 22f
        val w = 248f
        // 점수 줄을 숨기는 끝은 카드를 줄인다(빈칸을 두지 않는다 — 맥 resultCompactHeight 112 와 같다). 가운데(y 162)는 그대로.
        val h = if (result.hidesScore) RESULT_COMPACT_H else RESULT_H
        val top = RESULT_CENTER_Y - h / 2
        if (result.outcome == BumpSoccerOutcome.win && result.headline == null && burst != null) {
            clipRect(0f, 38f, 292f, top + 7) { image(burst, Rect(Offset(146f - 108f, top + 10 - 108f), Size(216f, 216f))) }
        }
        drawRoundRect(Color(0.04f, 0.05f, 0.12f).copy(alpha = 0.35f), Offset(x, top + 4), Size(w, h), CornerRadius(16f))
        drawRoundRect(
            Brush.verticalGradient(listOf(Color(1f, 0.99f, 0.97f), Color(0.96f, 0.94f, 1f), Color(0.89f, 0.85f, 1f)), startY = top, endY = top + h),
            Offset(x, top), Size(w, h), CornerRadius(16f),
        )
        drawRoundRect(BumpSoccerInk.me, Offset(x, top), Size(w, h), CornerRadius(16f), style = Stroke(1.2f))
        drawRoundRect(BumpSoccerInk.navy, Offset(x + 5, top + 5), Size(w - 10, h - 10), CornerRadius(12f))
        val tint = when (result.outcome) {
            BumpSoccerOutcome.win -> BumpSoccerInk.win
            BumpSoccerOutcome.loss -> BumpSoccerInk.loss
            BumpSoccerOutcome.draw -> BumpSoccerInk.draw
        }
        text(pen, result.headline ?: BumpSoccerNoticeText.headline(result.outcome), Offset(x + 20, top + 35), 21f, FontWeight.Black,
            if (result.headline == null) tint else BumpSoccerInk.draw, anchorLeading = true)
        if (result.reason.isNotEmpty()) {
            val layout = pen.measurer.measure(
                result.reason, TextStyle(fontSize = (11.5f / density / fontScale).sp, fontWeight = FontWeight.SemiBold, fontFamily = pen.font, color = Color.White.copy(alpha = 0.72f)),
                constraints = Constraints(maxWidth = (w - 40).toInt()), maxLines = 2,
            )
            drawText(layout, topLeft = Offset(x + 20, top + 52))
        }
        if (!result.hidesScore) {
            val nx = x + 44
            text(pen, "${result.mine}", Offset(nx, top + 104), 40f, FontWeight.Black, BumpSoccerInk.me)
            text(pen, ":", Offset(nx + 34, top + 102), 28f, FontWeight.Black, Color.White.copy(alpha = 0.45f))
            text(pen, "${result.theirs}", Offset(nx + 68, top + 104), 40f, FontWeight.Black, BumpSoccerInk.opponent)
            text(pen, BumpSoccerPracticeText.meShort, Offset(nx, top + 130), 10.5f, FontWeight.Bold, Color.White.copy(alpha = 0.6f))
            text(pen, result.theirsCaption ?: BumpSoccerPracticeText.opponentShort, Offset(nx + 68, top + 130), 10.5f, FontWeight.Bold, Color.White.copy(alpha = 0.6f))
        }
        drawRect(Color.White.copy(alpha = 0.10f), Offset(x + 16, top + h - 30), Size(w - 32, 1f))
        text(pen, result.footnote, Offset(x + 20, top + h - 15), 12f, FontWeight.Bold, Color.White.copy(alpha = 0.75f), anchorLeading = true)
    }
}
