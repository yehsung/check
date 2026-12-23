package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotateRad
import androidx.compose.ui.graphics.drawscope.translate
import com.yehsung.aingcheck.core.rules.minigame.hill.HillFixed
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStunt
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntCourse
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntPiece
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntZone
import com.yehsung.aingcheck.core.rules.minigame.hill.HillTerrain
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

// 언덕 묘기 코스(12-18) 그림 — 맥 · 아이폰 CheckCore `HillStuntDrawing.swift` 와 같은 모양(땅 끊김 · 어둠 · 물 · 가속 판 · 다리 · 고리).
internal object HillStuntPainter {
    private const val Q = HillFixed.one.toDouble()
    private val wood = Color(0.62f, 0.42f, 0.25f)
    private val woodLit = Color(0.80f, 0.60f, 0.38f)
    private val deepDark = Color(3 / 255f, 4 / 255f, 10 / 255f)

    fun isVoid(course: HillStuntCourse, i: Long): Boolean {
        val z = course.zone(i) ?: return false
        return when (z.piece) {
            HillStuntPiece.kicker -> i > z.lipN && i < z.landN
            HillStuntPiece.bridge -> i > z.anchorN && i <= z.anchorN + z.spanN
            else -> false
        }
    }

    /** 땅 점들을 끊긴 데 없는 줄들로(고전 코스면 통째 한 줄). */
    fun runs(firstNode: Long, points: List<Offset>, course: HillStuntCourse?): List<Pair<Long, List<Offset>>> {
        if (course == null) return listOf(firstNode to points)
        val out = ArrayList<Pair<Long, List<Offset>>>()
        var start = 0L
        var run = ArrayList<Offset>()
        for ((k, p) in points.withIndex()) {
            val i = firstNode + k
            if (isVoid(course, i)) {
                if (run.isNotEmpty()) out += start to run
                run = ArrayList()
                continue
            }
            if (run.isEmpty()) start = i
            run += p
        }
        if (run.isNotEmpty()) out += start to run
        return out
    }

    internal fun meters(raw: Long): Float = (raw / Q).toFloat()
    internal fun nodeY(game: HillGame, i: Long): Float = meters(game.terrain.nodeHeight(i))

    /** 골짜기 · 다리 밑: 아래로 어두워지는 어둠(땅보다 먼저). */
    fun drawVoids(scope: DrawScope, game: HillGame, firstNode: Long, count: Int, frame: HillFrame, palette: HillPalette, height: Float) =
        with(scope) {
            val course = game.terrain.stunt ?: return@with
            if (count <= 0) return@with
            var i = firstNode
            val last = firstNode + count - 1
            while (i <= last) {
                if (!isVoid(course, i)) {
                    i += 1
                    continue
                }
                val i0 = i
                while (i + 1 <= last && isVoid(course, i + 1)) i += 1
                val i1 = i
                val xa = frame.sx((i0 - 1) * 0.5f)
                val xb = frame.sx((i1 + 1) * 0.5f)
                // 점프대 골은 땅 높이(밑 선)부터 어둡다 — 두 점프대 사이 위쪽은 하늘이 보인다. 다리 밑은 널 높이부터.
                var top = min(frame.sy(nodeY(game, i0 - 1)), frame.sy(nodeY(game, i1 + 1)))
                val kz = course.zone(i0)
                if (kz != null && kz.piece == HillStuntPiece.kicker) {
                    top = min(frame.sy(meters(course.lineAt(kz, i0 - 1))), frame.sy(meters(course.lineAt(kz, i1 + 1))))
                }
                drawRect(
                    Brush.verticalGradient(0f to palette.dirt.color, 1f to deepDark, startY = top, endY = top + 120),
                    Offset(xa, top), Size(xb - xa, height + 40 - top),
                )
                i += 1
            }
        }

    /** 땅 뒤: 고리(받침 · 둥근 길). */
    fun drawBack(scope: DrawScope, game: HillGame, frame: HillFrame, palette: HillPalette, width: Float) = with(scope) {
        val course = game.terrain.stunt ?: return@with
        for (z in course.zones) {
            if (z.piece != HillStuntPiece.loop) continue
            val xa = frame.sx(z.startN * 0.5f)
            val xb = frame.sx(z.endN * 0.5f)
            if (xb <= -80 || xa >= width + 80) continue
            val ex = z.entryN * 0.5f
            val base = meters(game.terrain.ground(z.entryN.toLong() * HillTerrain.node))
            val radiusM = meters(HillStunt.LOOP_R)
            val cx = frame.sx(ex)
            val cy = frame.sy(base + radiusM)
            val r = radiusM * frame.ppm
            val t = 0.55f * frame.ppm
            val foot = frame.sy(base) + 1
            for (s in listOf(-1f, 1f)) {
                val leg = Path().apply {
                    moveTo(cx + s * (r + t * 0.2f), cy)
                    lineTo(cx + s * (r + t * 1.4f), foot)
                    lineTo(cx + s * (r - t * 0.6f), foot)
                    close()
                }
                drawPath(leg, palette.dirt.color)
            }
            val center = Offset(cx, cy)
            drawCircle(palette.dirt.color, r + t / 2, center, style = Stroke(t))
            drawCircle(palette.dirtLit.color(0.6f), r + t * 0.62f, center, style = Stroke(1.2f))
            drawCircle(palette.grass.color, r + 1, center, style = Stroke(4f))
            drawCircle(palette.grassLight.color(0.45f), r - 1.2f, center, style = Stroke(1.2f))
        }
    }

    /** 땅 앞: 웅덩이 물 · 가속 판 · 다리(널 · 기둥 · 밧줄). */
    fun drawFront(scope: DrawScope, game: HillGame, frame: HillFrame, palette: HillPalette, width: Float) = with(scope) {
        val course = game.terrain.stunt ?: return@with
        val now = game.tick.toFloat()
        for (z in course.zones) {
            val xa = frame.sx(z.startN * 0.5f)
            val xb = frame.sx(z.endN * 0.5f)
            if (xb <= -80 || xa >= width + 80) continue
            if (z.piece == HillStuntPiece.pit) {
                val line = meters(course.lineAt(z, z.lipN.toLong()))
                val top = frame.sy(line - 1.15f)
                val bottom = frame.sy(line - 4f)
                val x0 = frame.sx(z.lipN * 0.5f)
                val x1 = frame.sx((z.lipN + z.widthN) * 0.5f)
                drawRect(
                    Brush.verticalGradient(
                        0f to Color(110 / 255f, 190 / 255f, 1f, 0.62f), 1f to Color(40 / 255f, 90 / 255f, 200 / 255f, 0.75f),
                        startY = top, endY = bottom,
                    ),
                    Offset(x0, top), Size(x1 - x0, bottom - top),
                )
                val wave = Path().apply {
                    moveTo(x0, top)
                    var x = x0
                    while (x <= x1) {
                        lineTo(x, top + sin((x + now * 0.6f) * 0.35f) * 0.8f)
                        x += 2
                    }
                }
                drawPath(wave, Color(220 / 255f, 240 / 255f, 1f, 0.85f), style = Stroke(1.2f))
            }
            if (z.hasBoost) drawBoost(this, game, z.boostFrom, z.boostTo, frame, palette, now)
            if (z.piece == HillStuntPiece.kicker) HillStuntKicker.drawKicker(this, game, course, z, frame, palette)
            if (z.piece == HillStuntPiece.bridge) drawBridge(this, game, z, frame, now)
        }
    }

    private fun drawBoost(scope: DrawScope, game: HillGame, from: Int, to: Int, frame: HillFrame, palette: HillPalette, now: Float) =
        with(scope) {
            val pts = (from..to).map { Offset(frame.sx(it * 0.5f), frame.sy(nodeY(game, it.toLong()))) }
            if (pts.size < 2) return@with
            val path = Path().apply {
                moveTo(pts[0].x, pts[0].y)
                for (k in 1 until pts.size) lineTo(pts[k].x, pts[k].y)
            }
            drawPath(path, palette.glow.color(0.95f), style = Stroke(4.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawPath(path, Color.White.copy(alpha = 0.75f), style = Stroke(1.2f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            // 흐르는 화살 셋(>)
            val n = (pts.size - 1).toFloat()
            val phase = (now.toInt() % 40) / 40f
            for (k in 0 until 3) {
                val t = ((k / 3f + phase) % 1f) * n
                val j = min(pts.size - 2, t.toInt())
                val f = t - j
                val x = pts[j].x + (pts[j + 1].x - pts[j].x) * f
                val y = pts[j].y + (pts[j + 1].y - pts[j].y) * f - 7
                val chevron = Path().apply {
                    moveTo(x - 3, y - 3.5f)
                    lineTo(x + 1, y)
                    lineTo(x - 3, y + 3.5f)
                }
                drawPath(chevron, palette.glow.color(0.9f), style = Stroke(2f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }

    private fun drawBridge(scope: DrawScope, game: HillGame, z: HillStuntZone, frame: HillFrame, now: Float) = with(scope) {
        val ppm = frame.ppm
        val deckY = nodeY(game, z.anchorN.toLong())
        val deckY2 = nodeY(game, (z.anchorN + z.spanN + 1).toLong())
        // 기둥 · 밧줄
        val posts = listOf(z.anchorN * 0.5f - 0.1f to deckY, (z.anchorN + z.spanN + 1) * 0.5f + 0.1f to deckY2)
        for ((x, y) in posts) {
            drawLine(wood, Offset(frame.sx(x), frame.sy(y)), Offset(frame.sx(x), frame.sy(y + 1.1f)), max(1.5f, 0.14f * ppm), StrokeCap.Round)
        }
        val rope = Path().apply {
            moveTo(frame.sx(posts[0].first), frame.sy(posts[0].second + 1.0f))
            quadraticTo(
                frame.sx((posts[0].first + posts[1].first) / 2), frame.sy((posts[0].second + posts[1].second) / 2 + 0.35f),
                frame.sx(posts[1].first), frame.sy(posts[1].second + 1.0f),
            )
        }
        drawPath(rope, woodLit.copy(alpha = 0.9f), style = Stroke(1.1f, cap = StrokeCap.Round))
        // 널(밟으면 흔들리고 0.35초 뒤 떨어진다)
        val touched = game.stunt?.touched ?: emptyList()
        for (p in 0 until z.planks) {
            val key = z.index * 1_000 + p
            val touchTick = touched.firstOrNull { it.key == key }?.tick
            val fallen = game.terrain.fallenPlanks.contains(key)
            val x0 = (z.anchorN + 1 + 2 * p) * 0.5f - 0.25f + 0.04f
            val w = 1f - 0.08f
            var drop = 0f
            var rot = 0f
            if (fallen && touchTick != null) {
                val t = (now - (touchTick + HillStunt.PLANK_DELAY)) / 120f
                if (t > 2) continue
                drop = 4.9f * t * t
                rot = t * (if (p % 2 == 1) 1.2f else -1.0f)
            }
            val shake = if (touchTick != null && !fallen) sin(now * 1.7f + p) * 0.03f else 0f
            val y = deckY + (deckY2 - deckY) * (p + 0.5f) / z.planks - drop + shake
            translate(frame.sx(x0 + w / 2), frame.sy(y)) {
                rotateRad(rot, pivot = Offset.Zero) {
                    val tl = Offset(-w / 2 * ppm, -0.02f * ppm)
                    val sz = Size(w * ppm, 0.2f * ppm)
                    drawRoundRect(if (touchTick != null) woodLit else wood, tl, sz, CornerRadius(1.5f))
                    drawRoundRect(Color(40 / 255f, 24 / 255f, 12 / 255f, 0.65f), tl, sz, CornerRadius(1.5f), style = Stroke(0.8f))
                }
            }
        }
    }
}
