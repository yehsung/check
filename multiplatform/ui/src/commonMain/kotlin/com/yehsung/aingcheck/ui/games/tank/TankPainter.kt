// 원본: Sources/check/MiniGameTank.swift(TankBoardPainter · TankColors · TankPalette · TankSpriteFit) @ feat/tank-1206 c486406c
//   · 설계서 tank/SPEC-v0.1.md §2.1(논리 판 292×302 · 판 원점 (3, 30) · 칸 22 · 위 띠 30 · 아래 띠 30) · §6 · v2/SPEC-v0.2-DELTA.md §1~§3
//
// 판 한 장 그리기(폰). 맥과 같은 순서: 바닥 → 끈끈이 → 블록 → 지뢰 → 동료 → 나 → 포탄 → 효과 → 위 · 아래 띠(상태 칸) → 단계 표(판 소개 메모 · 판 깸 도장).
// 그림이 있으면 그림, 없으면 같은 자리에 벡터. 그림은 **늘리지 않는다** — 칸 안에 비율 그대로(가운데). 도는 그림의 회전축은 그림 한가운데.
// 바닥: 밝은 모드는 늘 단색 #ECE8F6, 어두운 모드는 floor 그림(있으면) 아니면 단색 #262B38. 두 모드는 색 · 질감만 다르고 구성은 같다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotateRad
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBoardGeometry
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEngine
import com.yehsung.aingcheck.core.rules.minigame.tank.TankFx
import com.yehsung.aingcheck.core.rules.minigame.tank.TankHUD
import com.yehsung.aingcheck.core.rules.minigame.tank.TankKind
import com.yehsung.aingcheck.core.rules.minigame.tank.TankPhase
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScoreText
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreen
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.max
import kotlin.math.round
import kotlin.math.sin

private fun hex(v: Long, alpha: Float = 1f): Color =
    Color(((v shr 16) and 0xFF).toInt(), ((v shr 8) and 0xFF).toInt(), (v and 0xFF).toInt(), (alpha * 255).toInt().coerceIn(0, 255))

/** 탱크 · 포탄 · 지뢰 · 블록의 색(v0.2 §1 · §2 — 두 모드 같다. 그림 자체의 색이다). */
object TankColors {
    val meHull = hex(0x8A72E6)
    val meTrack = hex(0x463494)
    val meTread = hex(0x6E5AD0)
    val meTurret = hex(0x9C88EE)
    val meBarrel = hex(0x6E5AD0)
    val meRider = hex(0xBAA3FF)
    val enHull = hex(0x2E9A80)
    val enTrack = hex(0xF3E4CC)
    val enTread = hex(0xC9B79A)
    val enOutline = hex(0x13493C)
    val enTurret = hex(0x38AE92)
    val enBarrel = hex(0x237D68)
    val enRider = hex(0xFFC978)
    val shellMe = hex(0xDCD0FF)
    val shellEn = hex(0xFF8A2B)
    val shellEnEdge = hex(0x8A3D0B)
    val mine = hex(0xD8394A)
    val cream = hex(0xF3E4CC)
    val shield = hex(0xEADFC8)
    val shieldEdge = hex(0xA89878)
    val sand = hex(0xE8CFA0)
    val sandSide = hex(0xC9A672)
    val crack = hex(0xA98552)
    val caramel = hex(0xB9853F)
    val alert = hex(0xFFD24A)
    val stamp = hex(0xE0475A)
}

/** 모드마다 갈리는 색 · 질감(바닥 · 안 깨지는 블록 · 띠 · 글자). 구성은 한 벌. */
class TankPalette(val isDark: Boolean) {
    val floor = if (isDark) hex(0x262B38) else hex(0xECE8F6)
    val floorTop = if (isDark) Color.White.copy(alpha = 0.045f) else Color.White.copy(alpha = 0.55f)
    val floorBottom = if (isDark) Color.Black.copy(alpha = 0.18f) else hex(0x8E84B8, 0.12f)
    val band = if (isDark) hex(0x1E222D) else hex(0xF7F5FC)
    val playEdge = if (isDark) Color.White.copy(alpha = 0.06f) else hex(0x8E84B8, 0.22f)
    val solidTop = if (isDark) hex(0x68739A) else hex(0x9AA3C6)
    val solidSide = if (isDark) hex(0x56607E) else hex(0x7C86AA)
    val solidShine = if (isDark) Color.White.copy(alpha = 0.16f) else Color.White.copy(alpha = 0.45f)
    val blockShadow = if (isDark) Color.Black.copy(alpha = 0.32f) else hex(0x5B5389, 0.18f)
    val sticky = if (isDark) TankColors.caramel.copy(alpha = 0.55f) else TankColors.caramel.copy(alpha = 0.45f)
    val chip = if (isDark) Color.White.copy(alpha = 0.06f) else hex(0x8A72E6, 0.08f)
    val chipStroke = if (isDark) Color.White.copy(alpha = 0.14f) else hex(0x8A72E6, 0.28f)
    val text = if (isDark) Color.White.copy(alpha = 0.94f) else hex(0x272238)
    val subtext = if (isDark) Color.White.copy(alpha = 0.62f) else hex(0x655E80)
    val faint = if (isDark) Color.White.copy(alpha = 0.22f) else hex(0x655E80, 0.30f)
    val warn = if (isDark) hex(0xFF7375) else hex(0xD23A4A)
    val dim = if (isDark) Color.Black.copy(alpha = 0.30f) else hex(0x3B3360, 0.18f)
    val memo = if (isDark) hex(0x2B2F3E) else hex(0xFFFFFF)
    val memoStroke = if (isDark) Color.White.copy(alpha = 0.16f) else hex(0x9C93C2, 0.5f)
}

/** 그림을 칸에 놓는 자리 — 비율 그대로 칸 안(fit) · 바닥만 판을 빈틈없이 덮음(fill). */
object TankSpriteFit {
    fun fit(w: Float, h: Float, rect: Rect): Rect {
        if (w <= 0 || h <= 0 || rect.width <= 0 || rect.height <= 0) return rect
        val k = min(rect.width / w, rect.height / h)
        return centered(w * k, h * k, rect)
    }

    fun fill(w: Float, h: Float, rect: Rect): Rect {
        if (w <= 0 || h <= 0 || rect.width <= 0 || rect.height <= 0) return rect
        val k = max(rect.width / w, rect.height / h)
        return centered(w * k, h * k, rect)
    }

    private fun centered(w: Float, h: Float, rect: Rect): Rect = Rect(rect.center.x - w / 2, rect.center.y - h / 2, rect.center.x + w / 2, rect.center.y + h / 2)
}

/** 논리 판(292×302)의 치수. */
object TankCanvasGeometry {
    const val LOGICAL_W: Float = 292f
    const val LOGICAL_H: Float = 302f
    const val BAND: Float = 30f
}

/**
 * 판 한 장. [sprite] = 그림 찾기(없으면 null → 벡터). [k] 는 DrawScope 가 정한다(캔버스 폭 ÷ 292). [reduceMotion] = 깜빡임 끔.
 */
class TankPainter(
    private val screen: TankScreen,
    private val palette: TankPalette,
    private val sprite: (TankArtKind) -> ImageBitmap?,
    private val measurer: TextMeasurer,
    private val font: FontFamily?,
    private val reduceMotion: Boolean = false,
) {
    private val isPreview = screen.phase == TankPhase.READY
    private val engine: TankEngine = if (isPreview) TankEngine(0uL, screen.engine.startStage).also { it.start() } else screen.engine
    private var k = 1f
    private val cell get() = TankBoardGeometry.cellPoints.toFloat() * k

    private fun lx(x: Double): Float = (TankBoardGeometry.originX + x * TankBoardGeometry.cellPoints / TankConst.cell).toFloat() * k
    private fun ly(y: Double): Float = (TankBoardGeometry.originY + y * TankBoardGeometry.cellPoints / TankConst.cell).toFloat() * k
    private val unitPx: Float get() = (TankBoardGeometry.cellPoints / TankConst.cell).toFloat() * k

    private fun boardRect(): Rect = Rect(
        TankBoardGeometry.originX.toFloat() * k, TankBoardGeometry.originY.toFloat() * k,
        (TankBoardGeometry.originX + TankBoardGeometry.boardWidth).toFloat() * k, (TankBoardGeometry.originY + TankBoardGeometry.boardHeight).toFloat() * k,
    )

    private fun cellRect(c: Int): Rect {
        val b = boardRect()
        val x = b.left + (c % TankConst.cols) * cell
        val y = b.top + (c / TankConst.cols) * cell
        return Rect(x, y, x + cell, y + cell)
    }

    fun draw(scope: DrawScope) = with(scope) {
        k = size.width / TankCanvasGeometry.LOGICAL_W
        densityGuess = density * fontScale
        // 띠 바탕(판 상자 바깥) — 위 · 아래 띠도 같은 상자 안이다.
        drawRoundRect(palette.band, cornerRadius = CornerRadius(14f * k))
        drawFloor()
        drawSticky()
        drawCells()
        drawMines()
        for (slot in engine.tanks.indices.reversed()) if (slot != 0 && engine.tanks[slot].alive) drawTank(slot)
        engine.tanks.firstOrNull()?.let { if (it.alive || engine.phase == TankPhase.HIT) drawTank(0) }
        drawShells()
        drawEffects()
        drawBands()
        drawStageMarks()
    }

    // MARK: 바닥

    private fun DrawScope.drawFloor() {
        val b = boardRect()
        val r = CornerRadius(8f * k)
        val shape = Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(b, r)) }
        val floorArt = if (palette.isDark) sprite(TankArtKind.floor) else null
        if (floorArt != null) {
            clipPath(shape) { image(floorArt, TankSpriteFit.fill(floorArt.width.toFloat(), floorArt.height.toFloat(), b)) }
        } else {
            drawPath(shape, palette.floor)
            drawPath(shape, Brush.verticalGradient(listOf(palette.floorTop, Color.Transparent, palette.floorBottom), b.top, b.bottom))
        }
        drawPath(shape, palette.playEdge, style = Stroke(1f * k))
    }

    private fun DrawScope.drawSticky() {
        for (f in engine.sticky) {
            val r = cellRect(f.cell).deflate(2f * k)
            val fade = min(1f, f.left.toFloat() / TankConst.ticksPerSecond)
            val art = sprite(TankArtKind.stickyFloor)
            if (art != null) {
                image(art, fitIn(art, r), fade)
                continue
            }
            drawRoundRect(palette.sticky.copy(alpha = palette.sticky.alpha * fade), r.topLeft, r.size, CornerRadius(6f * k))
            drawOval(Color.White.copy(alpha = 0.22f * fade), Offset(r.left + r.width * 0.18f, r.top + r.height * 0.18f), Size(r.width * 0.32f, r.height * 0.18f))
        }
    }

    private fun DrawScope.drawCells() {
        val cells = engine.cells
        for (c in cells.indices) {
            when (cells[c]) {
                1, 3 -> drawSolid(c, bar = false)
                2 -> drawSolid(c, bar = true)
                4 -> drawBreakable(c, placing = false)
                5 -> drawBreakable(c, placing = true)
            }
        }
    }

    /** 안 깨지는 블록 — 남회색 옆면 + 밝은 윗면. 막대(K)는 이웃 K 쪽으로 이어 그린다. */
    private fun DrawScope.drawSolid(c: Int, bar: Boolean) {
        val inset = 1.3f * k
        var r = cellRect(c).deflate(inset)
        if (bar) {
            val x = c % TankConst.cols
            val y = c / TankConst.cols
            fun isBar(dx: Int, dy: Int): Boolean {
                val nx = x + dx
                val ny = y + dy
                if (nx < 0 || nx >= TankConst.cols || ny < 0 || ny >= TankConst.rows) return false
                return engine.cells[ny * TankConst.cols + nx] == 2
            }
            r = Rect(
                if (isBar(-1, 0)) r.left - inset else r.left, if (isBar(0, -1)) r.top - inset else r.top,
                if (isBar(1, 0)) r.right + inset else r.right, if (isBar(0, 1)) r.bottom + inset else r.bottom,
            )
            sprite(TankArtKind.barSolidMid)?.let { image(it, fitIn(it, cellRect(c))); return }
        } else {
            sprite(TankArtKind.blockSolid)?.let { image(it, fitIn(it, cellRect(c))); return }
        }
        val cr = CornerRadius(4.5f * k)
        drawRoundRect(palette.blockShadow, r.topLeft + Offset(0f, 1.6f * k), r.size, cr)
        drawRoundRect(palette.solidSide, r.topLeft, r.size, cr)
        val top = Rect(r.left, r.top, r.right, r.bottom - 2.6f * k)
        drawRoundRect(palette.solidTop, top.topLeft, top.size, CornerRadius(4f * k))
        drawRoundRect(palette.solidShine, Offset(top.left + 2.6f * k, top.top + 2f * k), Size(max(0f, top.width - 5.2f * k), 2f * k), CornerRadius(1f * k))
    }

    /** 깨지는 블록 — 모래색 · 금 하나. 놓는 중(5)은 옅게 + 점선 테. */
    private fun DrawScope.drawBreakable(c: Int, placing: Boolean) {
        val r = cellRect(c).deflate(1.3f * k)
        val alpha = if (placing) 0.45f else 1f
        val art = sprite(TankArtKind.blockBreak)
        if (art != null) {
            image(art, fitIn(art, cellRect(c)), alpha)
        } else {
            val cr = CornerRadius(4.5f * k)
            drawRoundRect(palette.blockShadow, r.topLeft + Offset(0f, 1.6f * k), r.size, cr, alpha = alpha)
            drawRoundRect(TankColors.sandSide, r.topLeft, r.size, cr, alpha = alpha)
            val top = Rect(r.left, r.top, r.right, r.bottom - 2.6f * k)
            drawRoundRect(TankColors.sand, top.topLeft, top.size, CornerRadius(4f * k), alpha = alpha)
            val crack = Path().apply {
                moveTo(top.left + top.width * 0.34f, top.top + top.height * 0.12f)
                lineTo(top.left + top.width * 0.50f, top.top + top.height * 0.40f)
                lineTo(top.left + top.width * 0.42f, top.top + top.height * 0.58f)
                lineTo(top.left + top.width * 0.56f, top.top + top.height * 0.80f)
            }
            drawPath(crack, TankColors.crack, alpha = alpha, style = Stroke(0.9f * k, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        if (placing) {
            drawRoundRect(
                TankColors.sandSide, r.topLeft, r.size, CornerRadius(4.5f * k),
                style = Stroke(0.8f * k, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2f * k, 2f * k))),
            )
        }
    }

    private fun DrawScope.drawMines() {
        val tick = engine.tickNo
        for (m in engine.mines) {
            if (m.dead) continue
            val p = Offset(lx(m.x.toDouble()), ly(m.y.toDouble()))
            val radius = TankConst.mineHalf * unitPx
            val last = m.fuse <= TankConst.mineLastSecond
            val lightOn = if (reduceMotion) true else if (last) (tick / 6) % 2 == 0 else (tick / 30) % 2 == 0
            val kind = if (m.fuse > TankConst.mineFuse - 30) TankArtKind.mine0 else if (last) TankArtKind.mine2 else TankArtKind.mine1
            val disc = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
            val art = sprite(kind)
            if (art != null) {
                image(art, fitIn(art, disc.inflate(1.3f * k)))
                continue
            }
            drawOval(palette.blockShadow, disc.topLeft + Offset(0f, 1.3f * k), disc.size)
            drawOval(TankColors.mine, disc.topLeft, disc.size)
            val ring = disc.deflate(1f * k)
            drawOval(TankColors.cream, ring.topLeft, ring.size, style = Stroke(1.3f * k))
            val core = disc.deflate(radius * 0.62f)
            drawOval(if (lightOn) TankColors.cream else TankColors.mine.copy(alpha = 0.6f), core.topLeft, core.size)
            if (lightOn && last) {
                val glow = core.inflate(2f * k)
                drawOval(TankColors.cream.copy(alpha = 0.35f), glow.topLeft, glow.size)
            }
        }
    }

    // MARK: 탱크

    private fun drawPosition(slot: Int): Pair<Double, Double> {
        if (isPreview) return Pair(engine.tanks[slot].x.toDouble(), engine.tanks[slot].y.toDouble())
        return screen.game.drawPosition(slot)
    }

    private fun DrawScope.drawTank(slot: Int) {
        val t = engine.tanks[slot]
        val isMe = slot == 0
        val pos = drawPosition(slot)
        val p = Offset(lx(pos.first), ly(pos.second))
        val scale = if (t.kind == TankKind.BOSS) 1.33f else 1f
        val s = cell * 0.94f * scale
        val hull = (if (isPreview) null else screen.hullAngles[slot]) ?: (if (isMe) -PI / 2 else TankScreen.axisAngle(t.aim))
        val aim = TankScreen.angleOfAim(t.aim)
        val blink = t.kind == TankKind.BOSS && t.invuln > 0 && !reduceMotion && (engine.tickNo / 5) % 2 == 0
        val alpha = if (blink) 0.5f else 1f
        translate(p.x, p.y) {
            val squash = isMe && engine.phase == TankPhase.HIT
            scale(if (squash) 1.12f else 1f, if (squash) 0.72f else 1f, pivot = Offset.Zero) {
                drawOval(palette.blockShadow, Offset(-s * 0.48f, -s * 0.40f + 2f * k), Size(s * 0.96f, s * 0.86f), alpha = alpha)
                rotateRad((hull + PI / 2).toFloat(), pivot = Offset.Zero) { drawHull(s, isMe, t.kind, alpha) }
                if (t.kind == TankKind.SHIELD) {
                    rotateRad((TankScreen.angleOfAim(t.shieldDir) + PI / 2).toFloat(), pivot = Offset.Zero) {
                        val r = Rect(-s * 0.36f, -s * 0.74f, s * 0.36f, -s * 0.50f)
                        val art = sprite(TankArtKind.shield)
                        if (art != null) {
                            val box = Rect(r.center.x - r.width / 2, r.center.y - r.width / 2, r.center.x + r.width / 2, r.center.y + r.width / 2)
                            image(art, fitIn(art, box), alpha)
                        } else {
                            drawOval(TankColors.shield, r.topLeft, r.size, alpha = alpha)
                            drawOval(TankColors.shieldEdge, r.topLeft, r.size, alpha = alpha, style = Stroke(0.9f * k))
                        }
                    }
                }
                rotateRad((aim + PI / 2).toFloat(), pivot = Offset.Zero) { drawTurret(s, isMe, t.kind, alpha) }
                // 탄 아잉이(돌지 않음 — 늘 화면 쪽 얼굴).
                val riderSize = s * (if (t.kind == TankKind.BOSS) 0.62f else 0.58f)
                val riderRect = Rect(-riderSize / 2, -riderSize * 0.56f, riderSize / 2, riderSize * 0.44f)
                val riderKind = when {
                    isMe -> if (engine.phase == TankPhase.HIT) TankArtKind.riderMeHurt else TankArtKind.riderMe
                    t.kind == TankKind.BOSS -> TankArtKind.riderBoss
                    t.kind == TankKind.STATIONARY -> TankArtKind.riderEnemySleep
                    t.kind == TankKind.RAMMER -> TankArtKind.riderEnemyAngry
                    else -> TankArtKind.riderEnemy
                }
                val riderArt = sprite(riderKind) ?: (if (isMe) sprite(TankArtKind.riderMe) else sprite(TankArtKind.riderEnemy))
                if (riderArt != null) {
                    image(riderArt, fitIn(riderArt, riderRect), alpha)
                } else {
                    val face = riderRect.deflate(riderSize * 0.10f)
                    drawOval(if (isMe) TankColors.meRider else TankColors.enRider, face.topLeft, face.size, alpha = alpha)
                    drawOval(if (isMe) TankColors.meTrack else TankColors.enOutline, face.topLeft, face.size, alpha = alpha, style = Stroke(0.7f * k))
                    val eye = Color(0xFF2A2540)
                    val ey = face.top + face.height * 0.48f
                    drawCircle(eye, face.width * 0.07f, Offset(face.center.x - face.width * 0.18f, ey), alpha = alpha)
                    drawCircle(eye, face.width * 0.07f, Offset(face.center.x + face.width * 0.18f, ey), alpha = alpha)
                }
                if (t.kind == TankKind.CALLER && (t.callPrep > 0 || t.callLeft > 0)) {
                    val c = Offset(0f, -s * 0.98f + 4.5f * k)
                    drawCircle(TankColors.alert, 4.5f * k, c)
                    drawCircle(TankColors.enOutline, 4.5f * k, c, style = Stroke(0.7f * k))
                    drawRect(TankColors.enOutline, Offset(c.x - 0.6f * k, c.y - 3f * k), Size(1.2f * k, 3.6f * k))
                    drawCircle(TankColors.enOutline, 0.7f * k, Offset(c.x, c.y + 2.2f * k))
                }
                if (t.kind == TankKind.BOSS) {
                    val n = max(0, t.hp)
                    val pip = 4.5f * k
                    val gap = 1.3f * k
                    val total = n * pip + max(0, n - 1) * gap
                    for (i in 0 until n) {
                        val o = Offset(-total / 2 + i * (pip + gap), -s * 0.86f)
                        drawRoundRect(TankColors.stamp, o, Size(pip, 3.2f * k), CornerRadius(1.3f * k))
                        drawRoundRect(TankColors.cream, o, Size(pip, 3.2f * k), CornerRadius(1.3f * k), style = Stroke(0.5f * k))
                    }
                }
            }
        }
    }

    /** 차체(앞이 위) — 네모 몸 + 양옆 바퀴띠 두 줄. 끈끈이 · 블록 탱크는 뒤에 작은 짐. */
    private fun DrawScope.drawHull(s: Float, isMe: Boolean, kind: TankKind, alpha: Float) {
        val art = sprite(if (isMe) TankArtKind.hullMe else if (kind == TankKind.BOSS) TankArtKind.hullBoss else TankArtKind.hullEnemy)
        if (art != null) {
            image(art, fitIn(art, Rect(-s / 2, -s / 2, s / 2, s / 2)), alpha)
        } else {
            val w = s * 0.90f
            val h = s * 0.94f
            val tw = w * 0.25f
            val track = if (isMe) TankColors.meTrack else TankColors.enTrack
            val tread = if (isMe) TankColors.meTread else TankColors.enTread
            val body = if (isMe) TankColors.meHull else TankColors.enHull
            val edge = if (isMe) TankColors.meTrack else TankColors.enOutline
            for (x in listOf(-w / 2, w / 2 - tw)) {
                drawRoundRect(track, Offset(x, -h / 2), Size(tw, h), CornerRadius(tw * 0.45f), alpha = alpha)
                drawRoundRect(edge, Offset(x, -h / 2), Size(tw, h), CornerRadius(tw * 0.45f), alpha = alpha, style = Stroke(0.65f * k))
                for (i in 1 until 6) {
                    val y = -h / 2 + h * i / 6
                    drawLine(tread, Offset(x + 1f * k, y), Offset(x + tw - 1f * k, y), 0.7f * k, alpha = alpha)
                }
            }
            val bodyRect = Rect(-w / 2 + tw * 0.62f, -h * 0.44f, w / 2 - tw * 0.62f, h * 0.44f)
            drawRoundRect(body, bodyRect.topLeft, bodyRect.size, CornerRadius(s * 0.14f), alpha = alpha)
            drawRoundRect(edge, bodyRect.topLeft, bodyRect.size, CornerRadius(s * 0.14f), alpha = alpha, style = Stroke(0.85f * k))
            drawRoundRect(Color.White.copy(alpha = 0.22f), Offset(bodyRect.left + 2f * k, bodyRect.top + 1.6f * k), Size(bodyRect.width - 4f * k, 2f * k), CornerRadius(1f * k), alpha = alpha)
        }
        when (kind) {
            TankKind.STICKY -> {
                val r = Rect(-s * 0.17f, s * 0.40f, s * 0.17f, s * 0.66f)
                val prop = sprite(TankArtKind.propSticky)
                if (prop != null) image(prop, fitIn(prop, r), alpha) else {
                    drawRoundRect(TankColors.caramel, r.topLeft, r.size, CornerRadius(2.6f * k), alpha = alpha)
                    drawRoundRect(TankColors.enOutline, r.topLeft, r.size, CornerRadius(2.6f * k), alpha = alpha, style = Stroke(0.65f * k))
                }
            }
            TankKind.BUILDER -> {
                val r = Rect(-s * 0.16f, s * 0.40f, s * 0.16f, s * 0.66f)
                val prop = sprite(TankArtKind.propBlocks)
                if (prop != null) image(prop, fitIn(prop, r), alpha) else {
                    drawRoundRect(TankColors.sand, r.topLeft, r.size, CornerRadius(2f * k), alpha = alpha)
                    drawRoundRect(TankColors.sandSide, r.topLeft, r.size, CornerRadius(2f * k), alpha = alpha, style = Stroke(0.65f * k))
                }
            }
            else -> Unit
        }
    }

    /** 포탑 + 포신(포신이 위). 세 갈래는 포신 셋, 돌진은 포탑이 없다(쏘지 않는다). 그림의 회전축 = 그림 한가운데. */
    private fun DrawScope.drawTurret(s: Float, isMe: Boolean, kind: TankKind, alpha: Float) {
        if (kind == TankKind.RAMMER) return
        val artKind = when {
            isMe -> TankArtKind.turretMe
            kind == TankKind.BOSS -> TankArtKind.turretBoss
            kind == TankKind.TRIPLE -> TankArtKind.turretTriple
            else -> TankArtKind.turretEnemy
        }
        val art = sprite(artKind)
        if (art != null) {
            image(art, fitIn(art, Rect(-s / 2, -s / 2, s / 2, s / 2)), alpha)
            return
        }
        val turret = if (isMe) TankColors.meTurret else TankColors.enTurret
        val barrel = if (isMe) TankColors.meBarrel else TankColors.enBarrel
        val edge = if (isMe) TankColors.meTrack else TankColors.enOutline
        val bw = s * 0.17f
        val spreads = if (kind == TankKind.TRIPLE) listOf(-TankConst.tripleSpread, 0, TankConst.tripleSpread) else listOf(0)
        for (spread in spreads) {
            rotateRad((spread * PI / 128).toFloat(), pivot = Offset.Zero) {
                drawRoundRect(barrel, Offset(-bw / 2, -s * 0.66f), Size(bw, s * 0.52f), CornerRadius(bw * 0.3f), alpha = alpha)
                drawRoundRect(edge, Offset(-bw / 2, -s * 0.66f), Size(bw, s * 0.52f), CornerRadius(bw * 0.3f), alpha = alpha, style = Stroke(0.65f * k))
                drawRoundRect(edge, Offset(-bw * 0.62f, -s * 0.68f), Size(bw * 1.24f, s * 0.09f), CornerRadius(1f * k), alpha = alpha)
            }
        }
        val t = s * 0.52f
        drawRoundRect(turret, Offset(-t / 2, -t / 2 + s * 0.02f), Size(t, t), CornerRadius(t * 0.32f), alpha = alpha)
        drawRoundRect(edge, Offset(-t / 2, -t / 2 + s * 0.02f), Size(t, t), CornerRadius(t * 0.32f), alpha = alpha, style = Stroke(0.8f * k))
    }

    // MARK: 포탄 · 효과

    private fun DrawScope.drawShells() {
        val radius = TankConst.shellHalf * unitPx
        for (shell in engine.shells) {
            if (shell.dead) continue
            val pos = if (isPreview) Pair(shell.x.toDouble(), shell.y.toDouble()) else screen.game.drawPositionOfShell(shell.id) ?: continue
            val p = Offset(lx(pos.first), ly(pos.second))
            val r = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
            val mine = shell.owner == 0
            val art = sprite(if (mine) TankArtKind.shellMe else TankArtKind.shellEnemy)
            if (art != null) {
                image(art, fitIn(art, r.inflate(1f * k)))
                continue
            }
            drawOval(palette.blockShadow, r.topLeft + Offset(0f, 1f * k), r.size)
            drawOval(if (mine) TankColors.shellMe else TankColors.shellEn, r.topLeft, r.size)
            drawOval(if (mine) TankColors.meTrack else TankColors.shellEnEdge, r.topLeft, r.size, style = Stroke(0.8f * k))
            drawOval(Color.White.copy(alpha = 0.6f), Offset(r.left + radius * 0.45f, r.top + radius * 0.35f), Size(radius * 0.6f, radius * 0.45f))
        }
    }

    private fun DrawScope.drawEffects() {
        // 결과 카드 뒤에는 남은 효과를 그리지 않는다(그만두기 순간의 펑이 카드 뒤에 굳어 보이지 않게).
        if (isPreview || engine.phase == TankPhase.RESULT) return
        for (fx in screen.effects) {
            val life = TankScreen.effectLife(fx.kind)
            val t = ((screen.clock - fx.born) / life).coerceIn(0.0, 1.0).toFloat()
            val a = 1f - t
            val p = Offset(lx(fx.x.toDouble()), ly(fx.y.toDouble()))
            when (fx.kind) {
                TankFx.Kind.BOOM -> {
                    val reach = TankConst.mineReach * unitPx
                    val radius = reach * (0.6f + 0.4f * min(1f, t * 2))
                    val disc = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
                    val art = sprite(TankArtKind.fxBoom)
                    if (art != null) image(art, fitIn(art, disc), a) else {
                        drawOval(TankColors.shellEn.copy(alpha = 0.55f * a), disc.topLeft, disc.size)
                        val core = disc.deflate(radius * 0.38f)
                        drawOval(TankColors.alert.copy(alpha = 0.95f * a), core.topLeft, core.size)
                        val inner = core.deflate(core.width * 0.28f)
                        drawOval(TankColors.cream.copy(alpha = a), inner.topLeft, inner.size)
                        drawOval(TankColors.mine.copy(alpha = 0.9f * a), disc.topLeft, disc.size, style = Stroke(2f * k))
                        shards(p, 8, radius * 1.12f, a, TankColors.sandSide)
                    }
                }
                TankFx.Kind.BLOCK_BREAK -> shards(p, 6, cell * 0.8f * t, a, TankColors.sandSide)
                TankFx.Kind.ENEMY_DOWN, TankFx.Kind.ME_HIT -> {
                    val radius = cell * (0.3f + 0.5f * t)
                    val disc = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
                    val art = sprite(TankArtKind.fxHit)
                    if (art != null) image(art, fitIn(art, disc), a) else {
                        val color = if (fx.kind == TankFx.Kind.ME_HIT) TankColors.meHull else Color.White
                        drawOval(color.copy(alpha = 0.28f * a), disc.topLeft, disc.size)
                        drawOval(color.copy(alpha = 0.8f * a), disc.topLeft, disc.size, style = Stroke(1.3f * k))
                        shards(p, 5, radius * 1.1f, a, if (fx.kind == TankFx.Kind.ME_HIT) TankColors.meTrack else TankColors.enHull)
                    }
                }
                TankFx.Kind.BOSS_HIT -> {
                    val radius = cell * (0.5f + 0.5f * t)
                    drawCircle(TankColors.alert.copy(alpha = a), radius, p, style = Stroke(2f * k))
                }
                TankFx.Kind.REFLECT, TankFx.Kind.BOUNCE -> sparkle(p, (4.5f * a + 1.3f) * k, a)
                TankFx.Kind.FIZZLE -> drawCircle(palette.subtext.copy(alpha = 0.45f * a), (2f + 4f * t) * k, p)
            }
        }
    }

    private fun DrawScope.shards(p: Offset, count: Int, reach: Float, alpha: Float, color: Color) {
        for (i in 0 until count) {
            val ang = i.toDouble() / count * 2 * PI + 0.3
            val q = Offset(p.x + cos(ang).toFloat() * reach, p.y + sin(ang).toFloat() * reach)
            val r = Rect(q.x - 1.6f * k, q.y - 1.6f * k, q.x + 1.6f * k, q.y + 1.6f * k)
            val art = sprite(if (i % 2 == 0) TankArtKind.shardA else TankArtKind.shardB)
            if (art != null) image(art, fitIn(art, r.inflate(1.3f * k)), alpha) else drawRoundRect(color.copy(alpha = alpha), r.topLeft, r.size, CornerRadius(1f * k))
        }
    }

    private fun DrawScope.sparkle(p: Offset, size: Float, alpha: Float) {
        val star = Path().apply {
            moveTo(p.x, p.y - size)
            lineTo(p.x + size * 0.25f, p.y - size * 0.25f)
            lineTo(p.x + size, p.y)
            lineTo(p.x + size * 0.25f, p.y + size * 0.25f)
            lineTo(p.x, p.y + size)
            lineTo(p.x - size * 0.25f, p.y + size * 0.25f)
            lineTo(p.x - size, p.y)
            lineTo(p.x - size * 0.25f, p.y - size * 0.25f)
            close()
        }
        drawPath(star, Color.White.copy(alpha = 0.9f * alpha))
    }

    // MARK: 위 · 아래 띠(상태 칸 — §6: 위 = 판 메모 · 남은 동료 얼굴 · 목숨, 아래 = 포탄 · 지뢰 · 이 판 시간)

    private fun DrawScope.drawBands() {
        val hud = if (isPreview) TankHUD.of(engine) else screen.hud
        val band = TankCanvasGeometry.BAND * k
        val midTop = band / 2
        // 위 왼쪽: 'N번째 판' 메모 칩.
        val chipText = TankScoreText.stageName(hud.stage)
        val chipLayout = measurer.measure(chipText, style(10.5f, FontWeight.Bold, palette.text))
        val chip = Rect(4f * k, midTop - 9f * k, 4f * k + chipLayout.size.width + 14f * k, midTop + 9f * k)
        drawRoundRect(palette.chip, chip.topLeft, chip.size, CornerRadius(6f * k))
        drawRoundRect(palette.chipStroke, chip.topLeft, chip.size, CornerRadius(6f * k), style = Stroke(0.7f * k))
        drawText(chipLayout, topLeft = Offset(chip.left + 7f * k, chip.center.y - chipLayout.size.height / 2f))
        // 위 가운데: 남은 동료 얼굴 동그라미(숫자 아님).
        val face = 9f * k
        val gap = 3f * k
        val n = hud.mates.size
        var x = TankCanvasGeometry.LOGICAL_W * k / 2 - (n * face + max(0, n - 1) * gap) / 2
        for (alive in hud.mates) {
            val c = Offset(x + face / 2, midTop)
            if (alive) {
                drawCircle(TankColors.enHull, face / 2, c)
                drawCircle(TankColors.enRider, face * 0.32f, c)
            } else {
                drawCircle(palette.faint, face / 2, c, style = Stroke(0.8f * k))
            }
            x += face + gap
        }
        // 위 오른쪽: 목숨.
        val life = 8f * k
        for (i in 0 until TankConst.lives) {
            val c = Offset(TankCanvasGeometry.LOGICAL_W * k - 8f * k - (TankConst.lives - 1 - i) * (life + 3f * k), midTop)
            if (i < hud.lives) drawCircle(TankColors.meHull, life / 2, c) else drawCircle(palette.faint, life / 2, c, style = Stroke(0.8f * k))
        }
        // 아래 띠.
        val bottomMid = TankCanvasGeometry.LOGICAL_H * k - band / 2
        // 아래 왼쪽: 포탄 넷(쓴 것은 흐리게).
        val dot = 6f * k
        for (i in 0 until TankConst.meMaxShells) {
            val c = Offset(10f * k + i * (dot + 3f * k), bottomMid)
            if (i < hud.shellsLeft) drawCircle(TankColors.shellMe, dot / 2, c).also { drawCircle(TankColors.meTrack, dot / 2, c, style = Stroke(0.6f * k)) }
            else drawCircle(palette.faint, dot / 2, c, style = Stroke(0.7f * k))
        }
        // 가운데: 지뢰 칸.
        val mineText = when (val m = hud.mine) {
            TankHUD.Mine.Ready -> TankPhoneText.mineReady
            is TankHUD.Mine.Ticking -> TankPhoneText.mineTicking + " " + ((m.left + 5) / 6).let { "${it / 10}.${it % 10}" }
        }
        val mineLayout = measurer.measure(mineText, style(9.5f, FontWeight.SemiBold, palette.text))
        val mx = 60f * k
        drawCircle(TankColors.mine, 4.5f * k, Offset(mx + 4.5f * k, bottomMid))
        drawCircle(TankColors.cream, 1.6f * k, Offset(mx + 4.5f * k, bottomMid))
        drawText(mineLayout, topLeft = Offset(mx + 12f * k, bottomMid - mineLayout.size.height / 2f))
        // 오른쪽: 이 판 시간 · 150초부터 '30초 남았어요'.
        val clock = TankScoreText.clock(hud.stageDeciseconds)
        val clockLayout = measurer.measure(clock, style(13f, FontWeight.Bold, if (hud.timeWarning) palette.warn else palette.text))
        val right = TankCanvasGeometry.LOGICAL_W * k - 8f * k
        drawText(clockLayout, topLeft = Offset(right - clockLayout.size.width, bottomMid - clockLayout.size.height / 2f))
        if (hud.timeWarning) {
            val warn = measurer.measure(TankPhoneText.timeWarning, style(9f, FontWeight.SemiBold, palette.warn))
            drawText(warn, topLeft = Offset(right - clockLayout.size.width - 6f * k - warn.size.width, bottomMid - warn.size.height / 2f))
        }
    }

    // MARK: 단계 표(판 소개 메모 · 판 깸 도장 · 다 깸 · 목숨 다 씀)

    private fun DrawScope.drawStageMarks() {
        if (isPreview) return
        val b = boardRect()
        when (engine.phase) {
            TankPhase.INTRO -> {
                drawRect(palette.dim, b.topLeft, b.size)
                memo(TankScoreText.stageName(engine.stage), engine.stageDef(engine.stage).line, stamp = null)
            }
            TankPhase.CLEARED -> memo(TankScoreText.stageName(engine.stage), engine.stageDef(engine.stage).line, stamp = TankPhoneText.introStamp)
            TankPhase.ALL_CLEAR -> memo(TankScoreText.stageName(engine.stage), engine.stageDef(engine.stage).line, stamp = TankPhoneText.allClearStamp)
            TankPhase.OVER -> {
                drawRect(palette.dim, b.topLeft, b.size)
                memo(TankPhoneText.overTitle, null, stamp = null)
            }
            else -> Unit
        }
    }

    private fun DrawScope.memo(title: String, line: String?, stamp: String?) {
        val b = boardRect()
        val titleLayout = measurer.measure(title, style(17f, FontWeight.Bold, palette.text))
        val lineLayout = line?.let { measurer.measure(it, style(10f, FontWeight.Medium, palette.subtext)) }
        val w = max(titleLayout.size.width, lineLayout?.size?.width ?: 0) + 28f * k
        val h = titleLayout.size.height + (lineLayout?.size?.height ?: 0) + 22f * k
        val r = Rect(b.center.x - w / 2, b.center.y - h / 2, b.center.x + w / 2, b.center.y + h / 2)
        drawRoundRect(palette.blockShadow, r.topLeft + Offset(0f, 2f * k), r.size, CornerRadius(10f * k))
        drawRoundRect(palette.memo, r.topLeft, r.size, CornerRadius(10f * k))
        drawRoundRect(palette.memoStroke, r.topLeft, r.size, CornerRadius(10f * k), style = Stroke(0.8f * k))
        drawText(titleLayout, topLeft = Offset(r.center.x - titleLayout.size.width / 2f, r.top + 10f * k))
        if (lineLayout != null) drawText(lineLayout, topLeft = Offset(r.center.x - lineLayout.size.width / 2f, r.top + 10f * k + titleLayout.size.height + 2f * k))
        if (stamp != null) {
            val s = measurer.measure(stamp, style(12f, FontWeight.Black, TankColors.stamp))
            val c = Offset(r.right - 10f * k, r.top + 4f * k)
            rotateRad(-0.25f, pivot = c) {
                val sr = Rect(c.x - s.size.width / 2f - 6f * k, c.y - s.size.height / 2f - 2f * k, c.x + s.size.width / 2f + 6f * k, c.y + s.size.height / 2f + 2f * k)
                drawRoundRect(TankColors.stamp, sr.topLeft, sr.size, CornerRadius(4f * k), style = Stroke(1.4f * k))
                drawText(s, topLeft = Offset(c.x - s.size.width / 2f, c.y - s.size.height / 2f))
            }
        }
    }

    // MARK: 도구

    private fun style(sizePt: Float, weight: FontWeight, color: Color): TextStyle =
        TextStyle(fontSize = (sizePt * k / densityGuess).sp, fontWeight = weight, color = color, fontFamily = font)

    /** sp 는 밀도 · 글자 배율 곱이 붙는다 — 판 글자는 판과 같이 커지게 draw 때 [DrawScope.density] 로 나눈다. */
    private var densityGuess = 1f

    private fun fitIn(image: ImageBitmap, rect: Rect): Rect = TankSpriteFit.fit(image.width.toFloat(), image.height.toFloat(), rect)

    private fun DrawScope.image(image: ImageBitmap, dst: Rect, alpha: Float = 1f) {
        drawImage(
            image, IntOffset.Zero, IntSize(image.width, image.height),
            IntOffset(round(dst.left).toInt(), round(dst.top).toInt()), IntSize(max(1, round(dst.width).toInt()), max(1, round(dst.height).toInt())),
            alpha = alpha,
        )
    }
}

/** 게임 탭 카드 썸네일 한 장(벡터 탱크 — 그림을 받기 전에도 같은 꼴). */
fun DrawScope.drawTankThumbnail(dark: Boolean) {
    val w = size.width
    drawRect(if (dark) hex(0x262B38) else hex(0xECE8F6))
    val s = w * 0.62f
    translate(w / 2, size.height * 0.54f) {
        val tw = s * 0.22f
        for (x in listOf(-s * 0.45f, s * 0.45f - tw)) drawRoundRect(TankColors.meTrack, Offset(x, -s * 0.47f), Size(tw, s * 0.94f), CornerRadius(tw * 0.45f))
        drawRoundRect(TankColors.meHull, Offset(-s * 0.32f, -s * 0.40f), Size(s * 0.64f, s * 0.80f), CornerRadius(s * 0.14f))
        drawRoundRect(TankColors.meBarrel, Offset(-s * 0.08f, -s * 0.78f), Size(s * 0.16f, s * 0.50f), CornerRadius(s * 0.05f))
        drawRoundRect(TankColors.meTurret, Offset(-s * 0.26f, -s * 0.24f), Size(s * 0.52f, s * 0.52f), CornerRadius(s * 0.16f))
        drawCircle(TankColors.meRider, s * 0.17f, Offset(0f, -s * 0.02f))
    }
}
