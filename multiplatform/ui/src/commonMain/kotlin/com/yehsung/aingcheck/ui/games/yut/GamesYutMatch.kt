// 원본: Sources/CheckMobileKit/Games/GamesYutMatch.swift · Sources/CheckCore/GamesYutBoard.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
//
// 아잉 윷놀이 판 화면 — 새 디자인(대표 확정 #d_GyLV4nDDYMBE ① ~ ⑥). 위에서부터: 말 자리 카드(편마다 · 기다림 / 판 위 / 남) →
// 원목 말판(던지기 · 말 옮기기 · 업기 · 잡기) → 던진 결과 줄 → [윷 던지기] → (온라인: 반응 · 돌아왔어요) → 나가기. 끝 = 말판 위 결과 카드 + 아래 두 단추.
// 말 옮기기는 두 번 누른다: 빛나는 말을 누르면 갈 길(점선)과 도착 고리가 보이고, 고리나 그 말을 한 번 더 누르면 간다(대기 말은 자리 카드에서 빛난다).
// 움직임 계산은 코어 [YutEvent] · [YutMotionMove] · [YutThrowMotion](아이폰 · 맥과 같은 수). 두 모드는 색만 다르다(#r_HxsSbcUerv2o).
// 그림은 서버에서 받은 것([YutTugSprites]), 없으면 벡터.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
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
import com.yehsung.aingcheck.core.rules.yut.YutStack
import com.yehsung.aingcheck.core.rules.yut.YutTapRule
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.rules.yut.YutThrowMotion
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yut.YutTable
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.core.wire.games.YutWire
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
    const val CONFIRM: String = "yut.confirm"
    const val LEAVE_MATCH: String = "yut.leaveMatch"
    const val COME_BACK: String = "yut.comeBack"
    const val BACK_TO_LOBBY: String = "yut.backToLobby"
    const val AGAIN: String = "yut.again"
    const val RESULT: String = "yut.result"
    fun join(roomID: String): String = "yut.join.$roomID"
    fun decline(roomID: String): String = "yut.decline.$roomID"
    fun invite(userID: String): String = "yut.invite.$userID"
    fun pending(index: Int): String = "yut.pending.$index"
    fun token(side: Int, pos: Int): String = "yut.token.$side.$pos"
    fun react(key: String): String = "yut.react.$key"
}

/** 말판 · 말 색(아이폰 `GamesYutPalette` 와 같은 값 — 원목 판 위라 두 모드가 같다). */
internal object YutPalette {
    val woodLight = Color(0xFFCC9961)
    val woodDark = Color(0xFF9E6B3D)
    val burn = Color(0xFF4D2E1A)
    val me = Color(0xFFBAA3FF)
    val opponent = Color(0xFFFFA866)
    val path = Color(0xFFFAF5FF)
    val glow = Color(0xFFDBCCFF)
    val capture = Color(0xFFE04D57)
    val bubble = Color(0xFF7D63DB)
    val badgeInk = Color(0xFF2E2442)
    val stickBelly = Color(0xFFEDD19E)
    val stickBack = Color(0xFFB37A47)

    fun side(side: Int, mine: Int?): Color = if (side == (mine ?: 0)) me else opponent
}

/** 시험 · 캡처 전용: 움직임 한 장면을 멈춰 그린다. */
data class YutFrozenScene(val event: YutEvent?, val elapsed: Double, val picksFirst: Boolean = false)

/** 윷놀이 판 화면(새 디자인). 말판 한 변은 화면 폭(최대 520). */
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
    var chosen by remember(table.matchID) { mutableStateOf<YutThrow?>(null) }
    var picked by remember(table.matchID) { mutableStateOf<YutMove?>(null) }
    var note by remember(table.matchID) { mutableStateOf<String?>(null) }
    var confirmingLeave by remember { mutableStateOf(false) }
    var event by remember(table.matchID) { mutableStateOf<YutEvent?>(null) }
    var eventToken by remember { mutableIntStateOf(0) }
    var elapsedLive by remember { mutableDoubleStateOf(0.0) }
    var lastGame by remember(table.matchID) { mutableStateOf(game) }

    // 판 앞뒤를 견줘 움직임을 만든다(던짐 · 옮김 · 잡기 · 업기).
    LaunchedEffect(game) {
        val before = lastGame
        lastGame = game
        if (game.turnSeat != before.turnSeat || game.phase != before.phase) picked = null
        val found = YutEvent.diff(before, game) ?: return@LaunchedEffect
        event = found
        eventToken += 1
        if (found is YutEvent.Moved && found.move.side == (mySide ?: -1)) {
            note = if (found.move.captured.isNotEmpty()) YutNoticeText.captureAgain else if (found.move.stackedCount != null) YutNoticeText.stacked else null
        } else if (found is YutEvent.Thrown) {
            note = null
        }
    }
    LaunchedEffect(eventToken) {
        val current = event ?: return@LaunchedEffect
        val start = withFrameNanos { it }
        while (true) {
            val now = withFrameNanos { it }
            elapsedLive = (now - start) / 1e9
            if (elapsedLive >= current.duration) break
        }
        event = null
    }
    LaunchedEffect(frozen) { if (frozen?.picksFirst == true) picked = null }

    val shownEvent = frozen?.event ?: event
    val elapsed = frozen?.elapsed ?: elapsedLive
    val throwing = shownEvent is YutEvent.Thrown && elapsed < YutThrowMotion.landed

    val usable = table.legal.map { it.result }
    val selected = chosen?.takeIf { it in usable } ?: game.pending.firstOrNull { it in usable }
    val moves = if (selected != null && table.isMyTurn && game.phase == YutPhase.moving) table.legal.filter { it.result == selected } else emptyList()
    fun fromPosition(move: YutMove): Int = game.pieces.getOrNull(game.turnSide)?.getOrNull(move.piece)?.pos ?: YutBoard.home
    fun prevOf(move: YutMove): Int = game.pieces.getOrNull(game.turnSide)?.getOrNull(move.piece)?.prev ?: -1
    val shownPicked = picked ?: if (frozen?.picksFirst == true) moves.firstOrNull() else null
    val glowing = if (throwing || table.isFinished) emptySet() else moves.map(::fromPosition).filter(YutBoard::isOnBoard).toSet()
    val enterMove = moves.firstOrNull { fromPosition(it) == YutBoard.home }
    fun confirm() {
        val move = picked ?: return
        picked = null
        yut.scope.launch { yut.choose(move) }
    }
    // 누르기 규칙(YutTapRule — 한 번 / 두 번 누르기는 그 한 곳에서 정한다).
    fun handle(outcome: YutTapRule.Outcome) {
        when (outcome) {
            is YutTapRule.Outcome.Show -> picked = outcome.move
            is YutTapRule.Outcome.Move -> {
                picked = outcome.move
                confirm()
            }
        }
    }
    fun tapStack(stack: YutStack) {
        if (stack.side != game.turnSide) return
        val move = moves.firstOrNull { fromPosition(it) == stack.pos } ?: return
        handle(YutTapRule.tap(move, picked))
    }
    fun tapWaiting() {
        val move = enterMove ?: return
        handle(YutTapRule.tap(move, picked))
    }

    BoxWithConstraints(modifier) {
        val boardSide = minOf(maxWidth - AingDimens.sideMargin * 2, 520.dp)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 6.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            YutSeatCards(table, art, canEnter = enterMove != null && !throwing, onTapWaiting = ::tapWaiting)
            Box(Modifier.padding(vertical = 4.dp)) {
                YutBoardView(
                    game, mySide, boardSide, art, glowing, shownPicked, shownPicked?.let(::fromPosition), shownPicked?.let(::prevOf),
                    shownEvent, elapsed, onTapStack = ::tapStack, onConfirm = ::confirm,
                )
                if (table.isFinished) Box(Modifier.size(boardSide), contentAlignment = Alignment.Center) { YutResultCard(table) }
            }
            YutResultLine(yut, table, selected, throwing, line = yutLine(table, selected, shownPicked != null, throwing, note)) { t ->
                chosen = t
                picked = null
            }
            if (table.isFinished) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    AingButton(
                        YutNoticeText.backToLobby, { yut.backToLobby() }, Modifier.weight(1f).testTag(YutTags.BACK_TO_LOBBY),
                        kind = ButtonKind.Secondary, size = ButtonSize.Lg, fillsWidth = true,
                    )
                    if (table.isPractice) {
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
                    enabled = table.isMyTurn && game.phase == YutPhase.throwing && !yut.isWorking && !throwing,
                )
                if (!table.isPractice) YutOnlineRow(yut, table)
                TextButton(
                    onClick = { if (table.isPractice) yut.leavePractice() else confirmingLeave = true },
                    modifier = Modifier.testTag(YutTags.LEAVE_MATCH),
                ) { Text(YutNoticeText.leaveGame, style = TextStyle(fontSize = 15.sp), color = colors.label2) }
            }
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

private fun yutLine(table: YutTable, selected: YutThrow?, hasPick: Boolean, throwing: Boolean, note: String?): String {
    if (throwing) return YutNoticeText.throwing
    if (table.isFinished) return YutNoticeText.turnLine(table)
    if (table.isMyTurn) {
        if (table.game.phase == YutPhase.moving && selected != null) return if (hasPick) YutNoticeText.confirmMove else YutNoticeText.pickPiece(selected)
        if (note != null) return note
    }
    return YutNoticeText.turnLine(table)
}

// MARK: - 말 자리 카드

@Composable
private fun YutSeatCards(table: YutTable, art: YutTugSprites, canEnter: Boolean, onTapWaiting: () -> Unit) {
    val sides = (0 until table.game.setup.sides).toList()
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (row in sides.chunked(2)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (side in row) YutSeatCard(table, side, art, canEnter, onTapWaiting, Modifier.weight(1f))
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun YutSeatCard(table: YutTable, side: Int, art: YutTugSprites, canEnterNow: Boolean, onTapWaiting: () -> Unit, modifier: Modifier) {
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
    Column(
        modifier.background(colors.surface, shape)
            .border(if (isTurn) 2.dp else 1.dp, if (isTurn) sideColor else colors.label.copy(alpha = 0.06f), shape)
            .padding(10.dp).semantics(mergeDescendants = true) { },
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                name, style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = colors.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false),
            )
            if (away) Text("자리 비움", style = TextStyle(fontSize = 12.sp), color = colors.pending)
            Spacer(Modifier.weight(1f))
            if (isTurn) {
                Text(
                    if (table.isMyTurn) YutNoticeText.myTurnTag else YutNoticeText.turnTag,
                    style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold), color = colors.onAccentFill,
                    modifier = Modifier.background(colors.accentFill, RoundedCornerShape(50)).padding(horizontal = 7.dp, vertical = 2.dp),
                )
            }
        }
        Row(Modifier.height(28.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            home.forEachIndexed { i, _ ->
                YutPieceIcon(
                    mine, art, 26.dp, glowing = canEnter,
                    modifier = if (canEnter) Modifier.clickable(role = Role.Button) { onTapWaiting() }.then(if (i == 0) Modifier.testTag(YutTags.ENTER) else Modifier) else Modifier,
                )
            }
            for ((_, js) in onBoard) {
                Box(
                    if (js.size > 1) Modifier.border(1.5.dp, sideColor, RoundedCornerShape(50)).padding(horizontal = 3.dp) else Modifier,
                ) {
                    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) { js.forEach { _ -> YutPieceIcon(mine, art, 26.dp, modifier = Modifier.alpha(0.35f)) } }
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
        Text(
            YutNoticeText.seatCounts(home.size, pieces.count { it.isOnBoard }, out.size),
            style = TextStyle(fontSize = 12.sp, fontFeatureSettings = TNUM), color = colors.label2, maxLines = 1,
        )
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
private fun YutResultLine(yut: YutStore, table: YutTable, selected: YutThrow?, throwing: Boolean, line: String, onChoose: (YutThrow) -> Unit) {
    val colors = AingTheme.colors
    val game = table.game
    Row(
        Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(YutNoticeText.lastThrowLabel, style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold), color = colors.label3Text)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (!throwing) {
                    game.pending.forEachIndexed { index, t ->
                        val canUse = table.legal.any { it.result == t }
                        val isPicked = selected == t
                        Text(
                            t.label, style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.ExtraBold),
                            color = if (isPicked) colors.onAccentFill else colors.label,
                            modifier = Modifier.alpha(if (canUse) 1f else 0.4f).background(if (isPicked) colors.accentFill else colors.fill, RoundedCornerShape(50))
                                .clickable(enabled = canUse, role = Role.Button) { onChoose(t) }
                                .semantics { this.selected = isPicked }.padding(horizontal = 11.dp, vertical = 4.dp).testTag(YutTags.pending(index)),
                        )
                    }
                }
                Text(line, style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 2)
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
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        val mine = table.mySeat
        if (mine != null && table.isAway(mine)) {
            AingButton(YutNoticeText.comeBack, { yut.scope.launch { yut.comeBack() } }, Modifier.testTag(YutTags.COME_BACK), kind = ButtonKind.Primary, size = ButtonSize.Sm)
        }
        Spacer(Modifier.weight(1f))
        YutWire.reactionKeys.take(4).zip(listOf("😄", "❤️", "😢", "😠")).forEach { (key, face) ->
            Box(
                Modifier.size(40.dp).clickable(role = Role.Button) { yut.scope.launch { yut.react(key) } }
                    .semantics { contentDescription = "반응 $face" }.testTag(YutTags.react(key)),
                contentAlignment = Alignment.Center,
            ) { Text(face, fontSize = 22.sp) }
        }
        Spacer(Modifier.weight(1f))
    }
}

// MARK: - 결과 카드(말판 위)

@Composable
private fun YutResultCard(table: YutTable) {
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
        Text(
            title, style = TextStyle(fontSize = 26.sp, fontWeight = FontWeight.ExtraBold), textAlign = TextAlign.Center,
            color = if (table.isVoid) colors.label else if (won) Color(if (colors.isDark) 0xFF6BD6A8 else 0xFF2FA97A) else Color(if (colors.isDark) 0xFFF08088 else 0xFFD9555D),
        )
        reason?.let { Text(it, style = TextStyle(fontSize = 13.sp), color = colors.label2, textAlign = TextAlign.Center) }
    }
}

// MARK: - 말판

/** 말판 — 한 변 [side]. 판 위 말 · 고른 말의 길 · 윷 던지기 · 결과 글 · 말풍선. 말을 누르면 [onTapStack], 도착 고리를 누르면 [onConfirm]. */
@Composable
private fun YutBoardView(
    game: YutGameState,
    mySide: Int?,
    side: androidx.compose.ui.unit.Dp,
    art: YutTugSprites,
    glowing: Set<Int>,
    picked: YutMove?,
    pickedFrom: Int?,
    pickedPrev: Int?,
    event: YutEvent?,
    elapsed: Double,
    onTapStack: (YutStack) -> Unit,
    onConfirm: () -> Unit,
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
    val route: List<Int>? = if (picked != null && pickedFrom != null) listOf(pickedFrom) + YutBoard.path(pickedFrom, pickedPrev ?: -1, picked.result) else null
    fun px(dp: Float) = with(density) { dp.dp.toPx() }
    fun toDp(p: Float) = with(density) { p.toDp() }

    Box(Modifier.size(side).testTag(YutTags.BOARD)) {
        Canvas(Modifier.size(side)) {
            drawBoard(art[YutTugArtKind.yutBoard], g)
            if (route != null) drawRoute(route, g)
            for (st in stacks) {
                val foot = g.point(st.pos)
                val glow = st.pos in glowing && mine(st.side)
                val c = g.pieceCenter(foot)
                if (glow) drawOval(YutPalette.glow.copy(alpha = 0.55f), Offset(foot.first - g.pieceWidth * 0.55f, foot.second - g.pieceWidth * 0.18f), Size(g.pieceWidth * 1.1f, g.pieceWidth * 0.4f))
                drawPieceWithShadow(art, mine(st.side), Offset(c.first, c.second), g, glow)
                if (st.pieces.size > 1) drawCountBadge(measurer, st.pieces.size, mine(st.side), Offset(c.first - g.pieceWidth / 2, c.second - g.pieceHeight / 2), g)
            }
            if (move != null) drawMoving(move, elapsed, art, g, ::mine, measurer)
            if (event is YutEvent.Thrown) drawSticks(event.result, elapsed, art, g, measurer)
        }
        // 누르기 · 읽는 말 — 빛나는 묶음 · 도착 고리(그림 위 투명 칸).
        for (st in stacks) {
            val c = g.pieceCenter(g.point(st.pos))
            val glow = st.pos in glowing && mine(st.side)
            Box(
                Modifier.centerAt(c.first, c.second).size(toDp(g.pieceWidth * 1.1f), toDp(g.pieceHeight * 1.05f))
                    .then(if (glow) Modifier.clickable(role = Role.Button) { onTapStack(st) } else Modifier)
                    .semantics { contentDescription = "${if (mine(st.side)) YutNoticeText.me else "상대"} 말 ${st.pieces.size}개" }
                    .testTag(YutTags.token(st.side, st.pos)),
            )
        }
        if (picked != null && route != null) {
            val dest = g.point(picked.to)
            Box(
                Modifier.centerAt(dest.first, dest.second).size(toDp(g.pieceWidth * 1.15f)).clickable(role = Role.Button) { onConfirm() }
                    .semantics { contentDescription = YutNoticeText.confirmMove }.testTag(YutTags.CONFIRM),
            )
            if (picked.captures.isNotEmpty()) {
                Text(
                    YutNoticeText.canCapture, style = TextStyle(fontSize = max(11f, toDp(sidePx * 0.032f).value).sp, fontWeight = FontWeight.ExtraBold), color = Color.White,
                    modifier = Modifier.centerAt(dest.first, dest.second + g.pieceWidth * 0.85f).background(YutPalette.capture, RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 3.dp),
                )
            }
        }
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
    @Suppress("UNUSED_VARIABLE") val unused = ::px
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

private fun DrawScope.drawRoute(stops: List<Int>, g: YutGeometry) {
    val s = size.width
    val pts = stops.map { g.point(it).let { p -> Offset(p.first, p.second) } }
    val path = Path().apply {
        moveTo(pts[0].x, pts[0].y)
        for (q in pts.drop(1)) lineTo(q.x, q.y)
    }
    drawPath(path, Color.Black.copy(alpha = 0.25f), style = Stroke(max(3f, s * 0.008f) + 2f, cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(s * 0.012f, s * 0.02f))))
    drawPath(path, YutPalette.path.copy(alpha = 0.95f), style = Stroke(max(3f, s * 0.008f), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(s * 0.012f, s * 0.02f))))
    for (q in pts.drop(1).dropLast(1)) drawCircle(YutPalette.path, s * 0.011f, q)
    val dest = pts.last()
    val r = g.pieceWidth * 1.15f / 2
    drawCircle(YutPalette.glow.copy(alpha = 0.25f), r, dest)
    drawCircle(YutPalette.path, r - max(3f, s * 0.009f) / 2, dest, style = Stroke(max(3f, s * 0.009f), pathEffect = PathEffect.dashPathEffect(floatArrayOf(s * 0.016f, s * 0.01f))))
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
        drawCircle(YutPalette.glow.copy(alpha = 0.35f), g.pieceWidth * 0.78f, center)
        drawCircle(YutPalette.glow.copy(alpha = 0.35f), g.pieceWidth * 0.64f, center)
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
        val f = move.foot(elapsed, g)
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
