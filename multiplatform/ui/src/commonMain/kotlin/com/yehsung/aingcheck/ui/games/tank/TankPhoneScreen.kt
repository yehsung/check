// 원본: Sources/CheckMobileKit/Games/GamesTankStage.swift(판 · 띠 · 시작/결과 카드 · 조작 띠) · GamesMiniGameScreen.swift(머리 줄 · 정지 · 순위 — 아잉 탱크 갈래)
//   @ ios-tank-1206 a81c8074 · 설계서 tank/SPEC-v0.1.md §6 · §7.2~7.3 · §8.1~8.4 · v2/SPEC-v0.2-DELTA.md
//   **글 · 배치 기준은 아이폰**(12-08 — 두 폰이 갈리던 시작 카드 단추 · 정지 카드 · 막대 색 · 상태 칸 · 아래 순위를 아이폰 쪽으로 맞췄다).
//
// 아잉 탱크 폰 화면(안드로이드 혼자 판). 아이폰 미니게임 화면과 같은 차례:
//   머리 [‹ · 아잉 탱크 · ⏸(아이콘만 — 접근성 이름 '일시정지' · 판이 돌 때 · 3-2-1 동안)] · 머리 줄(🏆 최고 '13번째 판 · 1:23.4' · 오늘 N위 / 오늘 기록 없음) ·
//   캔버스(292:302 — 위 띠 · 판 · 아래 띠, 둘레 14 · 옅은 선) · 조작 띠(캔버스 밖 아래 132 판: 이동 막대 104 · 지뢰 56 · 겨눔 막대 104) ·
//   그 아래 스크롤 = **오늘 순위 [오늘 | 역대]**(서버 minigame_board 'tank' — [TankBoardModel]).
// 시작 · 결과 카드는 판 위 논리 232×158(아이폰 `GamesTankCardLayout` 표) · 정지는 공용 정지 화면(판을 가리는 스크림 + 카드 / 3-2-1).
// 상금 줄 · 정족수 줄은 없다(§8.4). 어두운 · 밝은 모드는 색 · 질감만 다르고 요소 · 위치 · 순서 · 글은 같다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.tank.TankBoardGeometry
import com.yehsung.aingcheck.core.rules.minigame.tank.TankResultText
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.MobileLoadKnowledge
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.core.stores.tank.TankBoardModel
import com.yehsung.aingcheck.core.stores.tank.TankBoardText
import com.yehsung.aingcheck.core.stores.tank.TankHaptic
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.ui.games.minigame.GamesMiniGamePauseOverlay
import com.yehsung.aingcheck.ui.games.minigame.MiniGameRankRow
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.games.minigame.kit.ChampionRow
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesBoardScopePicker
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InlineNotice
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadingRow
import com.yehsung.aingcheck.ui.games.minigame.kit.NoticeKind
import com.yehsung.aingcheck.ui.games.minigame.kit.RankBadge
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionTrailing
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.hypot
import kotlin.math.roundToInt

/** 시험 · 도구가 찾는 꼬리표. */
object TankTags {
    const val SCREEN = "tank.screen"
    const val HEADER = "tank.header"
    const val CANVAS = "tank.canvas"
    const val PAUSE = "tank.pause"
    const val START_CARD = "tank.startCard"
    const val CARD_SCOPE = "tank.startCard.scope"
    const val RESULT_CARD = "tank.resultCard"
    const val PAUSE_CARD = "tank.pauseCard"
    const val COUNTDOWN = "tank.countdown"
    const val FROM_START = "tank.fromStart"
    const val FROM_CHECKPOINT = "tank.fromCheckpoint"
    const val RESUME = "tank.resume"
    const val QUIT = "tank.quit"
    const val CONTROLS = "tank.controls"
    const val MOVE_STICK = "tank.moveStick"
    const val AIM_STICK = "tank.aimStick"
    const val MINE = "tank.mine"
    const val RECORDS = "tank.records"
    const val CARD = "games.hub.tank"
}

/** 화면 치수(§2.2 · §7.2 — 아이폰 `GamesTankControlLayout` · `GamesTankCardLayout`). */
object TankLayout {
    val sideMargin = 16.dp
    val canvasRadius = 14.dp
    val controlsHeight = 132.dp
    val stick = 104.dp
    val knob = 40.dp
    val mine = 56.dp

    /** 시작 · 결과 카드(논리 292×302 좌표 — 아이폰 `GamesTankCardLayout` 과 같은 수). */
    const val CARD_W = 232f
    const val CARD_H = 158f
    const val CARD_SIDE = 16f
    const val CARD_BOTTOM = 14f
    const val CARD_BUTTON_H = 32f
    const val CARD_BUTTON_GAP = 8f
    val cardX: Float get() = ((TankCanvasGeometry.LOGICAL_W - CARD_W) / 2).roundToInt().toFloat()
    val cardY: Float get() = (TankBoardGeometry.originY.toFloat() + (TankBoardGeometry.boardHeight.toFloat() - CARD_H) / 2).roundToInt().toFloat()
}

/**
 * 아잉 탱크 화면 하나. [frameLoop] 거짓 = 프레임 시계를 돌리지 않는다(스냅숏 — 시험이 판을 직접 민다).
 * [board] = 서버 순위(null 이면 빈 받기 — 시험 · 미리 보기). [myUserID] = 내 행 강조 · 머리 줄 등수. [isPublic] 거짓이면 공개 꺼짐 안내.
 */
@Composable
fun TankPhoneScreen(
    model: TankPlayModel,
    art: TankArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    frameLoop: Boolean = true,
    board: TankBoardModel? = null,
    myUserID: String? = null,
    isPublic: Boolean = true,
) {
    LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    LaunchedEffect(model) { model.refreshAccount() }
    val ranks = board ?: remember { TankBoardModel(fetchToday = { emptyList() }, fetchWinner = { null }, fetchAllTime = { emptyList() }) }
    LaunchedEffect(ranks) { ranks.loadToday() }
    val phase = model.phase
    if (frameLoop) TankFrameLoop(model, phase == TankPlayModel.Phase.playing || phase == TankPlayModel.Phase.countdown)
    TankHaptics(model)
    val colors = AingTheme.colors
    val palette = remember(colors.isDark, colors.accent, colors.working) { TankPalette(colors.isDark, colors.accent, colors.working) }
    Column(modifier.fillMaxSize().background(colors.background).testTag(TankTags.SCREEN)) {
        // [일시정지]: 판이 도는 중과 3-2-1 동안(3-2-1 중에 누르면 다시 멈춘다). 정지 카드가 떠 있으면 뺀다 — 카드에 [이어하기] 가 있다(아이폰과 같다).
        val showsPause = phase == TankPlayModel.Phase.playing || phase == TankPlayModel.Phase.countdown
        GamesHeaderBar(
            TankPhoneText.title,
            onBack = {
                model.quit()
                onBack()
            },
            // 아이폰 툴바처럼 **아이콘만**(12-08 — 전에는 '⏸ 일시정지' 알약). 이름은 보이스오버 · 톡백용으로 남긴다.
            trailing = if (!showsPause) null else ({
                Box(
                    Modifier.size(AingDimens.minimumTarget).testTag(TankTags.PAUSE)
                        .clickable(role = Role.Button) { model.togglePause() }
                        .semantics { contentDescription = TankPhoneText.pause },
                    contentAlignment = Alignment.Center,
                ) { AingIcon(AppIcon.PauseFill, contentDescription = null, size = 24.dp, tint = colors.accent) }
            }),
        )
        BoxWithConstraints(Modifier.fillMaxSize().padding(horizontal = TankLayout.sideMargin)) {
            // 캔버스는 **폭이 정한다**(좌우 16 여백 안 폭 × 302/292 — 아이폰 미니게임 화면과 같다).
            val width = maxWidth
            Column(Modifier.fillMaxSize().padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
                TankHeaderLine(model, ranks, myUserID)
                TankBoard(model, art, palette, Modifier.width(width).height(width * (TankCanvasGeometry.LOGICAL_H / TankCanvasGeometry.LOGICAL_W)))
                TankControls(model, palette, Modifier.width(width).height(TankLayout.controlsHeight))
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space6).testTag(TankTags.RECORDS)) {
                    if (!isPublic) InlineNotice(GamesMiniGameText.privateNotice, Modifier.padding(bottom = AingDimens.space2), NoticeKind.Info)
                    TankRankings(ranks, myUserID)
                }
            }
        }
    }
}

@Composable
private fun TankFrameLoop(model: TankPlayModel, running: Boolean) {
    LaunchedEffect(model, running) {
        if (!running) return@LaunchedEffect
        var last = -1L
        while (true) {
            withFrameNanos { now ->
                val dt = if (last < 0) 0.0 else (now - last) / 1_000_000_000.0
                last = now
                model.frame(dt)
            }
        }
    }
}

@Composable
private fun TankHaptics(model: TankPlayModel) {
    val haptics = LocalHapticFeedback.current
    val serial = model.hapticSerial
    LaunchedEffect(serial) {
        if (serial == 0L) return@LaunchedEffect
        when (model.haptic) {
            TankHaptic.fire, TankHaptic.hit -> haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            TankHaptic.clear, TankHaptic.over -> haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            null -> Unit
        }
    }
}

// MARK: 머리 줄(🏆 최고 · 오늘 등수 — 아이폰 `GamesMiniGameScreen.header`)

@Composable
private fun TankHeaderLine(model: TankPlayModel, ranks: TankBoardModel, myUserID: String?) {
    val colors = AingTheme.colors
    val best = maxOf(model.best, ranks.serverBest(myUserID))
    val rank = ranks.myRank(myUserID)
    val rankLine = ranks.rankLine(myUserID)
    Row(Modifier.fillMaxWidth().testTag(TankTags.HEADER), verticalAlignment = Alignment.CenterVertically) {
        // 트로피는 금(순위 메달 색).
        AingIcon(AppIcon.TrophyFill, contentDescription = null, size = 18.dp, tint = colors.gold)
        Spacer(Modifier.width(6.dp))
        Text(
            TankBoardText.bestLine(best), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM),
            color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
        )
        Spacer(Modifier.width(10.dp))
        // 오늘 순위 한 줄. 순위표를 모르면(불러오는 중 · 실패) 그리지 않는다 — 실패는 아래 순위 카드가 말한다.
        if (rank != null) {
            Row(
                Modifier.semantics(mergeDescendants = true) { contentDescription = rankLine ?: "오늘 ${rank}위" },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("오늘", style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                RankBadge(rank)
            }
        } else if (rankLine != null) {
            Text(rankLine, style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = TNUM), color = colors.label2)
        }
    }
}

// MARK: 판(캔버스 + 얹는 카드)

@Composable
private fun TankBoard(model: TankPlayModel, art: TankArt, palette: TankPalette, modifier: Modifier) {
    val colors = AingTheme.colors
    val measurer = rememberTextMeasurer()
    val font = canvasFont()
    val phase = model.phase
    val shape = RoundedCornerShape(TankLayout.canvasRadius)
    BoxWithConstraints(
        modifier.clip(shape).border(1.dp, colors.separator, shape)
            .testTag(TankTags.CANVAS)
            .pointerInput(model) {
                // 판을 톡 = 시작 · 다시(단추 밖 톡 = 기본 이어하기 · 놀이 중에는 아무것도 안 함 — §7.2). 카드 단추는 자기 누름을 먼저 먹는다.
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = true)
                    model.tapBoard()
                }
            }
            .semantics { contentDescription = TankPhoneText.controlsHint },
    ) {
        val k = maxWidth / TankCanvasGeometry.LOGICAL_W
        Canvas(Modifier.fillMaxSize()) {
            model.revision
            art.installedCount
            TankPainter(model.screen, palette, { art[it] }, measurer, font).draw(this)
        }
        when (phase) {
            TankPlayModel.Phase.ready -> TankCard(model, palette, k, result = false)
            TankPlayModel.Phase.result -> TankCard(model, palette, k, result = true)
            TankPlayModel.Phase.paused -> Box(Modifier.fillMaxSize().testTag(TankTags.PAUSE_CARD)) {
                GamesMiniGamePauseOverlay(
                    TankPhoneText.pauseSubtitle, MiniGamePauseState.Paused, onResume = { model.resume() }, onQuit = { model.quit() },
                    resumeTag = TankTags.RESUME, quitTag = TankTags.QUIT,
                )
            }
            TankPlayModel.Phase.countdown -> Box(Modifier.fillMaxSize().testTag(TankTags.COUNTDOWN)) {
                GamesMiniGamePauseOverlay(
                    TankPhoneText.pauseSubtitle, MiniGamePauseState.Resuming(ceil(model.countdownLeft).toInt().coerceIn(1, 3)),
                    onResume = { model.resume() }, onQuit = { model.quit() }, resumeTag = TankTags.RESUME, quitTag = TankTags.QUIT,
                )
            }
            TankPlayModel.Phase.playing -> Unit
        }
    }
}

/** 논리 pt → 글자 크기(판과 같이 커지고 시스템 글자 배율은 따르지 않는다 — 아이폰 캔버스 글자와 같은 뜻). */
@Composable
private fun logicalSp(pt: Float, k: Dp): TextUnit = with(LocalDensity.current) { (k * pt).toSp() }

/**
 * 시작 · 결과 카드(아이폰 `GamesTankLogicalBoard.card` — 논리 232×158 · 둥글기 16): 아이콘 원 · 제목 · 부제 · 아래 단추 칸.
 * 단추 하나 = '톡 해서 시작' / '톡 해서 다시'(열린 자리 없음) · 둘 = [처음부터] [N번째 판부터](둘째가 기본).
 */
@Composable
private fun TankCard(model: TankPlayModel, palette: TankPalette, k: Dp, result: Boolean) {
    val score = model.screen.engine.score
    val bestAtStart = model.screen.bestAtStart
    val open = TankStartChoice.checkpoint(model.checkpoint)
    val title = if (result) TankResultText.title(score) else TankPhoneText.title
    // 〔판 15 · 게임 스위치〕 쉬는 중이면 카드 단추 없이 안내 한 줄(돌던 판은 끝까지 — 카드는 판 밖에서만 뜬다).
    val newRoundsOff = com.yehsung.aingcheck.ui.games.LocalGamesNewRoundsOff.current
    val subtitle = when {
        newRoundsOff -> com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText.off
        result -> TankResultText.subtitle(score, bestAtStart)
        else -> TankPhoneText.howToPlay
    }
    val record = !newRoundsOff && result && TankResultText.isRecord(score, bestAtStart)
    val two = open > 1
    val iconTint = palette.accent
    val shape = RoundedCornerShape(k * 16f)
    Box(
        Modifier.offset(k * TankLayout.cardX, k * TankLayout.cardY).size(k * TankLayout.CARD_W, k * TankLayout.CARD_H)
            .clip(shape).background(palette.card, shape).border(1.dp, palette.accent.copy(alpha = 0.45f), shape)
            .testTag(if (result) TankTags.RESULT_CARD else TankTags.START_CARD),
    ) {
        Column(
            Modifier.fillMaxWidth().padding(top = k * 12f, start = k * TankLayout.CARD_SIDE, end = k * TankLayout.CARD_SIDE),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(k * 5f),
        ) {
            Box(Modifier.size(k * 28f).background(iconTint.copy(alpha = 0.16f), CircleShape), contentAlignment = Alignment.Center) {
                when {
                    result -> AingIcon(AppIcon.SportsScore, contentDescription = null, size = k * 14f, tint = iconTint)
                    // 시작 카드는 아이폰과 같은 겨눔 고리(SF 'scope') — 전에는 Material 'target'(겹 고리 과녁)이었다(12-08).
                    else -> TankScopeGlyph(k * 14f, iconTint, Modifier.testTag(TankTags.CARD_SCOPE))
                }
            }
            Text(
                title, style = MaterialTheme.typography.titleLarge.copy(fontSize = logicalSp(if (result) 20f else 17f, k), fontWeight = FontWeight.ExtraBold),
                color = palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
            )
            Text(
                subtitle,
                style = MaterialTheme.typography.bodySmall.copy(fontSize = logicalSp(10.5f, k), fontWeight = if (record) FontWeight.Bold else FontWeight.Normal),
                color = if (record) palette.good else palette.subtext,
                maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
            )
        }
        if (!newRoundsOff) Row(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                .padding(start = k * TankLayout.CARD_SIDE, end = k * TankLayout.CARD_SIDE, bottom = k * TankLayout.CARD_BOTTOM)
                .height(k * TankLayout.CARD_BUTTON_H),
            horizontalArrangement = Arrangement.spacedBy(k * TankLayout.CARD_BUTTON_GAP),
        ) {
            if (!two) {
                val label = if (result) TankPhoneText.againAction else TankPhoneText.startAction
                TankCardButton(label, TankTags.FROM_START, primary = true, palette, k, Modifier.weight(1f)) {
                    model.start(TankStartChoice.Button.FROM_START)
                }
            } else {
                TankCardButton(TankStartChoice.fromStartTitle, TankTags.FROM_START, primary = false, palette, k, Modifier.weight(1f)) {
                    model.start(TankStartChoice.Button.FROM_START)
                }
                TankCardButton(TankStartChoice.checkpointTitle(open), TankTags.FROM_CHECKPOINT, primary = true, palette, k, Modifier.weight(1f)) {
                    model.start(TankStartChoice.Button.FROM_CHECKPOINT)
                }
            }
        }
    }
}

/** 카드 단추(캡슐 — 기본 = 채움 강조 · 둘째 = 옅은 강조). */
@Composable
private fun TankCardButton(
    label: String,
    tag: String,
    primary: Boolean,
    palette: TankPalette,
    k: Dp,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val tint = palette.accent
    val filled = primary
    Box(
        modifier.fillMaxSize().clip(CircleShape)
            .background(if (filled) tint else tint.copy(alpha = 0.14f), CircleShape)
            .border(1.dp, tint.copy(alpha = 0.45f), CircleShape)
            .clickable(remember { MutableInteractionSource() }, indication = null, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label, style = MaterialTheme.typography.labelLarge.copy(fontSize = logicalSp(12f, k), fontWeight = FontWeight.SemiBold),
            color = if (filled) Color.White else tint, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}

// MARK: 조작 띠(§7.2 — 아이폰 `GamesTankControls`: 판 띠 위 이동 막대(보라) · 지뢰 단추(빨강) · 겨눔 막대(주황). 서로 다른 뷰의 제스처라 동시에 눌린다)

@Composable
private fun TankControls(model: TankPlayModel, palette: TankPalette, modifier: Modifier) {
    val usable = model.phase == TankPlayModel.Phase.playing
    // 3-2-1(이어하기 뒤) 동안 이동 막대는 엄지를 받는다 — 모델이 쥔 값만 적고 판이 다시 흐르는 첫 장에 건다(12-22 입력 연결 검토 android-v4:
    // 전에는 띠 덮개가 3-2-1 동안 올린 엄지를 먹어 떼고 다시 눌러야 갔다). 겨눔 · 지뢰는 판이 돌 때만.
    val moveTakesThumb = usable || model.phase == TankPlayModel.Phase.countdown
    // 정지 중(3-2-1 포함)에만 흐리다(아이폰 `isFrozen` → 0.35). 시작 · 결과 카드에서는 그대로 보이되 판을 켜지 않는다.
    val frozen = model.phase == TankPlayModel.Phase.paused || model.phase == TankPlayModel.Phase.countdown
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier.testTag(TankTags.CONTROLS)
            .then(if (frozen) Modifier.alpha(0.35f) else Modifier)
            .clip(shape).background(palette.panel, shape).border(1.dp, palette.panelStroke, shape)
            .padding(horizontal = 6.dp),
    ) {
        // 시작 · 결과 · 정지 중에는 띠가 죽어 있다(막대 · 단추로는 판을 켜지 않는다 — 판을 켜는 길은 판 톡 · 카드 단추).
        Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            TankBlockedWhen(!moveTakesThumb) {
                TankStick(
                    TankTags.MOVE_STICK, TankPhoneText.moveStick, TankColors.meHull, palette,
                    onMove = { dx, dy, r -> model.moveStick(dx, dy, r) }, onEnd = { _, _, _ -> model.moveStickEnd() },
                )
            }
            Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
            TankBlockedWhen(!usable) { TankMineButton(model, palette) }
            Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
            TankBlockedWhen(!usable) {
                TankStick(
                    TankTags.AIM_STICK, TankPhoneText.aimStick, TankColors.shellEn, palette,
                    onMove = { dx, dy, r -> model.aimStick(dx, dy, r) }, onEnd = { dx, dy, r -> model.aimStickEnd(dx, dy, r) },
                )
            }
        }
    }
}

/**
 * 조작 하나를 막는 덮개(혼자 판 · 1:1 같이 쓴다). [blocked] 면 그 조작 위에 누름을 먹는 투명 판을 얹는다 — 띠 전체가 아니라 조작마다 덮어,
 * 흐린 띠에서도 이동 막대만 손가락을 받게 할 수 있다(12-22 입력 연결 검토 F1). 덮개가 이미 쥔 손가락을 빼앗지는 않는다(Compose 는 누를 때만 맞힘을 고른다).
 */
@Composable
internal fun TankBlockedWhen(blocked: Boolean, content: @Composable () -> Unit) {
    Box(contentAlignment = Alignment.Center) {
        content()
        if (blocked) {
            Box(Modifier.matchParentSize().clearAndSetSemantics { }.pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() } })
        }
    }
}

/**
 * 막대 하나(104 — 칩 바탕 · 테두리 · 가운데 점선 원 · 손잡이 40 · 안 아래 이름). 가운데에서 민 거리(px)와 반지름(px)을 모델에 넘긴다.
 * 손잡이는 둥근 판 밖으로 안 나간다(반지름 − 18). 눌림은 접촉 하나에 묶는다(끝이 안 와도 다음 접촉은 새로 시작).
 * **한 막대에 손가락 둘 = 먼저 누른 손가락이 이긴다**(12-22 정함): 둘째 손가락은 무시한다 · 첫 손가락을 떼면 둘째가 남아 있어도 막대는 놓인다(멈춤) ·
 * 그 막대는 손가락이 모두 떨어진 뒤 다음 누름부터 다시 받는다(다른 막대 · 단추는 따로라 상관없다). 남은 손가락이 이어받지 않는 까닭: 뜻하지 않은
 * 쪽으로 갑자기 가는 것보다 서는 편이 안전하다.
 * 콜백은 늘 지금 것(rememberUpdatedState) — 손짓 고리는 처음 한 번만 서지만 화면이 넘긴 새 콜백으로 보낸다(12-22 입력 연결 검토 ⑤).
 */
@Composable
internal fun TankStick(
    tag: String,
    label: String,
    tint: Color,
    palette: TankPalette,
    onMove: (Double, Double, Double) -> Unit,
    onEnd: (Double, Double, Double) -> Unit,
) {
    var knob by remember { mutableStateOf<Offset?>(null) }
    val currentOnMove by rememberUpdatedState(onMove)
    val currentOnEnd by rememberUpdatedState(onEnd)
    Box(
        Modifier.size(TankLayout.stick).tankStickGestureExclusion().clip(CircleShape)
            .testTag(tag)
            .semantics { contentDescription = label }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val center = Offset(size.width / 2f, size.height / 2f)
                    val radius = size.width / 2.0
                    fun send(p: Offset, end: Boolean) {
                        var d = p - center
                        val len = hypot(d.x.toDouble(), d.y.toDouble())
                        if (len > radius) d = d * (radius / len).toFloat()
                        knob = if (end) null else d
                        if (end) currentOnEnd(d.x.toDouble(), d.y.toDouble(), radius) else currentOnMove(d.x.toDouble(), d.y.toDouble(), radius)
                    }
                    send(down.position, end = false)
                    down.consume()
                    var lastPos = down.position
                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                lastPos = change.position
                                break
                            }
                            lastPos = change.position
                            change.consume()
                            send(lastPos, end = false)
                        }
                    } finally {
                        send(lastPos, end = true)
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        val knobPx = with(LocalDensity.current) { TankLayout.knob.toPx() }
        val clampPx = with(LocalDensity.current) { (TankLayout.stick / 2 - 18.dp).toPx() }
        Canvas(Modifier.fillMaxSize()) {
            val r = size.minDimension / 2
            drawCircle(palette.chip, r)
            drawCircle(palette.chipStroke, r - 0.75.dp.toPx(), style = Stroke(1.5.dp.toPx()))
            drawCircle(palette.faint, size.minDimension * 0.20f, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx()))))
            val t = knob ?: Offset.Zero
            val len = hypot(t.x, t.y)
            val shown = if (len > clampPx && len > 0f) t * (clampPx / len) else t
            val c = center + shown
            drawCircle(tint.copy(alpha = if (knob == null) 0.75f else 0.95f), knobPx / 2, c)
            drawCircle(Color.White.copy(alpha = 0.5f), knobPx / 2 - 0.75.dp.toPx(), c, style = Stroke(1.5.dp.toPx()))
        }
        Text(
            label, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = palette.subtext,
            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 5.dp),
        )
    }
}

/** 지뢰 단추(56 — 빨강 원 · 크림 고리 · 가운데 점, 아래 '지뢰') — 누르는 순간(테트리스 firesOnTouchDown 꼴). */
@Composable
private fun TankMineButton(model: TankPlayModel, palette: TankPalette) {
    var pressed by remember { mutableStateOf(false) }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(
            Modifier.size(TankLayout.mine).scale(if (pressed) 0.94f else 1f).clip(CircleShape)
                .testTag(TankTags.MINE)
                .semantics {
                    contentDescription = TankPhoneText.mineButton
                    role = Role.Button
                    onClick { model.mineButton(); true }
                }
                .pointerInput(model) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        pressed = true
                        model.mineButton()
                        down.consume()
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) break
                            }
                        } finally {
                            pressed = false
                        }
                    }
                },
        ) {
            Canvas(Modifier.fillMaxSize()) {
                val r = size.minDimension / 2
                drawCircle(TankColors.mine.copy(alpha = if (pressed) 1f else 0.88f), r)
                drawCircle(TankColors.cream, r - 3.dp.toPx() - 1.5.dp.toPx(), style = Stroke(3.dp.toPx()))
                drawCircle(TankColors.cream, 5.dp.toPx())
            }
        }
        Text(TankPhoneText.mineButton, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = palette.subtext)
    }
}

// MARK: 아래 스크롤 — 오늘 순위 [오늘 | 역대](아이폰 `rankings` — 상금 · 정족수 줄 없음 §8.4)

@Composable
private fun TankRankings(ranks: TankBoardModel, myUserID: String?) {
    val colors = AingTheme.colors
    val scope = rememberCoroutineScope()
    val me = myUserID?.lowercase()
    val showsAllTime = ranks.scope == MiniGameBoardScope.allTime
    val state = ranks.board
    SectionHeader(
        ranks.scope.boardTitle,
        trailing = SectionTrailing.Custom { GamesBoardScopePicker(ranks.scope) { next -> scope.launch { ranks.select(next) } } },
        modifier = Modifier.padding(start = AingDimens.titleMargin - AingDimens.sideMargin, end = AingDimens.titleMargin - AingDimens.sideMargin, top = 4.dp, bottom = 8.dp),
    )
    // 어제 1등은 자기 그룹 — '오늘 순위' 첫 행처럼 읽히지 않게 떼어 둔다.
    if (!showsAllTime) state.yesterdayWinner?.let { winner ->
        ChampionRow(
            GamesMiniGameText.yesterdayChampion, winner.name, winner.center, TankBoardText.score(winner.score),
            if (winner.awarded) GamesMiniGameText.rubyPrizes[0] else null, Modifier.padding(bottom = 12.dp),
        )
    }
    if (showsAllTime) {
        InsetGroup {
            val entries = ranks.allTime
            if (entries.isEmpty()) {
                GroupRow(dividerInset = null) {
                    when {
                        ranks.allTimeShowsRetry -> LoadFailureRow(ranks.allTimeEmptyText, isRetrying = ranks.allTimeLoading) { scope.launch { ranks.loadAllTime() } }
                        !ranks.allTimeLoaded -> LoadingRow(ranks.allTimeEmptyText)
                        else -> Text(ranks.allTimeEmptyText, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    }
                }
            } else {
                entries.forEachIndexed { index, entry ->
                    MiniGameRankRow(
                        index + 1, entry.rankRowEntry, entry.userID.lowercase() == me, index == entries.size - 1, dateCaption = entry.dayCaption,
                        score = TankBoardText.score(entry.bestScore),
                    )
                }
            }
        }
        Column(
            Modifier.padding(start = AingDimens.titleMargin - AingDimens.sideMargin, top = AingDimens.space2),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(GamesMiniGameText.allTimeRuleCaption, style = rowSubtitleStyle(), color = colors.label2)
            Text(GamesMiniGameText.allTimeDayCaption, style = rowSubtitleStyle(), color = colors.label2)
        }
        return
    }
    InsetGroup {
        if (state.entries.isEmpty()) {
            GroupRow(dividerInset = null) {
                when (state.placeholder) {
                    MobileLoadKnowledge.Placeholder.failed ->
                        LoadFailureRow(GamesMiniGameText.failedCaption, isRetrying = state.loading) { scope.launch { ranks.loadToday() } }
                    MobileLoadKnowledge.Placeholder.loading -> LoadingRow(GamesMiniGameText.loadingCaption)
                    MobileLoadKnowledge.Placeholder.empty, MobileLoadKnowledge.Placeholder.rows ->
                        Text(GamesMiniGameText.emptyBoard, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                }
            }
        } else {
            state.entries.forEachIndexed { index, entry ->
                MiniGameRankRow(
                    index + 1, entry, entry.userID.lowercase() == me, index == state.entries.size - 1,
                    score = TankBoardText.score(entry.bestScore),
                )
            }
        }
    }
}

/** 게임 탭 카드 썸네일(60 · 둥글기 20% — 다른 카드와 같은 판). */
@Composable
fun TankTabThumbnail() {
    val dark = AingTheme.colors.isDark
    Box(Modifier.size(60.dp).clip(RoundedCornerShape(percent = 20)).clearAndSetSemantics { }) {
        Canvas(Modifier.fillMaxSize()) { drawTankThumbnail(dark) }
    }
}

/**
 * 시작 카드 겨눔 그림 — 아이폰 시작 카드의 SF Symbols 'scope'(고리 하나 + 고리를 가로질러 안팎으로 뻗는 십자 넷, 가운데는 빔)와 같은 꼴.
 * 앱 아이콘 집합(Material Symbols Rounded 177장)에 같은 그림이 없어(가장 가까운 'target' 은 겹 고리 과녁) 24 칸 격자에 선으로 그린다.
 */
@Composable
internal fun TankScopeGlyph(size: Dp, tint: Color, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        val u = this.size.minDimension / 24f
        val c = center
        val w = 2f * u
        drawCircle(tint, radius = 7.5f * u, center = c, style = Stroke(width = w))
        for ((dx, dy) in listOf(0f to -1f, 0f to 1f, -1f to 0f, 1f to 0f)) {
            drawLine(tint, Offset(c.x + dx * 3.5f * u, c.y + dy * 3.5f * u), Offset(c.x + dx * 11f * u, c.y + dy * 11f * u), strokeWidth = w, cap = StrokeCap.Round)
        }
    }
}
