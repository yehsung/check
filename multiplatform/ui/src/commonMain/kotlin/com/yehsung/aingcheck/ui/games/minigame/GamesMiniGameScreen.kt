// 원본: Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift @ 3bd04bd
// 원본: Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift:325-430 @ 1a5eeca6 (순위 [오늘 | 역대] — 폰 경로)
// 원본: Sources/check/MiniGamePanel.swift:466-604 @ 3bd04bd (정지 카드·카운트다운·5분 상한 — Windows 창 몫, G §8-2. 전이 표는 core MiniGamePauseState)
// 원본: Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift:60-64·103-113·216-231 @ de5c153b (폰 [일시정지] · 스크림 · 버튼 줄 잠금)
//
// 미니게임 화면(SPEC-ios §3.5): 머리 줄(최고 · 오늘 순위 · 안내) · 캔버스(논리 292×302 를 폭에 **등비 확대**) · (테트리스만) 버튼 줄 · 오늘 순위.
//  · 캔버스 어디든 **누르는 순간** = 행동(손을 뗄 때 발화하면 점프 게임엔 그 지연이 곧 낙차다).
//  · 프레임 상한은 화면 주사율을 core `MiniGameFrameRate` 에 넣은 값이다([MiniGameFrameLoop]).
//  · 햅틱 네 채널: 판에 먹힌 탭(가볍게) · 하드드롭(단단하게) · 줄소거(묵직하게) · 게임오버·완주(한 번). 이동·소프트드롭 걸음에는 없다
//    (L1 소프트드롭이 초당 56회, L5 는 213회 — 진동기가 낼 수 있는 속도가 아니다).
//  · 화면을 떠나면 판은 끝이다(`GamesMiniGameHub.closeScreen`). 타이밍 바·플래피는 버리고, **테트리스·길건너는 여기까지의 점수로 확정 제출한다.**
//  · 폰(isPhone): 앱을 내리면 판은 **얼고**(`GamesMiniGameHub.appWillResignActive`·`appDidEnterBackground`) 돌아와도 저절로 안 풀린다 — 스크림 + 카드 + 3-2-1. 상태·시계는 허브에 있고
//    화면은 `controller.pauseState` 만 읽는다.
//  · 판이 도는 동안 토큰 감시(`GamesMiniGameHub.runRoundTokenKeeper` — 맥 MiniGamePanel.swift:1199)를 띄운다. 28분을 넘긴 길건너 판이 토큰 만료로 점수를 잃지 않게 한다.
//  · Windows 창(기본값)의 몫(G §8-2): 창이 **초점을 잃으면** 판을 얼린다 — 전이는 맥과 한 벌(core MiniGamePauseState), 상태는 이 화면의 것이다.
//    얼린 동안 캔버스를 가린다(판을 들여다보며 다음 기둥을 외우는 것이 순위표 앞에서 이득이면 안 된다). 누적 5분이면 그 판을 끝낸다.
package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.changedToDownIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameCanvas
import com.yehsung.aingcheck.core.rules.minigame.MiniGameFrameRate
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.MiniGamePoint
import com.yehsung.aingcheck.core.rules.minigame.MiniGameSize
import com.yehsung.aingcheck.core.rules.minigame.TimingBarGame
import com.yehsung.aingcheck.core.rules.minigame.FlappyGame
import com.yehsung.aingcheck.core.rules.minigame.crossy.CrossyGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.ui.games.minigame.crossy.CrossyCanvas
import com.yehsung.aingcheck.core.rules.tetris.TetrisGame
import com.yehsung.aingcheck.core.rules.tetris.TetrisLayout
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameBoard
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.stores.games.MobileLoadKnowledge
import com.yehsung.aingcheck.ui.games.minigame.hill.HillCanvas
import com.yehsung.aingcheck.ui.games.minigame.hill.HillDrawing
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalLayout
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedals
import com.yehsung.aingcheck.ui.games.minigame.kit.ChampionRow
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesBoardScopePicker
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InlineNotice
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadingRow
import com.yehsung.aingcheck.ui.games.minigame.kit.NoticeKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonName
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.RankBadge
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionTrailing
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 화면 테스트 꼬리표(시험·계측이 캔버스를 찾는다). */
object MiniGameScreenTags {
    /** 〔판 16 · 16번〕 결과 칸 자랑하기 한 줄 · 그 단추. */
    const val BRAG: String = "minigame.brag"
    const val BRAG_SEND: String = "minigame.brag.send"
    const val CANVAS: String = "minigame.canvas"
    const val HOLD: String = "minigame.tetris.hold"
    const val ROTATE: String = "minigame.tetris.rotate"
    const val HARD_DROP: String = "minigame.tetris.hardDrop"
    const val PAUSE: String = "minigame.pause"
    const val RESUME: String = "minigame.pause.resume"
    const val QUIT: String = "minigame.pause.quit"
    /** 언덕 머리 줄 "12월 6일 코스" 칩. */
    const val HILL_COURSE: String = "minigame.hill.course"
}

/**
 * 미니게임 화면 하나. 열림·닫힘은 허브가 쥔다([GamesStore.miniGames] `openScreen`·`closeScreen` — 이 화면이 나타나고 사라질 때 한 번씩).
 *
 * @param refreshHz 이 화면이 선 디스플레이의 주사율(Android 셸이 `Display.refreshRate` 를 읽어 넘긴다 — 바뀌면 루프가 새 간격으로 다시 선다).
 * @param windowFocused Windows 창이 초점을 가졌는가. 거짓이 되면 진행 중인 판을 얼린다(G §8-2). 폰은 안 쓴다(Android 껍데기 MiniGameRoute 가 Activity 수명과 창 초점으로 스토어를 바로 부른다).
 * @param myUserID 순위 '나' 행 고르기(폰 세션 — Swift `context.session.session?.userID.lowercased()`).
 * @param pauseToggleSerial 바깥 정지 토글(공용 패치 11 — 데스크톱 창의 ESC). 값이 **바뀔 때마다** 한 번 [MiniGamePauseState.toggled]
 *   (맥 ESC 와 같은 전이 — 판 중이면 정지, 정지면 3-2-1, 카운트다운이면 다시 정지). 기본 0 이고 안 바꾸면 아무 일도 없다.
 * @param onFrozenChanged 판이 얼었는가(정지 카드 · 3-2-1)가 바뀔 때. 껍데기가 얼어 있는 동안 조작 키를 막는 데 쓴다. 기본 {}.
 * @param isPhone 안드로이드 폰 경로가 켠다(기본 꺼짐 — Windows 창은 마우스·키보드 그대로): 길건너 쓸기·탭 조작과 폰 문구 · 순위 [오늘 | 역대] 전환 · 머리의 [일시정지] 와 폰 정지 화면(그만두기·벽시계 상한).
 */
@Composable
fun GamesMiniGameScreen(
    store: GamesStore,
    kind: MiniGameKind,
    refreshHz: Int,
    art: MiniGameArt,
    myUserID: String?,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    windowFocused: Boolean = true,
    reduceMotion: Boolean = false,
    pauseToggleSerial: Int = 0,
    onFrozenChanged: (Boolean) -> Unit = {},
    isPhone: Boolean = false,
) {
    val hub = store.miniGames
    DisposableEffect(kind) {
        hub.openScreen(kind)
        onDispose { hub.closeScreen(kind) }
    }
    // 켜 둔 채 자정을 넘기면 오늘 순위를 다시 받는다(판이 끝난 뒤).
    LaunchedEffect(hub) { hub.keepTodayBoards() }
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background)) {
        val headerController = hub.controller
        // [일시정지]: 판이 도는 중과 3-2-1 동안 보인다(3-2-1 중에 누르면 취소하고 다시 멈춘다 — 맥과 같다).
        // 카드가 떠 있으면 뺀다 — 거기는 카드의 [이어하기] 가 있고, 같은 뜻의 단추가 둘이면 어느 쪽인지 고민하게 된다.
        val showsPause = isPhone && headerController != null && headerController.kind == kind && headerController.isPlaying && !headerController.pauseState.showsCard
        GamesHeaderBar(
            kind.title, onBack = onBack, trailingWidth = null,
            trailing = if (showsPause) {
                {
                    // 제목은 가운데라 게임 넷의 이름과 안 닿는다. 큰 글자에서 닿지 않게 글자 배율만 자른다(iOS 툴바도 자른다).
                    val density = LocalDensity.current
                    CompositionLocalProvider(LocalDensity provides Density(density.density, minOf(density.fontScale, PAUSE_BUTTON_MAX_FONT_SCALE))) {
                        PillButton(GamesMiniGameText.pauseTitle, Modifier.testTag(MiniGameScreenTags.PAUSE), kind = PillKind.Plain, size = PillSize.Sm, icon = AppIcon.PauseFill) { hub.togglePause() }
                    }
                }
            } else null,
        )
        Column(Modifier.fillMaxSize().padding(horizontal = AingDimens.sideMargin).padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            MiniGameHeader(store, kind)
            BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                // 캔버스는 **폭이 정한다**(좌우 16 여백 안 폭 × 302/292). 아래 순위 스크롤과 높이를 나눠 갖게 두면 비율 맞춤이 캔버스를 좁혀
                // 양옆에 빈 띠가 생긴다(데모 스크린샷 실측). 폰만: 판과 조작 줄이 높이에 다 안 들어가는 큰 화면에서는 [MiniGameBoardSize] 가 줄인다.
                val width = if (isPhone) MiniGameBoardSize.width(kind, maxWidth, maxHeight) else maxWidth
                Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing), horizontalAlignment = Alignment.CenterHorizontally) {
                    val controller = hub.controller
                    if (controller != null && controller.kind == kind) {
                        // 〔판 15 · 게임 스위치〕 쉬는 중이면 판 밖 입력이 새 판을 켜지 않는다(돌던 판은 끝까지).
                        val newRoundsOff = com.yehsung.aingcheck.ui.games.LocalGamesNewRoundsOff.current
                        androidx.compose.runtime.SideEffect { controller.newRoundsAllowed = !newRoundsOff }
                        val surface = Modifier.width(width).aspectRatio((MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight).toFloat())
                        if (isPhone) MiniGamePhonePlaySurface(store, controller, refreshHz, art, reduceMotion, surface)
                        else MiniGamePlaySurface(store, controller, refreshHz, art, windowFocused, reduceMotion, surface, pauseToggleSerial, onFrozenChanged, isPhone)
                        // 테트리스는 버튼 줄이 붙는다 — 끌기로 표현할 수 없는 셋(홀드 · 반시계 회전 · 즉시 내리기)이다.
                        if (kind == MiniGameKind.tetris) TetrisControls(controller, width, frozen = controller.isFrozen)
                        // 언덕 드라이브는 같은 자리에 페달 둘(설계서 §5.3 — 누르고 있기. 얼림 · 결과에선 죽는다).
                        if (kind == MiniGameKind.hill) HillPedals(controller, width, frozen = controller.isFrozen)
                    } else {
                        Box(
                            Modifier.width(width).aspectRatio((MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight).toFloat())
                                .clip(RoundedCornerShape(14.dp)).background(GamesCanvasColors.panel),
                        )
                    }
                    Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space6)) {
                        if (!hub.isPublic) InlineNotice(GamesMiniGameText.privateNotice, Modifier.padding(bottom = AingDimens.space2), NoticeKind.Info)
                        MiniGameRankings(store, kind, myUserID, isPhone)
                    }
                }
            }
        }
    }
}

/**
 * 판 폭. **폭이 정한다**(좌우 16 여백 안 폭 — 폰 세로는 늘 이쪽이라 전과 같다). 다만 그 폭의 판 아래로 조작 줄(테트리스 단추 · 언덕 페달)이 다 안 들어가는
 * 화면(펼친 폴드 · 가로로 든 태블릿 — 최소 폭 600 이상은 세로로 묶지 않는다, RummyOrientationDriver)에서는 남는 높이가 판 높이를 정하고 폭은 비율대로
 * 줄여 가운데 둔다(탱크 1:1 `TankDuelBoardSize` 와 같은 규칙). 조작 줄은 늘 판과 같은 폭이다. 두 모드 같은 자리.
 */
internal object MiniGameBoardSize {
    /** 테트리스 버튼 줄 높이([TetrisControlButton]). */
    val tetrisControls: Dp = 48.dp
    /** 이보다 낮게는 안 줄인다(아주 낮은 분할 창 — 판이 점이 되지 않게). */
    private val leastHeight: Dp = 120.dp

    /** 판 아래 세로 몫 — 조작 줄과 그 위 틈 · 순위 위 틈. */
    fun below(kind: MiniGameKind): Dp = AingDimens.rowSpacing + when (kind) {
        MiniGameKind.tetris -> AingDimens.rowSpacing + tetrisControls
        MiniGameKind.hill -> AingDimens.rowSpacing + HillPedalLayout.height
        else -> 0.dp
    }

    /** 머리 줄 아래 몸의 [maxWidth] × [maxHeight] → 판 폭. */
    fun width(kind: MiniGameKind, maxWidth: Dp, maxHeight: Dp): Dp {
        val ratio = (MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight).toFloat()
        val room = maxHeight - below(kind)
        if (maxHeight == Dp.Infinity || maxWidth / ratio <= room) return maxWidth
        return minOf(maxWidth, room.coerceAtLeast(leastHeight) * ratio)
    }
}

// MARK: 머리 줄

@Composable
private fun MiniGameHeader(store: GamesStore, kind: MiniGameKind) {
    val hub = store.miniGames
    val colors = AingTheme.colors
    val best = hub.best(kind)
    val board = hub.boards[kind] ?: GamesMiniGameBoard()
    val rank = hub.myRank(kind)
    val rankLine = GamesMiniGameText.rankLine(rank, board.knowsPlayerCount)
    // 오늘 순위 한 줄. 순위표를 모르면(불러오는 중·실패) 그리지 않는다 — 실패는 아래 순위 카드가 말한다.
    val rankPart: @Composable () -> Unit = {
        if (rank != null && !com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign.current) {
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
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (kind == MiniGameKind.hill) {
            // 언덕은 머리 줄에 코스 칩이 더 선다 — 큰 글자 · 좁은 폭에서 순위를 짓누르지 않게, 한 줄에 안 들어가면 순위를 아랫줄로 내린다
            // (아이폰 `ViewThatFits` 와 같은 두 모양).
            MiniGameHeaderLine(
                left = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        AingIcon(AppIcon.TrophyFill, contentDescription = null, size = 18.dp, tint = colors.gold)
                        Spacer(Modifier.width(6.dp))
                        Text(GamesMiniGameText.bestLine(best, kind), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM), color = colors.label)
                        HillCourseChip(store)
                    }
                },
                right = rankPart,
            )
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                // 트로피는 금(순위 메달 색) — 앰버는 연결 끊김·대기 전용이다.
                AingIcon(AppIcon.TrophyFill, contentDescription = null, size = 18.dp, tint = colors.gold)
                Spacer(Modifier.width(6.dp))
                Text(GamesMiniGameText.bestLine(best, kind), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM), color = colors.label)
                Spacer(Modifier.weight(1f))
                rankPart()
            }
        }
        // 제출 실패·판 끝남은 조용히 삼키지 않는다(삼키면 "잘 놀았는데 순위표에 없다"가 된다).
        val notice = hub.submitNotice
        if (notice != null) Text(notice, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.danger)
        hub.brag?.takeIf { it.kind == kind }?.let { MiniGameBragLine(it, onSend = hub::sendBrag) }
    }
}

/**
 * 〔판 16 · 12-18 기능 조사 16번 · #d_T8pL8z38PPG8〕 결과 칸 자랑하기 한 줄 — '오늘 순위에서 ○○님을 앞질렀어요' + [자랑하기].
 * 보낸 뒤 '보냈어요'(꺼짐 — 다시 못 누름) · 실패면 [다시 보내기] + 까닭 한 줄. 두 모드 같은 구성(색만 다르다).
 */
@Composable
internal fun MiniGameBragLine(brag: com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag, onSend: () -> Unit) {
    val colors = AingTheme.colors
    val state = brag.state
    Column(Modifier.fillMaxWidth().testTag(MiniGameScreenTags.BRAG), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                com.yehsung.aingcheck.core.stores.minigame.MiniGameBragText.line(brag.peerName),
                style = MaterialTheme.typography.bodyMedium, color = colors.label, maxLines = 2, modifier = Modifier.weight(1f),
            )
            val title = when (state) {
                com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag.State.sent -> com.yehsung.aingcheck.core.stores.minigame.MiniGameBragText.sent
                com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag.State.failed -> com.yehsung.aingcheck.core.stores.minigame.MiniGameBragText.retry
                else -> com.yehsung.aingcheck.core.stores.minigame.MiniGameBragText.button
            }
            PillButton(
                title, Modifier.testTag(MiniGameScreenTags.BRAG_SEND), size = PillSize.Sm,
                enabled = state == com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag.State.ready || state == com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag.State.failed,
                onClick = onSend,
            )
        }
        brag.failure?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.danger) }
    }
}

/**
 * 머리 줄 두 모양(아이폰 `ViewThatFits(in: .horizontal)`): [left] 와 [right] 가 사이 6 을 두고 한 줄에 들어가면 왼쪽 · 오른쪽 끝에 세로 가운데로(`Row` 의 CenterVertically 와 같은 반올림 — 한 줄 모양은 다른 게임 머리 줄과 픽셀이 같다),
 * 안 들어가면 [right] 를 [left] 아래 4 에 왼쪽 맞춤으로 내린다. 어느 쪽도 폭을 넘겨 재지 않는다(넘치는 글자는 각자 줄을 바꾼다).
 */
@Composable
internal fun MiniGameHeaderLine(left: @Composable () -> Unit, right: @Composable () -> Unit, modifier: Modifier = Modifier) {
    Layout(contents = listOf(left, right), modifier = modifier.fillMaxWidth()) { (l, r), constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val lp = l.map { it.measure(loose) }
        val rp = r.map { it.measure(loose) }
        val lw = lp.maxOfOrNull { it.width } ?: 0
        val lh = lp.maxOfOrNull { it.height } ?: 0
        val rw = rp.maxOfOrNull { it.width } ?: 0
        val rh = rp.maxOfOrNull { it.height } ?: 0
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else lw + rw
        val gap = 6.dp.roundToPx()
        val oneLine = rp.isEmpty() || lw + gap + rw <= width
        if (oneLine) {
            val h = maxOf(lh, rh)
            layout(width, h) {
                lp.forEach { it.placeRelative(0, Alignment.CenterVertically.align(it.height, h)) }
                rp.forEach { it.placeRelative(width - it.width, Alignment.CenterVertically.align(it.height, h)) }
            }
        } else {
            val top = lh + 4.dp.roundToPx()
            layout(width, top + rh) {
                lp.forEach { it.placeRelative(0, 0) }
                rp.forEach { it.placeRelative(0, top) }
            }
        }
    }
}

/**
 * 언덕만: 머리 줄 "12월 6일 코스" 칩(설계서 §5.3 머리 줄 · 시안 `mock/phone.png` `.pcourse` · 아이폰 `courseChip`). 하루 한 코스라 오늘이 어느 길인지
 * 말한다. 글자는 **판의 씨앗**에서 읽는다(출발 순간 구동기가 씨앗을 오늘로 맞추면 칩도 같이 바뀐다). 판은 프레임마다 새 값이라
 * 씨앗만 [derivedStateOf] 로 걸러 머리 줄이 프레임마다 다시 그려지지 않게 한다.
 */
@Composable
private fun HillCourseChip(store: GamesStore) {
    val hub = store.miniGames
    val seed by remember(hub) { derivedStateOf { hub.controller?.takeIf { it.kind == MiniGameKind.hill }?.hill?.seed } }
    val value = seed ?: return
    val colors = AingTheme.colors
    Spacer(Modifier.width(8.dp))
    Text(
        GamesMiniGameText.hillCourseChip(value),
        Modifier.testTag(MiniGameScreenTags.HILL_COURSE).clip(RoundedCornerShape(9.dp)).background(colors.fill).padding(horizontal = 8.dp, vertical = 2.dp),
        style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = TNUM),
        color = colors.label2,
        maxLines = 1,
        softWrap = false,
    )
}

// MARK: 판(UI 루프) + 정지

/**
 * 폰 판(캔버스 + 정지 화면). 정지의 주인은 허브다(앱을 내리면 화면이 안 그려져도 얼어야 한다) — 여기는 `controller.pauseState` 를 그리기만 한다.
 * 토큰 감시는 정지 중에도 돈다(멈춰 둔 동안에도 서버 TTL 은 흐른다 — 앱이 background 면 허브가 쉬고 복귀가 챙긴다).
 */
@Composable
private fun MiniGamePhonePlaySurface(
    store: GamesStore,
    controller: GamesPlayController,
    refreshHz: Int,
    art: MiniGameArt,
    reduceMotion: Boolean,
    modifier: Modifier,
) {
    val hub = store.miniGames
    val playing = controller.isPlaying
    LaunchedEffect(controller, playing) { if (playing) hub.runRoundTokenKeeper(controller) }
    val frozen = controller.isFrozen
    Box(modifier) {
        GamesMiniGameCanvasHost(controller, hub.best(controller.kind), refreshHz, art, Modifier.fillMaxSize(), reduceMotion, frozen = frozen, isPhone = true)
        // 캔버스 제스처 **밖**이다 — 스크림 위 탭이 판으로 새지 않는다(얼어 있으면 캔버스 제스처는 아예 안 받는다).
        if (frozen) GamesMiniGamePauseOverlay(controller.kind, controller.pauseState, onResume = hub::togglePause, onQuit = hub::quitPausedRound)
    }
}

/**
 * Windows 창의 캔버스 + 정지(창 초점 상실 · ESC). 정지는 이 화면의 상태다(맥 `CheckMiniGameWindowView.PauseState` 와 같은 주인 — 게임은 얼었는가만 읽는다).
 * 전이는 core [MiniGamePauseState] 한 벌: 초점 상실 → `resigningKey`(언제나 얼린다 · 이미 정지면 그대로) · [이어하기] → `toggled`(3-2-1) ·
 * 1초마다 `steppedDown`. **누적** 정지가 [MiniGamePauseState.PAUSE_LIMIT_SECONDS] 를 넘으면 그 판을 끝낸다(허브 `appDidEnterBackground` 의 기본 경로 —
 * 테트리스는 확정 제출, 나머지는 기록 없이). 상한은 순위 공정성의 보루라 사용자 스위치가 아니다.
 */
@Composable
private fun MiniGamePlaySurface(
    store: GamesStore,
    controller: GamesPlayController,
    refreshHz: Int,
    art: MiniGameArt,
    windowFocused: Boolean,
    reduceMotion: Boolean,
    modifier: Modifier,
    pauseToggleSerial: Int = 0,
    onFrozenChanged: (Boolean) -> Unit = {},
    isPhone: Boolean = false,
) {
    var pause by remember(controller) { mutableStateOf<MiniGamePauseState>(MiniGamePauseState.None) }
    var pausedSeconds by remember(controller) { mutableStateOf(0) }
    val playing = controller.isPlaying
    // 판 도중 토큰 감시 — 판이 도는 동안만 띄우고, 끝나거나 화면이 사라지면 거둔다(갈아 끼우지 않는 게임이면 곧장 돌아온다).
    LaunchedEffect(controller, playing) { if (playing) store.miniGames.runRoundTokenKeeper(controller) }
    // 새 판(또는 판이 끝남)에서 누적을 비운다 — 누적은 **판마다** 잰다.
    LaunchedEffect(controller, playing) { if (!playing) { pausedSeconds = 0; pause = MiniGamePauseState.None } }
    LaunchedEffect(windowFocused) {
        if (!windowFocused) pause.resigningKey(controller.isPlaying)?.let { pause = it }
    }
    // 바깥 정지 토글(공용 패치 11): 판이 설 때의 값을 기준으로, 바뀔 때마다 한 번 맥 ESC 전이. 기본 0 그대로면 들어오지 않는다.
    val seenToggle = remember(controller) { intArrayOf(pauseToggleSerial) }
    LaunchedEffect(controller, pauseToggleSerial) {
        if (pauseToggleSerial != seenToggle[0]) {
            seenToggle[0] = pauseToggleSerial
            pause = pause.toggled(controller.isPlaying)
        }
    }
    // 얼었는가를 밖에 알린다(바뀔 때 · 화면이 사라지면 풀림으로).
    val frozen = pause.isFrozen
    val reportFrozen by rememberUpdatedState(onFrozenChanged)
    LaunchedEffect(frozen) { reportFrozen(frozen) }
    DisposableEffect(Unit) { onDispose { reportFrozen(false) } }
    // 카운트다운 한 걸음 = 1초.
    LaunchedEffect(pause) {
        if (pause.countdown != null) {
            delay(1000)
            pause = pause.steppedDown()
        }
    }
    // 정지 누적(초). 얼어 있는 동안만 센다.
    LaunchedEffect(pause.isFrozen, controller) {
        while (pause.isFrozen) {
            delay(1000)
            pausedSeconds += 1
            if (pausedSeconds >= MiniGamePauseState.PAUSE_LIMIT_SECONDS) {
                pause = MiniGamePauseState.None
                store.miniGames.appDidEnterBackground()
                break
            }
        }
    }
    Box(modifier) {
        GamesMiniGameCanvasHost(controller, store.miniGames.best(controller.kind), refreshHz, art, Modifier.fillMaxSize(), reduceMotion, frozen = pause.isFrozen, isPhone = isPhone)
        if (pause.isFrozen) MiniGamePauseOverlay(pause, onResume = { pause = pause.toggled(controller.isPlaying) })
    }
}

/** 폰 머리 [일시정지] 글자 배율 상한. */
private const val PAUSE_BUTTON_MAX_FONT_SCALE: Float = 1.3f

/** Windows 창의 정지 가림막: 캔버스를 통째로 가린다(판을 들여다보는 이득이 없게) · 정지 카드([이어하기]) 또는 3-2-1. 폰은 [GamesMiniGamePauseOverlay]. */
@Composable
private fun MiniGamePauseOverlay(pause: MiniGamePauseState, onResume: () -> Unit) {
    Box(
        Modifier.fillMaxSize().clip(RoundedCornerShape(14.dp)).background(GamesCanvasColors.panel.copy(alpha = 0.96f)),
        contentAlignment = Alignment.Center,
    ) {
        val countdown = pause.countdown
        if (pause.showsCard) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                AingIcon(AppIcon.PauseCircleFill, contentDescription = null, size = 36.dp, tint = GamesCanvasColors.primaryText)
                Text("일시정지", style = MaterialTheme.typography.titleMedium, color = GamesCanvasColors.primaryText)
                PillButton("이어하기", kind = PillKind.Filled, onClick = onResume)
            }
        } else if (countdown != null) {
            Text(countdown.toString(), style = MaterialTheme.typography.displayLarge.copy(fontWeight = FontWeight.ExtraBold), color = GamesCanvasColors.primaryText)
        }
    }
}

/**
 * **UI 루프** — 프레임 루프 · 손가락 · 그림 · 햅틱 · 보이스오버. 미니게임 화면이 쓰는 것과 같은 것이고 시험(대본 재생)이 이것을 통째로 몬다.
 *
 * INV-GamesMiniGameScreen-99a8a013 이식: **끌기 트래커 게임은 진행 중일 때만 다르다**([usesCanvasTracker] — 테트리스 · 폰 길건너): 테트리스는 한 번의 끌기가 여러 칸을
 *   만들고 행동도 셋(좌·우·소프트드롭)이고, 길건너는 쓸기 방향이 넷이라 래치로는 표현이 안 된다. 그때만 구동기의 제스처 트래커로 넘긴다. 시작 화면에서는 그 둘도 래치가
 *   판을 켠다(트래커로만 받으면 0.25초를 넘겨 천천히 뗀 사람에게 시작이 안 되고, 그건 '고장'으로 읽힌다). 갈래는 아래 [canvasGesture] 의 `isPlaying` 이다.
 * INV-GamesMiniGameScreen-48c66a1e 이식: 손가락 입력(`pointerInput`)은 **이 자리 하나**에 걸고, 게임 종류·진행 여부 갈래는 **핸들러 안**에 둔다 —
 *   종류로 수정자 자체를 갈라 붙이면 노드 정체성이 갈려 진행 중인 접촉이 끊긴다(Compose 는 키가 바뀌면 포인터 입력 코루틴을 다시 띄운다 —
 *   그래서 키는 구동기 하나다).
 */
@Composable
fun GamesMiniGameCanvasHost(
    controller: GamesPlayController,
    bestScore: Long,
    refreshHz: Int,
    art: MiniGameArt,
    modifier: Modifier = Modifier,
    reduceMotion: Boolean = false,
    frozen: Boolean = false,
    isPhone: Boolean = false,
) {
    val density = LocalDensity.current.density
    val kind = controller.kind
    // 순간에 맞춰 누르는 두 게임만 폰의 빠른 화면에서 120장까지. 나머지는 전처럼 60 가까이.
    val quick = isPhone && (kind == MiniGameKind.timingBar || kind == MiniGameKind.flappy)
    val targetFPS = if (quick) MiniGameFrameRate.quickFPS(refreshHz) else MiniGameFrameRate.targetFPS(refreshHz)
    MiniGameFrameLoop(running = controller.isPlaying && !frozen, refreshHz = refreshHz, targetFPS = targetFPS) { nanos ->
        controller.tick(MiniGameFramePacer.tickDate(nanos))
    }
    MiniGameHaptics(controller)
    val shape = RoundedCornerShape(14.dp)
    BoxWithConstraints(
        modifier
            .clip(shape)
            .background(GamesCanvasColors.panel)
            .border(1.dp, AingTheme.colors.separator, shape)
            .testTag(MiniGameScreenTags.CANVAS)
            .canvasGesture(controller, density, frozen, isPhone)
            // 폰: 정지 중 TalkBack 도 판을 못 읽는다(점수·조작이 스크림 뒤에 남으면 가린 것이 아니다).
            .then(if (isPhone && frozen) Modifier.clearAndSetSemantics { } else Modifier.canvasSemantics(controller, isPhone)),
    ) {
        // 한 칸 문턱은 **화면 셀 폭**이다(논리 13 × 배율) — 폭이 정해질 때마다 건넨다.
        val widthDp = maxWidth.value.toDouble()
        LaunchedEffect(controller, widthDp) { controller.updateCellWidth(TetrisLayout.cell * widthDp / TetrisLayout.logicalSize.width) }
        when (kind) {
            MiniGameKind.timingBar -> GamesTimingBarCanvas(controller.timing, bestScore, reduceMotion, Modifier.fillMaxSize())
            MiniGameKind.flappy -> GamesFlappyCanvas(controller.flappyShown, bestScore, reduceMotion, art, Modifier.fillMaxSize())
            MiniGameKind.tetris -> GamesTetrisCanvas(controller.tetris, bestScore, reduceMotion, Modifier.fillMaxSize())
            // 길건너 아잉이(v0.3.67): 그림은 ui crossy/ 한 벌(맥·iOS 의 3D 대신 Windows 와 같은 2.5D), 마스코트는 플래피와 같은 그림 경로(art).
            MiniGameKind.crossy -> CrossyCanvas(controller.crossy, bestScore, reduceMotion, art, Modifier.fillMaxSize(), touchControls = isPhone)
            // 아잉 언덕 드라이브(2026-12-06): 그림은 ui hill/ 한 벌(맥 HillDrawing 그대로 — 2D Canvas). "새 기록!"은 판을 시작할 때의 최고와 잰다
            // (끝난 판이 올라가면 허브 최고가 그 점수로 바뀐다 — 지금 최고와 재면 늘 "최고 N"). 판마다 [roundSerial] 이 열쇠다.
            MiniGameKind.hill -> {
                val bestAtStart = remember(controller, controller.roundSerial) { bestScore }
                HillCanvas(controller.hill, bestScore, bestAtStart, controller.hillCoffeePop, reduceMotion, art, Modifier.fillMaxSize())
            }
        }
    }
}

/**
 * 이 화면이 캔버스 입력을 끌기 트래커로 받는가. 판정은 코어 한 곳(`MiniGameKind.usesCanvasDragTracker`)에서 오고, 길건너만 폰 경로에서 켠다 —
 * 데스크톱 창의 클릭은 맥 마우스 다운처럼 **누르는 순간** 앞으로 한 칸이다(MiniGameCrossy.swift:209-211. 뗄 때 뛰면 늦고, 조작은 방향키가 맡는다).
 */
internal fun usesCanvasTracker(kind: MiniGameKind, isPhone: Boolean): Boolean =
    kind.usesCanvasDragTracker && (isPhone || kind != MiniGameKind.crossy)

/**
 * 캔버스 위 한 번의 접촉. 갈래는 **'진행 중인가'** 이지 종류가 아니다 — 시작 화면에서는 트래커 게임도 래치가 판을 켠다.
 *
 * 다 쓴 접촉 표시([swallowed])는 불리언이 아니라 **접촉 id** 다 — 끝(up)이 늘 오지 않는다(시스템 제스처·전화 수신으로 취소). 참인 채 남으면
 * 그다음 멀쩡한 탭의 회전이 대신 삼켜진다. 들어오는 길은 둘: ① 시작 래치가 판을 켠 그 접촉(안 삼키면 한 번의 탭이 시작과 회전을 둘 다 하고,
 * 그 손가락이 한 칸 폭 이상 흔들리면 새 판 첫 조각이 곧장 옆으로 간다) ② 그 접촉으로 끌던 도중에 판이 끝난 경우(같은 손가락이 새 판을 켜면
 * 트래커에 남은 앞 끌기의 축 잠금으로 첫 조각이 튄다. 길건너는 한 칸 더 뛴다).
 */
private fun Modifier.canvasGesture(controller: GamesPlayController, density: Float, frozen: Boolean, isPhone: Boolean): Modifier = pointerInput(controller, frozen, isPhone) {
    if (frozen) return@pointerInput
    fun toPoints(px: Float): Double = px / density.toDouble()
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false)
        // 순간에 맞춰 한 번 누르는 두 게임은 **닿는 손가락마다** 듣는다 — 두 엄지로 번갈아 치면 앞 손가락을 떼기 전에 다음 손가락이 닿는다.
        if (controller.kind == MiniGameKind.timingBar || controller.kind == MiniGameKind.flappy) {
            val wasPlaying = controller.isPlaying
            controller.tap(touchedAt = SwiftDate.fromReferenceDate(down.uptimeMillis / 1000.0))
            down.consume()
            // 타이밍 바: 판을 켠 누름이면 손을 다 뗄 때까지 다른 손가락을 안 듣는다 — 두 엄지로 같이 누르면 둘째가 첫 라운드를 0초 자리에서 멈춘다.
            val startedRound = controller.kind == MiniGameKind.timingBar && !wasPlaying && controller.isPlaying
            do {
                val event = awaitPointerEvent()
                event.changes.forEach { change ->
                    if (!startedRound && change.changedToDownIgnoreConsumed()) controller.tap(touchedAt = SwiftDate.fromReferenceDate(change.uptimeMillis / 1000.0))
                    change.consume()
                }
            } while (event.changes.any { it.pressed })
            return@awaitEachGesture
        }
        val start = MiniGamePoint(toPoints(down.position.x), toPoints(down.position.y))
        val startMillis = down.uptimeMillis
        fun date(millis: Long): SwiftDate = SwiftDate.fromReferenceDate(millis / 1000.0)
        val usesTracker = usesCanvasTracker(controller.kind, isPhone)
        var swallowed = false
        var playContact = false
        // 첫 변화(= 누름) — 래치 또는 트래커.
        if (usesTracker && controller.isPlaying) {
            playContact = true
            controller.canvasDragChanged(start, MiniGameSize(0.0, 0.0), date(startMillis))
        } else {
            val wasPlaying = controller.isPlaying
            controller.tap()
            if (usesTracker && !wasPlaying && controller.isPlaying) swallowed = true
        }
        down.consume()
        var lastTranslation = MiniGameSize(0.0, 0.0)
        var lastMillis = startMillis
        while (true) {
            val event = awaitPointerEvent()
            val change = event.changes.firstOrNull { it.id == down.id } ?: break
            lastTranslation = MiniGameSize(toPoints(change.position.x) - start.x, toPoints(change.position.y) - start.y)
            lastMillis = change.uptimeMillis
            if (!change.pressed) break
            change.consume()
            if (!usesTracker || swallowed) continue
            if (!controller.isPlaying) {
                // 이 접촉이 끌던 판이 방금 끝났다(상한·탑아웃) — 같은 손가락이 새 판을 켜면 안 된다.
                if (playContact) swallowed = true
                continue
            }
            playContact = true
            controller.canvasDragChanged(start, lastTranslation, date(lastMillis))
        }
        // 끝(뗌) — 트래커 게임만: 다 쓴 접촉이 아니고 판이 진행 중이면 탭 판정(테트리스 시계 회전 · 길건너 앞으로 한 칸).
        if (usesTracker && !swallowed && controller.isPlaying) controller.canvasDragEnded(lastTranslation, date(lastMillis))
    }
}

/**
 * 보이스오버(TalkBack). 기본 동작: 진행 중이면 시계 회전, 시작 전·결과면 새 판(구동기가 가른다).
 * 테트리스에는 **직접 조작을 걸지 않는다**(셀이 15~18 인 판에서 눈 없이 겨냥하라는 뜻이라 실질 조작이 불가능하다) — 버튼이 없는 조작만 액션으로 낸다.
 */
private fun Modifier.canvasSemantics(controller: GamesPlayController, isPhone: Boolean): Modifier = semantics {
    contentDescription = if (controller.kind == MiniGameKind.crossy && !isPhone) GamesMiniGameText.crossyDesktopCanvasAccessibility() else GamesMiniGameText.canvasAccessibility(controller.kind)
    stateDescription = accessibilityValue(controller, isPhone)
    role = Role.Button
    onClick { controller.tap(); true }
    if (controller.kind == MiniGameKind.tetris && controller.isPlaying) {
        customActions = listOf(
            CustomAccessibilityAction(GamesMiniGameText.tetrisMoveLeft) { controller.moveLeftOneCell(); true },
            CustomAccessibilityAction(GamesMiniGameText.tetrisMoveRight) { controller.moveRightOneCell(); true },
            CustomAccessibilityAction(GamesMiniGameText.tetrisSoftDrop) { controller.softDropOneCell(); true },
        )
    }
}

/** 보이스오버 값. 테트리스는 **느린 값만**(점수·레벨·줄) — 조각 자리를 넣으면 읽는 동안 값이 계속 바뀐다. */
internal fun accessibilityValue(controller: GamesPlayController, isPhone: Boolean = false): String = when (controller.kind) {
    MiniGameKind.timingBar -> {
        val phase = controller.timing.phase
        if (phase is TimingBarGame.Phase.Finished) "총점 ${phase.total}"
        else if (controller.isPlaying) "라운드 ${maxOf(1, controller.timing.round)}, 총점 ${controller.timing.total}"
        else GamesMiniGameText.startAction
    }
    MiniGameKind.flappy ->
        if (controller.flappy.phase == FlappyGame.Phase.Result || controller.isPlaying) "${controller.flappy.score}점" else GamesMiniGameText.startAction
    MiniGameKind.tetris -> {
        val game = controller.tetris
        if (game.phase == TetrisGame.Phase.Ready) GamesMiniGameText.startAction
        else GamesMiniGameText.tetrisValue(game.score, game.scoreLevel, game.lines)
    }
    // 값은 느린 것만(점수) — 자리를 넣으면 읽는 동안 값이 계속 바뀐다.
    MiniGameKind.crossy ->
        if (controller.crossy.phase == CrossyGame.Phase.Result || controller.isPlaying) "${controller.crossy.score}점"
        else if (isPhone) GamesMiniGameText.startAction else GamesMiniGameText.crossyStartAction
    // 언덕: "533 미터, 커피 64%, 언덕"(설계서 §5.3). 시작 전이면 출발 안내, 결과면 거리 글자 하나(아이폰 accessibilityValue 와 같다 —
    // 끝난 판의 커피 · 단계는 읽을 까닭이 없다. 다른 넷의 결과 값 "N점" 과 같은 모양).
    MiniGameKind.hill -> {
        val game = controller.hill
        when (game.phase) {
            HillGame.Phase.Ready -> GamesMiniGameText.hillStartAction
            HillGame.Phase.Result -> MiniGameKind.hill.scoreText(game.score)
            HillGame.Phase.Running, is HillGame.Phase.Over ->
                GamesMiniGameText.hillValue(game.score, game.fuelPermille / 10, HillDrawing.stageName(game.stage))
        }
    }
}

/** 햅틱 네 채널(serial 이 오를 때만 — 처음 값은 기준이다). */
@Composable
private fun MiniGameHaptics(controller: GamesPlayController) {
    val haptics = LocalHapticFeedback.current
    DisposableEffect(controller, haptics) {
        controller.onTapLanded = { haptics.performHapticFeedback(HapticFeedbackType.SegmentTick) }
        onDispose { controller.onTapLanded = null }
    }
    SerialHaptic(controller.hardDropSerial) { haptics.performHapticFeedback(HapticFeedbackType.ContextClick) }
    SerialHaptic(controller.lineClearSerial) { haptics.performHapticFeedback(HapticFeedbackType.LongPress) }
    SerialHaptic(controller.gameOverSerial) { haptics.performHapticFeedback(HapticFeedbackType.Reject) }
}

@Composable
private fun SerialHaptic(serial: Int, fire: () -> Unit) {
    val initial = remember { serial }
    val action by rememberUpdatedState(fire)
    LaunchedEffect(serial) { if (serial != initial) action() }
}

// MARK: 테트리스 — 버튼 줄

/**
 * 캔버스와 같은 폭 W. [홀드][반시계][즉시 내리기] — 간격 8·16 을 뺀 쓸 폭을 26 : 30 : 44 로 나눈다.
 * **확인 대화상자를 넣지 마라**(즉시 내리기에도): L15 부터 20G 라 조각이 스폰과 같은 틱에 접지하고 락딜레이가 0.16초다 — 확인창 한 번이 그 예산 전부다.
 */
@Composable
private fun TetrisControls(controller: GamesPlayController, width: Dp, frozen: Boolean) {
    val usable = (width - AingDimens.space2 - AingDimens.space4).coerceAtLeast(0.dp)
    // 정지 중 버튼 줄은 죽어 있다(구동기가 입력을 막지만, 눌러도 조용한 버튼이 멀쩡해 보이면 안 된다). 누름은 위 막이 받는다 — 터치-다운 버튼이 눌린 색을 내지 않게.
    Box(Modifier.width(width).then(if (frozen) Modifier.alpha(0.35f).clearAndSetSemantics { } else Modifier)) {
        TetrisControlRow(controller, width, usable)
        if (frozen) {
            Box(
                Modifier.matchParentSize().pointerInput(Unit) {
                    awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() }
                },
            )
        }
    }
}

@Composable
private fun TetrisControlRow(controller: GamesPlayController, width: Dp, usable: Dp) {
    Row(Modifier.width(width)) {
        TetrisControlButton(
            GamesMiniGameText.tetrisHold, AppIcon.FilterNone, usable * 0.26f, isSpent = controller.tetris.holdUsed,
            firesOnTouchDown = true, tag = MiniGameScreenTags.HOLD, spentValue = GamesMiniGameText.tetrisHoldSpent,
        ) { controller.hold() }
        // 죽은 간격이다 — 버튼 쪽으로 넓히지 마라.
        Spacer(Modifier.width(AingDimens.space2))
        TetrisControlButton(
            GamesMiniGameText.tetrisRotateCounterClockwise, AppIcon.RotateLeft, usable * 0.30f, firesOnTouchDown = true, tag = MiniGameScreenTags.ROTATE,
        ) { controller.rotate(clockwise = false) }
        Spacer(Modifier.width(AingDimens.space4))
        TetrisControlButton(
            GamesMiniGameText.tetrisHardDrop, AppIcon.VerticalAlignBottom, usable * 0.44f, firesOnTouchDown = false, tag = MiniGameScreenTags.HARD_DROP,
        ) { controller.hardDrop() }
    }
}

/**
 * 조작 버튼 한 개 — 아이콘 위 + 글자 아래 · 높이 48 · **틴트**(채운 버튼은 화면당 하나라는 규약 — 하나도 채우지 않는다). 눌림은 **색만**.
 * 발화 시점이 둘: 홀드·반시계는 **터치-다운**(20G 구간에서는 뗌을 기다릴 여유가 없다), 즉시 내리기만 **터치-업 안쪽**(끌어 빼면 취소 —
 * 잘못 누르면 그 판이 끝난다). 소진(홀드를 이미 씀)은 채움을 빼고 글자를 한 단계 내린다 — **비활성으로 만들지 않는다**(조각마다 꺼졌다 켜져
 * 보이스오버가 버튼을 목록에서 뺐다 넣었다 한다).
 */
@Composable
internal fun TetrisControlButton(
    title: String,
    icon: AppIcon,
    width: Dp,
    firesOnTouchDown: Boolean,
    tag: String,
    isSpent: Boolean = false,
    spentValue: String? = null,
    action: () -> Unit,
) {
    val colors = AingTheme.colors
    var pressed by remember { mutableStateOf(false) }
    val onAction by rememberUpdatedState(action)
    val ink = if (isSpent) colors.label2 else colors.accent
    val press = if (firesOnTouchDown) {
        // INV-GamesMiniGameScreen-e292b3f8 이식: 눌림은 **접촉 하나**에 묶는다(불리언 래치가 아니다) — 끝(up/cancel)이 오지 않아도 다음 접촉은 새 id 라
        //   늘 통과한다. 래치가 굳어 버튼이 화면을 떠날 때까지 죽는 길(홈 끌어 올리기·전화 수신)을 막는다. 남는 것은 눌린 색뿐이다.
        Modifier.pointerInput(Unit) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                pressed = true
                onAction()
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
        }
    } else {
        Modifier.clickable(role = Role.Button) { onAction() }
    }
    Column(
        Modifier
            .width(width)
            .height(MiniGameBoardSize.tetrisControls)
            .clip(CircleShape)
            .background(if (isSpent) androidx.compose.ui.graphics.Color.Transparent else colors.accentTint)
            .then(if (isSpent) Modifier.border(1.dp, colors.separator, CircleShape) else Modifier)
            .alpha(if (pressed) 0.75f else 1f)
            .testTag(tag)
            .semantics {
                contentDescription = title
                role = Role.Button
                if (isSpent && spentValue != null) stateDescription = spentValue
                onClick { onAction(); true }
            }
            .then(press),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        AingIcon(icon, contentDescription = null, size = 17.dp, tint = ink)
        Text(title, style = MaterialTheme.typography.labelSmall, color = ink, maxLines = 1)
    }
}

// MARK: 순위 — [오늘 | 역대]

/**
 * 순위 절. 폰 경로는 머리에 **[오늘 | 역대] 전환**이 붙는다(상태는 허브 하나 — `hub.boardScope`). 두 판이 같은 행을 쓰고 [역대] 만 점수 앞에 작은 날짜가 붙는다.
 * **[오늘] 에만 있는 것 둘**: 어제 1등 · 상금·정족수 줄. [역대] 바닥은 규칙·날짜 두 줄이다. 머리 오른쪽 자리는 전환이 쓰므로 폰의 정족수 줄은 바닥으로 내려간다(좁은 폰 머리에 함께 몰면 제목이 꺾인다).
 * Windows(기본값)는 지금 그대로 오늘 판 + 머리 정족수다.
 */
@Composable
private fun MiniGameRankings(store: GamesStore, kind: MiniGameKind, myUserID: String?, isPhone: Boolean) {
    val hub = store.miniGames
    val colors = AingTheme.colors
    val state = hub.boards[kind] ?: GamesMiniGameBoard()
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val showsAllTime = isPhone && hub.boardScope == MiniGameBoardScope.allTime
    val quorum = if (state.knowsPlayerCount) GamesMiniGameText.quorumCaption(state.entries.size) else null
    // 정족수 줄은 사람 수를 알 때만 — 불러오지 못했거나 불러오는 중이면 "아무도 안 했어요"라고 말하지 않는다.
    SectionHeader(
        if (isPhone) hub.boardScope.boardTitle else GamesMiniGameText.rankTitle,
        trailing = when {
            isPhone -> SectionTrailing.Custom { GamesBoardScopePicker(hub.boardScope) { hub.selectBoardScope(it) } }
            quorum != null -> SectionTrailing.Label(quorum)
            else -> SectionTrailing.None
        },
        modifier = Modifier.padding(start = AingDimens.titleMargin - AingDimens.sideMargin, end = AingDimens.titleMargin - AingDimens.sideMargin, top = 4.dp, bottom = 8.dp),
    )
    // 어제 1등은 **자기 그룹**(순위 탭과 같은 꼴) — '오늘 순위' 첫 행처럼 읽히지 않게 떼어 둔다.
    if (!showsAllTime) state.yesterdayWinner?.let { winner ->
        ChampionRow(
            GamesMiniGameText.yesterdayChampion, winner.name, winner.center, GamesMiniGameText.score(winner.score, kind),
            if (winner.awarded) GamesMiniGameText.rubyPrizes[0] else null, Modifier.padding(bottom = 12.dp),
        )
    }
    if (showsAllTime) {
        InsetGroup { MiniGameAllTimeRows(store, kind, myUserID) }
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
                        LoadFailureRow(GamesMiniGameText.failedCaption, isRetrying = state.loading) {
                            scope.launch { hub.loadBoard(kind, withWinner = true) }
                        }
                    MobileLoadKnowledge.Placeholder.loading -> LoadingRow(GamesMiniGameText.loadingCaption)
                    MobileLoadKnowledge.Placeholder.empty, MobileLoadKnowledge.Placeholder.rows ->
                        Text(GamesMiniGameText.emptyBoard, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                }
            }
        } else {
            state.entries.forEachIndexed { index, entry ->
                MiniGameRankRow(index + 1, entry, entry.userID == myUserID, index == state.entries.size - 1, kind)
            }
        }
    }
    val footer = if (isPhone) GamesMiniGameText.prizeFooterLines(if (state.knowsPlayerCount) state.entries.size else null, hub.todayBoardIsGroup)
    else listOf(GamesMiniGameText.prizeCaption)
    footer.forEachIndexed { index, line ->
        Text(
            line, style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2,
            modifier = Modifier.padding(start = AingDimens.titleMargin - AingDimens.sideMargin, top = if (index == 0) AingDimens.space2 else 2.dp),
        )
    }
}

/** [역대] 줄. 빈 자리의 문구와 [다시 시도] 여부는 허브의 판정 하나에서 온다(`allTimeEmptyText` · `allTimeShowsRetry`). */
@Composable
private fun MiniGameAllTimeRows(store: GamesStore, kind: MiniGameKind, myUserID: String?) {
    val hub = store.miniGames
    val entries = hub.allTimeBoard
    if (entries.isEmpty()) {
        GroupRow(dividerInset = null) {
            when {
                hub.allTimeShowsRetry -> LoadFailureRow(hub.allTimeEmptyText, isRetrying = hub.allTimeLoading) { hub.loadAllTimeBoard() }
                !hub.allTimeLoaded -> LoadingRow(hub.allTimeEmptyText)
                else -> Text(hub.allTimeEmptyText, style = MaterialTheme.typography.bodyMedium, color = AingTheme.colors.label2)
            }
        }
    } else {
        entries.forEachIndexed { index, entry ->
            MiniGameRankRow(index + 1, entry.rankRowEntry, entry.userID == myUserID, index == entries.size - 1, kind, entry.dayCaption)
        }
    }
}

/**
 * 순위 한 줄(순위 탭과 같은 꼴 — 아잉 탱크 화면도 이 한 벌을 쓴다 · [score] 는 게임 점수 글): 등수 원 · 얼굴 · 이름(+ 센터 · '나') · 점수. 내 행 = 파랑 6%. [오늘]과 [역대]가 이 한 벌을 나눠 쓴다 — 두 벌이면 열 규격이 언젠가 갈린다.
 * @param dateCaption [역대] 줄의 작은 날짜("9/13" — 그 점수를 처음 낸 날). 점수 **앞**이고 한 단 흐리다. [오늘] 판은 null.
 */
@Composable
internal fun MiniGameRankRow(
    rank: Int,
    entry: MiniGameBoardEntry,
    isMe: Boolean,
    isLast: Boolean,
    kind: MiniGameKind? = null,
    dateCaption: String? = null,
    // 아잉 탱크(12-07)는 점수 칸 글을 따로 넘긴다(TankBoardText.score — 판 수 · 시간). null = 미니게임 종류([kind]) 글.
    score: String? = null,
) {
    val colors = AingTheme.colors
    GroupRow(
        dividerInset = if (isLast) null else AingDimens.cardPadding + 24.dp + AingDimens.space3 + 30.dp + AingDimens.space3,
        minHeight = 48.dp,
        padding = androidx.compose.foundation.layout.PaddingValues(horizontal = AingDimens.cardPadding, vertical = 7.dp),
        isHighlighted = isMe,
        modifier = Modifier.semantics(mergeDescendants = true) { },
    ) {
        RankBadge(rank)
        PersonAvatar(entry.name, entry.userID, 30.dp, url = entry.avatarURL?.absoluteString)
        PersonName(entry.name, Modifier.weight(1f), center = entry.center, isMe = isMe)
        if (dateCaption != null) Text(dateCaption, style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = TNUM), color = colors.label3Text, maxLines = 1)
        Text(score ?: kind?.let { GamesMiniGameText.score(entry.bestScore, it) }.orEmpty(), style = MaterialTheme.typography.titleSmall.copy(fontFeatureSettings = TNUM), color = colors.label)
    }
}
