// 원본: Sources/check/HillDuelPanel.swift `HillDuelPalette` · `HillDuelDrawing` @ bb540cd4 · 24449481(feat/hill-drive-1206 — 맥 1:1 언덕 드라이브 · 유령 이름표 칩) — Android
//
// 1:1 판 그림 — 혼자 판 그림([HillDrawing])의 조각을 그대로 쓰고 결승 깃발 · 상대 유령만 더한다(맥과 같은 순서 · 같은 색 · 같은 크기).
// 순서: 하늘 → 땅 → 표지 → 커피 → 결승 → **유령**(내 차 뒤) → 내 차 → 위 화면.
// 유령(계약 §7 · 규칙 9): `#FFC978` · 불투명도 0.38, 1초 넘게 프레임이 안 오면 0.2 로 흐리게(글자 '연결 확인 중' 은 화면 겹이 띄운다).
// 바퀴는 서스펜션 없이 출발 자세의 고정 자리. 이름표는 차 위 1.85 m · 판 가장자리에서도 판 안에 온전히(맥 12-06 렌더 05).
// 상대 판이 끝났으면(결승 · 커피 끝) 이름표 오른쪽에 칩(`HillDuelNoticeText.ghostChip` — 유령 색 바탕 · 어두운 글자, 맥 24449481 같은 수치) —
// 끝난 뒤 방송이 멎어도 유령은 흐리지 않고 마지막 자리에 서며 칩이 까닭을 말한다(12-07 검토 F1). 이름표 + 칩 묶음이 판 안에 온전히 선다.
// 반복 애니메이션 · 흐림 · 레이어 효과 없음(혼자 판 머리말과 같은 규약) — 흐리게는 불투명도로만.
// 큰 거리 숫자(12-07 결정): 진행 막대 · 결과 카드와 같은 '내 거리'(스냅숏 myDistance = 서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종)를 쓴다 —
// 판 중 앱을 다시 켜면 새 엔진은 출발선부터라 엔진 거리(16 m)가 막대(38 m)보다 작게 찍혔다(12-07 에뮬레이터 resume 장면).
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.yehsung.aingcheck.core.rules.minigame.MiniGameCanvas
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCar
import com.yehsung.aingcheck.core.rules.minigame.hill.HillFixed
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelGhost
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.ui.games.minigame.MiniGameProjection
import com.yehsung.aingcheck.ui.games.minigame.hill.HillDrawing
import com.yehsung.aingcheck.ui.games.minigame.hill.HillFrame
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPalette
import com.yehsung.aingcheck.ui.games.minigame.hill.HillRGB
import com.yehsung.aingcheck.ui.games.minigame.hill.HillTextKit
import kotlin.math.max
import kotlin.math.min

/** 1:1 판 색(맥 `HillDuelPalette` 그대로). 판 화면은 맥처럼 어두운 창 바탕 위 흰 글자다. */
object HillDuelPalette {
    val window: Color = Color(0.118f, 0.125f, 0.161f)
    val card: Color = Color.White.copy(alpha = 0.045f)
    val cardLine: Color = Color.White.copy(alpha = 0.10f)

    /** 내 차 · 내 막대(계약 §7 `#BAA3FF`) — 막대는 시안처럼 파랑 쪽(#54ABFF)으로 내 점만 구분한다. */
    val me: Color = HillRGB.hex(0xBAA3FF).color
    val myBar: Color = HillRGB.hex(0x54ABFF).color

    /** 상대 유령(계약 §7 `#FFC978`, 불투명도 0.38 · 끊기면 0.2). */
    val ghost: HillRGB = HillRGB.hex(0xFFC978)
    const val GHOST_OPACITY: Float = 0.38f
    const val GHOST_STALE_OPACITY: Float = 0.2f
    val running: Color = HillRGB.hex(0x5EE0A0).color
    val warning: Color = HillRGB.hex(0xFF7375).color
    val secondary: Color = Color.White.copy(alpha = 0.62f)
    val chip: Color = Color.White.copy(alpha = 0.08f)

    /** 결과 카드 바탕(불투명 — 뒤 판의 큰 거리 글자가 제목 뒤로 비치지 않게, 맥 12-06 렌더 07). */
    val resultCard: Color = Color(0.09f, 0.10f, 0.13f)

    /** 결승 깃발의 어두운 칸 · 이름표 바탕. */
    val flagDark: Color = Color(0.13f, 0.14f, 0.18f)
    val tagBack: Color = Color(0.07f, 0.08f, 0.11f).copy(alpha = 0.75f)

    /** 유령 칩 글자(유령 색 바탕 위 어두운 글자 — 맥 `drawGhost` 의 ink). */
    val tagInk: Color = Color(0.07f, 0.08f, 0.11f)

    /** 유령 불투명도(규칙 9) — 시험이 이 함수를 잰다. */
    fun ghostAlpha(stale: Boolean): Float = if (stale) GHOST_STALE_OPACITY else GHOST_OPACITY
}

object HillDuelDrawing {
    /** 결승 기둥 높이(m). */
    const val FINISH_POLE_HEIGHT: Float = 2.6f

    fun draw(
        scope: DrawScope,
        game: HillGame,
        goal: Int,
        ghost: HillDuelGhost.Pose?,
        ghostName: String,
        ghostStale: Boolean,
        mascot: ImageBitmap?,
        text: HillTextKit,
        shownDistance: Int = game.score,
        ghostStatus: HillGame.DuelStatus? = null,
    ) = with(scope) {
        val palette = HillPalette.forDistance(game.score.toDouble())
        drawRect(palette.skyTop.color)
        val t = MiniGameProjection(size, MiniGameCanvas.logicalSize)
        withTransform({
            translate(t.origin.x, t.origin.y)
            scale(t.scale, t.scale, pivot = Offset.Zero)
        }) {
            val frame = HillFrame(game)
            HillDrawing.drawSky(this, palette, frame)
            HillDrawing.drawGround(this, palette, frame, game)
            HillDrawing.drawMarkers(this, frame, game, 0L, text)
            HillDrawing.drawCoffeeCups(this, frame, game)
            drawFinish(this, frame, game, goal)
            if (ghost != null) drawGhost(this, frame, ghost, ghostName, ghostStale, mascot, text, ghostStatus)
            HillDrawing.drawCar(this, frame, game, mascot)
            HillDrawing.drawHUD(this, palette, game, true, text, meters = shownDistance)
        }
    }

    /** 결승(출발 + 결승 m) — 체크 깃발 기둥. 혼자 판의 100 m 큰 깃발 글자를 덮지 않게 그 위로 올린다(맥 12-06 렌더). */
    fun drawFinish(scope: DrawScope, frame: HillFrame, game: HillGame, goal: Int) = with(scope) {
        val rawX = game.car.originX + goal.toLong() * HillFixed.one
        val x = (rawX.toDouble() / HillFrame.Q).toFloat()
        val sx = frame.sx(x)
        if (sx <= -40f || sx >= HillDrawing.logicalWidth + 40f) return@with
        val ground = (game.terrain.ground(rawX).toDouble() / HillFrame.Q).toFloat()
        val ppm = frame.ppm
        val base = frame.point(x, ground)
        val cell = max(2f, 0.22f * ppm)
        val lift = max(FINISH_POLE_HEIGHT * ppm, 46f + 3 * cell + 4f)
        val top = Offset(base.x, base.y - lift)
        drawLine(Color.White, base, top, strokeWidth = max(1.2f, 0.08f * ppm), cap = StrokeCap.Round)
        for (row in 0 until 3) {
            for (col in 0 until 5) {
                val ink = if ((row + col) % 2 == 0) Color.White else HillDuelPalette.flagDark
                drawRect(ink, Offset(top.x + col * cell, top.y + row * cell), Size(cell, cell))
            }
        }
    }

    /**
     * 상대 유령. 바퀴는 고정 자리(출발 자세) · 차체는 0.85 채움 + 선 · 전부 한 불투명도(0.38 · 끊기면 0.2). 이름표는 더 진하게(0.95 · 0.45).
     * 상대 판이 끝났으면([status] 결승 · 커피 끝) 이름표 오른쪽에 그 칩(유령 색 바탕 · 어두운 글자)을 붙인다(맥 24449481 `drawGhost`).
     */
    fun drawGhost(
        scope: DrawScope, frame: HillFrame, pose: HillDuelGhost.Pose, name: String, stale: Boolean, mascot: ImageBitmap?, text: HillTextKit,
        status: HillGame.DuelStatus? = null,
    ) = with(scope) {
        val ppm = frame.ppm
        val x = pose.x.toFloat()
        val y = pose.y.toFloat()
        val sx = frame.sx(x)
        if (sx <= -60f || sx >= HillDrawing.logicalWidth + 60f) return@with
        val alpha = HillDuelPalette.ghostAlpha(stale)
        val tint = HillDuelPalette.ghost
        val q = HillFrame.Q
        val wheelY = ((HillCar.wheelRadius + HillCar.startWheelGap - HillCar.startBodyLift).toDouble() / q).toFloat()
        val r = HillDrawing.wheelRadius
        withTransform({
            translate(sx, frame.sy(y))
            rotate(-(pose.angle * 180.0 / kotlin.math.PI).toFloat(), pivot = Offset.Zero)
            scale(ppm, -ppm, pivot = Offset.Zero)
        }) {
            for (wx in floatArrayOf((HillCar.rearAnchorX.toDouble() / q).toFloat(), (HillCar.frontAnchorX.toDouble() / q).toFloat())) {
                drawLine(tint.color(alpha), Offset(wx, HillDrawing.anchorY), Offset(wx, wheelY), strokeWidth = 0.09f)
                drawCircle(tint.color(0.35f * alpha), r, Offset(wx, wheelY))
                drawCircle(tint.color(alpha), r, Offset(wx, wheelY), style = Stroke(0.07f))
                drawCircle(tint.color(alpha), r * 0.3f, Offset(wx, wheelY))
            }
            if (mascot != null && mascot.width > 0 && mascot.height > 0) {
                val box = HillDrawing.mascotBox
                withTransform({
                    scale(1f, -1f, pivot = Offset.Zero)
                    translate(box.left, -box.bottom)
                    scale(box.width / mascot.width, box.height / mascot.height, pivot = Offset.Zero)
                }) {
                    drawImage(
                        mascot, IntOffset.Zero, IntSize(mascot.width, mascot.height), IntOffset.Zero, IntSize(mascot.width, mascot.height),
                        alpha = alpha, filterQuality = FilterQuality.High,
                    )
                }
            }
            val outline = HillDrawing.bodyOutline
            drawPath(outline, tint.color(0.85f * alpha))
            drawPath(outline, tint.color(alpha), style = Stroke(0.07f, join = StrokeJoin.Round))
        }
        // 이름표(유령보다 진하게 — 누구인지는 흐려도 읽혀야 한다).
        val tagAlpha = if (stale) 0.45f else 0.95f
        val label = text.layout(name, 9.5f, FontWeight.Black, tint.color(tagAlpha))
        val w = min(label.size.width.toFloat(), 120f) + 14f
        val chip = HillDuelNoticeText.ghostChip(status)?.let { text.layout(it, 9.5f, FontWeight.Black, HillDuelPalette.tagInk.copy(alpha = tagAlpha)) }
        val chipWidth = chip?.let { min(it.size.width.toFloat(), 120f) + 12f } ?: 0f
        val gap = if (chip == null) 0f else 4f
        val group = w + gap + chipWidth
        // 유령이 판 가장자리에 걸려도 이름표(+ 칩)는 판 안에 온전히 선다(12-06 렌더 05 — 왼쪽 끝에서 이름이 잘렸다).
        val groupX = min(max(sx, group / 2 + 4), HillDrawing.logicalWidth - group / 2 - 4)
        val center = Offset(groupX - group / 2 + w / 2, frame.sy(y) - 1.85f * ppm)
        val pillTopLeft = Offset(center.x - w / 2, center.y - 8f)
        drawRoundRect(HillDuelPalette.tagBack.copy(alpha = 0.75f * tagAlpha), pillTopLeft, Size(w, 16f), CornerRadius(8f))
        drawRoundRect(tint.color(tagAlpha), pillTopLeft, Size(w, 16f), CornerRadius(8f), style = Stroke(1f))
        drawText(label, topLeft = Offset(center.x - label.size.width / 2f, center.y - label.size.height / 2f))
        if (chip != null) {
            val chipCenter = Offset(groupX + group / 2 - chipWidth / 2, center.y)
            drawRoundRect(tint.color(tagAlpha), Offset(chipCenter.x - chipWidth / 2, chipCenter.y - 8f), Size(chipWidth, 16f), CornerRadius(8f))
            drawText(chip, topLeft = Offset(chipCenter.x - chip.size.width / 2f, chipCenter.y - chip.size.height / 2f))
        }
    }

    /** 결승 체크 깃발(세로 띠 — 진행 카드 끝). */
    fun drawFinishStrip(scope: DrawScope) = with(scope) {
        val cell = size.width / 2
        val rows = (size.height / cell).toInt()
        for (row in 0 until rows) {
            for (col in 0 until 2) {
                if ((row + col) % 2 == 0) drawRect(Color.White, Offset(col * cell, row * cell), Size(cell, cell))
            }
        }
        drawRect(Color.White.copy(alpha = 0.6f), style = Stroke(0.5f))
    }

    /** 바퀴 Y(차체 로컬 m) — 시험이 맥 값과 잰다. */
    val ghostWheelY: Float get() = ((HillCar.wheelRadius + HillCar.startWheelGap - HillCar.startBodyLift).toDouble() / HillFrame.Q).toFloat()
}
