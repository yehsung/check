// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesTankDuelPainter.swift(= 맥 TankDuelBoard.swift 의 붓) @ games/tank-duel-3dev-1218 — Android
//
// 아잉 탱크 1:1 — 폰 판 그림. 혼자 판 그림(TankPainter — 받은 점토 스프라이트 · 벡터 폴백 · 두 모드 TankPalette)과 같은 붓을 쓴다(아래 블록 ·
// 막대 · 지뢰 · 차체 · 포탑 · 조각 · 반짝임은 TankPainter 에서 그대로 옮겼다). 다른 곳만:
//  · 재료는 TankDuelPicture(되감기 세션의 예측 상태). 그리기 전에 **화면 방향 사본**(screenView — 자리 1 은 180° 돌림)으로 바꿔,
//    붓은 늘 '내가 아래' 판을 그린다. 상대 탱크에만 따라붙기 어긋남(peerOffset)을 더한다.
//  · 결투 판에는 적 종류 · 끈끈이 · 보스 · 방패가 없다. 두 탱크는 나(연보라) · 상대(적 색)다. 위 · 아래 띠도 없다(사람 줄 · 시계는 화면이 그린다).
//  · 논리 판 = 판만(292 × 248 — 판 292×242 둘레 3). 혼자 판 좌표(TankBoardGeometry, 위 띠 30)를 그대로 쓰려고 y 를 27 올려 그린다.
package com.yehsung.aingcheck.ui.games.tankduel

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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBarPiece
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBarRule
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBarShape
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBoardGeometry
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEngine
import com.yehsung.aingcheck.core.rules.minigame.tank.TankFx
import com.yehsung.aingcheck.core.rules.minigame.tank.TankHUD
import com.yehsung.aingcheck.core.rules.minigame.tank.TankKind
import com.yehsung.aingcheck.core.rules.minigame.tank.TankPhase
import com.yehsung.aingcheck.core.rules.minigame.tank.TankResultText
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
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelTank
import com.yehsung.aingcheck.core.rules.minigame.tankduel.screenView
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPicture
import com.yehsung.aingcheck.ui.games.tank.TankColors
import com.yehsung.aingcheck.ui.games.tank.TankPalette
import com.yehsung.aingcheck.ui.games.tank.TankSpriteFit

/** 1:1 논리 판 치수(판만 — 둘레 3). */
object TankDuelCanvasGeometry {
    const val LOGICAL_W: Float = 292f
    const val LOGICAL_H: Float = 248f

    /** 혼자 판 좌표(위 띠 30)를 1:1 판(둘레 3)으로 — 그릴 때 y 를 이만큼 올린다. */
    val shiftY: Float = (3.0 - TankBoardGeometry.originY).toFloat()
}

/** 1:1 판 한 장. [sprite] = 그림 찾기(없으면 null → 벡터). [k] 는 DrawScope 가 정한다(캔버스 폭 ÷ 292). */
class TankDuelPainter(
    private val picture: TankDuelPicture,
    private val palette: TankPalette,
    private val sprite: (TankArtKind) -> ImageBitmap?,
    private val reduceMotion: Boolean = false,
) {
    /** 화면 방향 엔진(그리기 전용). */
    private val engine: TankDuelEngine = picture.engine.screenView(picture.seat.rotated)
    private val me: Int get() = picture.seat.side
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
        k = size.width / TankDuelCanvasGeometry.LOGICAL_W
        drawRect(palette.floor)
        translate(0f, TankDuelCanvasGeometry.shiftY * k) {
            drawFloor()
            drawCells()
            drawMines()
            drawTank(1 - me)
            drawTank(me)
            drawShells()
            drawEffects()
        }
    }

    private fun DrawScope.drawFloor() {
        val b = boardRect()
        val r = CornerRadius(10f * k)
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

    // MARK: 탱크

    /** 그리는 자리(u, 화면 방향). 상대 탱크는 되감기 따라붙기 어긋남(pt → u)을 더한다. */
    private fun drawPosition(slot: Int): Pair<Double, Double> {
        val t = engine.tanks[slot]
        if (slot == me) return t.x.toDouble() to t.y.toDouble()
        val off = picture.seat.screenOffset(picture.peerOffset)
        val u = TankConst.cell.toDouble() / TankDuelLockstep.pointsPerCell
        return (t.x + off.x * u) to (t.y + off.y * u)
    }

    /** 차체 방향(라디안) — 마지막 이동 비트(facing). 아직 안 움직였으면 포탑 축. */
    private fun hullAngle(t: TankDuelTank): Double {
        var dx = 0
        var dy = 0
        if (t.facing and TankInput.up != 0) dy -= 1
        if (t.facing and TankInput.down != 0) dy += 1
        if (t.facing and TankInput.left != 0) dx -= 1
        if (t.facing and TankInput.right != 0) dx += 1
        if (dx == 0 && dy == 0) return TankScreen.axisAngle(t.aim)
        return TankScreen.angle(dx, dy)
    }

    private fun DrawScope.drawTank(slot: Int) {
        val t = engine.tanks[slot]
        val isMe = slot == me
        val kind = if (isMe) TankKind.ME else TankKind.PATROL
        val pos = drawPosition(slot)
        val p = Offset(lx(pos.first), ly(pos.second))
        val s = cell * 0.94f
        val hull = hullAngle(t)
        val aim = TankScreen.angleOfAim(t.aim)
        translate(p.x, p.y) {
            // 맞음 멈춤: 맞은 탱크가 납작해진다.
            scale(if (t.hit) 1.12f else 1f, if (t.hit) 0.72f else 1f, pivot = Offset.Zero) {
                drawOval(palette.blockShadow, Offset(-s * 0.48f, -s * 0.40f + 2f * k), Size(s * 0.96f, s * 0.86f))
                rotateRad((hull + PI / 2).toFloat(), pivot = Offset.Zero) { drawHull(s, isMe, kind, 1f) }
                rotateRad((aim + PI / 2).toFloat(), pivot = Offset.Zero) { drawTurret(s, isMe, kind, 1f) }
                // 탄 아잉이(돌지 않음 — 늘 화면 쪽 얼굴).
                val riderSize = s * 0.58f
                val riderRect = Rect(-riderSize / 2, -riderSize * 0.56f, riderSize / 2, riderSize * 0.44f)
                val riderKind = if (isMe) (if (t.hit) TankArtKind.riderMeHurt else TankArtKind.riderMe) else TankArtKind.riderEnemy
                val riderArt = sprite(riderKind) ?: (if (isMe) sprite(TankArtKind.riderMe) else null)
                if (riderArt != null) {
                    image(riderArt, fitIn(riderArt, riderRect))
                } else {
                    val face = riderRect.deflate(riderSize * 0.10f)
                    drawOval(if (isMe) TankColors.meRider else TankColors.enRider, face.topLeft, face.size)
                    drawOval(if (isMe) TankColors.meTrack else TankColors.enOutline, face.topLeft, face.size, style = Stroke(0.7f * k))
                    val eye = Color(0xFF2A2540)
                    val ey = face.top + face.height * 0.48f
                    drawCircle(eye, face.width * 0.07f, Offset(face.center.x - face.width * 0.18f, ey))
                    drawCircle(eye, face.width * 0.07f, Offset(face.center.x + face.width * 0.18f, ey))
                }
            }
        }
    }

    // MARK: 포탄 · 효과

    private fun DrawScope.drawShells() {
        val radius = TankConst.shellHalf * unitPx
        for (shell in engine.shells) {
            if (shell.dead) continue
            val p = Offset(lx(shell.x.toDouble()), ly(shell.y.toDouble()))
            val r = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
            val mine = shell.owner == me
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

    /** 연출(걸음 기준 수명 — [TankDuelPicture.EFFECT_TICKS]). 자리는 엔진 좌표라 여기서 화면 방향으로 돌린다. */
    private fun DrawScope.drawEffects() {
        val now = picture.engine.tickNo
        for (e in picture.effects) {
            val t = ((now - e.tick.toInt()).toFloat() / TankDuelPicture.EFFECT_TICKS).coerceIn(0f, 1f)
            val a = 1f - t
            val p = Offset(lx(picture.seat.screenX(e.fx.x).toDouble()), ly(picture.seat.screenY(e.fx.y).toDouble()))
            when (e.fx.kind) {
                TankFx.Kind.BOOM -> {
                    val reach = TankConst.mineReach * unitPx
                    val radius = reach * (0.6f + 0.4f * min(1f, t * 2))
                    val disc = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
                    val art = sprite(TankArtKind.fxBoom)
                    if (art != null) image(art, fitIn(art, disc), a) else {
                        drawOval(TankColors.shellEn.copy(alpha = 0.55f * a), disc.topLeft, disc.size)
                        drawOval(TankColors.mine.copy(alpha = 0.9f * a), disc.topLeft, disc.size, style = Stroke(2f * k))
                        shards(p, 8, radius * 1.12f, a, TankColors.sandSide)
                    }
                }
                TankFx.Kind.BLOCK_BREAK -> shards(p, 6, cell * 0.8f * t, a, TankColors.sandSide)
                TankFx.Kind.ENEMY_DOWN, TankFx.Kind.ME_HIT, TankFx.Kind.BOSS_HIT -> {
                    val radius = cell * (0.3f + 0.5f * t)
                    val disc = Rect(p.x - radius, p.y - radius, p.x + radius, p.y + radius)
                    val art = sprite(TankArtKind.fxHit)
                    if (art != null) image(art, fitIn(art, disc), a) else {
                        drawOval(Color.White.copy(alpha = 0.28f * a), disc.topLeft, disc.size)
                        drawOval(Color.White.copy(alpha = 0.8f * a), disc.topLeft, disc.size, style = Stroke(1.3f * k))
                    }
                }
                TankFx.Kind.REFLECT, TankFx.Kind.BOUNCE -> sparkle(p, (4.5f * a + 1.3f) * k, a)
                TankFx.Kind.FIZZLE -> drawCircle(palette.subtext.copy(alpha = 0.45f * a), (2f + 4f * t) * k, p)
            }
        }
    }

    // MARK: 혼자 판 붓에서 그대로 옮긴 조각

    /**
     * 안 깨지는 블록 — 남회색 옆면 + 밝은 윗면. 막대(K)는 이웃 K 쪽으로 이어 그린다.
     * 그림이 있으면 막대 칸마다 끝 · 가운데 조각을 고르고 돌리거나 거울로 뒤집는다([TankBarRule] — 세 기기 같은 규칙).
     */
    private fun DrawScope.drawSolid(c: Int, bar: Boolean) {
        val inset = 1.3f * k
        var r = cellRect(c).deflate(inset)
        val mid = if (bar) sprite(TankArtKind.barSolidMid) else null
        val piece = if (mid != null) TankBarRule.piece(engine.cells, c) else null
        if (mid != null && piece != null) {
            when (piece.shape) {
                TankBarShape.single -> sprite(TankArtKind.blockSolid)?.let { image(it, fitIn(it, cellRect(c))); return }
                TankBarShape.end -> { drawBarPiece(sprite(TankArtKind.barSolidEnd) ?: mid, piece, cellRect(c)); return }
                TankBarShape.mid -> { drawBarPiece(mid, piece, cellRect(c)); return }
            }
        }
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

    /** 막대 조각 한 칸: 칸 가운데로 옮겨 (세로면 시계 방향 90° · 끝이면 거울) 그린다. 이어지는 쪽은 이음매가 안 보이게 조금 넓힌다. */
    private fun DrawScope.drawBarPiece(img: ImageBitmap, p: TankBarPiece, cell: Rect) {
        val o = TankBarRule.seamOverlap.dp.toPx()
        val half = cell.width / 2f
        val local = Rect(
            -half - (if (p.joinsImageLeft) o else 0f), -cell.height / 2f,
            half + (if (p.joinsImageRight) o else 0f), cell.height / 2f,
        )
        val sx = if (!p.vertical && p.flip) -1f else 1f
        val sy = if (p.vertical && p.flip) -1f else 1f
        translate(cell.center.x, cell.center.y) {
            scale(sx, sy, pivot = Offset.Zero) {
                rotateRad(if (p.vertical) (PI / 2).toFloat() else 0f, pivot = Offset.Zero) { image(img, local) }
            }
        }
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

    private fun fitIn(image: ImageBitmap, rect: Rect): Rect = TankSpriteFit.fit(image.width.toFloat(), image.height.toFloat(), rect)

    private fun DrawScope.image(image: ImageBitmap, dst: Rect, alpha: Float = 1f) {
        drawImage(
            image, IntOffset.Zero, IntSize(image.width, image.height),
            IntOffset(round(dst.left).toInt(), round(dst.top).toInt()), IntSize(max(1, round(dst.width).toInt()), max(1, round(dst.height).toInt())),
            alpha = alpha,
        )
    }
}
