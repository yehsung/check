// 원본: Sources/CheckMobileKit/Games/GamesTugMatch.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
//
// 아잉 줄다리기 판 화면 — 새 디자인(대표 확정 #d_GyLV4nDDYMBE ⑦ ⑧ · 세 판 두 판 #d_kH9fVK4xqz7l). 아이폰과 같은 차례:
// 점수 줄(나 ●○ · 세 판 중 n판 · 남은 시간 · 상대 ○○) → 위 막대(빨간 점 = 리본 자리) → 판(하늘 · '영차' 원 · 머리 위 힘 글 · 끝에서 끝까지 밧줄 ·
// 양 끝 아잉이 · 원목 마루 세 선) → 박자 점 줄 → 큰 [당기기] → 기권. 판 사이 쉼 = 판 위 '1 : 0' + 3초 세기. 끝 = 판 위 결과 카드 + 아래 두 단추.
// 두 모드는 색만 다르다(#r_HxsSbcUerv2o). 그림은 서버에서 받은 것([YutTugSprites]), 없으면 벡터.
// [당기기]는 손가락이 닿는 **순간** 센다(박자 판정 ±60ms). 판 루프 · 보고 · 방송은 코어 [TugStore].
package com.yehsung.aingcheck.ui.games.tug

import com.yehsung.aingcheck.ui.games.GamesRematchBar
import com.yehsung.aingcheck.core.stores.games.rematching
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.tug.TugBarLayout
import com.yehsung.aingcheck.core.rules.tug.TugBeatDots
import com.yehsung.aingcheck.core.rules.tug.TugFieldLayout
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.tug.TugOutcome
import com.yehsung.aingcheck.core.stores.tug.TugScreen
import com.yehsung.aingcheck.core.stores.tug.TugSnapshot
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import com.yehsung.aingcheck.ui.games.duel.ResignFailedLine
import com.yehsung.aingcheck.ui.games.minigame.MiniGameFrameLoop
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object TugTags {
    const val LOBBY: String = "tug.lobby"
    const val MATCH: String = "tug.match"
    const val PULL: String = "tug.pull"
    const val PRACTICE: String = "tug.practice"
    const val PRACTICE_CARD: String = "tug.practiceCard"
    fun level(raw: String): String = "tug.level.$raw"
    fun challenge(userID: String): String = "tug.challenge.$userID"
    fun accept(matchID: String): String = "tug.accept.$matchID"
    fun decline(matchID: String): String = "tug.decline.$matchID"
    const val STAKE_SEND: String = "tug.stake.send"
    fun stake(value: Long): String = "tug.stake.$value"
    const val RESIGN: String = "tug.resign"
    const val BACK_TO_LOBBY: String = "tug.backToLobby"
    const val AGAIN: String = "tug.again"
    const val FIELD: String = "tug.field"
    const val RESULT: String = "tug.result"
}

/** 판 색(두 모드 — 구성은 같고 색만 다르다 · 아이폰 `GamesTugPalette` 와 같은 값). */
internal class TugColors(val dark: Boolean) {
    private fun p(light: Long, darkHex: Long): Color = Color(if (dark) darkHex else light)

    val sky = p(0xFFEDE8FA, 0xFF2C2B48)
    val track = p(0xFFDCD7EA, 0xFF3A3C49)
    val myZone = p(0xFF8FDDBF, 0xFF5CC79E)
    val opponentZone = p(0xFFF2A6AC, 0xFFB9676B)
    val opponentLine = p(0xFFF07C84, 0xFFE0767E)
    val ribbonDot = Color(0xFFE5383F)
    val dot = p(0xFFA996F5, 0xFFB7A6FF)
    val dotMissed = p(0xFFC9C2DD, 0xFF5A5870)
    val dotUpcoming = p(0xFFE2DDF0, 0xFF34343F)
    val button = p(0xFFC6B6FF, 0xFFC3B2FF)
    val buttonInk = p(0xFF2A2244, 0xFF221C38)
    val woodTop = p(0xFFA9784B, 0xFF8A5F3A)
    val woodBottom = p(0xFF7E5533, 0xFF60412A)
    val rope = p(0xFFD2A86E, 0xFFC79C63)
    val ropeEdge = p(0xFF8A6436, 0xFF7A5630)
    val me = Color(0xFFBAA3FF)
    val opponent = Color(0xFFFFB878)
    val beat = p(0xFFA996F5, 0xFFB7A6FF)
    val beatFill = p(0xFFD9CFFF, 0xFF47406E)

    fun grade(grade: TugRules.Grade?, fallback: Color): Color = when (grade) {
        TugRules.Grade.great -> p(0xFF2FA97A, 0xFF6BD6A8)
        TugRules.Grade.good, TugRules.Grade.ok -> p(0xFFE07A3E, 0xFFF0A15E)
        TugRules.Grade.slip, TugRules.Grade.miss -> p(0xFFD9555D, 0xFFF08088)
        null -> fallback
    }
}

@Composable
internal fun rememberTugColors(): TugColors {
    val dark = AingTheme.colors.isDark
    return remember(dark) { TugColors(dark) }
}

/** 자식을 (x, y) px 가운데에 둔다(부모 Box 왼쪽 위 기준). */
internal fun Modifier.centerAt(x: Float, y: Float): Modifier = layout { measurable, constraints ->
    val placeable = measurable.measure(constraints.copy(minWidth = 0, minHeight = 0))
    layout(placeable.width, placeable.height) {
        placeable.place((x - placeable.width / 2f).roundToInt(), (y - placeable.height / 2f).roundToInt())
    }
}

/**
 * 판 화면. 판 루프는 코어가 돌리고(0.05초), 이 화면은 프레임마다 [TugStore.snapshot] 한 장을 다시 읽는다.
 * [당기기]는 **닿는 순간** 센다 — 박자 판정이 ±60ms 라 손을 뗄 때까지 기다리면 늘 늦다.
 */
@Composable
fun GamesTugMatchView(tug: TugStore, refreshHz: Int, modifier: Modifier = Modifier, art: YutTugSprites = YutTugSprites.vector, rematchBlocked: Boolean = false, rubyBalance: Long? = null) {
    val colors = AingTheme.colors
    val match = tug.match
    val live = match != null && !match.isFinished
    var frame by remember { mutableLongStateOf(0L) }
    MiniGameFrameLoop(running = live, refreshHz = refreshHz) { frame += 1 }
    @Suppress("UNUSED_VARIABLE") val redraw = frame
    val shot = tug.snapshot(tug.uptime())
    var confirmingResign by remember { mutableStateOf(false) }
    // [기권]이 서버에 닿지 못한 까닭(잠깐 뜨는 한 줄).
    var resignNotice: String? by remember { mutableStateOf(null) }
    LaunchedEffect(match?.id) {
        confirmingResign = false
        resignNotice = null
    }
    val finished = shot.screen == TugScreen.finished
    Box(modifier) {
    Column(Modifier.fillMaxSize().padding(horizontal = AingDimens.sideMargin)) {
        TugScoreRow(shot, match?.opponentName ?: TugNoticeText.someone, Modifier.padding(top = 4.dp))
        TugTopBar(shot.position, Modifier.padding(top = 14.dp))
        // 판의 제 높이는 330. 낮은 화면(360×640)에서는 아래 단추를 두고 남는 높이까지만 — [당기기] · [기권] · [로비로]가 화면 밖으로 밀리지 않게.
        Column(Modifier.weight(1f).padding(bottom = if (finished) 0.dp else 12.dp)) {
            Box(
                Modifier.weight(1f, fill = false).padding(top = 14.dp).fillMaxWidth().height(330.dp).clip(RoundedCornerShape(20.dp))
                    .border(1.dp, colors.label.copy(alpha = 0.08f), RoundedCornerShape(20.dp)),
            ) {
                TugFieldView(shot, art, Modifier.fillMaxSize().testTag(TugTags.FIELD))
                TugOverlay(tug, shot)
            }
            if (!finished) {
                TugBeatDotsRow(shot.beatGrades, Modifier.padding(top = 12.dp))
                if (tug.connectionTrouble) {
                    Text(TugNoticeText.connectionTrouble, style = TextStyle(fontSize = 13.sp), color = colors.label2, modifier = Modifier.padding(top = 6.dp))
                }
            }
        }
        if (finished && match?.isPractice == false) {
            Box(Modifier.padding(vertical = 12.dp)) {
                GamesRematchBar(remember(tug) { tug.rematching() }, rematchBlocked, rubyBalance, onLobby = { tug.backToLobby() },
                    lobbyTitle = TugNoticeText.backToLobby, lobbyTag = TugTags.BACK_TO_LOBBY, showsNotice = true)
            }
        } else if (finished) {
            Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                AingButton(
                    TugNoticeText.backToLobby, { tug.backToLobby() }, Modifier.weight(1f).testTag(TugTags.BACK_TO_LOBBY),
                    kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true,
                )
                if (match?.isPractice == true) {
                    AingButton(
                        TugNoticeText.againPractice, { tug.startPractice() }, Modifier.weight(1f).testTag(TugTags.AGAIN),
                        kind = ButtonKind.Primary, size = ButtonSize.Lg, fillsWidth = true,
                    )
                }
            }
        } else {
            TugPullPad(enabled = shot.screen == TugScreen.playing && !shot.waitingForResult) { tug.press() }
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                TextButton(
                    onClick = { if (match?.isPractice == true) tug.scope.launch { tug.resign() } else confirmingResign = true },
                    enabled = match?.isFinished == false,
                    modifier = Modifier.padding(vertical = 2.dp).testTag(TugTags.RESIGN),
                ) { Text(TugNoticeText.resign, style = TextStyle(fontSize = 15.sp), color = colors.label2) }
            }
        }
    }
        ResignFailedLine(resignNotice.takeIf { !finished }) { resignNotice = null }
    }
    if (confirmingResign) {
        ConfirmSheet(
            title = TugNoticeText.resignConfirm,
            message = TugNoticeText.resignWarning(tug.match?.stake),
            confirmText = TugNoticeText.confirmResign,
            cancelText = TugNoticeText.keepPlaying,
            onConfirm = {
                confirmingResign = false
                resignNotice = null
                tug.scope.launch { if (!tug.resign()) resignNotice = tug.notice ?: TugNoticeText.checkConnection }
            },
            onDismiss = { confirmingResign = false },
        )
    }
}

// MARK: - 점수 줄 · 위 막대 · 박자 점

/** 나 ●○ │ 세 판 중 n판 · 0:12 │ 상대 ○○ (점 = 이긴 판). */
@Composable
private fun TugScoreRow(shot: TugSnapshot, opponentName: String, modifier: Modifier) {
    val colors = AingTheme.colors
    Row(modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically) {
        TugScoreSide(TugNoticeText.me, shot.myRoundWins, shot.rounds, Alignment.Start, Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(TugNoticeText.roundOf(shot.roundNo, shot.rounds), style = TextStyle(fontSize = 12.sp), color = colors.label2)
            Text(
                TugNoticeText.clock(if (shot.screen == TugScreen.finished) 0 else shot.remainingSeconds),
                style = TextStyle(fontSize = 26.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM), color = colors.label,
            )
        }
        TugScoreSide(opponentName, shot.opponentRoundWins, shot.rounds, Alignment.End, Modifier.weight(1f))
    }
}

@Composable
private fun TugScoreSide(name: String, wins: Int, rounds: Int, alignment: Alignment.Horizontal, modifier: Modifier) {
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    Column(modifier, horizontalAlignment = alignment, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            name, style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = colors.label,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 120.dp),
        )
        if (rounds > 1) {
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                repeat(rounds / 2 + 1) { i ->
                    Box(
                        Modifier.size(11.dp).clip(CircleShape).background(if (i < wins) tc.dot else Color.Transparent)
                            .border(1.5.dp, tc.dot, CircleShape),
                    )
                }
            }
        }
    }
}

/** 위 막대 — 양 끝 띠(내 선 너머 초록 · 상대 선 너머 빨강) · 가운데 눈금 · 빨간 점(리본 자리) · 아래 한 줄. */
@Composable
private fun TugTopBar(position: Int, modifier: Modifier) {
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    val animated by animateFloatAsState(position.toFloat(), tween(250))
    Column(
        modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = TugNoticeText.ribbonHint + " · " + position },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        Canvas(Modifier.fillMaxWidth().height(18.dp)) {
            val bar = TugBarLayout(size.width)
            val trackH = 6.dp.toPx()
            val y = size.height / 2
            drawRoundRect(tc.track, Offset(0f, y - trackH / 2), Size(size.width, trackH), CornerRadius(trackH / 2))
            drawRoundRect(tc.myZone, Offset(0f, y - trackH / 2), Size(bar.zoneWidth, trackH), CornerRadius(trackH / 2))
            drawRoundRect(tc.opponentZone, Offset(size.width - bar.zoneWidth, y - trackH / 2), Size(bar.zoneWidth, trackH), CornerRadius(trackH / 2))
            drawRect(colors.label3, Offset(size.width / 2 - 0.75.dp.toPx(), y - 7.dp.toPx()), Size(1.5.dp.toPx(), 14.dp.toPx()))
            val clamped = max(-TugRules.line.toFloat(), min(TugRules.line.toFloat(), animated))
            val x = size.width / 2 - clamped / TugRules.line * bar.reach
            drawCircle(tc.ribbonDot, 9.dp.toPx(), Offset(x, y))
            drawCircle(Color.White, 9.dp.toPx() - 1.25.dp.toPx(), Offset(x, y), style = Stroke(2.5.dp.toPx()))
        }
        Text(TugNoticeText.ribbonHint, style = TextStyle(fontSize = 12.sp), color = colors.label2)
    }
}

/** 박자 점 12개 + '박자 맞춤 n/k'. */
@Composable
private fun TugBeatDotsRow(grades: List<TugRules.Grade>, modifier: Modifier) {
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    val line = TugNoticeText.beatsHit(TugBeatDots.hitCount(grades), grades.size)
    Row(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = line }, verticalAlignment = Alignment.CenterVertically) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (dot in TugBeatDots.dots(grades)) {
                val c = when (dot) {
                    TugBeatDots.Dot.hit -> tc.dot
                    TugBeatDots.Dot.missed -> tc.dotMissed
                    TugBeatDots.Dot.upcoming -> tc.dotUpcoming
                }
                Box(Modifier.size(11.dp).clip(CircleShape).background(c))
            }
        }
        Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
        Text(line, style = TextStyle(fontSize = 12.sp, fontFeatureSettings = TNUM), color = colors.label2)
    }
}

// MARK: - 판

/** 하늘 · '영차' 원 · 머리 위 힘 글 · 밧줄 · 리본 · 양 끝 아잉이 · 원목 마루 세 선. */
@Composable
private fun TugFieldView(shot: TugSnapshot, art: YutTugSprites, modifier: Modifier) {
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    val animated by animateFloatAsState(max(-TugRules.line, min(TugRules.line, shot.position)).toFloat(), tween(250))
    BoxWithConstraints(modifier.clearAndSetSemantics { contentDescription = TugNoticeText.ribbonHint }) {
        val density = LocalDensity.current
        val w = constraints.maxWidth.toFloat()
        val h = constraints.maxHeight.toFloat()
        val layout = TugFieldLayout(w, h)
        val shift = animated * layout.unit
        val myX = w * 0.29f - shift
        val opX = w * 0.71f - shift
        val floorH = h - layout.floorTop
        val lineTop = layout.floorTop + floorH * 0.10f
        val lineBottom = layout.floorTop + floorH * 0.70f
        Canvas(Modifier.fillMaxSize()) {
            drawRect(tc.sky)
            val floorImage = art[YutTugArtKind.tugFloor]
            if (floorImage != null) {
                drawCropped(floorImage, Offset(0f, layout.floorTop), Size(w, floorH))
            } else {
                drawRect(Brush.verticalGradient(listOf(tc.woodTop, tc.woodBottom), startY = layout.floorTop, endY = h), Offset(0f, layout.floorTop), Size(w, floorH))
            }
            val lw = 3.dp.toPx()
            drawRect(tc.myZone, Offset(layout.myLineX - lw / 2, lineTop), Size(lw, lineBottom - lineTop))
            drawRect(Color.White.copy(alpha = 0.85f), Offset(layout.centerX - lw / 2, lineTop), Size(lw, lineBottom - lineTop))
            drawRect(tc.opponentLine, Offset(layout.opponentLineX - lw / 2, lineTop), Size(lw, lineBottom - lineTop))
            // 밧줄 — 판 왼쪽 끝 너머에서 오른쪽 끝 너머까지(다 끌려도 끝이 보이지 않게).
            val extra = TugRules.line * layout.unit
            val left = -extra - shift
            val ropeW = w + extra * 2
            val rope = art[YutTugArtKind.tugRope]
            if (rope != null) {
                val rh = 12.dp.toPx()
                val tileW = rope.width * rh / rope.height
                var x = left
                while (x < left + ropeW) {
                    drawImage(rope, IntOffset.Zero, IntSize(rope.width, rope.height), IntOffset(x.roundToInt(), (layout.ropeY - rh / 2).roundToInt()), IntSize(tileW.roundToInt() + 1, rh.roundToInt()))
                    x += tileW
                }
            } else {
                val rh = 8.dp.toPx()
                drawRoundRect(tc.rope, Offset(left, layout.ropeY - rh / 2), Size(ropeW, rh), CornerRadius(rh / 2))
                drawRoundRect(tc.ropeEdge, Offset(left, layout.ropeY - rh / 2), Size(ropeW, rh), CornerRadius(rh / 2), style = Stroke(1.dp.toPx()))
            }
            // 리본(줄 아래로 조금).
            val ribbonX = layout.centerX - shift
            val ribbonY = layout.ropeY + 10.dp.toPx()
            val ribbon = art[YutTugArtKind.tugRibbon]
            if (ribbon != null) {
                drawFit(ribbon, Offset(ribbonX, ribbonY), 34.dp.toPx())
            } else {
                drawBow(Offset(ribbonX, ribbonY), 26.dp.toPx(), tc.ribbonDot)
            }
            // 두 아잉이.
            val fy = layout.ropeY - layout.figure * 0.05f
            val meArt = art[YutTugArtKind.tugMe]
            if (meArt != null) drawFit(meArt, Offset(myX, fy), layout.figure) else drawAing(Offset(myX, fy), layout.figure * 0.8f, tc.me, -0.3f)
            val botArt = art[YutTugArtKind.tugBot]
            if (botArt != null) drawFit(botArt, Offset(opX, fy), layout.figure) else drawAing(Offset(opX, fy), layout.figure * 0.8f, tc.opponent, 0.3f)
        }
        val labelStyle = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White, shadow = Shadow(Color.Black.copy(alpha = 0.5f), Offset(0f, 1f), 3f))
        val labelY = lineBottom + with(density) { 11.dp.toPx() }
        Text(TugNoticeText.myLine, style = labelStyle, modifier = Modifier.centerAt(layout.myLineX, labelY))
        Text(TugNoticeText.center, style = labelStyle, modifier = Modifier.centerAt(layout.centerX, labelY))
        Text(TugNoticeText.opponentLine, style = labelStyle, modifier = Modifier.centerAt(layout.opponentLineX, labelY))
        if (shot.screen == TugScreen.playing || (shot.screen == TugScreen.countdown && !shot.isRoundBreak)) {
            // 낮은 판에서도 원(지름 70까지)이 위로 잘리지 않게.
            val beatY = max(h * 0.17f, with(density) { 37.dp.toPx() })
            TugBeatCircle(shot.beatCloseness, shot.lastGrade, live = shot.screen == TugScreen.playing && !shot.waitingForResult, Modifier.centerAt(layout.centerX, beatY))
        }
        if (shot.screen == TugScreen.playing) {
            val edge = with(density) { 36.dp.toPx() }
            val powerStyle = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.ExtraBold, shadow = Shadow(Color.Black.copy(alpha = 0.25f), Offset(0f, 1f), 2f))
            shot.myLastLabel?.let { Text(it, style = powerStyle, color = tc.grade(shot.lastGrade, colors.label), modifier = Modifier.centerAt(max(edge, myX), layout.labelY)) }
            shot.opponentLastLabel?.let {
                Text(it, style = powerStyle, color = tc.grade(shot.opponentLastGrade, colors.label), modifier = Modifier.centerAt(min(w - edge, opX), layout.labelY))
            }
        }
    }
}

/** 그림을 [size] 상자에 맞춰(비율 유지) [center] 에 그린다. */
internal fun DrawScope.drawFit(image: ImageBitmap, center: Offset, size: Float) {
    val scale = min(size / image.width, size / image.height)
    val dw = image.width * scale
    val dh = image.height * scale
    drawImage(image, IntOffset.Zero, IntSize(image.width, image.height), IntOffset((center.x - dw / 2).roundToInt(), (center.y - dh / 2).roundToInt()), IntSize(dw.roundToInt(), dh.roundToInt()))
}

/** 그림으로 칸을 꽉 채운다(넘치는 쪽은 잘라 냄 — SwiftUI `.fill` + `.clipped`). */
internal fun DrawScope.drawCropped(image: ImageBitmap, topLeft: Offset, box: Size) {
    val scale = max(box.width / image.width, box.height / image.height)
    val sw = box.width / scale
    val sh = box.height / scale
    val sx = (image.width - sw) / 2
    val sy = (image.height - sh) / 2
    clipRect(topLeft.x, topLeft.y, topLeft.x + box.width, topLeft.y + box.height) {
        drawImage(image, IntOffset(sx.roundToInt(), sy.roundToInt()), IntSize(sw.roundToInt(), sh.roundToInt()), IntOffset(topLeft.x.roundToInt(), topLeft.y.roundToInt()), IntSize(box.width.roundToInt() + 1, box.height.roundToInt() + 1))
    }
}

/** 리본 벡터(나비 매듭). */
private fun DrawScope.drawBow(center: Offset, size: Float, color: Color) {
    val half = size / 2
    val left = Path().apply {
        moveTo(center.x, center.y); lineTo(center.x - half, center.y - half * 0.6f); lineTo(center.x - half, center.y + half * 0.6f); close()
    }
    val right = Path().apply {
        moveTo(center.x, center.y); lineTo(center.x + half, center.y - half * 0.6f); lineTo(center.x + half, center.y + half * 0.6f); close()
    }
    drawPath(left, color)
    drawPath(right, color)
    drawCircle(color, size * 0.16f, center)
}

/** 아잉이 한 마리(그림이 없을 때 — 아이폰 `GamesTugAingFigure` 와 같은 모양). [lean] −1…1. */
private fun DrawScope.drawAing(center: Offset, size: Float, color: Color, lean: Float) {
    rotate(lean * 18f, center) {
        drawOval(color, Offset(center.x - size * 0.45f, center.y - size / 2), Size(size * 0.9f, size))
        val eye = Color(0xFF262626)
        val ey = center.y - size * 0.12f
        val ex = (size * 0.18f + size * 0.13f) / 2
        drawCircle(eye, size * 0.065f, Offset(center.x - ex, ey))
        drawCircle(eye, size * 0.065f, Offset(center.x + ex, ey))
        val cheek = Color(0xFFFF8FB3)
        val cy = center.y + size * 0.08f
        val cx = (size * 0.36f + size * 0.18f) / 2
        drawOval(cheek, Offset(center.x - cx - size * 0.09f, cy - size * 0.05f), Size(size * 0.18f, size * 0.1f))
        drawOval(cheek, Offset(center.x + cx - size * 0.09f, cy - size * 0.05f), Size(size * 0.18f, size * 0.1f))
    }
}

/** '영차' 원 — 박자 정각에 가까울수록 차오른다. 끝난 박자의 이름표를 가운데에 쓴다. */
@Composable
private fun TugBeatCircle(closeness: Double, grade: TugRules.Grade?, live: Boolean, modifier: Modifier) {
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    val d = (62 + 8 * closeness).dp
    Box(
        modifier.size(d).clip(CircleShape).background(tc.beatFill.copy(alpha = (0.55 + 0.45 * closeness).toFloat()))
            .border(2.5.dp, tc.beat, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            if (live) (grade?.let { TugNoticeText.gradeText(it) } ?: "영차!") else "영차!",
            style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.ExtraBold),
            color = if (live) tc.grade(grade, colors.label) else colors.label,
        )
    }
}

// MARK: - 판 위 덮개(기다림 · 카운트다운 · 판정 · 결과)

@Composable
private fun TugOverlay(tug: TugStore, shot: TugSnapshot) {
    when (shot.screen) {
        TugScreen.waiting -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            TugBanner(TugNoticeText.waitingReady, if (tug.match?.otherDevice == true) TugNoticeText.otherDevice else null)
        }
        TugScreen.countdown -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { TugCountdown(shot) }
        TugScreen.playing -> if (shot.waitingForResult) Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { TugBanner(TugNoticeText.judging, null) }
        TugScreen.finished -> Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.Center) { TugResultCard(tug) }
        TugScreen.lobby -> Unit
    }
}

/** 덮개 글 자리 — 판 가운데보다 68 위(밧줄과 아잉이를 덜 가리게). 낮은 판에서는 위로 잘리지 않는 데까지만 올린다. */
private fun Modifier.liftedOnField(): Modifier = layout { measurable, constraints ->
    val placeable = measurable.measure(constraints.copy(minWidth = 0, minHeight = 0))
    layout(constraints.maxWidth, constraints.maxHeight) {
        val center = (constraints.maxHeight - placeable.height) / 2f
        val y = max(center - 68.dp.toPx(), min(center, 8.dp.toPx()))
        placeable.place(((constraints.maxWidth - placeable.width) / 2f).roundToInt(), y.roundToInt())
    }
}

/** 카운트다운 · 판 사이 쉼 — 쉼이면 '1 : 0' + '이번 판은 이겼어요' 위에 남은 초. 두 모드 모두 어두운 상자(밝은 하늘에서도 흰 글이 보이게). */
@Composable
private fun TugCountdown(shot: TugSnapshot) {
    val n = ceil(shot.countdown ?: 0.0).toInt()
    Column(
        Modifier.liftedOnField().background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(22.dp)).padding(horizontal = 26.dp, vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (shot.isRoundBreak) {
            Text(
                TugNoticeText.roundScore(shot.myRoundWins, shot.opponentRoundWins),
                style = TextStyle(fontSize = 38.sp, fontWeight = FontWeight.ExtraBold, fontFeatureSettings = TNUM), color = Color.White,
            )
            Text(TugNoticeText.roundBreakLine(shot.lastRoundOutcome), style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = Color.White)
            val seconds = TugRules.countdownMs / 1000
            Text(
                TugNoticeText.roundLabel(shot.roundNo) + " · " + min(n, seconds),
                style = TextStyle(fontSize = 13.sp, fontFeatureSettings = TNUM), color = Color.White,
                modifier = Modifier.alpha(if (n <= seconds) 1f else 0f),
            )
        } else {
            Text(
                if (n > 0) "$n" else TugNoticeText.go,
                style = TextStyle(fontSize = 56.sp, fontWeight = FontWeight.ExtraBold, fontFeatureSettings = TNUM), color = Color.White,
            )
        }
    }
}

@Composable
private fun TugBanner(title: String, sub: String?) {
    Column(
        Modifier.liftedOnField().background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(16.dp)).padding(horizontal = 20.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(title, style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold), color = Color.White)
        sub?.let { Text(it, style = TextStyle(fontSize = 13.sp), color = Color.White.copy(alpha = 0.75f), textAlign = TextAlign.Center) }
    }
}

/** 결과 카드(판 위) — 제목 · 까닭 · 판 점수(세 판) · 루비. 단추는 판 아래 두 개. */
@Composable
private fun TugResultCard(tug: TugStore) {
    val match = tug.match ?: return
    val colors = AingTheme.colors
    val tc = rememberTugColors()
    val won: Boolean? = when (match.outcome) {
        TugOutcome.win -> true
        TugOutcome.loss -> false
        else -> null
    }
    Column(
        Modifier.widthIn(max = 300.dp).fillMaxWidth().shadow(10.dp, RoundedCornerShape(22.dp)).background(colors.surface, RoundedCornerShape(22.dp))
            .padding(horizontal = 22.dp, vertical = 20.dp).semantics(mergeDescendants = true) { }.testTag(TugTags.RESULT),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            when (match.outcome) {
                TugOutcome.win -> TugNoticeText.won
                TugOutcome.loss -> TugNoticeText.lost
                else -> TugNoticeText.drew
            },
            style = TextStyle(fontSize = 26.sp, fontWeight = FontWeight.ExtraBold),
            color = when (won) {
                true -> tc.grade(TugRules.Grade.great, colors.label)
                false -> tc.grade(TugRules.Grade.miss, colors.label)
                null -> colors.label
            },
        )
        if (match.rounds > 1) {
            Text(
                TugNoticeText.roundScore(match.myRoundWins, match.opponentRoundWins),
                style = TextStyle(fontSize = 34.sp, fontWeight = FontWeight.ExtraBold, fontFeatureSettings = TNUM), color = colors.label,
            )
        }
        match.endReason?.let { reason ->
            val line = TugNoticeText.reasonText(reason, won)
            if (line.isNotEmpty()) Text(line, style = TextStyle(fontSize = 13.sp), color = colors.label2, textAlign = TextAlign.Center)
        }
        val delta = match.rubyDelta ?: 0
        if (delta != 0L) {
            Text(
                TugNoticeText.rubyDelta(delta), style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM),
                color = if (delta > 0) tc.grade(TugRules.Grade.great, colors.label) else tc.grade(TugRules.Grade.miss, colors.label),
            )
        }
    }
}

/** 큰 [당기기] — 닿는 순간 한 번(손을 떼야 다시 센다 — 누르고 있기 = 한 번). */
@Composable
private fun TugPullPad(enabled: Boolean, onPress: () -> Unit) {
    val tc = rememberTugColors()
    var isDown by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(28.dp)
    Box(
        Modifier.fillMaxWidth().heightIn(min = 120.dp).scale(if (isDown) 0.97f else 1f).alpha(if (enabled) 1f else 0.5f)
            .shadow(if (isDown) 3.dp else 8.dp, shape, ambientColor = tc.button, spotColor = tc.button)
            .clip(shape).background(tc.button.copy(alpha = if (isDown) 0.82f else 1f), shape)
            .pointerInput(enabled) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    isDown = true
                    if (enabled) onPress()
                    waitForUpOrCancellation()
                    isDown = false
                }
            }
            .semantics {
                role = Role.Button
                contentDescription = TugNoticeText.pull
                customActions = listOf(CustomAccessibilityAction(TugNoticeText.pull) { onPress(); true })
            }
            .testTag(TugTags.PULL),
        contentAlignment = Alignment.Center,
    ) {
        Text(TugNoticeText.pull, style = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.ExtraBold), color = tc.buttonInk)
    }
}
