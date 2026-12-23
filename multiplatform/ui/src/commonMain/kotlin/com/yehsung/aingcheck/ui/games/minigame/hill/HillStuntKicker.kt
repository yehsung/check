package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntCourse
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntPiece
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntZone
import kotlin.math.max

// 언덕 묘기 코스 점프대 그림(12-18 · 대표 #d_xIpOdmqn7Ikb "점프대가 별론데 좀 더 잘 표현해봐" → #d_0aeDIZHSXfto "철제 점프대로 하기").
// 맥 · 아이폰 CheckCore `HillStuntKicker.swift` 와 같은 그림: 오르막(뜀판)과 건너편 내리막(받이판)을 지은 철제 구조물로 —
// 강철 몸통 · 철골(기둥 · 엇갈린 버팀) · 밝은 덮개 · 덮개 등 · 입술 앞면 노랑 검정 빗금. 물리는 그대로(그림만 덧입힌다).
internal object HillStuntKicker {
    private val steelTop = Color(0.34f, 0.39f, 0.50f)
    private val steelBottom = Color(0.13f, 0.15f, 0.21f)
    private val truss = Color(0.66f, 0.72f, 0.82f, 0.6f)
    private val deckColor = Color(0.80f, 0.84f, 0.90f)
    private val deckShadow = Color(0.08f, 0.09f, 0.13f, 0.8f)
    private val lampGlow = Color(1f, 0.72f, 0.25f, 0.55f)
    private val lampCore = Color(1f, 0.86f, 0.55f)
    private val hazardYellow = Color(1f, 0.80f, 0.16f)
    private val hazardBlack = Color(0.08f, 0.08f, 0.1f)

    /** 땅 줄 점에서 점프대 두 판(뜀판 · 받이판) 칸을 밑 선 높이로 내린다 — 풀 · 흙은 판 밑에 평평히 깔리고, 판은 그 위에 지은 것으로 보인다. */
    fun flattenRamps(firstNode: Long, points: List<Offset>, game: HillGame, frame: HillFrame): List<Offset> {
        val course = game.terrain.stunt ?: return points
        return points.mapIndexed { k, p ->
            val i = firstNode + k
            val z = course.zone(i)
            if (z == null || z.piece != HillStuntPiece.kicker ||
                !((i >= z.rampN && i <= z.lipN) || (i >= z.landN && i <= z.shapeEndN))
            ) {
                p
            } else {
                Offset(p.x, frame.sy(HillStuntPainter.meters(course.lineAt(z, i))))
            }
        }
    }

    private class Ramp(val deck: List<Offset>, val base: List<Offset>, val takeoff: Boolean) {
        /** 덮개 → 밑 선(거꾸로)을 한 고리로. */
        val body: Path = Path().apply {
            moveTo(deck[0].x, deck[0].y)
            for (q in deck.drop(1)) lineTo(q.x, q.y)
            for (q in base.reversed()) lineTo(q.x, q.y)
            close()
        }

        fun deckPath(dy: Float): Path = Path().apply {
            moveTo(deck[0].x, deck[0].y + dy)
            for (q in deck.drop(1)) lineTo(q.x, q.y + dy)
        }
    }

    fun drawKicker(scope: DrawScope, game: HillGame, course: HillStuntCourse, z: HillStuntZone, frame: HillFrame, palette: HillPalette) =
        with(scope) {
            fun deckPoint(i: Int) = Offset(frame.sx(i * 0.5f), frame.sy(HillStuntPainter.nodeY(game, i.toLong())))
            fun basePoint(i: Int) = Offset(frame.sx(i * 0.5f), frame.sy(HillStuntPainter.meters(course.lineAt(z, i.toLong()))))
            fun ramp(nodes: IntRange, takeoff: Boolean) = Ramp(nodes.map(::deckPoint), nodes.map(::basePoint), takeoff)
            drawCliffs(this, basePoint(z.lipN), basePoint(z.landN), frame, palette)
            for (r in listOf(ramp(z.rampN..z.lipN, true), ramp(z.landN..z.shapeEndN, false))) {
                if (r.deck.size >= 2) drawSteelRamp(this, r, frame)
            }
        }

    /** 골 양쪽 벼랑: 밝은 바위 결이 아래로 옅어진다. */
    private fun drawCliffs(scope: DrawScope, lip: Offset, land: Offset, frame: HillFrame, palette: HillPalette) = with(scope) {
        val w = max(4f, 0.32f * frame.ppm)
        val depth = 3.2f * frame.ppm
        for ((top, inward) in listOf(lip to -1f, land to 1f)) {
            val x0 = if (inward < 0) top.x - w else top.x
            drawRect(
                Brush.verticalGradient(0f to palette.dirtLit.color(0.85f), 1f to palette.dirtLit.color(0f), startY = top.y, endY = top.y + depth),
                Offset(x0, top.y), Size(w, depth),
            )
            for (k in 0 until 4) {
                val y = top.y + (k + 0.6f) * depth / 5
                drawLine(
                    palette.dirt.color(0.7f - k * 0.12f), Offset(top.x, y),
                    Offset(top.x + inward * w * (if (k % 2 == 0) 1.6f else 1.1f), y + 2), strokeWidth = 1.2f,
                )
            }
            drawLine(
                Brush.verticalGradient(0f to palette.grassLight.color(0.55f), 1f to palette.grassLight.color(0f), startY = top.y, endY = top.y + depth * 0.8f),
                top, Offset(top.x, top.y + depth * 0.8f), strokeWidth = 1.2f,
            )
        }
    }

    private fun drawSteelRamp(scope: DrawScope, r: Ramp, frame: HillFrame) = with(scope) {
        val top = r.deck.minOf { it.y }
        val bottom = r.base.maxOf { it.y }
        drawPath(r.body, Brush.verticalGradient(0f to steelTop, 1f to steelBottom, startY = top, endY = bottom))
        clipPath(r.body) {
            val posts = (0 until r.deck.size step 2).toList()
            for ((a, b) in posts.zip(posts.drop(1))) {
                if ((a / 2) % 2 == 0) drawLine(truss, r.base[a], r.deck[b], strokeWidth = 1.3f)
                else drawLine(truss, r.deck[a], r.base[b], strokeWidth = 1.3f)
            }
            for (k in posts) drawLine(truss, r.base[k], r.deck[k], strokeWidth = 1.3f)
        }
        val thick = max(4f, 0.16f * frame.ppm)
        drawPath(r.deckPath(thick / 2), deckColor, style = Stroke(thick, join = StrokeJoin.Round))
        drawPath(r.deckPath(0.8f), Color.White.copy(alpha = 0.85f), style = Stroke(1.2f))
        drawPath(r.deckPath(thick), deckShadow, style = Stroke(1f))
        // 덮개 위 주황 등(1.5 m 마다 · 둘레 빛)
        for ((k, p) in r.deck.withIndex()) {
            if (k % 3 != 1) continue
            val lamp = Offset(p.x, p.y + thick / 2)
            drawCircle(Brush.radialGradient(0f to lampGlow, 1f to lampGlow.copy(alpha = 0f), center = lamp, radius = 6f), 6f, lamp)
            drawCircle(lampCore, 1.6f, lamp)
        }
        drawHazardFace(this, r, frame)
    }

    /** 입술 앞면(뜀판 끝 · 받이판 처음의 세로 면)에 노랑 · 검정 빗금. */
    private fun drawHazardFace(scope: DrawScope, r: Ramp, frame: HillFrame) = with(scope) {
        val k = if (r.takeoff) r.deck.size - 1 else 0
        val topY = r.deck[k].y
        val bottomY = r.base[k].y
        if (bottomY - topY <= 3) return@with
        val w = max(5f, 0.3f * frame.ppm)
        val x0 = if (r.takeoff) r.deck[k].x - w else r.deck[k].x
        val rect = Rect(x0, topY, x0 + w, bottomY)
        drawRect(hazardYellow, rect.topLeft, rect.size)
        clipPath(Path().apply { addRect(rect) }) {
            var y = topY - w
            while (y < bottomY + w) {
                val s = Path().apply {
                    moveTo(x0, y)
                    lineTo(x0 + w, y + w)
                    lineTo(x0 + w, y + w + 4)
                    lineTo(x0, y + 4)
                    close()
                }
                drawPath(s, hazardBlack)
                y += 8
            }
        }
    }
}
