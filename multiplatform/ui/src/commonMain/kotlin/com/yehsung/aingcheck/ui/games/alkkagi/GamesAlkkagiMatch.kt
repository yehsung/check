// 원본: Sources/CheckMobileKit/Games/GamesAlkkagiMatch.swift @ 928d5562(폰 1.0.18 — 판 · 연습 · 관전 · 결과 카드 · 배치 막대) — Android 판 8
package com.yehsung.aingcheck.ui.games.alkkagi

import com.yehsung.aingcheck.ui.games.GamesRematchBar
import com.yehsung.aingcheck.core.stores.games.rematching
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.alkkagi.AlkkagiGame
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiEndReason
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiMatch
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOutcome
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiWatchState
import com.yehsung.aingcheck.core.stores.alkkagi.GamesAlkkagiBoardModel
import com.yehsung.aingcheck.core.stores.alkkagi.endReason
import com.yehsung.aingcheck.core.stores.alkkagi.isFinished
import com.yehsung.aingcheck.core.stores.alkkagi.rules
import com.yehsung.aingcheck.core.wire.games.AlkkagiMatchPhase
import com.yehsung.aingcheck.core.wire.games.AlkkagiPeer
import com.yehsung.aingcheck.core.wire.games.AlkkagiPlayerWire
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.gomoku.GomokuBoardInk
import com.yehsung.aingcheck.ui.games.gomoku.BoardPortrait
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.PortraitSubject
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.StakeLine
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import com.yehsung.aingcheck.ui.games.GamesPlayerBand
import com.yehsung.aingcheck.ui.games.GamesPlayerBandMetrics
import com.yehsung.aingcheck.ui.games.GamesTurnClockText
import com.yehsung.aingcheck.ui.games.GamesResultOverlay
import com.yehsung.aingcheck.ui.games.GamesResultTone
import com.yehsung.aingcheck.ui.games.GamesResultMetrics
import com.yehsung.aingcheck.ui.games.GamesBottomBar
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.games.gomoku.GameConfirmBox

object AlkkagiTags {
    const val MATCH = "alkkagi.match"
    const val PRACTICE = "alkkagi.practice"
    const val WATCH = "alkkagi.watch"
    const val RESIGN = "alkkagi.resign"
    const val RESULT = "alkkagi.result"
    const val READY = "alkkagi.ready"
    const val BACK_TO_LOBBY = "alkkagi.backToLobby"
    /** 판 9 안내 — 상태 상자 · 가운데 띠 · 손 안내 · 처음 따라 하기 카드. */
    const val STATUS_BOX = "alkkagi.statusBox"
    const val GUIDE_BAND = "alkkagi.guideBand"
    const val PULL_HINT = "alkkagi.pullHint"
    const val COACH = "alkkagi.coach"
    const val COACH_DONE = "alkkagi.coachDone"
}

/** 서버 판(배치 · 조준 · 굴림 · 결과). 판 그림 · 손짓은 [GamesAlkkagiBoardView], 판 값은 [GamesAlkkagiBoardModel]. */
@Composable
fun GamesAlkkagiMatchView(
    alkkagi: AlkkagiOnlineStore,
    state: AlkkagiMatch,
    myName: String?,
    refreshHz: Int,
    reduceMotion: Boolean,
    modifier: Modifier = Modifier,
    /** 손 안내 횟수를 기억할 앱 설정 저장소(판 9 — 이 기기에서 세 번 쏘면 그만). null 이면 이 판에서만 센다. */
    guidePrefs: com.yehsung.aingcheck.core.foundation.platform.KeyValueStore? = null,
    /** 내 착용 캐릭터(판 위 내 줄 그림 — 12-06 얼굴 규칙). null 이면 서버가 실은 내 줄 값 → 아잉. */
    myCharacterID: String? = null,
    /** 〔판 22〕 [다시 신청]을 흐리게 하는 값 — 다른 판이 열려 있다(`GamesStore.…EntryBlock`) · 내 루비. */
    rematchBlocked: Boolean = false,
    rubyBalance: Long? = null,
) {
    val model = remember(alkkagi) { GamesAlkkagiBoardModel() }
    LaunchedEffect(alkkagi, model) { model.attachOnline(alkkagi) }
    LaunchedEffect(model, guidePrefs) { if (guidePrefs != null && model.guidePrefs == null) model.guidePrefs = guidePrefs }
    var confirmingResign by remember { mutableStateOf(false) }
    val myColor = state.myColor.rules()
    val myPeer = if (state.myColor == AlkkagiPlayerWire.black) state.black else state.white
    val opponent = if (state.myColor == AlkkagiPlayerWire.black) state.white else state.black
    val colors = AingTheme.colors
    // 〔B14〕 결과 덮개 접힘 — 새 판이면 다시 펼친다.
    var resultFolded by remember(state.id) { mutableStateOf(false) }
    Column(modifier.fillMaxSize().testTag(AlkkagiTags.MATCH)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space1),
            verticalArrangement = Arrangement.spacedBy(AingDimens.space2),
        ) {
            state.stake?.let { stake ->
                StakeLine(stake.toInt(), prefix = AlkkagiPhoneText.stakeTitle, suffix = AlkkagiPhoneText.stakeGainSuffix(stake.toInt()))
            }
            // 〔B14〕 결과는 판 위 덮개(아래 판 상자) — 판 위 카드(옛 GamesAlkkagiResultCard)는 이 화면에서 뺐다.
            PlayerRow(opponent, null, myColor.opponent, detail(model, myColor.opponent, state, state.opponentMissedTurns), isTurn(myColor.opponent, state), alkkagi, subject = PortraitSubject.OPPONENT)
            Box {
                GamesAlkkagiBoardView(model, if (state.phase == AlkkagiMatchPhase.placing) myColor else null, refreshHz, reduceMotion)
                if (state.phase == AlkkagiMatchPhase.finished) {
                    // 제목 · 까닭 · 루비는 옛 결과 카드 그대로(판돈 0 판은 루비 칸 없음 — DU-04).
                    val outcome = alkkagi.outcome
                    val tone = when (outcome) {
                        AlkkagiOutcome.win -> GamesResultTone.Won
                        AlkkagiOutcome.loss -> GamesResultTone.Lost
                        else -> GamesResultTone.Draw
                    }
                    val reason = AlkkagiNoticeText.endReason(alkkagi.endReason, outcome, stake = state.stake)
                    val delta = alkkagi.rubyDelta
                    GamesResultOverlay(
                        title = AlkkagiPhoneText.outcomeTitle(outcome), tone = tone, reason = reason.ifEmpty { null },
                        ruby = if (delta != null && (state.stake ?: 1L) > 0) delta.toLong() to AlkkagiPhoneText.rubyLine(delta) else null,
                        folded = resultFolded, onFoldedChange = { resultFolded = it }, modifier = Modifier.matchParentSize().testTag(AlkkagiTags.RESULT),
                        portrait = {
                            BoardPortrait(myCharacterID ?: myPeer.characterID, CharacterMood.Plain, GamesResultMetrics.portrait, stoneIsBlack = myColor == AlkkagiGame.Player.black,
                                expression = if (tone == GamesResultTone.Lost) CharacterExpression.Negative else CharacterExpression.Neutral)
                        },
                    )
                }
            }
            PlayerRow(myPeer, myName, myColor, detail(model, myColor, state, state.myMissedTurns), isTurn(myColor, state), alkkagi, mine = true, myCharacterID = myCharacterID)
            StatusLine(alkkagi, model, state)
            if (state.phase == AlkkagiMatchPhase.placing) GamesAlkkagiPlacementBar(model, state.myReady)
        }
        // 〔새 디자인 4단계 · SCREENS §8 아래 단추 줄〕 공용 아래 막대 — 대국 중 안내 한 줄 + [기권] 44 · 끝나면 같은 자리 [로비로] 50
        // · [다시 신청](끝난 판을 먼저 나가고 신청한다 — `AlkkagiOnlineStore.rematching`). 거절 · 실패 한 줄은 위 상태 줄이 말한다.
        GamesBottomBar {
            if (state.phase == AlkkagiMatchPhase.finished) {
                GamesRematchBar(remember(alkkagi) { alkkagi.rematching() }, rematchBlocked, rubyBalance, onLobby = { alkkagi.backToLobby() },
                    lobbyTitle = AlkkagiPhoneText.backToLobby, lobbyTag = AlkkagiTags.BACK_TO_LOBBY)
            } else {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(AlkkagiPhoneText.leaveKeepsMatch, style = AingType.type12Regular, color = colors.label3Text, modifier = Modifier.weight(1f))
                    AingButton(
                        AlkkagiPhoneText.resign, { confirmingResign = true }, Modifier.testTag(AlkkagiTags.RESIGN),
                        kind = ButtonKind.Destructive, size = ButtonSize.Md, enabled = !alkkagi.isBusy, icon = AppIcon.Flag, maxLines = 1,
                    )
                }
            }
        }
    }
    if (confirmingResign) {
        // 〔판 14 · 대표 고칠 점 ① — 기권 창은 가운데 상자〕 기권 확인 = 판 게임과 같은 가운데 상자(GameConfirmBox). 문구 · 결과 그대로.
        GameConfirmBox(
            title = AlkkagiPhoneText.resignWarning(state.stake?.toInt()),
            message = null,
            confirmTitle = AlkkagiPhoneText.confirmResign,
            cancelTitle = AlkkagiPhoneText.keepPlaying,
            onConfirm = {
                confirmingResign = false
                alkkagi.scope.launch { alkkagi.resign() }
            },
            onCancel = { confirmingResign = false },
            testTag = "alkkagi.resignConfirm",
        )
    }
}

private fun isTurn(player: AlkkagiGame.Player, state: AlkkagiMatch): Boolean = when (state.phase) {
    AlkkagiMatchPhase.placing -> if (player == state.myColor.rules()) !state.myReady else !state.opponentReady
    AlkkagiMatchPhase.aiming -> state.currentPlayer.rules() == player
    else -> false
}

private fun detail(model: GamesAlkkagiBoardModel, player: AlkkagiGame.Player, state: AlkkagiMatch, missed: Long?): String {
    val parts = mutableListOf(AlkkagiPhoneText.stoneTitle(player))
    if (state.phase == AlkkagiMatchPhase.placing) {
        val ready = if (player == state.myColor.rules()) state.myReady else state.opponentReady
        parts += if (ready) AlkkagiPhoneText.readyDone else "숨겨 놓는 중"
    } else {
        parts += AlkkagiPhoneText.stonesLeft(model.game.remaining(player))
    }
    if (missed != null && missed > 0) parts += AlkkagiPhoneText.missedLine(missed.toInt(), (state.forfeitAfter ?: 3).toInt())
    return parts.joinToString(" · ")
}

@Composable
private fun StatusLine(alkkagi: AlkkagiOnlineStore, model: GamesAlkkagiBoardModel, state: AlkkagiMatch) {
    val colors = AingTheme.colors
    val warning = alkkagi.missedTurnWarning?.let { AlkkagiNoticeText.missedTurn(it.first, it.second) }
    val (text, tint) = when {
        alkkagi.notice != null -> alkkagi.notice!! to colors.pending
        warning != null -> warning to colors.pending
        model.notice != null -> model.notice!! to colors.pending
        // 〔새 디자인 4단계 · U-04〕 내 차례 = accent(초록은 '근무 중' 뜻만).
        alkkagi.isMyTurn && state.phase != AlkkagiMatchPhase.finished -> model.status to colors.accent
        // 판 9(아이폰 1.0.19): 숨겨 놓기에서 아직 준비 전이면 내가 할 일.
        state.phase == AlkkagiMatchPhase.placing && !state.myReady -> model.status to colors.accent
        else -> model.status to colors.label2
    }
    GamesAlkkagiStatusBox(text, tint, if (model.selectedID != null) model.power else null)
}

/**
 * 상태 상자(판 9 · 아이폰 1.0.19 faba845a — 맥 0.3.86 C안의 '오목처럼 큰 글 + 상태 색 상자'). 내 차례 초록 · 기다림 회색 · 경고 주황.
 * [power] — 조준 중이면 힘(0…1).
 */
@Composable
fun GamesAlkkagiStatusBox(text: String, tint: androidx.compose.ui.graphics.Color, power: Double?, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(12.dp)
    Row(
        modifier.fillMaxWidth().heightIn(min = 40.dp)
            .background(colors.surface, shape).background(tint.copy(alpha = 0.12f), shape)
            .border(1.5.dp, tint.copy(alpha = 0.45f), shape)
            .padding(horizontal = 12.dp, vertical = 8.dp)
            .semantics(mergeDescendants = true) { }
            .testTag(AlkkagiTags.STATUS_BOX),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = tint, maxLines = 2, modifier = Modifier.weight(1f))
        if (power != null) {
            Text(AlkkagiPhoneText.power(power), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM),
                color = colors.accent, modifier = Modifier.padding(start = 4.dp))
        }
    }
}

/**
 * 한 사람 줄 — 선수 그림 · 이름 · 돌 수/준비 · 차례면 남은 초. 판 위아래에 선 선수라 그림은 **캐릭터**(대표 12-06 #d_ZyQZSTg31DEm · 판정 J4 무표정 ·
 * 링 없음). 나([mine])는 내 착용값, 남은 표 → 줄 값 → 아잉([boardSeatCharacter]).
 * 〔판 14 · 얼굴 규칙 검토 끝 '알까기 돌 표시'〕 흑 · 백은 오목 · 체스 판 카드와 같은 **초상 배지**(아이폰과 같은 꼴) — 이름 아래 돌 그림은 뺐다(보조 줄 글이 이미 '흑돌 · …').
 */
@Composable
internal fun PlayerRow(
    peer: AlkkagiPeer, name: String?, color: AlkkagiGame.Player, detail: String, active: Boolean, store: AlkkagiOnlineStore?, deadlineMs: Double? = null,
    mine: Boolean = false, myCharacterID: String? = null, subject: String = PortraitSubject.PLAYER,
) {
    val colors = AingTheme.colors
    // 〔새 디자인 4단계〕 선수 띠([GamesPlayerBand]) — 얼굴 32 · 이름 type15 600 · 차례면 accentLine 테(옛 accentTint 칠) · 시계 글자.
    GamesPlayerBand(
        isTurn = active, status = detail to colors.label2,
        face = {
            val black = color == AlkkagiGame.Player.black
            if (mine) BoardPortrait(myCharacterID ?: peer.characterID, CharacterMood.Plain, GamesPlayerBandMetrics.face, stoneIsBlack = black)
            else BoardPortrait(peer.characterID, CharacterMood.Plain, GamesPlayerBandMetrics.face, stoneIsBlack = black, userID = peer.id, subject = subject)
        },
        name = { Text(AlkkagiPhoneText.displayName(name ?: peer.displayName), style = AingType.type15Strong, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis) },
    ) {
        if (active && store != null) {
            ClockLeaf(isMine = mine) { if (deadlineMs != null) max(0.0, (deadlineMs - store.estimatedServerNowMs) / 1000) else store.remainingSeconds }
        }
    }
}

/** 남은 초(0.5초마다 — 잎만 다시 그린다). 〔새 디자인 4단계〕 공용 시계 글자([GamesTurnClockText] · type17 고정폭 · 내 차례 accent · 10초 이하 danger). */
@Composable
private fun ClockLeaf(isMine: Boolean = false, remaining: () -> Double) {
    var value by remember { mutableIntStateOf(ceil(max(0.0, remaining())).toInt()) }
    LaunchedEffect(Unit) {
        while (true) {
            value = ceil(max(0.0, remaining())).toInt()
            delay(500)
        }
    }
    GamesTurnClockText(value.toDouble(), "${value}초", "남은 시간 ${value}초", isMine = isMine)
}

/** 흑 · 백 돌 표시(오목 돌 그림). */
@Composable
fun GamesAlkkagiStoneMark(player: AlkkagiGame.Player, size: androidx.compose.ui.unit.Dp = 26.dp) {
    Canvas(Modifier.size(size)) {
        GamesAlkkagiDrawing.disc(this, Offset(this.size.width / 2, this.size.height / 2), this.size.width * 0.45f, player)
    }
}

/** 숨겨 놓기 막대 — 놓을 돌 고르기 다섯 칸 · [배치 완료 n/5] · 도움 한 줄. */
@Composable
fun GamesAlkkagiPlacementBar(model: GamesAlkkagiBoardModel, ready: Boolean) {
    val colors = AingTheme.colors
    val game = model.game
    val mine = game.stones.filter { it.owner == game.currentPlayer }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            mine.forEach { stone ->
                Box(
                    Modifier.size(30.dp).border(2.dp, if (model.placementID == stone.id) colors.accent else Color.Transparent, CircleShape)
                        .clickable(role = Role.Button) { model.placementID = stone.id }
                        .semantics { contentDescription = "${AlkkagiPhoneText.stoneTitle(stone.owner)} ${stone.id % 5 + 1}번 돌 선택" },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(Modifier.size(24.dp)) { GamesAlkkagiStoneMark(stone.owner, 24.dp) }
                    if (stone.isPlaced) Box(Modifier.size(6.dp).background(colors.working, CircleShape).align(Alignment.BottomEnd))
                }
            }
            Spacer(Modifier.weight(1f))
            val placed = game.placedCount(game.currentPlayer)
            PillButton(
                if (ready) AlkkagiPhoneText.readyDone else AlkkagiPhoneText.placementDone(placed), Modifier.testTag(AlkkagiTags.READY),
                kind = PillKind.Filled, size = PillSize.Sm, enabled = !ready && placed >= 5 && model.canInteract,
            ) { model.confirmPlacement() }
        }
        Text(
            if (model.isOnline) AlkkagiPhoneText.placingHelpOnline else AlkkagiPhoneText.placingHelpPractice,
            style = MaterialTheme.typography.labelSmall, color = colors.label2,
        )
    }
}

/** 연습 판 — 한 폰에서 둘이 번갈아(루비 · 전적에 남지 않는다). */
@Composable
fun GamesAlkkagiPracticeView(
    refreshHz: Int,
    reduceMotion: Boolean,
    onExit: () -> Unit,
    modifier: Modifier = Modifier,
    guidePrefs: com.yehsung.aingcheck.core.foundation.platform.KeyValueStore? = null,
) {
    val model = remember { GamesAlkkagiBoardModel() }
    LaunchedEffect(model, guidePrefs) { if (guidePrefs != null && model.guidePrefs == null) model.guidePrefs = guidePrefs }
    val game = model.game
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().testTag(AlkkagiTags.PRACTICE)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space1),
            verticalArrangement = Arrangement.spacedBy(AingDimens.space2),
        ) {
            Text(AlkkagiPhoneText.practiceSubtitle, style = MaterialTheme.typography.labelSmall, color = colors.label2)
            PracticeRow(model, AlkkagiGame.Player.white)
            GamesAlkkagiBoardView(model, if (game.phase == AlkkagiGame.Phase.placing) game.currentPlayer else null, refreshHz, reduceMotion)
            PracticeRow(model, AlkkagiGame.Player.black)
            // 연습 판 상태 색: 안내(놓기 실패) 주황 · 놓기 · 쏘기 차례 초록 · 굴림 · 끝 회색(아이폰 1.0.19 practiceTint).
            val practiceTint = when {
                model.notice != null -> colors.pending
                // 〔U-04〕 연습 차례 색 accent — 초록은 '근무 중' 뜻만.
                game.phase == AlkkagiGame.Phase.placing || game.phase == AlkkagiGame.Phase.aiming -> colors.accent
                else -> colors.label2
            }
            GamesAlkkagiStatusBox(model.notice ?: model.status, practiceTint, if (model.selectedID != null) model.power else null)
            if (game.phase == AlkkagiGame.Phase.placing) GamesAlkkagiPlacementBar(model, false)
        }
        // 〔새 디자인 4단계〕 연습 [로비로][새 판]도 공용 아래 막대(옛 surface 띠 없앰).
        GamesBottomBar {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                PillButton(AlkkagiPhoneText.backToLobby, Modifier.weight(1f), kind = PillKind.Gray, fillsWidth = true) { onExit() }
                PillButton(
                    AlkkagiPhoneText.practiceRestart, Modifier.weight(1f), kind = if (game.phase == AlkkagiGame.Phase.finished) PillKind.Filled else PillKind.Tinted,
                    fillsWidth = true,
                ) { model.restartPractice() }
            }
        }
    }
}

@Composable
private fun PracticeRow(model: GamesAlkkagiBoardModel, player: AlkkagiGame.Player) {
    val colors = AingTheme.colors
    val game = model.game
    val active = (game.phase == AlkkagiGame.Phase.placing || game.phase == AlkkagiGame.Phase.aiming) && game.currentPlayer == player
    Row(
        Modifier.fillMaxWidth().height(40.dp).background(if (active) colors.accentTint else colors.surface, RoundedCornerShape(12.dp)).padding(horizontal = 12.dp)
            .semantics(mergeDescendants = true) { },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        GamesAlkkagiStoneMark(player)
        Text(AlkkagiPhoneText.stoneTitle(player), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
        Text(AlkkagiPhoneText.stonesLeft(game.remaining(player)), style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = TNUM), color = colors.label2)
        Spacer(Modifier.weight(1f))
        if (active) ClockLeaf(isMine = true) { model.remainingSeconds }
    }
}

/** 관전 판(입력 없음 · 3인칭 문장). */
@Composable
fun GamesAlkkagiWatchView(alkkagi: AlkkagiOnlineStore, watch: AlkkagiWatchState, refreshHz: Int, onLeave: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().testTag(AlkkagiTags.WATCH)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space1),
            verticalArrangement = Arrangement.spacedBy(AingDimens.space2),
        ) {
            if (watch.isFinished) {
                Column(
                    Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(14.dp)).padding(12.dp).semantics(mergeDescendants = true) { },
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(AlkkagiPhoneText.watchOutcome(watch.result), style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = colors.label)
                    val reason = AlkkagiPhoneText.watchEndReason(watch.endReason, watch.result)
                    if (reason.isNotEmpty()) Text(reason, style = MaterialTheme.typography.bodySmall, color = colors.label2, textAlign = TextAlign.Center)
                }
            }
            WatchRow(alkkagi, watch, AlkkagiGame.Player.white)
            GamesAlkkagiWatchBoard(alkkagi, watch, refreshHz)
            WatchRow(alkkagi, watch, AlkkagiGame.Player.black)
            Text(AlkkagiPhoneText.watchHeadline(watch), style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label2)
        }
        // 〔새 디자인 4단계〕 관전 [나가기]도 공용 아래 막대.
        GamesBottomBar {
            PillButton(AlkkagiPhoneText.leaveWatch, Modifier.fillMaxWidth(), kind = PillKind.Gray, fillsWidth = true) { onLeave() }
        }
    }
}

@Composable
private fun WatchRow(alkkagi: AlkkagiOnlineStore, watch: AlkkagiWatchState, player: AlkkagiGame.Player) {
    val peer = if (player == AlkkagiGame.Player.black) watch.black else watch.white
    val ready = if (player == AlkkagiGame.Player.black) watch.blackReady else watch.whiteReady
    val active = if (watch.phase == AlkkagiMatchPhase.placing) !ready else (watch.phase == AlkkagiMatchPhase.aiming && watch.currentPlayer.rules() == player)
    val parts = mutableListOf(AlkkagiPhoneText.stoneTitle(player))
    parts += if (watch.phase == AlkkagiMatchPhase.placing) (if (ready) AlkkagiPhoneText.readyDone else "숨겨 놓는 중") else AlkkagiPhoneText.stonesLeft(AlkkagiPhoneText.remaining(watch.stones, player))
    PlayerRow(peer, null, player, parts.joinToString(" · "), active, alkkagi, if (active) watch.deadlineMs else null)
}
