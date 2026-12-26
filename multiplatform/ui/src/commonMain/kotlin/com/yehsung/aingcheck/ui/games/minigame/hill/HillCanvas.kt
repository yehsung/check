// 원본: Sources/check/MiniGameHill.swift @ 3f0dac96 (HillRGB · HillPalette · HillFrame · HillDrawing · HillOverlay — 맥 잎 뷰 그림 한 벌)
//
// 아잉 언덕 드라이브(2026-12-06) 폰 판 그림 — Compose Canvas 한 장 + 글자 겹(커피 팝 · 시작/결과 카드).
// 그림은 맥 `HillDrawing` 을 **같은 순서 · 같은 논리 좌표(292×302) · 같은 색**으로 옮겼다: 하늘 → 먼 능선 둘 → 땅 → 표지(말뚝 · 큰 깃발 ·
// 내 최고) → 커피 컵 → 차(그림자 · 축 · 바퀴 · 아잉이 · 차체) → 끝 말풍선 → 위 화면(커피 막대 · 거리 · 단계 칩 · 다음 커피).
// 무대 섞기는 **sRGB 값으로** 한다(Compose `lerp(Color, Color)` 는 Oklab 이라 맥과 색이 갈린다 — 그래서 [HillRGB] 를 따로 둔다).
// 글자는 밀도 1 의 TextMeasurer 로 잰다 — 캔버스 변환이 논리 단위를 픽셀로 키우므로 글자 크기도 논리 단위(맥 pt)와 같다.
//
// ⚠️ 흐림 필터 · 반복 애니메이션 금지(맥 머리 주석과 같은 까닭) — 부드러운 빛은 전부 방사 그라디언트다.
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameCanvas
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.MiniGameRandom
import com.yehsung.aingcheck.core.rules.minigame.MiniGameStage
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCar
import com.yehsung.aingcheck.core.rules.minigame.hill.HillFixed
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntText
import com.yehsung.aingcheck.core.rules.minigame.hill.HillTerrain
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.HillCoffeePop
import com.yehsung.aingcheck.ui.games.minigame.GamesOverlayCard
import com.yehsung.aingcheck.ui.games.minigame.GamesScorePop
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.MiniGameProjection
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.games.minigame.centeredAt
import com.yehsung.aingcheck.ui.games.minigame.paint
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

// MARK: - 색

/** sRGB 세 값(0…1). 무대 사이 30 m 섞기를 **색 값으로** 하려고 둔다(맥 `HillRGB`). */
data class HillRGB(val r: Float, val g: Float, val b: Float) {
    fun mixed(other: HillRGB, t: Float): HillRGB = HillRGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    val color: Color get() = Color(r, g, b, 1f)
    fun color(alpha: Float): Color = Color(r, g, b, alpha.coerceIn(0f, 1f))

    companion object {
        fun hex(value: Int): HillRGB = HillRGB(((value shr 16) and 0xFF) / 255f, ((value shr 8) and 0xFF) / 255f, (value and 0xFF) / 255f)
        fun of(color: Color): HillRGB = HillRGB(color.red, color.green, color.blue)
    }
}

/**
 * 언덕 판 한 장의 색 — 하늘 무대(`MiniGameStage` 다섯)에서 온다(맥 `HillPalette`). 땅도 무대를 따른다: 흙 = structureDeep · 흙 윗결 =
 * structureDeepLit · 풀 띠 = structure · 풀 빛 = structureEdge.
 */
data class HillPalette(
    val skyTop: HillRGB,
    val skyBottom: HillRGB,
    val far: HillRGB,
    val near: HillRGB,
    val dirt: HillRGB,
    val dirtLit: HillRGB,
    val grass: HillRGB,
    val grassLight: HillRGB,
    val glow: HillRGB,
    val stars: Double,
    /** 무대 번호(섞는 중이면 소수 — 해 · 달 · 구름의 불투명도를 가른다). */
    val stageIndex: Double,
) {
    fun mixed(o: HillPalette, t: Double): HillPalette {
        val f = t.toFloat()
        return HillPalette(
            skyTop.mixed(o.skyTop, f), skyBottom.mixed(o.skyBottom, f), far.mixed(o.far, f), near.mixed(o.near, f),
            dirt.mixed(o.dirt, f), dirtLit.mixed(o.dirtLit, f), grass.mixed(o.grass, f), grassLight.mixed(o.grassLight, f), glow.mixed(o.glow, f),
            stars + (o.stars - stars) * t, stageIndex + (o.stageIndex - stageIndex) * t,
        )
    }

    companion object {
        fun of(stage: MiniGameStage): HillPalette {
            val p = stage.paint
            return HillPalette(
                HillRGB.of(p.skyTop), HillRGB.of(p.skyBottom), HillRGB.of(p.far), HillRGB.of(p.near),
                HillRGB.of(p.structureDeep), HillRGB.of(p.structureDeepLit), HillRGB.of(p.structure), HillRGB.of(p.structureEdge), HillRGB.of(p.glow),
                stage.starCount.toDouble(), stage.id.toDouble(),
            )
        }

        /** 다섯 무대의 색(한 번만 푼다). */
        val stages: List<HillPalette> by lazy { MiniGameStage.all.map { of(it) } }

        /** 거리 m 의 하늘: `HillGame.skyThresholdMeters` 에서 다음 무대로 넘어가며 `skyBlendMeters`(30 m) 동안 섞는다(§2.7). */
        fun forDistance(meters: Double): HillPalette {
            val thresholds = HillGame.skyThresholdMeters
            val blend = HillGame.skyBlendMeters.toDouble()
            var index = 0
            for ((i, threshold) in thresholds.withIndex()) if (meters >= threshold) index = i
            index = min(index, stages.size - 1)
            val into = meters - thresholds[index]
            if (index > 0 && into < blend) return stages[index - 1].mixed(stages[index], max(0.0, into) / blend)
            return stages[index]
        }
    }
}

// MARK: - 카메라 · 보간된 자세

/** 그리기 한 장 — 직전 걸음 자세와 지금 자세를 `interpolationPermille` 로 섞은 값(m · 라디안, y 위)과 논리 px 투영(§5.2, 맥 `HillFrame`). */
class HillFrame(game: HillGame) {
    val cx: Float
    val cy: Float
    /** 차체 각(라디안, 반시계 +). */
    val angle: Float
    val rearX: Float
    val rearY: Float
    val frontX: Float
    val frontY: Float
    val rearSpin: Float
    val frontSpin: Float
    /** 젤리 눌림(비율). */
    val wob: Float
    val camX: Float
    val camY: Float
    /** px/m = 30 × zoom. */
    val ppm: Float

    init {
        // 머리가 닿아 끝났으면 닿은 순간에 멈춘 채 그린다(엔진은 그 뒤에도 구른다 — 그대로 그리면 아잉이가 땅에 묻힌다).
        val p0 = game.headTouchPose ?: game.previousPose
        val p1 = game.headTouchPose ?: game.pose
        val f = game.interpolationPermille.coerceIn(0, 1_000) / 1_000.0
        fun m(a: Long, b: Long): Float = ((a.toDouble() + (b.toDouble() - a.toDouble()) * f) / Q).toFloat()
        fun turn(a: Long, b: Long): Float =
            ((a.toDouble() + HillGame.Pose.angleDelta(a, b).toDouble() * f) / HillFixed.turn.toDouble() * 2 * PI).toFloat()
        cx = m(p0.cx, p1.cx)
        cy = m(p0.cy, p1.cy)
        angle = turn(p0.a, p1.a)
        rearX = m(p0.rearX, p1.rearX)
        rearY = m(p0.rearY, p1.rearY)
        frontX = m(p0.frontX, p1.frontX)
        frontY = m(p0.frontY, p1.frontY)
        rearSpin = turn(p0.rearSpin, p1.rearSpin)
        frontSpin = turn(p0.frontSpin, p1.frontSpin)
        wob = m(p0.wob, p1.wob)
        camX = m(p0.camX, p1.camX)
        camY = m(p0.camY, p1.camY)
        ppm = HillGame.pixelsPerMeterAtZoomOne * m(p0.zoom, p1.zoom)
    }

    /** 세계 x(m) → 논리 px. */
    fun sx(x: Float): Float = HillGame.screenAnchorX + (x - camX) * ppm
    /** 세계 y(m, 위 +) → 논리 px(아래 +). */
    fun sy(y: Float): Float = HillGame.screenAnchorY - (y - camY) * ppm
    fun point(x: Float, y: Float): Offset = Offset(sx(x), sy(y))

    /** 차체 로컬(m, y 위) → 세계(m). */
    fun world(lx: Float, ly: Float): Pair<Float, Float> =
        (cx + lx * cos(angle) - ly * sin(angle)) to (cy + lx * sin(angle) + ly * cos(angle))

    companion object {
        val Q: Double = HillFixed.one.toDouble()
    }
}

// MARK: - 글자(캔버스 안)

/**
 * 캔버스 안 글자 재기 한 벌 — 밀도 1(글자 크기 = 논리 단위)이라 캔버스 변환이 맥 pt 와 같은 크기로 키운다.
 * 바탕 글자 모양([base])은 테마 글꼴로 시작한다(부르는 쪽 [rememberHillTextKit] — OS 기본 글꼴로 떨어지면 러너마다 글자가 갈린다).
 */
class HillTextKit(val measurer: TextMeasurer, val base: TextStyle) {
    fun layout(text: String, size: Float, weight: FontWeight, color: Color): TextLayoutResult =
        measurer.measure(AnnotatedString(text), base.copy(fontSize = size.sp, fontWeight = weight, color = color), softWrap = false)

    fun layout(text: AnnotatedString, color: Color): TextLayoutResult =
        measurer.measure(text, base.copy(color = color), softWrap = false)
}

@Composable
internal fun rememberHillTextKit(): HillTextKit {
    val resolver = LocalFontFamilyResolver.current
    val base = TextStyle(
        fontFamily = canvasFont(),
    )
    return remember(resolver, base) { HillTextKit(TextMeasurer(resolver, Density(1f, 1f), LayoutDirection.Ltr, cacheSize = 24), base) }
}

private enum class Anchor { Center, Leading, Trailing }

private fun DrawScope.drawLabel(layout: TextLayoutResult, at: Offset, anchor: Anchor) {
    val w = layout.size.width.toFloat()
    val h = layout.size.height.toFloat()
    val x = when (anchor) {
        Anchor.Center -> at.x - w / 2
        Anchor.Leading -> at.x
        Anchor.Trailing -> at.x - w
    }
    drawText(layout, topLeft = Offset(x, at.y - h / 2))
}

// MARK: - 그림(Canvas 한 장)

/** 판 그림(맥 `HillDrawing`). 전부 **논리 292×302** 에서 그리고 캔버스 크기로 비율 유지 확대한다. */
object HillDrawing {
    val logicalWidth: Float = MiniGameCanvas.logicalWidth.toFloat()
    val logicalHeight: Float = MiniGameCanvas.logicalHeight.toFloat()

    // 색(설계서 §4 · 시안 `mac.png`).
    val bodyTop: HillRGB = HillRGB.hex(0xE4DAFF)
    val bodyBottom: HillRGB = HillRGB.hex(0xB49EFF)
    /** 차체 대표색(설계서 §4 `#C9B8FF`) — 카드 강조색으로도 쓴다. */
    val body: HillRGB = HillRGB.hex(0xC9B8FF)
    val bodyLine: HillRGB = HillRGB.hex(0x7D6BCF)
    val axle: HillRGB = HillRGB.hex(0x8F7BE0)
    val light: HillRGB = HillRGB.hex(0xFFE8A8)
    val tire: HillRGB = HillRGB.hex(0x2B2E3D)
    val fuel: HillRGB = HillRGB.hex(0x8AF0BF)
    val fuelWarning: HillRGB = HillRGB.hex(0xFF7375)
    val plate: HillRGB = HillRGB.hex(0x070912)
    val myBestFlag: HillRGB = HillRGB.hex(0x54ABFF)
    val bigFlag: HillRGB = HillRGB.hex(0xFFB854)
    val cupBand: HillRGB = HillRGB.hex(0xA8683C)

    /** 말뚝 간격 · 큰 깃발 간격(m, §2.7). */
    const val postEveryMeters: Int = 50
    const val flagEveryMeters: Int = 500
    /** 바퀴 반지름(m). */
    val wheelRadius: Float = (HillCar.wheelRadius.toDouble() / HillFixed.one).toFloat()
    /** 축이 차체에 붙는 자리(차체 로컬 m). */
    val anchorX: Float = (HillCar.frontAnchorX.toDouble() / HillFixed.one).toFloat()
    val anchorY: Float = (HillCar.anchorY.toDouble() / HillFixed.one).toFloat()

    /** 별 자리 씨앗(맥과 같은 값 — 프레임마다 같은 자리). */
    const val STAR_SEED: ULong = 0x48115EEDuL

    fun draw(scope: DrawScope, game: HillGame, bestScore: Long, reduceMotion: Boolean, mascot: ImageBitmap?, text: HillTextKit) = with(scope) {
        val palette = HillPalette.forDistance(game.score.toDouble())
        // 레터박스 여백까지 하늘로 덮는다 — 판이 액자 속 그림처럼 보이지 않게.
        drawRect(palette.skyTop.color)
        val t = MiniGameProjection(size, MiniGameCanvas.logicalSize)
        withTransform({
            translate(t.origin.x, t.origin.y)
            scale(t.scale, t.scale, pivot = Offset.Zero)
        }) {
            val frame = HillFrame(game)
            drawSky(this, palette, frame)
            drawGround(this, palette, frame, game)
            drawMarkers(this, frame, game, bestScore, text)
            drawCoffeeCups(this, frame, game)
            drawCar(this, frame, game, mascot)
            drawEndBubble(this, frame, game, text)
            drawHUD(this, palette, game, reduceMotion, text)
        }
    }

    // MARK: 하늘

    fun drawSky(scope: DrawScope, palette: HillPalette, frame: HillFrame) = with(scope) {
        val w = logicalWidth
        val h = logicalHeight
        drawRect(
            Brush.verticalGradient(0f to palette.skyTop.color, 0.78f to palette.skyBottom.color, startY = 0f, endY = h),
            topLeft = Offset(-2f, -2f), size = Size(w + 4, h + 4),
        )
        // 별 — 자리는 고정. 섞는 중이면 개수도 섞인다.
        val starCount = palette.stars.roundToInt()
        if (starCount > 0) {
            val rng = MiniGameRandom(STAR_SEED)
            val radii = floatArrayOf(0.6f, 0.7f, 0.9f, 1.1f, 1.3f)
            repeat(starCount) {
                val x = 4 + rng.unit().toFloat() * (w - 8)
                val y = 4 + rng.unit().toFloat() * 146
                val r = radii[(rng.unit() * 5).toInt() % 5]
                val opacity = 0.35 + rng.unit() * 0.6
                drawCircle(Color.White.copy(alpha = opacity.toFloat()), r, Offset(x, y))
            }
        }
        // 해(한낮 · 노을) · 달(밤 · 오로라).
        val sunWeight = max(0.0, 1 - abs(palette.stageIndex - 1)) + max(0.0, 1 - abs(palette.stageIndex - 2)) * 0.8
        if (sunWeight > 0.01) {
            val set = (palette.stageIndex - 1).coerceIn(0.0, 1.0).toFloat()
            val center = Offset(78 + (212 - 78) * set, 70 + (138 - 70) * set)
            halo(this, center, 15 * 2.4f, palette.glow, (0.38 * sunWeight).toFloat())
            drawCircle(palette.glow.color((0.95 * sunWeight).toFloat()), 15f, center)
        }
        val moonWeight = min(1.0, max(0.0, palette.stageIndex - 2)).toFloat()
        if (moonWeight > 0.01f) {
            val center = Offset(62f, 92f)
            val r = 13f
            halo(this, center, r * 2.6f, palette.glow, 0.38f * moonWeight)
            // 초승달은 **빼기 모양**으로 그린다 — 하늘색 원을 덮어 깎으면 그라디언트 하늘에 덮은 원이 비친다.
            val cut = Offset(center.x + r * 0.42f, center.y - r * 0.18f)
            val disc = Path().apply { addOval(Rect(center, r)) }
            val bite = Path().apply { addOval(Rect(cut, r * 0.92f)) }
            val moon = Path().apply { op(disc, bite, PathOperation.Difference) }
            drawPath(moon, Color(0.918f, 0.949f, 1f, moonWeight))
        }
        // 구름 몇 점(한낮).
        val cloudWeight = max(0.0, 1 - abs(palette.stageIndex - 1)).toFloat()
        if (cloudWeight > 0.01f) {
            val drift = frame.camX * 1.2f
            for ((cx, cy, k) in CLOUDS) {
                val x = (cx - drift) % (w + 60)
                val px = if (x < -30) x + w + 60 else x
                for ((dx, dy, rx, ry) in listOf(
                    floatArrayOf(0f, 0f, 22 * k, 7 * k), floatArrayOf(-8 * k, -5 * k, 10 * k, 7 * k), floatArrayOf(7 * k, -7 * k, 12 * k, 9 * k),
                )) {
                    drawOval(Color.White.copy(alpha = 0.16f * cloudWeight), Offset(px + dx - rx, cy + dy - ry), Size(rx * 2, ry * 2))
                }
            }
        }
        // 먼 능선 · 가까운 능선(장식 — 시차 0.2 · 0.4, 설계서 §4). 땅 높이와 무관한 화면 고정 띠다.
        ridge(this, palette.far.color, 168f, frame.camX * 30 * 0.2f, far = true)
        ridge(this, palette.near.color, 205f, frame.camX * 30 * 0.4f, far = false)
        drawRect(
            Brush.verticalGradient(0f to palette.glow.color(0f), 0.6f to palette.glow.color(0.07f), 1f to palette.glow.color(0f), startY = 150f, endY = 220f),
            topLeft = Offset(0f, 150f), size = Size(w, 70f),
        )
    }

    private val CLOUDS: List<Triple<Float, Float, Float>> = listOf(Triple(52f, 118f, 1.0f), Triple(218f, 132f, 0.8f), Triple(150f, 96f, 0.6f))

    private fun halo(scope: DrawScope, center: Offset, radius: Float, color: HillRGB, opacity: Float) = with(scope) {
        drawCircle(Brush.radialGradient(listOf(color.color(opacity), color.color(0f)), center = center, radius = radius), radius, center)
    }

    private fun ridge(scope: DrawScope, color: Color, base: Float, shift: Float, far: Boolean) = with(scope) {
        val w = logicalWidth
        val path = Path()
        path.moveTo(-10f, logicalHeight)
        var x = -10f
        while (x <= w + 10) {
            val s = (x + shift).toDouble()
            val y = if (far) {
                base - 26 * sin(s * 0.021 + 1.3) - 14 * sin(s * 0.057 + 0.4) - 6 * sin(s * 0.13)
            } else {
                base - 14 * sin(s * 0.03 + 2.1) - 7 * sin(s * 0.075 + 1)
            }
            path.lineTo(x, y.toFloat())
            x += 5
        }
        path.lineTo(w + 10, logicalHeight)
        path.close()
        drawPath(path, color)
    }

    // MARK: 땅

    /** 보이는 땅 마디(0.5 m 간격 — 엔진 `HillTerrain.node` 와 같은 자리라 그림이 물리와 한 점도 안 어긋난다). */
    fun groundPoints(frame: HillFrame, terrain: HillTerrain): Pair<Long, List<Offset>> {
        val node = HillTerrain.node / HillFrame.Q
        val half = ((logicalWidth / 2 + 24) / frame.ppm).toDouble()
        val x0 = (frame.camX - half) / node
        val x1 = (frame.camX + half) / node
        val points = ArrayList<Offset>()
        val firstNode = floor(x0).toLong()
        val last = ceil(x1).toLong()
        var i = firstNode
        while (i <= last) {
            val raw = i * HillTerrain.node
            val y = terrain.ground(raw) / HillFrame.Q
            points.add(frame.point((raw / HillFrame.Q).toFloat(), y.toFloat()))
            i += 1
        }
        return firstNode to points
    }

    private fun polyline(points: List<Offset>): Path = Path().apply {
        moveTo(points[0].x, points[0].y)
        for (k in 1 until points.size) lineTo(points[k].x, points[k].y)
    }

    fun drawGround(scope: DrawScope, palette: HillPalette, frame: HillFrame, game: HillGame) = with(scope) {
        val (firstIndex, points) = groundPoints(frame, game.terrain)
        // 묘기 코스(12-18): 고리 뒤 → 골짜기 · 다리 밑 어둠 → 끊긴 땅 줄들 → 물 · 가속 판 · 다리. 고전 코스는 한 줄 그대로.
        HillStuntPainter.drawBack(this, game, frame, palette, logicalWidth)
        HillStuntPainter.drawVoids(this, game, firstIndex, points.size, frame, palette, logicalHeight)
        // 점프대 두 판 칸은 땅 줄을 밑 선까지 내린다(판은 그 위에 지은 철제 구조물로 — HillStuntKicker).
        val surface = HillStuntKicker.flattenRamps(firstIndex, points, game, frame)
        for ((runFirst, runPoints) in HillStuntPainter.runs(firstIndex, surface, game.terrain.stunt)) {
            if (runPoints.size >= 2) drawGroundRun(this, palette, runFirst, runPoints)
        }
        HillStuntPainter.drawFront(this, game, frame, palette, logicalWidth)
    }

    /** 끊긴 데 없는 땅 한 줄(흙 · 결 · 자갈 · 풀 — 설계서 §4). */
    fun drawGroundRun(scope: DrawScope, palette: HillPalette, firstIndex: Long, points: List<Offset>) = with(scope) {
        if (points.isEmpty()) return@with
        val first = points.first()
        val last = points.last()
        val surface = polyline(points)
        val fill = polyline(points).apply {
            lineTo(last.x, logicalHeight + 30)
            lineTo(first.x, logicalHeight + 30)
            close()
        }
        val top = points.minOf { it.y }
        val span = max(1f, logicalHeight + 30 - top)
        drawPath(
            fill,
            Brush.verticalGradient(
                0f to palette.dirtLit.color, min(1f, 0.22f * 200 / span) to palette.dirt.color, 1f to palette.dirt.color,
                startY = top, endY = logicalHeight + 30,
            ),
        )
        // 흙 결 두 줄(표면을 따라 내려간 옅은 줄).
        for ((offset, opacity, width) in listOf(Triple(15f, 0.45f, 2.0f), Triple(31f, 0.28f, 1.5f))) {
            translate(0f, offset) {
                drawPath(surface, palette.dirtLit.color(opacity), style = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
        // 자갈 — 세계 마디에 묶어 땅과 같이 흐른다(화면 자리에 묶으면 차가 달릴 때 흙이 끓는다).
        for ((k, p) in points.withIndex()) {
            if (k % 2 != 0) continue
            val index = firstIndex + k
            val h = HillFixed.mix64(index.toULong() xor 0xC0FFEE00uL)
            val dy = 8 + (h and 0xFFuL).toFloat() / 255 * 52
            val r = 1.0f + ((h shr 8) and 0xFFuL).toFloat() / 255 * 1.2f
            val dx = (((h shr 16) and 0xFFuL).toFloat() / 255 - 0.5f) * 12
            val opacity = 0.35f + ((h shr 24) and 0xFFuL).toFloat() / 255 * 0.35f
            drawOval(palette.dirtLit.color(opacity), Offset(p.x + dx - r * 1.3f, p.y + dy - r), Size(r * 2.6f, r * 2))
        }
        // 풀 띠 5px + 빛 1.4px(35%) — 설계서 §4.
        drawPath(surface, palette.grass.color, style = Stroke(5.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        translate(0f, -2.2f) {
            drawPath(surface, palette.grassLight.color(0.35f), style = Stroke(1.4f, join = StrokeJoin.Round))
        }
        // 풀 몇 포기(세계 마디에 묶는다).
        val tufts = Path()
        for ((k, p) in points.withIndex()) {
            if ((firstIndex + k) % 4 != 0L) continue
            tufts.moveTo(p.x - 2, p.y - 1); tufts.lineTo(p.x - 3.2f, p.y - 5)
            tufts.moveTo(p.x, p.y - 1.5f); tufts.lineTo(p.x + 0.3f, p.y - 6.5f)
            tufts.moveTo(p.x + 2, p.y - 1); tufts.lineTo(p.x + 3.6f, p.y - 4.6f)
        }
        drawPath(tufts, palette.grass.color, style = Stroke(1.3f, cap = StrokeCap.Round))
    }

    // MARK: 표지

    /** 거리 m 의 땅 위 자리(논리 px). */
    fun groundPoint(meters: Int, frame: HillFrame, game: HillGame, originX: Long): Offset {
        val raw = originX + meters.toLong() * HillFixed.one
        val y = game.terrain.ground(raw) / HillFrame.Q
        return frame.point((raw / HillFrame.Q).toFloat(), y.toFloat())
    }

    /** 말뚝 · 깃발 글자("550 m"). */
    fun meterLabel(meters: Int): String = MiniGameKind.hill.scoreText(meters)

    fun drawMarkers(scope: DrawScope, frame: HillFrame, game: HillGame, bestScore: Long, text: HillTextKit) = with(scope) {
        val originX = game.car.originX
        val origin = originX / HillFrame.Q
        val half = ((logicalWidth / 2 + 60) / frame.ppm).toDouble()
        val from = ceil((frame.camX - half - origin) / postEveryMeters).toInt()
        val to = floor((frame.camX + half - origin) / postEveryMeters).toInt()
        val lo = max(1, from)
        if (lo <= to) {
            for (k in lo..to) {
                val meters = k * postEveryMeters
                if (meters > HillGame.maxScore) break
                val p = groundPoint(meters, frame, game, originX)
                if (meters % flagEveryMeters == 0) {
                    flag(this, p, meterLabel(meters), bigFlag, HillRGB.hex(0x3A2410), text)
                } else {
                    post(this, p, meterLabel(meters), text)
                }
            }
        }
        // 내 최고 깃발(로컬 최고 거리 — §2.7). 0 이면 아직 없다.
        if (bestScore > 0) {
            val p = groundPoint(bestScore.coerceAtMost(HillGame.maxScore.toLong()).toInt(), frame, game, originX)
            if (p.x > -40 && p.x < logicalWidth + 40) flag(this, p, "내 최고", myBestFlag, HillRGB(1f, 1f, 1f), text)
        }
    }

    private fun post(scope: DrawScope, p: Offset, label: String, text: HillTextKit) = with(scope) {
        drawLine(Color(0.91f, 0.86f, 0.75f), Offset(p.x, p.y + 1), Offset(p.x, p.y - 19), strokeWidth = 2.2f, cap = StrokeCap.Round)
        val layout = text.layout(label, 7.5f, FontWeight.ExtraBold, Color(0.36f, 0.23f, 0.12f))
        val tw = layout.size.width.toFloat()
        val rect = Rect(Offset(p.x - (tw + 9) / 2, p.y - 32), Size(tw + 9, 13f))
        drawRoundRect(Color(1f, 0.97f, 0.88f), rect.topLeft, rect.size, CornerRadius(4f))
        drawRoundRect(Color(0.91f, 0.78f, 0.47f), rect.topLeft, rect.size, CornerRadius(4f), style = Stroke(0.8f))
        drawLabel(layout, rect.center, Anchor.Center)
    }

    private fun flag(scope: DrawScope, p: Offset, label: String, color: HillRGB, ink: HillRGB, text: HillTextKit) = with(scope) {
        val h = 46f
        drawLine(Color(0.96f, 0.95f, 0.98f), Offset(p.x, p.y + 1), Offset(p.x, p.y - h), strokeWidth = 2f, cap = StrokeCap.Round)
        drawCircle(color.color, 2.2f, Offset(p.x, p.y - h - 1.5f))
        val layout = text.layout(label, 8.5f, FontWeight.ExtraBold, ink.color)
        val w = layout.size.width + 12f
        val pennant = Path().apply {
            moveTo(p.x + 1, p.y - h + 1)
            lineTo(p.x + 1 + w, p.y - h + 1)
            lineTo(p.x + 1 + w - 5, p.y - h + 9)
            lineTo(p.x + 1 + w, p.y - h + 17)
            lineTo(p.x + 1, p.y - h + 17)
            close()
        }
        drawPath(pennant, color.color)
        drawLabel(layout, Offset(p.x + 6, p.y - h + 9), Anchor.Leading)
    }

    // MARK: 커피 컵

    fun drawCoffeeCups(scope: DrawScope, frame: HillFrame, game: HillGame) = with(scope) {
        val meters = HillGame.coffeeMeters
        if (game.nextCoffee >= meters.size) return@with
        for (index in game.nextCoffee until meters.size) {
            val world = game.coffeeWorld(index)
            val x = (world.first / HillFrame.Q).toFloat()
            val sx = frame.sx(x)
            if (sx > logicalWidth + 40) break
            if (sx <= -40) continue
            // 컵은 땅에 앉는다(줍는 판정 높이 = 땅 + 0.55 m 는 컵 꼭대기 쯤이다).
            val groundY = (game.terrain.ground(world.first) / HillFrame.Q).toFloat()
            cup(this, Offset(sx, frame.sy(groundY) + 0.5f), frame.ppm)
        }
    }

    /** 커피 컵 — 흰 종이컵 + 갈색 띠 + 연보라 뚜껑 + 김 두 줄(높이 0.58 m, 동전 모양 금지 — §4). */
    fun cup(scope: DrawScope, p: Offset, s: Float) = with(scope) {
        val h = 0.58f * s
        val wt = 0.44f * s
        val wb = 0.32f * s
        val top = p.y - h
        halo(this, Offset(p.x, p.y - h * 0.55f), h * 1.05f, light, 0.55f)
        val paper = Path().apply {
            moveTo(p.x - wt / 2, top + h * 0.18f)
            lineTo(p.x + wt / 2, top + h * 0.18f)
            lineTo(p.x + wb / 2, p.y)
            lineTo(p.x - wb / 2, p.y)
            close()
        }
        drawPath(paper, Color.White)
        drawPath(paper, Color(0.79f, 0.77f, 0.85f), style = Stroke(0.6f))
        fun half(y: Float): Float = wt / 2 + (wb / 2 - wt / 2) * ((y - (top + h * 0.18f)) / (h * 0.82f))
        val y1 = top + h * 0.42f
        val y2 = top + h * 0.70f
        val band = Path().apply {
            moveTo(p.x - half(y1), y1)
            lineTo(p.x + half(y1), y1)
            lineTo(p.x + half(y2), y2)
            lineTo(p.x - half(y2), y2)
            close()
        }
        drawPath(band, cupBand.color)
        val dot = h * 0.07f
        drawCircle(light.color(0.9f), dot, Offset(p.x, (y1 + y2) / 2))
        val lidTopLeft = Offset(p.x - wt / 2 - h * 0.05f, top + h * 0.07f)
        val lidSize = Size(wt + h * 0.10f, h * 0.13f)
        drawRoundRect(body.color, lidTopLeft, lidSize, CornerRadius(h * 0.06f))
        drawRoundRect(bodyLine.color, lidTopLeft, lidSize, CornerRadius(h * 0.06f), style = Stroke(0.6f))
        val knobTopLeft = Offset(p.x - wt * 0.28f, top)
        val knobSize = Size(wt * 0.56f, h * 0.09f)
        drawRoundRect(body.color, knobTopLeft, knobSize, CornerRadius(h * 0.04f))
        drawRoundRect(bodyLine.color, knobTopLeft, knobSize, CornerRadius(h * 0.04f), style = Stroke(0.6f))
        for (dx in floatArrayOf(-0.08f * s, 0.08f * s)) {
            val x = p.x + dx
            val y = top - h * 0.08f
            val steam = Path().apply {
                moveTo(x, y)
                quadraticTo(x - h * 0.12f, y - h * 0.16f, x, y - h * 0.32f)
                quadraticTo(x + h * 0.12f, y - h * 0.48f, x, y - h * 0.64f)
            }
            drawPath(steam, Color.White.copy(alpha = 0.75f), style = Stroke(max(1f, h * 0.07f), cap = StrokeCap.Round))
        }
    }

    // MARK: 차

    /** 차체 윤곽(차체 로컬 m, y 위). 시안 `gen.py` 의 `bpath` 그대로 — 앞(+x)이 둥근 젤리 장난감 차. */
    val bodyOutline: Path
        get() = Path().apply {
            moveTo(-1.06f, -0.34f)
            lineTo(0.96f, -0.34f)
            quadraticTo(1.34f, -0.34f, 1.34f, -0.04f)
            quadraticTo(1.33f, 0.22f, 1.08f, 0.26f)
            lineTo(0.52f, 0.28f)
            quadraticTo(0.41f, 0.29f, 0.37f, 0.23f)
            quadraticTo(0.05f, 0.15f, -0.42f, 0.17f)
            quadraticTo(-0.80f, 0.19f, -0.90f, 0.33f)
            quadraticTo(-0.97f, 0.50f, -1.13f, 0.50f)
            quadraticTo(-1.34f, 0.50f, -1.34f, 0.24f)
            lineTo(-1.34f, -0.10f)
            quadraticTo(-1.34f, -0.34f, -1.06f, -0.34f)
            close()
        }

    /** 아잉이 그림 상자(차체 로컬 m, y 위 — 설계서 §4: x −0.95~0.35, y 0.03~1.33). */
    val mascotBox: Rect = Rect(-0.95f, 0.03f, -0.95f + 1.30f, 0.03f + 1.30f)
    /** 젤리 출렁의 기준점(발밑 — 차체 로컬 m). */
    val squashAnchor: Offset = Offset(-0.30f, 0.13f)

    fun drawCar(scope: DrawScope, frame: HillFrame, game: HillGame, mascot: ImageBitmap?) = with(scope) {
        val ppm = frame.ppm
        // 땅 그림자(차 밑 타원 — 비탈을 따라 눕는다).
        val gx = frame.cx
        val rawX = (gx.toDouble() * HillFrame.Q).toLong()
        val g0 = game.terrain.ground(rawX - HillFixed.one / 2) / HillFrame.Q
        val g1 = game.terrain.ground(rawX + HillFixed.one / 2) / HillFrame.Q
        val gm = game.terrain.ground(rawX) / HillFrame.Q
        val slope = atan2(g1 - g0, 1.0)
        withTransform({
            translate(frame.sx(gx), frame.sy(gm.toFloat()) + 0.5f)
            rotate(degrees(-slope), pivot = Offset.Zero)
        }) {
            drawOval(Color.Black.copy(alpha = 0.22f), Offset(-1.15f * ppm, -0.11f * ppm), Size(2.3f * ppm, 0.22f * ppm))
        }

        // 축(보라) — 차체에 붙는 자리 → 바퀴 중심.
        val wheels = listOf(
            floatArrayOf(frame.rearX, frame.rearY, frame.rearSpin, -anchorX),
            floatArrayOf(frame.frontX, frame.frontY, frame.frontSpin, anchorX),
        )
        for (wheel in wheels) {
            val (a0, a1) = frame.world(wheel[3], anchorY)
            drawLine(axle.color, frame.point(a0, a1), frame.point(wheel[0], wheel[1]), strokeWidth = max(1.2f, 0.09f * ppm), cap = StrokeCap.Round)
        }
        // 바퀴(세계 좌표 그대로) — 검은 타이어 + 홈 8 + 노란 휠캡 + 보라 축머리.
        for (wheel in wheels) drawWheel(this, frame.point(wheel[0], wheel[1]), wheelRadius * ppm, wheel[2])

        // 차체 묶음: 로컬 m, y 위. 화면은 y 가 아래라 회전은 −각, 세로는 −배율이다.
        withTransform({
            translate(frame.sx(frame.cx), frame.sy(frame.cy))
            rotate(degrees(-frame.angle.toDouble()), pivot = Offset.Zero)
            scale(ppm, -ppm, pivot = Offset.Zero)
        }) {
            drawCarBodyLocal(this, mascot, frame.wob)
        }
    }

    /** 바퀴 한 개(화면 좌표 — 중심 · 반지름 px · 돌기 라디안). */
    fun drawWheel(scope: DrawScope, center: Offset, r: Float, spin: Float) = with(scope) {
        drawCircle(tire.color, r, center)
        drawCircle(Color(0.07f, 0.075f, 0.10f), r, center, style = Stroke(1f))
        val ticks = Path()
        for (k in 0 until 8) {
            // 화면은 y 가 아래라 세계의 반시계 돌기가 시계로 보인다 — 부호를 뒤집는다.
            val a = -spin + k * PI.toFloat() / 4
            ticks.moveTo(center.x + cos(a) * r * 0.80f, center.y + sin(a) * r * 0.80f)
            ticks.lineTo(center.x + cos(a) * r * 0.96f, center.y + sin(a) * r * 0.96f)
        }
        drawPath(ticks, Color(0.27f, 0.29f, 0.38f), style = Stroke(max(1f, r * 0.12f), cap = StrokeCap.Round))
        drawCircle(light.color, r * 0.52f, center)
        drawCircle(Color(0.89f, 0.76f, 0.49f), r * 0.52f, center, style = Stroke(0.8f))
        drawCircle(bodyLine.color, r * 0.18f, center)
    }

    /** 차체 · 아잉이 · 장식 — 지금 변환이 **차체 로컬 m(y 위)** 이라고 보고 그린다(판 그림 · 허브 타일이 같이 쓴다). */
    fun drawCarBodyLocal(scope: DrawScope, mascot: ImageBitmap?, wob: Float) = with(scope) {
        // 뒤 깃발(초록 삼각) — 장식.
        drawLine(bodyLine.color, Offset(-1.20f, 0.46f), Offset(-1.34f, 1.00f), strokeWidth = 0.045f, cap = StrokeCap.Round)
        val pennant = Path().apply {
            moveTo(-1.33f, 0.98f)
            lineTo(-1.00f, 0.91f)
            lineTo(-1.30f, 0.78f)
            close()
        }
        drawPath(pennant, fuel.color)
        drawPath(pennant, Color(0.18f, 0.66f, 0.44f), style = Stroke(0.02f))

        // 아잉이 — 차체 **뒤에 먼저** 그린다(차 테두리가 아랫몸을 가려 '앉은' 모습). 젤리 출렁은 발밑 기준
        // scaleY = 1 − wob · scaleX = 1 + 0.6·wob(설계서 §3.9). 넘어지면 차에 붙은 채 같이 돈다(§4).
        if (mascot != null && mascot.width > 0 && mascot.height > 0) {
            withTransform({
                translate(squashAnchor.x, squashAnchor.y)
                scale(1 + 0.6f * wob, 1 - wob, pivot = Offset.Zero)
                translate(-squashAnchor.x, -squashAnchor.y)
                // 그림은 y 가 아래인 좌표로 그려야 똑바로 선다. 정수 자리 그리기라 그림 픽셀 단위로 한 번 더 줄인다.
                scale(1f, -1f, pivot = Offset.Zero)
                translate(mascotBox.left, -mascotBox.bottom)
                scale(mascotBox.width / mascot.width, mascotBox.height / mascot.height, pivot = Offset.Zero)
            }) {
                drawImage(mascot, IntOffset.Zero, IntSize(mascot.width, mascot.height), IntOffset.Zero, IntSize(mascot.width, mascot.height), filterQuality = FilterQuality.High)
            }
        }

        // 앞 유리(아잉이 코앞, 투명).
        val glass = Path().apply {
            moveTo(0.33f, 0.22f)
            quadraticTo(0.30f, 0.44f, 0.21f, 0.60f)
            lineTo(0.31f, 0.63f)
            quadraticTo(0.43f, 0.45f, 0.47f, 0.27f)
            close()
        }
        drawPath(glass, Color(0.90f, 0.96f, 1f, 0.38f))
        drawPath(glass, Color.White.copy(alpha = 0.75f), style = Stroke(0.025f))

        // 몸통.
        val outline = bodyOutline
        drawPath(outline, Brush.linearGradient(listOf(bodyTop.color, bodyBottom.color), start = Offset(0f, 0.50f), end = Offset(0f, -0.34f)))
        drawPath(outline, bodyLine.color, style = Stroke(0.055f, join = StrokeJoin.Round))
        // 아래 그늘 띠 · 흰 하이라이트(설계서 §4 "흰 하이라이트 한 줄" + 옆 결 둘).
        drawLine(bodyLine.color(0.22f), Offset(-1.18f, -0.21f), Offset(1.12f, -0.21f), strokeWidth = 0.09f, cap = StrokeCap.Round)
        val shine = Path().apply {
            moveTo(0.56f, 0.19f)
            lineTo(1.02f, 0.17f)
            quadraticTo(1.21f, 0.14f, 1.25f, 0.02f)
        }
        drawPath(shine, Color.White.copy(alpha = 0.85f), style = Stroke(0.065f, cap = StrokeCap.Round))
        val back = Path().apply {
            moveTo(-1.26f, 0.16f)
            quadraticTo(-1.26f, 0.38f, -1.14f, 0.42f)
        }
        drawPath(back, Color.White.copy(alpha = 0.75f), style = Stroke(0.055f, cap = StrokeCap.Round))
        val side = Path().apply {
            moveTo(-0.98f, -0.05f)
            quadraticTo(-0.40f, -0.02f, 0.30f, -0.04f)
        }
        drawPath(side, Color.White.copy(alpha = 0.40f), style = Stroke(0.05f, cap = StrokeCap.Round))
        // 앞 노란 등 · 뒷 분홍 등.
        drawCircle(light.color(0.35f), 0.14f, Offset(1.24f, -0.02f))
        drawCircle(Color(1f, 0.96f, 0.78f), 0.08f, Offset(1.24f, -0.02f))
        drawCircle(bodyLine.color, 0.08f, Offset(1.24f, -0.02f), style = Stroke(0.025f))
        drawRoundRect(Color(1f, 0.62f, 0.71f), Offset(-1.37f, -0.02f), Size(0.07f, 0.15f), CornerRadius(0.03f))
        // 옆면 커피콩 딱지.
        withTransform({
            translate(-0.36f, 0.03f)
            rotate(-20f, pivot = Offset.Zero)
        }) {
            drawOval(Color(0.54f, 0.35f, 0.21f), Offset(-0.13f, -0.09f), Size(0.26f, 0.18f))
            drawOval(Color.White.copy(alpha = 0.7f), Offset(-0.13f, -0.09f), Size(0.26f, 0.18f), style = Stroke(0.02f))
            val crease = Path().apply {
                moveTo(-0.10f, 0.01f)
                quadraticTo(0f, -0.03f, 0.10f, 0.01f)
            }
            drawPath(crease, Color(0.79f, 0.60f, 0.43f), style = Stroke(0.025f, cap = StrokeCap.Round))
        }
    }

    private fun degrees(radians: Double): Float = (radians * 180.0 / PI).toFloat()

    // MARK: 끝 말풍선

    /** 끝 연출(over) 동안 차 위에 뜨는 말. 머리 닿음 · 커피 떨어짐 · 코스 끝(설계서 §2.3). */
    fun endBubbleText(game: HillGame): String? {
        return HillStuntText.endBubble(game)
    }

    fun drawEndBubble(scope: DrawScope, frame: HillFrame, game: HillGame, text: HillTextKit) = with(scope) {
        val message = endBubbleText(game) ?: return@with
        val isShout = HillStuntText.isShout(game)
        val layout = text.layout(message, if (isShout) 15f else 11f, FontWeight.ExtraBold, Color(0.17f, 0.18f, 0.24f))
        val w = layout.size.width + 16f
        val h = layout.size.height + 8f
        val anchor = Offset(frame.sx(frame.cx), frame.sy(frame.cy) - 1.5f * frame.ppm)
        // Swift min(max(…)) 그대로 — 아래 한계가 위 한계를 넘으면 위 한계가 이긴다(coerceIn 은 그때 던진다).
        val x = min(max(anchor.x + 10 - w / 2, 6f), logicalWidth - w - 6)
        val y = min(max(anchor.y - h - 10, 50f), logicalHeight - h - 6)
        val rect = Rect(Offset(x, y), Size(w, h))
        val tx = min(max(anchor.x, rect.left + 10), rect.right - 10)
        val tail = Path().apply {
            moveTo(tx - 5, rect.bottom - 1)
            lineTo(tx, rect.bottom + 7)
            lineTo(tx + 5, rect.bottom - 1)
            close()
        }
        val bubble = Path().apply { addRoundRect(RoundRect(rect, CornerRadius(h / 2))) }
        translate(0f, 1.5f) { drawPath(bubble, Color.Black.copy(alpha = 0.25f)) }
        drawPath(bubble, Color.White.copy(alpha = 0.96f))
        drawPath(tail, Color.White.copy(alpha = 0.96f))
        drawLabel(layout, rect.center, Anchor.Center)
    }

    // MARK: 위 화면

    /** 단계 칩 이름(코스 단계 — 하늘 무대 이름과 다르다, §2.7). */
    fun stageName(stage: HillGame.Stage): String = when (stage) {
        HillGame.Stage.flat -> "평지"
        HillGame.Stage.hills -> "언덕"
        HillGame.Stage.steep -> "가파른 언덕"
    }

    /** 커피 막대 경고 깜박임(2 Hz — 걸음 60개마다 한 번 꺼졌다 켜진다). 걸음으로 재서 정지 중엔 같이 멈춘다. */
    fun fuelBlinkVisible(tick: Int, reduceMotion: Boolean): Boolean = reduceMotion || (tick / 30) % 2 == 0

    /** 다음 커피 알약 글자("169 m"). */
    fun nextCoffeeText(meters: Int): String = MiniGameKind.hill.scoreText(meters)

    /** 다음 커피 알약을 그리는가 — 달리는 중 · 끝 연출에만(시작 카드가 알약을 반쯤 덮어 "1 0 m" 처럼 비쳤다 — 맥 2026-12-06 검토). */
    fun showsNextCoffee(phase: HillGame.Phase): Boolean = when (phase) {
        HillGame.Phase.Running, is HillGame.Phase.Over -> true
        HillGame.Phase.Ready, HillGame.Phase.Result -> false
    }

    /**
     * 위 화면(커피 막대 · 거리 · 단계 칩 · 다음 커피). [meters] = 오른쪽 위 큰 거리 숫자 — 혼자 판은 엔진 거리,
     * 1:1 판은 서버 거리와 엔진 거리 중 큰 쪽(HillDuelDrawing — 다시 켠 앱의 엔진은 출발선부터라 서버 거리보다 짧다).
     */
    fun drawHUD(scope: DrawScope, palette: HillPalette, game: HillGame, reduceMotion: Boolean, text: HillTextKit, meters: Int = game.score) = with(scope) {
        // 커피 막대 판(118×24).
        drawRoundRect(plate.color(0.72f), Offset(10f, 10f), Size(118f, 24f), CornerRadius(12f))
        drawRoundRect(Color.White.copy(alpha = 0.12f), Offset(10f, 10f), Size(118f, 24f), CornerRadius(12f), style = Stroke(1f))
        cupIcon(this, 23f, 28.5f, 1f)
        drawRoundRect(Color.White.copy(alpha = 0.14f), Offset(36f, 18f), Size(80f, 8f), CornerRadius(4f))
        val fraction = game.fuelPermille.coerceIn(0, 1_000) / 1_000f
        if (fraction > 0) {
            val warn = game.isFuelLow
            val visible = !warn || fuelBlinkVisible(game.tick, reduceMotion)
            val color = if (warn) fuelWarning else fuel
            val width = max(8f, 80 * fraction)
            drawRoundRect(color.color(if (visible) 1f else 0.30f), Offset(36f, 18f), Size(width, 8f), CornerRadius(4f))
            if (width > 6) {
                drawRoundRect(Color.White.copy(alpha = if (visible) 0.35f else 0.10f), Offset(38f, 19.2f), Size(width - 6, 2f), CornerRadius(1f))
            }
        }
        // 거리(오른쪽 위) — 숫자 25 · 'm' 14, 굵게. 어두운 그림자 한 겹이 밝은 하늘 · 구름 위에서도 글자를 세운다.
        val distance = buildAnnotatedString {
            withStyle(SpanStyle(fontSize = 25.sp, fontWeight = FontWeight.ExtraBold)) { append(MiniGameKind.groupedThousands(meters.toLong())) }
            withStyle(SpanStyle(fontSize = 14.sp, fontWeight = FontWeight.ExtraBold)) { append(" m") }
        }
        drawLabel(text.layout(distance, Color(0.02f, 0.03f, 0.05f, 0.45f)), Offset(282f, 26.2f), Anchor.Trailing)
        drawLabel(text.layout(distance, Color.White), Offset(282f, 25f), Anchor.Trailing)
        // 단계 칩(평지 · 언덕 · 가파른 언덕).
        val chip = text.layout(stageName(game.stage), 10f, FontWeight.SemiBold, palette.glow.color)
        val chipW = chip.size.width + 12f
        drawRoundRect(palette.glow.color(0.16f), Offset(282 - chipW, 41f), Size(chipW, 16f), CornerRadius(8f))
        drawRoundRect(palette.glow.color(0.45f), Offset(282 - chipW, 41f), Size(chipW, 16f), CornerRadius(8f), style = Stroke(1f))
        drawLabel(chip, Offset(282 - chipW / 2, 49f), Anchor.Center)
        // 다음 커피(오른쪽 가운데 · 논리 y 100~120 — 거리 묶음과 떨어뜨림, §4).
        val next = game.metersToNextCoffee
        if (next != null && showsNextCoffee(game.phase)) {
            val label = text.layout(nextCoffeeText(next), 10.5f, FontWeight.ExtraBold, Color.White)
            val w = 22 + label.size.width + 17f
            val x0 = 282 - w
            drawRoundRect(plate.color(0.50f), Offset(x0, 100f), Size(w, 20f), CornerRadius(10f))
            drawRoundRect(Color.White.copy(alpha = 0.12f), Offset(x0, 100f), Size(w, 20f), CornerRadius(10f), style = Stroke(1f))
            cupIcon(this, x0 + 11, 115f, 0.78f)
            drawLabel(label, Offset(x0 + 21, 110f), Anchor.Leading)
            val chevron = Path().apply {
                moveTo(x0 + w - 10, 106.5f)
                lineTo(x0 + w - 7, 110f)
                lineTo(x0 + w - 10, 113.5f)
            }
            drawPath(chevron, Color.White.copy(alpha = 0.75f), style = Stroke(1.4f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }

    /** 위 화면 컵 아이콘(가운데 x · 바닥 y). */
    private fun cupIcon(scope: DrawScope, x: Float, y: Float, k: Float) = with(scope) {
        val cupBody = Path().apply {
            moveTo(x - 4.2f * k, y - 9.5f * k)
            lineTo(x + 4.2f * k, y - 9.5f * k)
            lineTo(x + 3.1f * k, y)
            lineTo(x - 3.1f * k, y)
            close()
        }
        drawPath(cupBody, Color.White)
        drawRect(cupBand.color, Offset(x - 3.9f * k, y - 6.4f * k), Size(7.8f * k, 3.0f * k))
        drawRoundRect(body.color, Offset(x - 4.9f * k, y - 11.4f * k), Size(9.8f * k, 2.4f * k), CornerRadius(1.1f * k))
    }
}

// MARK: - 캔버스 + 글자 겹

/** 팝 색(커피 노랑 · 한 바퀴 초록 · "더 빨리!" 흰색). */
internal fun popColor(tint: HillCoffeePop.Tint): Color = when (tint) {
    HillCoffeePop.Tint.light -> HillDrawing.light.color
    HillCoffeePop.Tint.fuel -> HillDrawing.fuel.color
    HillCoffeePop.Tint.white -> Color.White
}

/** 카드 강조색 — 차체 연보라(설계서 §4 `#C9B8FF`, 맥 `HillOverlay.tint`). */
val HillCardTint: Color = HillDrawing.body.color

/**
 * 언덕 판 한 장(폰). 그림은 [HillDrawing] 한 벌, 위에 "커피 가득!" 팝과 공용 카드(시작 · 결과)를 얹는다(맥 `HillOverlay`).
 * 카드 배율은 다른 폰 캔버스와 같은 0.82 다(조작 줄이 하나 더 있어 원래 배율이면 글자가 낱글자로 꺾인다 — 길건너 폰 카드와 같은 까닭).
 *
 * @param bestAtStart 이 판을 시작할 때의 최고 — 결과 카드 "새 기록!" 판정(끝난 판이 올라가면 허브 최고가 그 점수로 바뀌므로 지금 최고와 재면 늘 "최고 N").
 */
@Composable
fun HillCanvas(
    game: HillGame,
    bestScore: Long,
    bestAtStart: Long,
    coffeePop: HillCoffeePop?,
    reduceMotion: Boolean,
    art: MiniGameArt,
    modifier: Modifier = Modifier,
) {
    val text = rememberHillTextKit()
    val density = LocalDensity.current.density
    BoxWithConstraints(modifier) {
        val size = Size(constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat())
        val t = MiniGameProjection(size, MiniGameCanvas.logicalSize, density)
        val scale = t.scaleDp
        val mascot = art.flappySide
        Canvas(Modifier.fillMaxSize()) { HillDrawing.draw(this, game, bestScore, reduceMotion, mascot, text) }
        Box(Modifier.fillMaxSize().clearAndSetSemantics { }) {
            if (coffeePop != null && coffeePop.isVisible(game)) {
                val frame = HillFrame(game)
                val x = min(max(frame.sx(frame.cx) + 6, 50f), HillDrawing.logicalWidth - 50)
                val y = max(frame.sy(frame.cy) - 56, 40f)
                GamesScorePop(
                    coffeePop.text, key = coffeePop.serial, tint = popColor(coffeePop.tint), reduceMotion = reduceMotion, scale = scale,
                    modifier = Modifier.centeredAt(t.x(x.toDouble()), t.y(y.toDouble())),
                )
            }
            when (game.phase) {
                HillGame.Phase.Ready -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    GamesOverlayCard(
                        title = MiniGameKind.hill.title,
                        subtitle = GamesMiniGameText.hillCourseLine(game.seed) + "\n" +
                            (HillStuntText.startLine(game.course) ?: GamesMiniGameText.howToPlay(MiniGameKind.hill)),
                        action = GamesMiniGameText.hillStartAction,
                        icon = MiniGameKind.hill.icon, tint = HillCardTint, scale = scale * 0.82f,
                    )
                }
                HillGame.Phase.Result -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    GamesOverlayCard(
                        title = MiniGameKind.hill.scoreText(game.score), titleIsScore = true,
                        subtitle = GamesMiniGameText.hillResultSubtitle(game.score, bestAtStart),
                        subtitleIsHighlighted = game.score.toLong() > bestAtStart,
                        action = GamesMiniGameText.againAction, icon = MiniGameKind.hill.icon, tint = HillCardTint, scale = scale * 0.82f,
                    )
                }
                HillGame.Phase.Running, is HillGame.Phase.Over -> Unit
            }
        }
    }
}
