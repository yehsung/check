// 원본: Sources/CheckMobileKit/Games/GamesTab.swift @ 3bd04bd (GamesTileArt · GamesGameIconSquare · GamesChessTabThumbnail · GamesTetrisDuelTabThumbnail · gamesHex)
// 원본: Sources/CheckMobileKit/Games/GamesComponents.swift @ 3bd04bd (GamesWoodThumbnail — 오목 카드 썸네일)
// 원본: Sources/CheckMobileKit/Games/GamesGomokuBoardCanvas.swift:19-21·128-143 @ 3bd04bd (나무·선 색 · 돌 그리기 — 썸네일이 쓰는 몫만)
//
// 게임 탭 그림(시안 px 색 — 뜻 색이 아니라 무대 그림 전용이다). 캔버스 무대처럼 밤 톤이라 라이트·다크와 무관하게 같다.
// 조각 색·우물 잉크는 **판과 같은 표**(core TetrisPalette)에서 온다 — 타일만 다른 색이면 열고 나서 다른 게임처럼 보인다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.rummy.RummyTilePalette
import com.yehsung.aingcheck.core.rules.tetris.TetrisGame
import com.yehsung.aingcheck.core.rules.tetris.TetrisPalette
import com.yehsung.aingcheck.ui.games.minigame.FlappyAingImage
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.crossy.CrossyTileArt
import com.yehsung.aingcheck.ui.games.minigame.hill.HillTileArt
import com.yehsung.aingcheck.ui.games.minigame.hill.HillTileColors
import com.yehsung.aingcheck.ui.games.tetris.TetrisDuelPalette
import com.yehsung.aingcheck.ui.games.tetris.TetrisPaletteColors
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon

/** 시안 px 색(무대 그림 전용 — 뜻 색이 아니다). */
internal fun gamesHex(value: Long): Color =
    Color(((value shr 16) and 0xFF) / 255f, ((value shr 8) and 0xFF) / 255f, (value and 0xFF) / 255f)

private val tileStars: List<Pair<Float, Float>> = listOf(
    0.12f to 14f, 0.30f to 26f, 0.52f to 10f, 0.70f to 22f, 0.86f to 12f, 0.22f to 88f, 0.78f to 92f, 0.92f to 70f,
)

/** 미니게임 타일 그림(시안 `.b-art-timing` · `.b-art-flappy` · 테트리스). 접근성에서 숨긴다(타일 글자가 말한다). */
@Composable
fun MiniGameTileArt(kind: MiniGameKind, art: MiniGameArt, modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.clipToBounds().clearAndSetSemantics { }) {
        val w = maxWidth
        when (kind) {
            MiniGameKind.timingBar -> Canvas(Modifier.fillMaxSize()) { drawTimingTile(this) }
            MiniGameKind.flappy -> {
                Canvas(Modifier.fillMaxSize()) { drawFlappyTile(this) }
                FlappyAingImage(art.flappySide, 52.dp, Modifier.offset(w * 0.24f, 34.dp))
            }
            MiniGameKind.tetris -> Canvas(Modifier.fillMaxSize()) { drawTetrisTile(this) }
            // 길건너 아잉이(v0.3.67): 그림은 ui crossy/ 한 벌(공용 패치 16).
            MiniGameKind.crossy -> CrossyTileArt(art, Modifier.fillMaxSize())
            // 아잉 언덕 드라이브(2026-12-06): 그림은 ui hill/ 한 벌(판과 같은 차 · 땅).
            MiniGameKind.hill -> HillTileArt(art, Modifier.fillMaxSize())
        }
    }
}

private fun DrawScope.starDots(count: Int) {
    for ((x, y) in tileStars.take(count)) {
        drawCircle(Color.White.copy(alpha = 0.7f), radius = 1.dp.toPx(), center = Offset(size.width * x + 1.dp.toPx(), y.dp.toPx() + 1.dp.toPx()))
    }
}

private val zone = Color(1f, 210 / 255f, 120 / 255f)

private fun drawTimingTile(scope: DrawScope) = with(scope) {
    drawRect(
        Brush.radialGradient(
            0f to gamesHex(0x7A4A6B), 0.45f to gamesHex(0x3A2856), 1f to gamesHex(0x1D1733),
            center = Offset(size.width * 0.5f, size.height * 1.1f), radius = maxOf(size.width, size.height) * 0.95f,
        ),
    )
    starDots(tileStars.size)
    val trackWidth = maxOf(0f, size.width - 28.dp.toPx())
    val left = 14.dp.toPx()
    val top = 52.dp.toPx()
    val h = 14.dp.toPx()
    val radius = CornerRadius(7.dp.toPx())
    drawRoundRect(gamesHex(0x120E1E), Offset(left, top), Size(trackWidth, h), radius)
    drawRoundRect(Color.White.copy(alpha = 0.12f), Offset(left, top), Size(trackWidth, h), radius, style = Stroke(1.dp.toPx()))
    val zoneLeft = left + trackWidth * 0.58f
    drawRoundRect(
        Brush.horizontalGradient(listOf(zone.copy(alpha = 0.2f), zone.copy(alpha = 0.85f), zone.copy(alpha = 0.2f)), startX = zoneLeft, endX = zoneLeft + trackWidth * 0.16f),
        Offset(zoneLeft, top), Size(trackWidth * 0.16f, h), radius,
    )
    val markerX = left + trackWidth * 0.41f
    val markerH = 26.dp.toPx()
    drawCircle(Color.White.copy(alpha = 0.25f), radius = 6.dp.toPx(), center = Offset(markerX + 1.5.dp.toPx(), top + h / 2))
    drawRoundRect(Color.White, Offset(markerX, top + h / 2 - markerH / 2), Size(3.dp.toPx(), markerH), CornerRadius(1.5.dp.toPx()))
}

/** 기둥(시안 px — 타일 폭 182 기준을 폭 비율로): (왼쪽 비율, 위, 높이). */
private val tilePipes: List<Triple<Float, Float, Float>> = listOf(
    Triple(0.615f, -4f, 38f), Triple(0.615f, 84f, 40f), Triple(0.879f, -4f, 18f), Triple(0.879f, 66f, 60f),
)

private fun drawFlappyTile(scope: DrawScope) = with(scope) {
    drawRect(Brush.verticalGradient(0f to gamesHex(0x1F4A63), 0.7f to gamesHex(0x2E6F73), 1f to gamesHex(0x3C8A6C)))
    for ((x, top, height) in tilePipes) {
        val left = size.width * x
        val w = 26.dp.toPx()
        drawRoundRect(
            Brush.horizontalGradient(0f to gamesHex(0x3FA66A), 0.45f to gamesHex(0x6BD58F), 1f to gamesHex(0x3A9660), startX = left, endX = left + w),
            Offset(left, top.dp.toPx()), Size(w, height.dp.toPx()), CornerRadius(3.dp.toPx()),
        )
    }
}

/** 타일 한 장의 판(6×7 칸): 아래 두 줄은 쌓인 조각, 위 한 줄은 **떨어지는 중인 I** — 정지 그림 한 장으로 "움직이는 게임"이라고 말한다. */
private val tetrisTileCells: List<Triple<Int, Int, TetrisGame.Piece>> = listOf(
    Triple(1, 1, TetrisGame.Piece.i), Triple(2, 1, TetrisGame.Piece.i), Triple(3, 1, TetrisGame.Piece.i), Triple(4, 1, TetrisGame.Piece.i),
    Triple(0, 5, TetrisGame.Piece.l), Triple(1, 5, TetrisGame.Piece.l), Triple(2, 5, TetrisGame.Piece.o), Triple(3, 5, TetrisGame.Piece.o), Triple(5, 5, TetrisGame.Piece.t),
    Triple(0, 6, TetrisGame.Piece.l), Triple(1, 6, TetrisGame.Piece.z), Triple(2, 6, TetrisGame.Piece.o), Triple(3, 6, TetrisGame.Piece.o), Triple(4, 6, TetrisGame.Piece.s), Triple(5, 6, TetrisGame.Piece.t),
)

private fun drawTetrisTile(scope: DrawScope) = with(scope) {
    drawRect(Brush.verticalGradient(0f to gamesHex(0x151A3A), 0.55f to gamesHex(0x24204E), 1f to gamesHex(0x3A2A5E)))
    starDots(5)
    val cell = 14.dp.toPx()
    val wellW = cell * 6
    val wellH = cell * 7
    val originX = (size.width - wellW) / 2
    val originY = 7.dp.toPx()
    val corner = CornerRadius(4.dp.toPx())
    drawRoundRect(TetrisPaletteColors.wellColor.copy(alpha = TetrisPalette.wellOpacity.toFloat()), Offset(originX, originY), Size(wellW, wellH), corner)
    drawRoundRect(Color.White.copy(alpha = 0.18f), Offset(originX, originY), Size(wellW, wellH), corner, style = Stroke(1.dp.toPx()))
    val half = 0.5.dp.toPx()
    for ((x, y, piece) in tetrisTileCells) {
        drawRoundRect(
            TetrisPaletteColors.color(piece), Offset(originX + x * cell + half, originY + y * cell + half), Size(cell - 2 * half, cell - 2 * half),
            CornerRadius(2.dp.toPx()),
        )
    }
}

/** "오늘 내 순위" 행 앞 30 둥근 네모 — 타일과 같은 무대 색 · 흰 기호(플래피는 아잉 옆모습). 게임마다 자기 타일 무대 색이다. */
@Composable
fun GamesGameIconSquare(kind: MiniGameKind, art: MiniGameArt, modifier: Modifier = Modifier) {
    val colors = when (kind) {
        MiniGameKind.timingBar -> listOf(gamesHex(0x4B3274), gamesHex(0x8A4F74))
        MiniGameKind.flappy -> listOf(gamesHex(0x1F4A63), gamesHex(0x3C8A6C))
        MiniGameKind.tetris -> listOf(gamesHex(0x24204E), gamesHex(0x3A2A5E))
        MiniGameKind.crossy -> listOf(gamesHex(0x2E5A2A), gamesHex(0x4F8A3C))
        MiniGameKind.hill -> HillTileColors
    }
    Box(
        modifier.size(30.dp).clip(RoundedCornerShape(8.dp)).background(Brush.linearGradient(colors)).clearAndSetSemantics { },
        contentAlignment = Alignment.Center,
    ) {
        when (kind) {
            MiniGameKind.timingBar -> AingIcon(AppIcon.Timer, contentDescription = null, size = 16.dp, tint = Color.White)
            MiniGameKind.flappy -> FlappyAingImage(art.flappySide, 24.dp)
            // 타일 그림과 같은 두 색(I 하늘 · O 노랑)으로 작은 조각 하나 — 기호를 쓰면 30 에서 오목 입구(3×3 격자)와 실루엣이 겹친다.
            MiniGameKind.tetris -> Row(horizontalArrangement = Arrangement.spacedBy(1.5.dp), verticalAlignment = Alignment.Top) {
                Box(Modifier.size(5.dp, 14.dp).background(TetrisPaletteColors.color(TetrisGame.Piece.i), RoundedCornerShape(1.5.dp)))
                Box(Modifier.offset(y = 2.dp).size(10.dp).background(TetrisPaletteColors.color(TetrisGame.Piece.o), RoundedCornerShape(1.5.dp)))
            }
            MiniGameKind.crossy -> AingIcon(AppIcon.DirectionsWalk, contentDescription = null, size = 16.dp, tint = Color.White)
            MiniGameKind.hill -> AingIcon(AppIcon.DirectionsCarFill, contentDescription = null, size = 16.dp, tint = Color.White)
        }
    }
}

/** 썸네일 판(60 · 둥글기 20%) — 세 카드가 한 열로 선다. */
@Composable
private fun Thumbnail(side: Dp, modifier: Modifier, draw: DrawScope.() -> Unit) {
    Canvas(modifier.size(side).clearAndSetSemantics { }) {
        val clip = Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(0f, 0f, size.width, size.height, CornerRadius(size.width * 0.2f))) }
        clipPath(clip) { draw() }
    }
}

private val woodLight = Color(0.88f, 0.73f, 0.49f)
private val woodDark = Color(0.79f, 0.62f, 0.38f)
private val woodLine = Color(0.30f, 0.21f, 0.12f)

/** 돌 하나(오목 판 그림과 같은 레시피 — 그림자 · 하이라이트 방사형). */
private fun DrawScope.drawStone(center: Offset, radius: Float, black: Boolean) {
    drawCircle(Color.Black.copy(alpha = 0.25f), radius, Offset(center.x + radius * 0.06f, center.y + radius * 0.14f))
    val highlight = Offset(center.x - radius * 0.35f, center.y - radius * 0.4f)
    if (black) {
        drawCircle(Brush.radialGradient(listOf(Color(0.45f, 0.45f, 0.45f), Color(0.05f, 0.05f, 0.05f)), highlight, radius * 1.5f), radius, center)
    } else {
        drawCircle(Brush.radialGradient(listOf(Color.White, Color(0.80f, 0.80f, 0.80f)), highlight, radius * 1.6f), radius, center)
        drawCircle(Color.Black.copy(alpha = 0.2f), radius, center, style = Stroke(0.8f * density))
    }
}

/** 아잉 큐브 썸네일 — 남보라 펠트 위 타일 넷(실제 4색 · 색 표식). 판 그림과 같은 값이다(core RummyTilePalette). */
@Composable
fun GamesRummyTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Brush.verticalGradient(listOf(gamesHex(0x332B61), gamesHex(0x211C45))))
    val tileWidth = size.width * 0.34f
    val tileHeight = size.height * 0.40f
    val gap = size.width * 0.05f
    val left = (size.width - tileWidth * 2 - gap) / 2
    val top = (size.height - tileHeight * 2 - gap) / 2
    val corner = CornerRadius(tileWidth * 0.18f)
    RummyTilePalette.inks.forEachIndexed { index, ink ->
        val x = left + (index % 2) * (tileWidth + gap)
        val y = top + (index / 2) * (tileHeight + gap)
        drawRoundRect(gamesHex(RummyTilePalette.bevel.toLong()), Offset(x, y), Size(tileWidth, tileHeight), corner)
        drawRoundRect(gamesHex(RummyTilePalette.bodyTop.toLong()), Offset(x, y), Size(tileWidth, tileHeight * 0.88f), corner)
        val mark = tileWidth * 0.46f
        val markLeft = x + (tileWidth - mark) / 2
        val markTop = y + (tileHeight * 0.88f - mark) / 2
        val color = gamesHex(ink.toLong())
        when (index) {
            0 -> drawCircle(color, mark / 2, Offset(markLeft + mark / 2, markTop + mark / 2))
            1 -> drawPath(Path().apply { moveTo(markLeft + mark / 2, markTop); lineTo(markLeft + mark, markTop + mark); lineTo(markLeft, markTop + mark); close() }, color)
            2 -> drawRect(color, Offset(markLeft, markTop), Size(mark, mark))
            else -> drawPath(Path().apply { moveTo(markLeft + mark / 2, markTop); lineTo(markLeft + mark, markTop + mark / 2); lineTo(markLeft + mark / 2, markTop + mark); lineTo(markLeft, markTop + mark / 2); close() }, color)
        }
    }
}

/**
 * 아잉 뒤집기 썸네일 60 — 오목 나무판·체스판·테트리스 썸네일과 **같은 변·같은 둥글기**라 다섯 카드가 한 열로 선다(iOS 1.0.17 `GamesReversiTabThumbnail` 그대로).
 * 초록 판 8×8 한 장 + 가운데 처음 네 돌 + 한 수 둔 뒤의 돌 둘 + **막 뒤집히는 돌 하나**(반은 흑·반은 백 — 맥 입구 기호와 같은 뜻). 정지 그림 한 장이다.
 */
@Composable
fun GamesReversiTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Brush.linearGradient(listOf(gamesHex(0x2F8A57), gamesHex(0x1F6A41)), Offset.Zero, Offset(size.width, size.height)))
    val cell = size.width / 8
    for (index in 1 until 8) {
        val o = index * cell
        drawLine(Color.Black.copy(alpha = 0.22f), Offset(o, 0f), Offset(o, size.height), 0.5f * density)
        drawLine(Color.Black.copy(alpha = 0.22f), Offset(0f, o), Offset(size.width, o), 0.5f * density)
    }
    val dark = Color(0.1f, 0.1f, 0.1f)
    val light = Color(0.97f, 0.97f, 0.97f)
    val edge = Color.Black.copy(alpha = 0.25f)
    // (열, 행, 흑인가) — 처음 네 돌(d4 백 · e4 흑 · d5 흑 · e5 백)과 한 수 둔 뒤의 돌 둘.
    for ((col, row, black) in listOf(Triple(3, 3, false), Triple(4, 3, true), Triple(3, 4, true), Triple(4, 4, false), Triple(4, 2, true), Triple(2, 4, false))) {
        val c = Offset(col * cell + cell / 2, row * cell + cell / 2)
        drawCircle(if (black) dark else light, cell * 0.38f, c)
        drawCircle(edge, cell * 0.38f, c, style = Stroke(0.5f * density))
    }
    // 막 뒤집히는 돌(반은 흑 · 반은 백).
    val c = Offset(5 * cell + cell / 2, 2 * cell + cell / 2)
    val r = cell * 0.38f
    drawCircle(light, r, c)
    drawArc(dark, 90f, 180f, true, Offset(c.x - r, c.y - r), Size(r * 2, r * 2))
    drawCircle(edge, r, c, style = Stroke(0.5f * density))
}

/** 나무판 썸네일(시안 `.b-woodthumb` 60) — 판 그림과 같은 나무·돌. */
@Composable
fun GamesWoodThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Brush.linearGradient(listOf(woodLight, woodDark), Offset.Zero, Offset(size.width, size.height)))
    val lines = 11
    val inset = size.width * 0.12f
    val cell = (size.width - inset * 2) / (lines - 1)
    for (i in 0 until lines) {
        val o = inset + i * cell
        drawLine(woodLine.copy(alpha = 0.55f), Offset(o, inset), Offset(o, size.width - inset), 0.5f * density)
        drawLine(woodLine.copy(alpha = 0.55f), Offset(inset, o), Offset(size.width - inset, o), 0.5f * density)
    }
    for ((x, y, black) in listOf(Triple(5, 5, true), Triple(6, 4, false), Triple(4, 6, true), Triple(6, 6, false), Triple(5, 3, true))) {
        drawStone(Offset(inset + x * cell, inset + y * cell), cell * 0.48f, black)
    }
}

/** 체스판 썸네일 60 — 나무판 썸네일과 같은 변·같은 둥글기. 흑·백 한 점씩(두 사람이 두는 판). */
@Composable
fun GamesChessTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    val light = Color(0.93f, 0.88f, 0.78f)
    val dark = Color(0.54f, 0.38f, 0.27f)
    drawRect(light)
    val cell = size.width / 8
    for (rank in 0 until 8) for (file in 0 until 8) if ((rank + file) % 2 == 1) {
        drawRect(dark, Offset(file * cell, rank * cell), Size(cell, cell))
    }
    for ((file, rank, white) in listOf(Triple(3, 6, true), Triple(4, 4, true), Triple(4, 1, false), Triple(2, 3, false))) {
        val c = Offset((file + 0.5f) * cell, (rank + 0.5f) * cell)
        drawCircle(if (white) Color.White else Color(0.12f, 0.12f, 0.12f), cell * 0.3f, c)
        drawCircle(Color.Black.copy(alpha = 0.25f), cell * 0.3f, c, style = Stroke(0.5f * density))
    }
}

/**
 * 1:1 테트리스 썸네일 60 — 우물 **둘**(1:1 이라는 사실을 정지 그림 한 장으로). 왼쪽은 떨어지는 I + 쌓인 두 줄, 오른쪽은 **회색 방해 줄**이
 * 올라온 판(공격형 — 판과 같은 토큰 TetrisDuelPalette.garbageColor). 솔로 타일 그림은 건드리지 않았다(설계서 P1).
 */
@Composable
fun GamesTetrisDuelTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Brush.linearGradient(listOf(gamesHex(0x1D2148), gamesHex(0x3A2A5E)), Offset.Zero, Offset(size.width, size.height)))
    val cell = size.width / 11
    val origins = listOf(0.09f to 0.14f, 0.545f to 0.14f)
    val blocks: List<List<Triple<Int, Int, TetrisGame.Piece?>>> = listOf(
        listOf(
            Triple(0, 0, TetrisGame.Piece.i), Triple(1, 0, TetrisGame.Piece.i), Triple(2, 0, TetrisGame.Piece.i), Triple(3, 0, TetrisGame.Piece.i),
            Triple(0, 5, TetrisGame.Piece.l), Triple(1, 5, TetrisGame.Piece.o), Triple(2, 5, TetrisGame.Piece.o), Triple(0, 6, TetrisGame.Piece.l),
            Triple(1, 6, TetrisGame.Piece.o), Triple(2, 6, TetrisGame.Piece.o), Triple(3, 6, TetrisGame.Piece.t),
        ),
        listOf(
            Triple(2, 3, TetrisGame.Piece.s), Triple(3, 3, TetrisGame.Piece.s), Triple(1, 4, TetrisGame.Piece.s), Triple(2, 4, TetrisGame.Piece.s),
            Triple(0, 5, TetrisGame.Piece.z), Triple(1, 5, TetrisGame.Piece.z), Triple(2, 5, TetrisGame.Piece.t), Triple(0, 6, null), Triple(1, 6, null),
            Triple(2, 6, null), Triple(3, 6, null),
        ),
    )
    origins.forEachIndexed { index, (ox, oy) ->
        val left = ox * size.width
        val top = oy * size.height
        val corner = CornerRadius(2 * density)
        drawRoundRect(TetrisPaletteColors.wellColor.copy(alpha = TetrisPalette.wellOpacity.toFloat()), Offset(left, top), Size(cell * 4, cell * 7), corner)
        drawRoundRect(Color.White.copy(alpha = 0.18f), Offset(left, top), Size(cell * 4, cell * 7), corner, style = Stroke(0.5f * density))
        for ((x, y, piece) in blocks[index]) {
            drawRoundRect(
                piece?.let { TetrisPaletteColors.color(it) } ?: TetrisDuelPalette.garbageColor,
                Offset(left + x * cell + 0.5f * density, top + y * cell + 0.5f * density), Size(cell - density, cell - density), CornerRadius(density),
            )
        }
    }
}

/**
 * 1:1 길건너 썸네일 60(판 8) — 다른 대결 카드와 **같은 변·같은 둥글기**. 풀밭 · 찻길(가운데 흰 점선) · 풀밭 위에 두 사람(파랑 = 나 · 반투명 = 상대)이
 * 나란히 앞으로 가는 모습 하나. 정지 그림 한 장이다(아이폰은 SF 기호 `flag.checkered` 를 쓴다 — Android 는 판 그림으로 같은 뜻을 낸다).
 */
@Composable
fun GamesCrossyDuelTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    val band = size.height / 5
    val grass = gamesHex(0x6CBF5A)
    val grassDark = gamesHex(0x5DAE4C)
    val road = gamesHex(0x55595F)
    drawRect(grass)
    drawRect(grassDark, Offset(0f, band * 4), Size(size.width, band))
    drawRect(road, Offset(0f, band), Size(size.width, band * 2))
    val dash = size.width / 7
    var x = dash * 0.3f
    while (x < size.width) {
        drawRect(Color.White.copy(alpha = 0.85f), Offset(x, band * 2 - 0.75f * density), Size(dash * 0.55f, 1.5f * density))
        x += dash
    }
    // 차 한 대(위 차선).
    drawRoundRect(gamesHex(0xE5533D), Offset(size.width * 0.58f, band * 1.2f), Size(size.width * 0.26f, band * 0.6f), androidx.compose.ui.geometry.CornerRadius(2f * density))
    // 두 사람 — 나(진한 파랑)와 상대(반투명).
    drawCircle(gamesHex(0x2E7CF6), band * 0.42f, Offset(size.width * 0.36f, band * 3.5f))
    drawCircle(gamesHex(0x2E7CF6).copy(alpha = 0.38f), band * 0.42f, Offset(size.width * 0.64f, band * 3.5f))
}

/**
 * 1:1 언덕 드라이브 썸네일 60 — 혼자 판 타일 그림(밤 언덕 · 젤리 차) 위에 결승 체크 깃발과 상대 유령 차 한 대(`#FFC978` 0.38 — 판 유령과 같은 색).
 * 정지 그림 한 장(아잉이 그림은 싣지 않는다 — 60 칸에서는 차 모양만 읽힌다).
 */
@Composable
fun GamesHillDuelTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    com.yehsung.aingcheck.ui.games.minigame.hill.drawHillTile(this, null)
    val cell = size.width * 0.05f
    val poleX = size.width * 0.80f
    val poleTop = size.height * 0.14f
    drawLine(Color.White, Offset(poleX, poleTop), Offset(poleX, size.height * 0.46f), strokeWidth = 1.2f * density)
    for (row in 0 until 3) for (col in 0 until 4) {
        drawRect(if ((row + col) % 2 == 0) Color.White else gamesHex(0x22242E), Offset(poleX + col * cell, poleTop + row * cell), Size(cell, cell))
    }
    val ghost = gamesHex(0xFFC978).copy(alpha = 0.38f)
    drawRoundRect(ghost, Offset(size.width * 0.12f, size.height * 0.30f), Size(size.width * 0.30f, size.height * 0.12f), CornerRadius(4f * density))
    drawCircle(ghost, size.width * 0.05f, Offset(size.width * 0.17f, size.height * 0.44f))
    drawCircle(ghost, size.width * 0.05f, Offset(size.width * 0.37f, size.height * 0.44f))
}

/** 1:1 알까기 썸네일 60(판 8) — 나무 판 위에 흑 · 백 돌 몇 알과 판 밖으로 튀어 나가는 백 하나(같은 변 · 같은 둥글기). 정지 그림 한 장. */
@Composable
fun GamesAlkkagiTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Brush.linearGradient(listOf(woodLight, woodDark), Offset.Zero, Offset(size.width, size.height)))
    val r = size.width * 0.09f
    for ((x, y, black) in listOf(Triple(0.3f, 0.72f, true), Triple(0.55f, 0.78f, true), Triple(0.42f, 0.3f, false), Triple(0.7f, 0.36f, false))) {
        drawStone(Offset(size.width * x, size.height * y), r, black)
    }
    // 판 밖으로 나가는 백 — 반쯤 걸친 자리 + 지나온 자국.
    drawLine(Color.White.copy(alpha = 0.55f), Offset(size.width * 0.62f, size.height * 0.55f), Offset(size.width * 0.9f, size.height * 0.2f), 1.2f * density)
    drawStone(Offset(size.width * 0.95f, size.height * 0.14f), r, false)
}

/** 아잉 윷놀이 썸네일 60 — 한지 빛 말판(네모 + 두 대각선 · 큰 자리 다섯) 위 두 아잉이(파랑 · 주황). 맥 말판 그림과 같은 색. */
@Composable
fun GamesYutTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(gamesHex(0xF5EBD6))
    val i = size.width * 0.18f
    val s = size.width - i * 2
    val ink = gamesHex(0x544538)
    val corners = listOf(Offset(i + s, i + s), Offset(i + s, i), Offset(i, i), Offset(i, i + s))
    for (k in corners.indices) drawLine(ink, corners[k], corners[(k + 1) % corners.size], 1.5f * density)
    drawLine(ink, corners[0], corners[2], 1.5f * density)
    drawLine(ink, corners[1], corners[3], 1.5f * density)
    for (p in corners + Offset(size.width / 2, size.height / 2)) {
        drawCircle(gamesHex(0xEDD6B3), size.width * 0.07f, p)
        drawCircle(ink, size.width * 0.07f, p, style = androidx.compose.ui.graphics.drawscope.Stroke(1.2f * density))
    }
    drawCircle(gamesHex(0x5494F5), size.width * 0.1f, Offset(i + s * 0.5f, i + s * 0.5f - size.width * 0.02f))
    drawCircle(gamesHex(0xFA9445), size.width * 0.1f, corners[1])
}

/** 아잉 줄다리기 썸네일 60 — 저녁 하늘 바닥 위 줄 하나 · 가운데 분홍 리본 · 양 끝 두 아잉이(나 보라 · 상대 주황). 맥 판 그림과 같은 색. */
@Composable
fun GamesTugTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(gamesHex(0x1F2430))
    val ground = size.height * 0.74f
    drawRect(gamesHex(0x3B4052), Offset(0f, ground), Size(size.width, size.height - ground))
    val ropeY = size.height * 0.52f
    drawLine(gamesHex(0xD9B37A), Offset(size.width * 0.16f, ropeY), Offset(size.width * 0.84f, ropeY), 3f * density)
    drawRoundRect(gamesHex(0xFF5C8F), Offset(size.width * 0.44f, ropeY - size.height * 0.1f), Size(size.width * 0.08f, size.height * 0.2f), CornerRadius(1.5f * density))
    val r = size.width * 0.13f
    drawCircle(gamesHex(0xBAA3FF), r, Offset(size.width * 0.15f, ropeY - r * 0.2f))
    drawCircle(gamesHex(0xFFC978), r, Offset(size.width * 0.85f, ropeY - r * 0.2f))
}

/** 아잉 마작 썸네일 — 청록 펠트 위에 패 셋(뒷면 하나 · 앞면 둘). 글자 없이 몸체 · 통 · 삭 모양만. */
@Composable
fun GamesMahjongTabThumbnail(modifier: Modifier = Modifier, side: Dp = 60.dp) = Thumbnail(side, modifier) {
    drawRect(Color(0.24f, 0.39f, 0.36f))
    val w = size.width * 0.26f
    val h = w * 62f / 46f
    val top = size.height * 0.5f - h / 2
    val r = CornerRadius(w * 0.14f)
    val navy = Color(0.16f, 0.20f, 0.44f)
    val pink = Color(1f, 0.44f, 0.65f)
    val cream = Color(0.98f, 0.97f, 1f)
    val bevel = Color(0.79f, 0.75f, 0.89f)
    val lefts = listOf(size.width * 0.08f, size.width * 0.37f, size.width * 0.66f)
    // 뒷면
    drawRoundRect(navy, Offset(lefts[0], top), Size(w, h), r)
    drawRoundRect(pink, Offset(lefts[0] + 1.5f, top + 1.5f), Size(w - 3f, h - 3f), r, style = androidx.compose.ui.graphics.drawscope.Stroke(1.5f))
    // 앞면 둘
    for (x in lefts.drop(1)) {
        drawRoundRect(bevel, Offset(x, top), Size(w, h), r)
        drawRoundRect(cream, Offset(x, top), Size(w, h * 0.92f), r)
    }
    // 1통(빨간 고리)
    val c1 = Offset(lefts[1] + w / 2, top + h * 0.46f)
    drawCircle(Color(0.87f, 0.18f, 0.27f), w * 0.3f, c1)
    drawCircle(cream, w * 0.19f, c1)
    drawCircle(Color(0.87f, 0.18f, 0.27f), w * 0.1f, c1)
    // 2삭(초록 막대 둘)
    val sw = w * 0.13f
    for (y in listOf(0.27f, 0.62f)) drawRoundRect(Color(0.07f, 0.72f, 0.53f), Offset(lefts[2] + w / 2 - sw / 2, top + h * y), Size(sw, h * 0.26f), CornerRadius(sw / 2))
}

