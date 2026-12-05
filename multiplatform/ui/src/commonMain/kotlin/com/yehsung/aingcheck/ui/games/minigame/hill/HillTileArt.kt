// 원본: 없음 — 폰 게임 탭 타일(맥은 사이드바 기호 칸 · iOS 는 아직 폰에 없음). 색은 iOS `GamesTab.swift` 의 hill 기호 칸 두 색(밤 언덕
// `#1E3056` → `#4F7AD9`)과 판 그림([HillDrawing])의 땅 · 차를 그대로 쓴다 — 타일만 보고도 판과 같은 게임으로 읽히게.
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameStage
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** 타일 무대 두 색(iOS hill 기호 칸과 같은 밤 언덕). 게임 탭 '오늘 내 순위' 행 기호 칸도 이 두 색이다. */
val HillTileColors: List<Color> = listOf(Color(0xFF1E3056), Color(0xFF4F7AD9))

/** 허브 타일 그림(접근성은 부르는 쪽이 숨긴다 — 타일 글자가 말한다). */
@Composable
fun HillTileArt(art: MiniGameArt, modifier: Modifier = Modifier) {
    val mascot = art.flappySide
    Canvas(modifier) { drawHillTile(this, mascot) }
}

private val tileStars: List<Pair<Float, Float>> = listOf(0.10f to 12f, 0.28f to 24f, 0.46f to 9f, 0.62f to 20f, 0.84f to 11f, 0.93f to 30f)

/** 타일 무대: 밤 언덕 하늘 → 먼 능선 → 오르막 땅(풀 띠) → 비탈에 선 젤리 차(아잉이 탑승). 차는 판 그림과 같은 함수로 그린다. */
fun drawHillTile(scope: DrawScope, mascot: ImageBitmap?) = with(scope) {
    val w = size.width
    val h = size.height
    val u = 1.dp.toPx()
    drawRect(Brush.verticalGradient(HillTileColors))
    for ((x, y) in tileStars) drawCircle(Color.White.copy(alpha = 0.7f), u, Offset(w * x, y * u))
    // 먼 능선(판의 밤 무대 색).
    val night = HillPalette.of(MiniGameStage.night)
    val ridge = Path().apply {
        moveTo(0f, h)
        var x = 0f
        while (x <= w) {
            lineTo(x, h * 0.58f - 10 * u * sin(x / (34 * u) + 0.6f) - 5 * u * sin(x / (13 * u)))
            x += 4 * u
        }
        lineTo(w, h)
        close()
    }
    drawPath(ridge, night.far.color)
    // 오르막 땅: 왼쪽 아래 → 오른쪽 위 비탈(약 14°).
    val day = HillPalette.of(MiniGameStage.day)
    val slope = (14.0 * PI / 180.0).toFloat()
    fun groundY(x: Float): Float = h * 0.86f - (x - w * 0.5f) * kotlin.math.tan(slope) - 3 * u * sin(x / (40 * u))
    val surface = Path().apply {
        moveTo(-4 * u, groundY(-4 * u))
        var x = -4 * u
        while (x <= w + 4 * u) {
            lineTo(x, groundY(x))
            x += 4 * u
        }
    }
    val fill = Path().apply {
        addPath(surface)
        lineTo(w + 4 * u, h + 4 * u)
        lineTo(-4 * u, h + 4 * u)
        close()
    }
    drawPath(fill, Brush.verticalGradient(listOf(day.dirtLit.color, day.dirt.color), startY = h * 0.6f, endY = h))
    drawPath(surface, day.grass.color, style = Stroke(4 * u, cap = StrokeCap.Round, join = StrokeJoin.Round))
    translate(0f, -1.6f * u) { drawPath(surface, day.grassLight.color(0.35f), style = Stroke(1.1f * u, join = StrokeJoin.Round)) }
    // 차(판과 같은 그림 · 같은 비율 — 1 m = 21dp). 바퀴는 비탈에 닿게 놓는다.
    val ppm = 21 * u
    val cx = w * 0.48f
    val angle = slope
    val wheelR = HillDrawing.wheelRadius * ppm
    val ax = HillDrawing.anchorX
    // 바퀴 중심(차체 로컬 → 화면): 축 아래 0.40 m.
    fun local(lx: Float, ly: Float, centerY: Float): Offset =
        Offset(cx + (lx * cos(angle) - ly * sin(angle)) * ppm, centerY - (lx * sin(angle) + ly * cos(angle)) * ppm)
    val wheelLocalY = HillDrawing.anchorY - 0.40f
    // 차체 중심 높이: 앞바퀴 · 뒷바퀴가 땅에 닿도록(두 바퀴 접점 평균).
    val rearGuess = local(-ax, wheelLocalY, 0f)
    val frontGuess = local(ax, wheelLocalY, 0f)
    val centerY = ((groundY(rearGuess.x) - wheelR - rearGuess.y) + (groundY(frontGuess.x) - wheelR - frontGuess.y)) / 2
    for (lx in floatArrayOf(-ax, ax)) {
        val a = local(lx, HillDrawing.anchorY, centerY)
        val c = local(lx, wheelLocalY, centerY)
        drawLine(HillDrawing.axle.color, a, c, strokeWidth = maxOf(1.2f * u, 0.09f * ppm), cap = StrokeCap.Round)
    }
    for (lx in floatArrayOf(-ax, ax)) HillDrawing.drawWheel(this, local(lx, wheelLocalY, centerY), wheelR, 0.4f)
    withTransform({
        translate(cx, centerY)
        rotate((-angle * 180.0 / PI).toFloat(), pivot = Offset.Zero)
        scale(ppm, -ppm, pivot = Offset.Zero)
    }) {
        HillDrawing.drawCarBodyLocal(this, mascot, 0f)
    }
}
