// 원본: Sources/CheckMobileKit/Games/GamesYutMatch.swift · Sources/CheckCore/GamesYutBoard.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
//
// 아잉 윷놀이 판 화면 — 새 디자인(대표 확정 #d_GyLV4nDDYMBE ① ~ ⑥). 위에서부터: 말 자리 카드(편마다 · 기다림 / 판 위 / 남) →
// 원목 말판(던지기 · 말 옮기기 · 업기 · 잡기) → 던진 결과 줄 → [윷 던지기] → (온라인: 반응 · 돌아왔어요) → 나가기. 끝 = 말판 위 결과 카드 + 아래 두 단추.
// 말 옮기기(대표 #d_w4LHqlxyiRT0): 말을 누르면 쌓인 결과 전부로 갈 수 있는 곳이 잔상으로 보이고, 잔상을 누르면 간다([YutPickRule]).
// 움직임 계산은 코어 [YutEvent] · [YutMotionMove] · [YutThrowMotion](아이폰 · 맥과 같은 수). 두 모드는 색만 다르다(#r_HxsSbcUerv2o).
// 그림은 서버에서 받은 것([YutTugSprites]), 없으면 벡터.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.yut.YutBoard
import com.yehsung.aingcheck.core.rules.yut.YutEvent
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutGeometry
import com.yehsung.aingcheck.core.rules.yut.YutMotionMove
import com.yehsung.aingcheck.core.rules.yut.YutMove
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutPickRule
import com.yehsung.aingcheck.core.rules.yut.YutStack
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.rules.yut.YutThrowMotion
import com.yehsung.aingcheck.core.rules.yut.newPieceFoot
import com.yehsung.aingcheck.core.rules.yut.tapOutset
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutReactionBubble
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yut.YutTable
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.core.wire.games.YutWire
import com.yehsung.aingcheck.ui.games.LocalGamesNewRoundsOff
import com.yehsung.aingcheck.ui.components.kit.FitOneLineText
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.tug.centerAt
import com.yehsung.aingcheck.ui.games.tug.drawFit
import com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object YutTags {
    const val LOBBY: String = "yut.lobby"
    const val ROOM: String = "yut.room"
    const val MATCH: String = "yut.match"
    const val BOARD: String = "yut.board"
    const val PRACTICE: String = "yut.practice"
    const val CREATE_PRIVATE: String = "yut.create.private"
    const val CREATE_PUBLIC: String = "yut.create.public"
    const val CREATE_ROOM: String = "yut.create"
    const val START: String = "yut.start"
    const val LEAVE_ROOM: String = "yut.leaveRoom"
    const val THROW: String = "yut.throw"
    const val ENTER: String = "yut.enter"
    fun target(to: Int): String = "$TARGET_PREFIX$to"
    const val TARGET_PREFIX: String = "yut.target."
    const val LEAVE_MATCH: String = "yut.leaveMatch"
    const val COME_BACK: String = "yut.comeBack"
    const val RETURN: String = "yut.return"
    const val BACK_TO_LOBBY: String = "yut.backToLobby"
    const val AGAIN: String = "yut.again"
    const val RESULT: String = "yut.result"
    fun join(roomID: String): String = "yut.join.$roomID"
    fun decline(roomID: String): String = "yut.decline.$roomID"
    fun invite(userID: String): String = "yut.invite.$userID"
    fun pending(index: Int): String = "yut.pending.$index"
    fun token(side: Int, pos: Int): String = "yut.token.$side.$pos"
    fun react(key: String): String = "yut.react.$key"
    fun reaction(side: Int): String = "yut.reaction.$side"
}

/** 말판 · 말 색(아이폰 `GamesYutPalette` 와 같은 값 — 원목 판 위라 두 모드가 같다). */
internal object YutPalette {
    val woodLight = Color(0xFFCC9961)
    val woodDark = Color(0xFF9E6B3D)
    val burn = Color(0xFF4D2E1A)
    val me = Color(0xFFBAA3FF)
    val opponent = Color(0xFFFFA866)
    val shade = Color(0x421F120A)
    val glow = Color(0xFFDBCCFF)
    val bubble = Color(0xFF7D63DB)
    val badgeInk = Color(0xFF2E2442)
    val stickBelly = Color(0xFFEDD19E)
    val stickBack = Color(0xFFB37A47)

    fun side(side: Int, mine: Int?): Color = if (side == (mine ?: 0)) me else opponent
}

/** 시험 · 캡처 전용: 움직임 한 장면을 멈춰 그린다. */
data class YutFrozenScene(val event: YutEvent?, val elapsed: Double, val picksFirst: Boolean = false)

/** 윷놀이 판 화면(새 디자인). 말판 한 변은 화면 폭(최대 520) — 높이가 모자라면 [YutFitRule] 만큼 줄인다. */
@Composable
fun GamesYutMatchView(
    yut: YutStore,
    table: YutTable,
    modifier: Modifier = Modifier,
    art: YutTugSprites = YutTugSprites.vector,
    frozen: YutFrozenScene? = null,
) {
    val colors = AingTheme.colors
    val game = table.game
    val mySide = table.mySide
    // 고른 말 자리([YutBoard.home] = 새 말).
    var picked by remember(table.matchID) { mutableStateOf<Int?>(null) }
    var note by remember(table.matchID) { mutableStateOf<String?>(null) }
    var confirmingLeave by remember { mutableStateOf(false) }
    var frameTick by remember { mutableLongStateOf(0L) }
    var lastGame by remember(table.matchID) { mutableStateOf(game) }

    LaunchedEffect(game) {
        val before = lastGame
        lastGame = game
        if (game != before) picked = null
    }
    // 움직임이 하나 시작될 때마다(재생기가 앞 움직임을 다 보여 준 뒤에만 넘긴다).
    val playing = yut.playing
    LaunchedEffect(playing?.serial) {
        val current = playing ?: return@LaunchedEffect
        val found = current.event
        if (found is YutEvent.Moved && found.move.side == (mySide ?: -1)) {
            note = if (found.move.captured.isNotEmpty()) YutNoticeText.captureAgain else if (found.move.stackedCount != null) YutNoticeText.stacked else null
        } else if (found is YutEvent.Thrown) {
            note = null
        }
        while (true) {
            frameTick = withFrameNanos { it }
        }
    }

    // 흐른 시간은 재생기와 같은 시계로 잰다(프레임은 다시 그리라는 신호일 뿐) — 첫 장부터 0초라 새 판이 움직임 없이 먼저 비치지 않는다.
    val now = frameTick.let { yut.playNow() }
    val shownEvent = if (frozen != null) frozen.event else playing?.event
    val elapsed = frozen?.elapsed ?: playing?.elapsed(now) ?: 0.0
    val ready = frozen != null || yut.acceptsInput
    val throwing = shownEvent is YutEvent.Thrown && elapsed < YutThrowMotion.landed

    // 지금 둘 수 있는 수 — 쌓인 결과 전부(내 차례 · 고르기 단계).
    val moves = if (table.isMyTurn && game.phase == YutPhase.moving) table.legal else emptyList()
    val open = if (!ready || throwing || table.isFinished) emptyList() else moves
    val shownPicked = picked ?: if (frozen?.picksFirst == true) moves.firstOrNull()?.let { YutPickRule.source(it, game) } else null
    val hasPick = open.isNotEmpty() &&
        YutPickRule.effectivePick(shownPicked, open, game, YutPickRule.sources(open, game, YutPickRule.newPieceOpacity(shownEvent, elapsed))) != null
    // 말을 고른다 — 깔린 윷가락은 바로 비킨다.
    fun pick(source: Int) {
        picked = source
        yut.didPickPiece()
    }
    // 말판 누름의 뜻([YutPickRule.tap])대로 한다.
    fun act(tap: YutPickRule.Tap) {
        when (tap) {
            is YutPickRule.Tap.Move -> {
                picked = null
                yut.scope.launch { yut.choose(tap.move) }
            }
            is YutPickRule.Tap.Pick -> pick(tap.source)
            YutPickRule.Tap.Cancel -> picked = null
        }
    }

    BoxWithConstraints(modifier) {
        val screenHeight = maxHeight
        val boardMax = minOf(maxWidth - AingDimens.sideMargin * 2, 520.dp)
        val playingOn = !yut.showsResult
        val slim = screenHeight < YutFitRule.SLIM_BELOW.dp
        // 작은 화면에서는 빈 곳과 말판이 줄어 밀지 않아도 다 보인다([YutFitRule]).
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)) {
            YutFitColumn(
                available = screenHeight, boardMax = boardMax, finished = !playingOn,
                seats = {
                    YutSeatCards(yut, table, art, slim, canEnter = open.any { YutPickRule.source(it, game) == YutBoard.home }, onTapWaiting = { pick(YutBoard.home) })
                },
                board = { side ->
                    YutBoardView(game, mySide, side, art, open, shownPicked, shownEvent, elapsed, onAct = ::act)
                    if (yut.showsResult) Box(Modifier.size(side), contentAlignment = Alignment.Center) { YutResultCard(table) }
                },
                line = { YutResultLine(yut, table, slim, throwing, dimsUnusable = moves.isNotEmpty(), line = yutLine(table, hasPick, throwing, note, showsResult = yut.showsResult)) },
                actions = {
                    if (yut.showsResult) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            AingButton(
                                YutNoticeText.backToLobby, { yut.backToLobby() }, Modifier.weight(1f).testTag(YutTags.BACK_TO_LOBBY),
                                kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true,
                            )
                            if (table.isPractice && !LocalGamesNewRoundsOff.current) {
                                AingButton(
                                    YutNoticeText.playAgain, { yut.startPractice() }, Modifier.weight(1f).testTag(YutTags.AGAIN),
                                    kind = ButtonKind.Primary, size = ButtonSize.Lg, fillsWidth = true,
                                )
                            }
                        }
                    } else {
                        AingButton(
                            YutNoticeText.throwButton,
                            {
                                picked = null
                                note = null
                                yut.scope.launch { yut.throwSticks() }
                            },
                            Modifier.fillMaxWidth().testTag(YutTags.THROW), kind = ButtonKind.Primary, size = ButtonSize.Lg, fillsWidth = true,
                            enabled = table.isMyTurn && game.phase == YutPhase.throwing && !yut.isWorking && !throwing && ready,
                        )
                    }
                },
                online = if (playingOn && !table.isPractice) ({ YutOnlineRow(yut, table) }) else null,
                leave = if (playingOn) ({
                    TextButton(
                        onClick = { if (table.isPractice) yut.leavePractice() else confirmingLeave = true },
                        modifier = Modifier.testTag(YutTags.LEAVE_MATCH),
                    ) { Text(YutNoticeText.leaveGame, style = TextStyle(fontSize = 15.sp), color = colors.label2) }
                }) else null,
            )
        }
    }
    if (confirmingLeave) {
        ConfirmSheet(
            title = YutNoticeText.leaveConfirm,
            message = YutNoticeText.leaveWarning,
            confirmText = YutNoticeText.leaveGame,
            cancelText = "계속하기",
            onConfirm = {
                confirmingLeave = false
                yut.scope.launch {
                    yut.leaveMatch()
                    yut.backToLobby()
                }
            },
            onDismiss = { confirmingLeave = false },
        )
    }
}

internal fun yutLine(table: YutTable, hasPick: Boolean, throwing: Boolean, note: String?, showsResult: Boolean): String {
    if (throwing) return YutNoticeText.throwing
    // 마지막 말이 다 나가기 전에는 이기고 진 것을 먼저 말하지 않는다 — 결과 카드가 설 때까지 둔 사람의 차례로 둔다.
    val winner = table.game.winnerSide
    if (winner != null && !showsResult) return if (winner == table.mySide) YutNoticeText.myTurnTag else YutNoticeText.othersTurn(table.seatName(table.game.turnSeat))
    if (table.isFinished) return YutNoticeText.turnLine(table)
    if (table.isMyTurn) {
        if (table.game.phase == YutPhase.moving) return if (hasPick) YutNoticeText.pickTarget else YutNoticeText.pickPiece
        if (note != null) return note
    }
    return YutNoticeText.turnLine(table)
}

// MARK: - 말 자리 카드

@Composable
private fun YutSeatCards(yut: YutStore, table: YutTable, art: YutTugSprites, slim: Boolean, canEnter: Boolean, onTapWaiting: () -> Unit) {
    val sides = (0 until table.game.setup.sides).toList()
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (row in sides.chunked(2)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (side in row) {
                    Box(Modifier.weight(1f)) {
                        YutSeatCard(table, side, art, slim, canEnter, onTapWaiting, Modifier.fillMaxWidth())
                        yut.reactionBubble(side, table)?.let { YutReactionMark(it, side, table, yut.reactionShowSeconds, yut.playback.reducesMotion, Modifier.align(Alignment.BottomEnd)) }
                    }
                }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun YutSeatCard(table: YutTable, side: Int, art: YutTugSprites, slim: Boolean, canEnterNow: Boolean, onTapWaiting: () -> Unit, modifier: Modifier) {
    val colors = AingTheme.colors
    val game = table.game
    val mySide = table.mySide
    val pieces = game.pieces[side]
    val isTurn = side == game.turnSide && !table.isFinished
    val mine = side == (mySide ?: 0)
    val canEnter = mine && canEnterNow
    val home = pieces.indices.filter { pieces[it].isHome }
    val out = pieces.indices.filter { pieces[it].isOut }
    val onBoard = pieces.indices.filter { pieces[it].isOnBoard }.groupBy { pieces[it].pos }.entries.sortedBy { it.key }
    val name = if (side == mySide && !game.setup.teams) YutNoticeText.me else table.sideName(side)
    val away = game.setup.seats(side).any { table.isAway(it) }
    val sideColor = YutPalette.side(side, mySide)
    val shape = RoundedCornerShape(14.dp)
    val counts = YutNoticeText.seatCounts(home.size, pieces.count { it.isOnBoard }, out.size)
    Column(
        modifier.background(colors.surface, shape)
            .border(if (isTurn) 2.dp else 1.dp, if (isTurn) sideColor else colors.label.copy(alpha = 0.06f), shape)
            .padding(10.dp).semantics(mergeDescendants = true) { if (slim) stateDescription = counts },
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        YutSeatHeader(name, away, if (!isTurn) null else if (table.isMyTurn) YutNoticeText.myTurnTag else YutNoticeText.turnTag)
        Row(Modifier.height(28.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            home.forEach { _ ->
                YutPieceIcon(mine, art, 26.dp, modifier = if (canEnter) Modifier.clickable(role = Role.Button) { onTapWaiting() } else Modifier)
            }
            for ((_, js) in onBoard) {
                Box {
                    // 테두리는 말 줄에 건다 — 바깥 상자에 걸면 선이 '업힘' 글자를 다 그린 뒤 그 위를 지나간다.
                    Row(
                        if (js.size > 1) Modifier.border(1.5.dp, sideColor, RoundedCornerShape(50)).padding(horizontal = 3.dp) else Modifier,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) { js.forEach { _ -> YutPieceIcon(mine, art, 26.dp, modifier = Modifier.alpha(0.35f)) } }
                    if (js.size > 1) {
                        Text(
                            YutNoticeText.stackTag, style = TextStyle(fontSize = 8.sp, fontWeight = FontWeight.ExtraBold), color = Color.White,
                            modifier = Modifier.align(Alignment.TopCenter).graphicsLayer { translationY = -6.dp.toPx() }
                                .background(sideColor, RoundedCornerShape(50)).padding(horizontal = 4.dp),
                        )
                    }
                }
            }
            out.forEach { _ ->
                Box {
                    YutPieceIcon(mine, art, 26.dp, modifier = Modifier.alpha(0.35f))
                    Box(Modifier.align(Alignment.BottomEnd).size(11.dp).background(colors.working, CircleShape), contentAlignment = Alignment.Center) {
                        Text("✓", style = TextStyle(fontSize = 8.sp, fontWeight = FontWeight.ExtraBold), color = Color.White)
                    }
                }
            }
        }
        // 아주 낮은 화면에서는 말 그림만 둔다(같은 말을 글로 한 번 더 적은 줄이다 — 읽어 주기에는 남긴다).
        // 큰 글자에서는 끝이 잘리지 않게 칸 폭만큼 줄인다.
        if (!slim) FitOneLineText(counts, TextStyle(fontSize = 12.sp, fontFeatureSettings = TNUM, color = colors.label2), minScale = 0.5f)
    }
}

/**
 * 자리 카드의 첫 줄: 이름 · 자리 비움 · 차례. 큰 글자에서 이름 자리가 두 글자보다 좁아지면 '자리 비움'을 이름 아래 줄로 내린다
 * (2배에서 이름이 '.'만 남았다). 그래도 이름이 길면 보통 크기(1배)까지만 줄이고, 1배에서는 지금처럼 말줄임이다.
 */
@Composable
private fun YutSeatHeader(name: String, away: Boolean, turnTag: String?) {
    val colors = AingTheme.colors
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    val nameStyle = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = colors.label)
    val awayStyle = TextStyle(fontSize = 12.sp)
    val turnStyle = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val width = constraints.maxWidth
        val awayBelow = away && remember(name, turnTag, width, measurer, density) {
            fun wide(text: String, style: TextStyle) = measurer.measure(text, style, maxLines = 1, softWrap = false).size.width
            with(density) {
                val turn = if (turnTag == null) 0 else wide(turnTag, turnStyle) + 14.dp.roundToPx() + 6.dp.roundToPx()
                val left = width - turn - wide(YUT_AWAY_TAG, awayStyle) - 6.dp.roundToPx()
                left < min(wide(name, nameStyle), (nameStyle.fontSize * 2).roundToPx())
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                // 이름 묶음이 남는 폭을 다 쓴다 — 차례 표시는 카드 오른쪽 끝에 붙는다(아이폰과 같게).
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    FitOneLineText(name, nameStyle, Modifier.weight(1f, fill = false), minScale = (1f / density.fontScale).coerceIn(0.5f, 1f))
                    if (away && !awayBelow) Text(YUT_AWAY_TAG, style = awayStyle, color = colors.pending)
                }
                if (turnTag != null) {
                    Text(
                        turnTag, style = turnStyle, color = colors.onAccentFill,
                        modifier = Modifier.background(colors.accentFill, RoundedCornerShape(50)).padding(horizontal = 7.dp, vertical = 2.dp),
                    )
                }
            }
            if (awayBelow) Text(YUT_AWAY_TAG, style = awayStyle, color = colors.pending)
        }
    }
}

private const val YUT_AWAY_TAG = "자리 비움"

/**
 * 자리 카드 오른쪽 아래에 잠깐 뜨는 이모지(세 기기 · 두 모드 같은 자리). 모양은 라미 · 마작의 반응 말풍선과 같다 —
 * 흰 둥근 판 + 자리 쪽 꼬리, 톡 튀어나와 마지막 0.3초에 옅어진다. 카드 안이라 말판은 안 가리고 카드의 자리도 안 바꾼다.
 */
@Composable
private fun YutReactionMark(bubble: YutReactionBubble, side: Int, table: YutTable, showSeconds: Double, reduceMotion: Boolean, modifier: Modifier) {
    val name = if (side == table.mySide && !table.game.setup.teams) YutNoticeText.me else table.sideName(side)
    val scale = remember(bubble.id) { Animatable(if (reduceMotion) 1f else 0.5f) }
    val fade = remember(bubble.id) { Animatable(1f) }
    LaunchedEffect(bubble.id) {
        launch { scale.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = 600f)) }
        delay((showSeconds * 1000).toLong() - 300)
        fade.animateTo(0f, tween(300, easing = LinearEasing))
    }
    Row(
        modifier.padding(7.dp)
            .graphicsLayer {
                scaleX = scale.value
                scaleY = scale.value
                alpha = fade.value
                transformOrigin = TransformOrigin(0f, 0.5f)
            }
            .clearAndSetSemantics { contentDescription = "$name 이모지 ${bubble.face}"; testTag = YutTags.reaction(side) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Canvas(Modifier.size(5.dp, 10.dp)) {
            val tail = Path().apply {
                moveTo(size.width, 0f)
                lineTo(0f, size.height / 2)
                lineTo(size.width, size.height)
                close()
            }
            drawPath(tail, Color.White)
        }
        Box(
            Modifier.size(34.dp).shadow(3.dp, RoundedCornerShape(11.dp)).background(Color.White, RoundedCornerShape(11.dp)),
            contentAlignment = Alignment.Center,
        ) { Text(bubble.face, style = TextStyle(fontSize = 20.sp)) }
    }
}

/** 작은 말 하나(자리 카드 · 결과) — 그림 · 없으면 벡터 아잉이. */
@Composable
private fun YutPieceIcon(mine: Boolean, art: YutTugSprites, width: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier, glowing: Boolean = false) {
    val image = art[if (mine) YutTugArtKind.yutPieceMe else YutTugArtKind.yutPieceBot]
    Canvas(modifier.size(width, width * 232f / 229f)) {
        if (glowing) drawCircle(YutPalette.glow.copy(alpha = 0.6f), size.width * 0.62f, center)
        drawPiece(image, if (mine) YutPalette.me else YutPalette.opponent, center, size.width)
    }
}

// MARK: - 던진 결과 줄

@Composable
private fun YutResultLine(yut: YutStore, table: YutTable, slim: Boolean, throwing: Boolean, dimsUnusable: Boolean, line: String) {
    val colors = AingTheme.colors
    val game = table.game
    Row(
        Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (!slim) Text(YutNoticeText.lastThrowLabel, style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold), color = colors.label3Text)
            // 칩이 있든 없든 줄 높이는 같다(아래 단추가 오르내리지 않게).
            Row(Modifier.heightIn(min = 30.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                // 남은 결과(보기만 — 어느 것을 쓸지는 갈 곳을 눌러 정한다).
                if (!throwing) {
                    game.pending.forEachIndexed { index, t ->
                        val dims = dimsUnusable && table.legal.none { it.result == t }
                        Text(
                            t.label, style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.ExtraBold), color = colors.onAccentFill,
                            modifier = Modifier.alpha(if (dims) 0.4f else 1f).background(colors.accentFill, RoundedCornerShape(50))
                                .padding(horizontal = 11.dp, vertical = 4.dp).testTag(YutTags.pending(index)),
                        )
                    }
                }
                // 온라인 판의 안 된 일(연결 등)은 다른 1:1 게임처럼 이 줄에 알린다 — 말없이 지나가지 않게.
                val failed = if (table.isPractice || throwing) null else yut.notice
                Text(failed ?: line, style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = if (failed == null) colors.label else colors.pending, maxLines = 2)
            }
        }
        if (!table.isPractice) YutSecondsLeft(yut, table)
    }
}

/** 남은 결정 시간(서버 판 · 내 차례만). */
@Composable
private fun YutSecondsLeft(yut: YutStore, table: YutTable) {
    if (!table.isMyTurn || table.isFinished) return
    var seconds by remember(table.dueAtMs) { mutableIntStateOf(yut.secondsLeft(yut.clock()) ?: 0) }
    LaunchedEffect(table.dueAtMs) {
        while (true) {
            seconds = yut.secondsLeft(yut.clock()) ?: 0
            delay(500)
        }
    }
    Text(
        YutNoticeText.secondsLeft(seconds), style = TextStyle(fontSize = 16.sp, fontFeatureSettings = TNUM),
        color = if (seconds <= 5) AingTheme.colors.danger else AingTheme.colors.label2,
    )
}

// MARK: - 온라인 줄(반응 · 돌아왔어요)

@Composable
private fun YutOnlineRow(yut: YutStore, table: YutTable) {
    val showsComeBack = table.mySeat?.let { table.isAway(it) } == true
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = remember(showsComeBack) { YutEmojiArrangement(showsComeBack) }) {
        if (showsComeBack) {
            AingButton(YutNoticeText.comeBack, { yut.scope.launch { yut.comeBack() } }, Modifier.testTag(YutTags.COME_BACK), kind = ButtonKind.Primary, size = ButtonSize.Sm)
        }
        // 마지막 말이 나가는 동안은 끈다 — 끝난 판의 이모지는 서버가 안 받는다.
        val canSend = yut.canReact && !table.isFinished
        YutWire.reactionButtons.forEach { (key, face) ->
            Box(
                Modifier.size(40.dp).alpha(if (canSend) 1f else 0.4f).clip(CircleShape)
                    .clickable(enabled = canSend, role = Role.Button) { yut.scope.launch { yut.react(key) } }
                    .semantics { contentDescription = "반응 $face" }.testTag(YutTags.react(key)),
                contentAlignment = Alignment.Center,
            ) { Text(face, fontSize = 22.sp) }
        }
    }
}

// MARK: - 결과 카드(말판 위)

@Composable
internal fun YutResultCard(table: YutTable) {
    val colors = AingTheme.colors
    val game = table.game
    val won = table.mySide != null && game.winnerSide == table.mySide
    val title = when {
        table.isVoid -> YutNoticeText.voided
        won -> YutNoticeText.youWon
        table.mySide == null -> YutNoticeText.won(game.winnerSide?.let { table.sideName(it) } ?: YutNoticeText.someone)
        else -> YutNoticeText.youLost
    }
    val reason = if (table.isVoid || table.mySide == null) null else YutNoticeText.finishReason(won)
    Column(
        Modifier.widthIn(max = 300.dp).fillMaxWidth(0.82f).background(colors.surface, RoundedCornerShape(22.dp))
            .border(1.dp, colors.label.copy(alpha = 0.08f), RoundedCornerShape(22.dp))
            .padding(horizontal = 22.dp, vertical = 20.dp).semantics(mergeDescendants = true) { }.testTag(YutTags.RESULT),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // 작은 말판에서 "아쉽게 졌어 / 요"로 끊기지 않게 한 줄에 담는다.
        FitOneLineText(
            title,
            TextStyle(
                fontSize = 26.sp, fontWeight = FontWeight.ExtraBold,
                color = if (table.isVoid) colors.label else if (won) Color(if (colors.isDark) 0xFF6BD6A8 else 0xFF2FA97A) else Color(if (colors.isDark) 0xFFF08088 else 0xFFD9555D),
            ),
            minScale = 0.5f,
        )
        reason?.let { Text(it, style = TextStyle(fontSize = 13.sp), color = colors.label2, textAlign = TextAlign.Center) }
    }
}

// MARK: - 말판

/**
 * 말판 — 한 변 [side]. 판 위 말 · 새 말 · 갈 곳 잔상 · 윷 던지기 · 결과 글 · 말풍선. 누름은 판 전체가 한 칸으로 받아 [YutPickRule.tap] 이 뜻을 정하고
 * [onAct] 로 낸다(그림마다 따로 받지 않는다 — 겹친 그림이 누름을 가로채지 않게). [legal] = 지금 둘 수 있는 수(누를 수 없는 때면 빈 줄).
 */
@Composable
private fun YutBoardView(
    game: YutGameState,
    mySide: Int?,
    side: androidx.compose.ui.unit.Dp,
    art: YutTugSprites,
    legal: List<YutMove>,
    picked: Int?,
    event: YutEvent?,
    elapsed: Double,
    onAct: (YutPickRule.Tap) -> Unit,
) {
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    val sidePx = with(density) { side.toPx() }
    val g = YutGeometry(sidePx)
    fun mine(s: Int) = s == (mySide ?: 0)
    val move = (event as? YutEvent.Moved)?.move
    val land = move?.let { it.path.size * YutMotionMove.hop } ?: 0.0
    val stacks = YutStack.stacks(game).let { all ->
        if (move == null || elapsed >= land) all
        else all.mapNotNull { st ->
            if (st.side != move.side) st else st.pieces.filter { it !in move.pieces }.takeIf { it.isNotEmpty() }?.let { YutStack(st.side, st.pos, it) }
        }
    }
    val newOpacity = YutPickRule.newPieceOpacity(event, elapsed)
    val sources = YutPickRule.sources(legal, game, newOpacity)
    val pick = YutPickRule.effectivePick(picked, legal, game, sources)
    val targets = YutPickRule.targets(pick, legal, game, g)
    val showsNewPiece = newOpacity > 0 && legal.any { YutPickRule.source(it, game) == YutBoard.home }
    val press by rememberUpdatedState { p: Offset -> if (legal.isNotEmpty()) onAct(YutPickRule.tap(p.x, p.y, pick, sources, targets, g)) }
    fun toDp(p: Float) = with(density) { p.toDp() }

    // 누름 칸만 아래로 조금 더 넓고(나가는 잔상), 자리는 판 크기만 차지한다.
    Box(Modifier.layout { m, c ->
        val placed = m.measure(c.copy(minHeight = 0))
        layout(placed.width, placed.height - g.tapOutset.toInt()) { placed.place(0, 0) }
    }.size(side, side + toDp(g.tapOutset)).pointerInput(Unit) { detectTapGestures { press(it) } }.testTag(YutTags.BOARD)) {
        // 던진 결과 크게.
        @Composable
        fun ThrowLabel() {
            if (event is YutEvent.Thrown && elapsed >= YutThrowMotion.landed && elapsed < YutThrowMotion.labelEnd) {
                val fade = (min(1.0, (elapsed - YutThrowMotion.landed) / 0.18) * min(1.0, (YutThrowMotion.labelEnd - elapsed) / 0.2)).toFloat()
                val at = g.board(0.0, 0.27)
                Column(
                    Modifier.centerAt(at.first, at.second).graphicsLayer { alpha = fade; scaleX = 0.85f + 0.15f * fade; scaleY = scaleX },
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        event.result.label,
                        style = TextStyle(fontSize = toDp(sidePx * 0.17f).value.sp, fontWeight = FontWeight.Black, shadow = Shadow(Color.Black.copy(alpha = 0.45f), Offset(0f, 3f), 12f)),
                        color = Color.White,
                    )
                    Text(
                        YutNoticeText.throwDetail(event.result), style = TextStyle(fontSize = toDp(sidePx * 0.038f).value.sp, fontWeight = FontWeight.Bold), color = Color.White,
                        modifier = Modifier.background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 5.dp),
                    )
                }
            }
        }
        Canvas(Modifier.size(side)) {
            drawBoard(art[YutTugArtKind.yutBoard], g)
            // 갈 곳이 보이는 동안 판을 살짝 가라앉혀 잔상이 떠 보이게.
            if (targets.isNotEmpty()) {
                val m = size.width * 0.071f
                drawRoundRect(YutPalette.shade, Offset(m, m), Size(size.width - m * 2, size.width - m * 2), CornerRadius(3 * this.density))
            }
            if (event is YutEvent.Thrown && targets.isNotEmpty()) drawSticks(event.result, elapsed, art, g, measurer)
        }
        // 고를 말이 하나뿐이라 갈 곳이 저절로 보이면, 멈춘 윷가락과 결과 글은 말 · 잔상 아래에 깔린다(갈 곳을 가리지 않게).
        if (targets.isNotEmpty()) ThrowLabel()
        Canvas(Modifier.size(side)) {
            fun standing(mine: Boolean, count: Int, foot: Pair<Float, Float>, isPicked: Boolean, glows: Boolean) {
                val lift = if (isPicked) g.pieceHeight * 0.1f else 0f
                val c = g.pieceCenter(foot, lift)
                drawPieceWithShadow(art, mine, Offset(c.first, c.second), g, isPicked || glows)
                if (count > 1) drawCountBadge(measurer, count, mine, Offset(c.first - g.pieceWidth / 2, c.second - g.pieceHeight / 2), g)
            }
            fun ghost(t: YutPickRule.Target, behind: Boolean) {
                val c = g.pieceCenter(t.foot)
                // 말이 서 있는 칸이면 그 말 뒤에서 살짝 내미니 조금 더 진하게.
                drawContextAlpha(if (behind) 0.75f else 0.6f) {
                    drawPiece(art[YutTugArtKind.yutPieceMe], YutPalette.me, Offset(c.first, c.second), g.pieceWidth)
                    if (t.move.group.size > 1) drawCountBadge(measurer, t.move.group.size, true, Offset(c.first - g.pieceWidth / 2, c.second - g.pieceHeight / 2), g)
                }
            }
            // 오른쪽 칸부터 그린다 — 옆 칸에 말이 붙어 서 있어도 뒤에서 내민 잔상이 그 말에 가리지 않게.
            for (st in stacks.sortedByDescending { g.point(it.pos).first }) {
                val isMine = mine(st.side)
                for (t in targets) if (!t.move.exits && t.move.to == st.pos) ghost(t, behind = true)
                standing(isMine, st.pieces.size, YutPickRule.standingFoot(st.pos, targets, g), isMine && pick == st.pos, isMine && pick == null && st.pos in sources)
            }
            if (showsNewPiece) drawContextAlpha(newOpacity.toFloat()) { standing(true, 1, g.newPieceFoot, pick == YutBoard.home, pick == null) }
            for (t in targets) if (t.move.exits || stacks.none { it.pos == t.move.to }) ghost(t, behind = false)
            if (move != null) drawMoving(move, elapsed, art, g, ::mine, measurer)
            if (event is YutEvent.Thrown && targets.isEmpty()) drawSticks(event.result, elapsed, art, g, measurer)
        }
        if (showsNewPiece) {
            val foot = g.newPieceFoot
            Text(
                YutNoticeText.newPiece, style = TextStyle(fontSize = max(11f, toDp(sidePx * 0.032f).value).sp, fontWeight = FontWeight.ExtraBold), color = Color.White,
                modifier = Modifier.centerAt(foot.first, foot.second - g.pieceHeight * 1.2f).alpha(newOpacity.toFloat())
                    .background(YutPalette.bubble, RoundedCornerShape(50)).padding(horizontal = 9.dp, vertical = 4.dp).clearAndSetSemantics { },
            )
        }
        // 읽어 주기 · 시험이 찾는 자리(손가락은 판 전체가 받는다).
        @Composable
        fun spot(foot: Pair<Float, Float>, label: String, tag: String, tap: YutPickRule.Tap?) {
            val c = g.pieceCenter(foot)
            Box(
                Modifier.centerAt(c.first, c.second).size(toDp(g.pieceWidth), toDp(g.pieceHeight)).semantics {
                    contentDescription = label
                    if (tap != null) {
                        role = Role.Button
                        onClick { onAct(tap); true }
                    }
                }.testTag(tag),
            )
        }
        for (st in stacks) {
            val isMine = mine(st.side)
            spot(g.point(st.pos), "${if (isMine) YutNoticeText.me else "상대"} 말 ${st.pieces.size}개", YutTags.token(st.side, st.pos),
                if (isMine && st.pos in sources) YutPickRule.Tap.Pick(st.pos) else null)
        }
        if (YutBoard.home in sources) spot(g.newPieceFoot, YutNoticeText.newPiece, YutTags.ENTER, YutPickRule.Tap.Pick(YutBoard.home))
        for (t in targets) spot(t.foot, YutNoticeText.targetLabel(t.move), YutTags.target(t.move.to), YutPickRule.Tap.Move(t.move))
        if (move != null) {
            val n = move.stackedCount
            val to = move.path.lastOrNull()
            if (n != null && n > 1 && to != null && elapsed >= land && elapsed < land + 1.2) {
                val p = g.point(to)
                Text(
                    YutNoticeText.stackedBubble, style = TextStyle(fontSize = max(12f, toDp(sidePx * 0.036f).value).sp, fontWeight = FontWeight.ExtraBold), color = Color.White,
                    modifier = Modifier.centerAt(p.first, p.second - g.pieceHeight * 1.15f).background(YutPalette.bubble, RoundedCornerShape(50)).padding(horizontal = 9.dp, vertical = 4.dp),
                )
            }
            if (move.captured.isNotEmpty() && mine(move.side) && elapsed >= land + 0.3 && elapsed < land + 1.6) {
                Column(
                    Modifier.centerAt(sidePx / 2, sidePx / 2).background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(18.dp)).padding(horizontal = 22.dp, vertical = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(YutNoticeText.captureBanner, style = TextStyle(fontSize = toDp(sidePx * 0.09f).value.sp, fontWeight = FontWeight.ExtraBold), color = Color.White)
                    Text(YutNoticeText.captureBannerSub, style = TextStyle(fontSize = toDp(sidePx * 0.038f).value.sp, fontWeight = FontWeight.Bold), color = Color.White)
                }
            }
        }
        if (targets.isEmpty()) ThrowLabel()
    }
}

private fun DrawScope.drawBoard(image: ImageBitmap?, g: YutGeometry) {
    val s = size.width
    if (image != null) {
        drawImage(image, IntOffset.Zero, IntSize(image.width, image.height), IntOffset.Zero, IntSize(s.roundToInt(), s.roundToInt()))
        return
    }
    val inset = s * 0.05f
    drawRoundRect(Color.Black.copy(alpha = 0.25f), Offset(inset, inset + s * 0.015f), Size(s * 0.9f, s * 0.9f), CornerRadius(s * 0.03f))
    drawRoundRect(Brush.linearGradient(listOf(YutPalette.woodLight, YutPalette.woodDark), Offset(inset, inset), Offset(s - inset, s - inset)), Offset(inset, inset), Size(s * 0.9f, s * 0.9f), CornerRadius(s * 0.03f))
    val lines = Path()
    fun p(pos: Int) = g.point(pos).let { Offset(it.first, it.second) }
    lines.moveTo(p(0).x, p(0).y)
    for (pos in listOf(5, 10, 15, 0)) lines.lineTo(p(pos).x, p(pos).y)
    lines.moveTo(p(5).x, p(5).y); lines.lineTo(p(15).x, p(15).y)
    lines.moveTo(p(10).x, p(10).y); lines.lineTo(p(0).x, p(0).y)
    drawPath(lines, YutPalette.burn.copy(alpha = 0.75f), style = Stroke(max(2f, s * 0.006f)))
    for (pos in 0 until YutBoard.stationCount) {
        val r = (if (YutBoard.isBigStation(pos)) 0.045f else 0.028f) * s
        drawCircle(YutPalette.woodLight, r, p(pos))
        drawCircle(YutPalette.burn.copy(alpha = 0.85f), r, p(pos), style = Stroke(max(1.5f, s * 0.005f)))
    }
}

/** 말 하나 — 그림(비율 유지)이나 벡터 아잉이. [center] = 말 그림 가운데. */
private fun DrawScope.drawPiece(image: ImageBitmap?, color: Color, center: Offset, width: Float) {
    if (image != null) {
        drawFit(image, center, width * 232f / 229f)
    } else {
        drawBlob(center, width * 0.86f, color)
    }
}

private fun DrawScope.drawPieceWithShadow(art: YutTugSprites, mine: Boolean, center: Offset, g: YutGeometry, glow: Boolean) {
    val foot = Offset(center.x, center.y + g.pieceHeight * 0.40f)
    if (glow) {
        // 말 둘레의 은은한 빛(가장자리로 갈수록 사라진다 — 딱딱한 동그라미가 안 보이게).
        val r = g.pieceWidth * 0.80f
        drawCircle(
            Brush.radialGradient(0.50f to YutPalette.glow.copy(alpha = 0.85f), 0.72f to YutPalette.glow.copy(alpha = 0.35f), 1f to YutPalette.glow.copy(alpha = 0f), center = center, radius = r),
            r, center,
        )
    } else {
        drawOval(Color.Black.copy(alpha = 0.28f), Offset(foot.x - g.pieceWidth * 0.36f, foot.y - g.pieceWidth * 0.08f), Size(g.pieceWidth * 0.72f, g.pieceWidth * 0.16f))
    }
    drawPiece(art[if (mine) YutTugArtKind.yutPieceMe else YutTugArtKind.yutPieceBot], if (mine) YutPalette.me else YutPalette.opponent, center, g.pieceWidth)
}

/** 업힌 수 — 흰 동그라미 · 편 색 테두리 · 숫자(말 그림 오른쪽 위). */
private fun DrawScope.drawCountBadge(measurer: androidx.compose.ui.text.TextMeasurer, count: Int, mine: Boolean, topLeft: Offset, g: YutGeometry) {
    val d = max(16f * density, g.pieceWidth * 0.36f)
    val c = Offset(topLeft.x + g.pieceWidth * 0.90f, topLeft.y + g.pieceHeight * 0.06f)
    drawCircle(Color.White, d / 2, c)
    drawCircle(if (mine) YutPalette.me else YutPalette.opponent, d / 2 - max(2f, d * 0.14f) / 2, c, style = Stroke(max(2f, d * 0.14f)))
    val layout = measurer.measure("$count", TextStyle(fontSize = (d * 0.62f / density / fontScale).sp, fontWeight = FontWeight.ExtraBold, color = YutPalette.badgeInk))
    drawText(layout, topLeft = Offset(c.x - layout.size.width / 2f, c.y - layout.size.height / 2f))
}

private fun DrawScope.drawMoving(move: YutMotionMove, elapsed: Double, art: YutTugSprites, g: YutGeometry, mine: (Int) -> Boolean, measurer: androidx.compose.ui.text.TextMeasurer) {
    val land = move.path.size * YutMotionMove.hop
    if (elapsed < land) {
        val f = move.foot(elapsed, g, if (mine(move.side)) g.newPieceFoot else null)
        val c = g.pieceCenter(f.x to f.y, f.lift)
        val bottom = Offset(f.x, f.y - f.lift + g.pieceHeight * 0.10f)
        withTransform({ scale(1 / f.squash, f.squash, bottom) }) {
            drawContextAlpha(f.opacity) {
                drawPiece(art[if (mine(move.side)) YutTugArtKind.yutPieceMe else YutTugArtKind.yutPieceBot], if (mine(move.side)) YutPalette.me else YutPalette.opponent, Offset(c.first, c.second), g.pieceWidth)
                if (move.pieces.size > 1) drawCountBadge(measurer, move.pieces.size, mine(move.side), Offset(c.first - g.pieceWidth / 2, c.second - g.pieceHeight / 2), g)
            }
        }
    }
    for (caught in move.captured) {
        val fl = move.flung(elapsed, g)
        val c = g.pieceCenter(g.point(caught.at))
        val center = Offset(c.first + fl.dx, c.second + fl.dy)
        withTransform({
            rotate(fl.angle, center)
            scale(fl.scale, fl.scale, center)
        }) {
            drawContextAlpha(fl.opacity) {
                drawPiece(art[if (mine(caught.side)) YutTugArtKind.yutPieceMe else YutTugArtKind.yutPieceBot], if (mine(caught.side)) YutPalette.me else YutPalette.opponent, center, g.pieceWidth)
            }
        }
    }
}

/** 투명도 [alpha] 로 그린다(레이어 하나). */
private inline fun DrawScope.drawContextAlpha(alpha: Float, block: DrawScope.() -> Unit) {
    if (alpha >= 0.999f) {
        block()
        return
    }
    if (alpha <= 0.001f) return
    drawIntoCanvasLayer(alpha, block)
}

private inline fun DrawScope.drawIntoCanvasLayer(alpha: Float, block: DrawScope.() -> Unit) {
    val paint = androidx.compose.ui.graphics.Paint().apply { this.alpha = alpha }
    drawContext.canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), paint)
    block()
    drawContext.canvas.restore()
}

private fun DrawScope.drawSticks(result: YutThrow, elapsed: Double, art: YutTugSprites, g: YutGeometry, measurer: androidx.compose.ui.text.TextMeasurer) {
    val flats = YutThrowMotion.flats(result)
    for (i in 0 until 4) {
        val s = YutThrowMotion.stick(i, elapsed, flats[i])
        if (s.opacity <= 0.001) continue
        val p = g.board(s.x, s.y)
        val center = Offset(p.first, p.second)
        val scale = (1 + 1.5 * s.height).toFloat()
        val shadowX = (0.30 * s.height * g.unit).toFloat() + 3 * density
        val shadowY = (0.42 * s.height * g.unit).toFloat() + 4 * density
        withTransform({
            rotate(s.angle.toFloat(), center)
            scale(scale, scale, center)
        }) {
            drawContextAlpha(s.opacity.toFloat()) {
                val sw = g.stickWidth * 0.96f
                val sh = g.stickHeight * 0.8f
                drawRoundRect(Color.Black.copy(alpha = max(0.10, 0.5 - 1.2 * s.height).toFloat()), Offset(center.x - sw / 2 + shadowX, center.y - sh / 2 + shadowY), Size(sw, sh), CornerRadius(sh / 2))
                drawStick(i, s.frame, art, Offset(center.x - g.stickWidth / 2, center.y - g.stickHeight / 2), g, measurer)
            }
        }
    }
}

private fun DrawScope.drawStick(i: Int, frame: Int, art: YutTugSprites, topLeft: Offset, g: YutGeometry, measurer: androidx.compose.ui.text.TextMeasurer) {
    val sheet = art[if (i == YutThrowMotion.backStick) YutTugArtKind.yutStickBack else YutTugArtKind.yutStick]
    if (sheet != null) {
        val fh = sheet.height / YutThrowMotion.frames
        drawImage(sheet, IntOffset(0, fh * frame), IntSize(sheet.width, fh), IntOffset(topLeft.x.roundToInt(), topLeft.y.roundToInt()), IntSize(g.stickWidth.roundToInt(), g.stickHeight.roundToInt()))
        return
    }
    val belly = frame in 4..12
    val w = g.stickWidth
    val h = g.stickHeight
    drawRoundRect(if (belly) YutPalette.stickBelly else YutPalette.stickBack, topLeft, Size(w, h), CornerRadius(h / 2))
    drawRoundRect(Color.Black.copy(alpha = 0.3f), topLeft, Size(w, h), CornerRadius(h / 2), style = Stroke(1f * density))
    val cy = topLeft.y + h / 2
    if (!belly) {
        val arm = h * 0.2f
        for (k in -1..1) {
            val cx = topLeft.x + w / 2 + k * w * 0.24f
            drawLine(YutPalette.burn, Offset(cx - arm, cy - arm), Offset(cx + arm, cy + arm), strokeWidth = h * 0.12f, cap = StrokeCap.Round)
            drawLine(YutPalette.burn, Offset(cx - arm, cy + arm), Offset(cx + arm, cy - arm), strokeWidth = h * 0.12f, cap = StrokeCap.Round)
        }
    } else if (i == YutThrowMotion.backStick) {
        val layout = measurer.measure("빽", TextStyle(fontSize = (h * 0.55f / density / fontScale).sp, fontWeight = FontWeight.Black, color = YutPalette.burn))
        drawText(layout, topLeft = Offset(topLeft.x + w / 2 - layout.size.width / 2f, cy - layout.size.height / 2f))
    }
}

/** 아잉이 한 마리(그림이 없을 때 — 동그란 몸 · 눈 둘 · 볼). */
private fun DrawScope.drawBlob(center: Offset, size: Float, color: Color) {
    drawOval(color, Offset(center.x - size * 0.45f, center.y - size / 2), Size(size * 0.9f, size))
    val eye = Color(0xFF262626)
    val ey = center.y - size * 0.12f
    val ex = size * 0.155f
    drawCircle(eye, size * 0.065f, Offset(center.x - ex, ey))
    drawCircle(eye, size * 0.065f, Offset(center.x + ex, ey))
    val cheek = Color(0xFFFF8FB3)
    val cy = center.y + size * 0.08f
    val cx = size * 0.27f
    drawOval(cheek, Offset(center.x - cx - size * 0.09f, cy - size * 0.05f), Size(size * 0.18f, size * 0.1f))
    drawOval(cheek, Offset(center.x + cx - size * 0.09f, cy - size * 0.05f), Size(size * 0.18f, size * 0.1f))
}
