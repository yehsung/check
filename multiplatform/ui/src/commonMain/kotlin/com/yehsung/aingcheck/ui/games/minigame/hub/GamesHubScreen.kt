// 원본: Sources/CheckMobileKit/Games/GamesTab.swift @ 3bd04bd (게임 탭 — 타일 · 오목/체스/1:1 테트리스 카드 · 오늘 내 순위 · 지금 대결 중)
// 원본: Sources/CheckMobileKit/Games/GamesComponents.swift:233-414 @ 3bd04bd (GamesLiveMatchRow — 허브 쪽 몫: 관전 입구 없이 관전자 수만)
// 아잉 큐브 카드는 ios-1017 설계서 §3(대결 절의 테트리스 옆 — 칩·보조 줄 서열은 core GamesRummyCard). 스토어가 없는 조립(Windows)에는 카드가 서지 않는다.
// 아잉 뒤집기 카드는 큐브 아래 다섯째(iOS 1.0.17 GamesTab `reversiCard` · 서열 core GamesReversiCard). 스토어가 없으면(떼어 내기 깃발 끔 · Windows) 서지 않는다.
//
// 게임 탭 첫 화면(SPEC-ios §3.5 · w15 시안 B 07): 큰 제목 + 상품 부제 · 오른쪽 위 루비 유리 알약(→ 상점) · 미니게임 타일(2열 격자) ·
// 1:1 오목·체스·테트리스 카드 · 오늘 내 순위 · 지금 대결 중(오목 — 로비를 이미 알 때만, 새 조회를 더하지 않는다).
// 미니게임 칸은 phoneCases(iOS 와 같은 넷 — 길건너 포함)를 미니게임 표시 깃발 MiniGameExposure 가 좁힌 목록이다.
// 경로(쌓기·딥링크)는 셸(K11 조립)이 쥔다 — 이 화면은 [onOpen] 으로 목적지를 넘기기만 한다. 대국 중 화면 꺼짐 방지는 화면이 쓰지 않는다
// (주인은 스토어 하나 — GamesStore.installIdleTimerSink, Android 싱크는 screens/games/hub GamesKeepScreenOn).
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import com.yehsung.aingcheck.ui.games.tank.TankTabThumbnail
import com.yehsung.aingcheck.ui.games.tank.TankTags
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPhoneText
import com.yehsung.aingcheck.core.stores.chess.ChessPhoneText
import com.yehsung.aingcheck.core.stores.chess.ChessRecord
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.games.GamesText
import com.yehsung.aingcheck.core.stores.games.GomokuPhoneText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuLiveMatch
import com.yehsung.aingcheck.core.stores.gomoku.GomokuRecord
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameBoard
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.core.stores.reversi.GamesReversiCard
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelPhoneText
import com.yehsung.aingcheck.core.stores.rummy.GamesRummyCard
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.tetris.GamesTetrisDuelCard
import com.yehsung.aingcheck.core.stores.tetris.TetrisPhoneText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.RubyBalanceChip
import com.yehsung.aingcheck.ui.components.RubyChipStyle
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerTabThumbnail
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerTags
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.kit.AingChip
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.RankBadge
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionTrailing
import com.yehsung.aingcheck.ui.games.minigame.kit.StakeLine
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.minigame.kit.WatcherBadge
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 오목·체스 카드가 읽는 사실 중 게임 탭 문(GamesContext 의 GamesGomokuLink·GamesBoardGameLink)에 **없는** 것들(W2-d 스토어 값).
 * 조립(K11)이 [of] 로 진짜 스토어를 건넨다. 시험·스냅숏은 손으로 채운다.
 */
interface GamesHubBoardFacts {
    val gomokuRecord: GomokuRecord?
    val gomokuHasOutgoing: Boolean

    /** 받은함 조회가 실패했고 아는 받은 신청이 없다(Swift `gomoku.inboxLoadFailed && gomoku.incoming.isEmpty`). */
    val gomokuInboxFailedEmpty: Boolean

    /** 지금 대결 중(오목 로비가 이미 아는 것 — 허브는 새 조회를 더하지 않는다). */
    val gomokuLiveMatches: List<GomokuLiveMatch>
    val chessRecord: ChessRecord?
    val chessHasIncoming: Boolean
    val chessHasOutgoing: Boolean

    /** 당겨서 새로고침의 오목·체스 몫(Swift `gomoku.loadInbox()` · `chess.refreshLobby()`). */
    suspend fun refreshBoardGames()

    companion object {
        /** 진짜 스토어 둘(W2-d)을 잇는다. */
        fun of(gomoku: com.yehsung.aingcheck.core.stores.gomoku.GomokuStore, chess: com.yehsung.aingcheck.core.stores.chess.ChessStore): GamesHubBoardFacts =
            object : GamesHubBoardFacts {
                override val gomokuRecord: GomokuRecord? get() = gomoku.record
                override val gomokuHasOutgoing: Boolean get() = gomoku.outgoing != null
                override val gomokuInboxFailedEmpty: Boolean get() = gomoku.inboxLoadFailed && gomoku.incoming.isEmpty()
                override val gomokuLiveMatches: List<GomokuLiveMatch> get() = gomoku.liveMatches
                override val chessRecord: ChessRecord? get() = chess.record
                override val chessHasIncoming: Boolean get() = chess.visibleIncoming != null
                override val chessHasOutgoing: Boolean get() = chess.outgoing != null
                override suspend fun refreshBoardGames() {
                    gomoku.loadInbox()
                    chess.refreshLobby()
                }
            }
    }
}

/** 게임 탭 꼬리표(시험·계측). */
object GamesHubTags {
    fun tile(kind: MiniGameKind): String = "games.hub.tile.${kind.rawValue}"
    fun rankRow(kind: MiniGameKind): String = "games.hub.rank.${kind.rawValue}"
    const val GOMOKU: String = "games.hub.gomoku"
    const val CHESS: String = "games.hub.chess"
    const val TETRIS_DUEL: String = "games.hub.tetrisDuel"
    const val RUMMY: String = "games.hub.rummy"
    const val REVERSI: String = "games.hub.reversi"
    const val CROSSY_DUEL: String = "games.hub.crossyDuel"
    const val TUG: String = "games.hub.tug"
    const val YUT: String = "games.hub.yut"
    const val ALKKAGI: String = "games.hub.alkkagi"
    const val MAHJONG: String = "games.hub.mahjong"
    const val HILL_DUEL: String = "games.hub.hillDuel"
    const val BUMP_SOCCER: String = BumpSoccerTags.CARD
    const val TANK: String = TankTags.CARD
}

/**
 * 아잉 박치기 축구 카드 재료 — **폰 조립만 넣는다**(null = 카드 없음: 데스크톱 · Windows 창엔 입구가 없다).
 * 카드는 다른 판이 흘러도 막지 않는다(아이폰 `bumpSoccerCard` — 연습은 서버 없이 돌고, 1:1 신청 · 수락은 1:1 화면이 들어올 때 화면 안에서 막는다).
 * [lockReason] = 그룹 잠금 까닭(null = 열림). 지금은 자리만 — 판 14 와 합칠 때 실제 막힘(GameBlocks · `bump_soccer`)에 잇는다.
 */
class GamesHubBumpSoccer(
    val lockReason: () -> String? = { null },
    /**
     * 1:1 칩(12-08 — 카드는 연습 카드 자리 그대로, 1:1 은 카드 뒤 화면에 있다). null = 칩 없음. 폰 조립은 [GamesHubBumpSoccer.duelChip] 으로
     * 문이 열렸을 때만 '받은 신청 N건' · '대국 중' 을 넘긴다(문이 닫히면 받은 신청 칩 · 배지가 함께 숨는다).
     */
    val chip: () -> String? = { null },
) {
    companion object {
        /** 1:1 칩 한 줄 — 문이 닫혔거나 스토어가 없으면 null. 진행 판이 받은 신청보다 앞선다(다른 1:1 카드와 같은 순서). */
        fun duelChip(store: GamesStore): String? {
            if (!store.bumpSoccerEntryVisible) return null
            val incoming = store.bumpSoccer?.visibleInvites?.size ?: 0
            return when {
                store.hasLiveBumpSoccerMatch -> GamesText.activeMatchChip
                incoming > 0 -> GamesText.incomingChip(incoming)
                else -> null
            }
        }
    }
}

/**
 * 아잉 탱크 카드 재료 — **폰 조립만 넣는다**(null = 카드 없음: 데스크톱 · Windows 창엔 입구가 없다 — 설계서 §7.3).
 * 혼자 판이라 다른 판이 흘러도 막지 않는다(박치기 축구 카드와 같은 꼴). [lockReason] = 그룹 잠금 까닭(null = 열림) — 지금은 자리만,
 * 그룹 게임 막기 배선이 들어올 때 `tank` 키의 실제 막힘에 잇는다.
 */
class GamesHubTank(
    val lockReason: () -> String? = { null },
    /** 오늘 순위표 내 등수(1부터 · 없으면 null) — 칸 딱지 '1위 · 13번째 판 · 1:23.4'(아이폰은 탱크가 미니게임 종류라 허브가 함께 받는다). */
    val todayRank: () -> Int? = { null },
    /** 오늘 순위표 내 점수(탱크 점수 정수 · 없으면 null = 딱지 없음). */
    val todayBest: () -> Int? = { null },
    /** 게임 고르기를 열 때 오늘 순위를 받는다(폰 조립이 스로틀 — 미니게임 요약과 같은 60초 · 새 판이 올라갔으면 바로). */
    val refresh: suspend () -> Unit = {},
)

/** 이 빌드 게임 탭에 서는 미니게임(폰 노출 규칙 ∩ 표시 깃발). 타일·오늘 내 순위·새로고침이 **같은 한 목록**을 본다. */
val hubMiniGames: List<MiniGameKind> get() = MiniGameExposure.visible

@Composable
fun GamesHubScreen(
    store: GamesStore,
    facts: GamesHubBoardFacts,
    art: MiniGameArt,
    now: () -> SwiftDate,
    onOpen: (GamesDestination) -> Unit,
    onOpenShop: () -> Unit,
    onOpenRankings: () -> Unit,
    modifier: Modifier = Modifier,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
) {
    LaunchedEffect(store) { store.hubDidAppear() }
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background).verticalScroll(rememberScrollState())) {
        Row(
            Modifier.fillMaxWidth().padding(start = AingDimens.titleMargin, end = AingDimens.sideMargin, top = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(GamesText.tabTitle, style = MaterialTheme.typography.headlineLarge, color = colors.label, modifier = Modifier.weight(1f))
            RubyBalanceChip(store.rubyBalance, rememberRubyArt(22f), style = RubyChipStyle.Toolbar, onClick = onOpenShop)
        }
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(bottom = 24.dp)) {
            Text(
                GamesMiniGameText.prizeCaption, style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
            )
            MiniGameTiles(store, art, onOpen, Modifier.padding(top = 14.dp))
            GomokuCard(store, facts, onOpen, Modifier.padding(top = 12.dp))
            ChessCard(store, facts, onOpen, Modifier.padding(top = 12.dp))
            TetrisDuelCard(store, onOpen, Modifier.padding(top = 12.dp))
            RummyCard(store, onOpen, Modifier.padding(top = 12.dp))
            ReversiCard(store, onOpen, Modifier.padding(top = 12.dp))
            CrossyDuelCard(store, onOpen, Modifier.padding(top = 12.dp))
            AlkkagiCard(store, onOpen, Modifier.padding(top = 12.dp))
            MahjongCard(store, onOpen, Modifier.padding(top = 12.dp))
            TugCard(store, onOpen, Modifier.padding(top = 12.dp))
            YutCard(store, onOpen, Modifier.padding(top = 12.dp))
            HillDuelCard(store, onOpen, Modifier.padding(top = 12.dp))
            if (bumpSoccer != null) BumpSoccerHubCard(bumpSoccer, onOpen, Modifier.padding(top = 12.dp))
            if (tank != null) TankHubCard(tank, onOpen, Modifier.padding(top = 12.dp))
            TodayRanks(store, art, onOpen, onOpenRankings)
            LiveMatches(facts, now)
        }
    }
}

// MARK: 미니게임 타일

@Composable
private fun MiniGameTiles(store: GamesStore, art: MiniGameArt, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val fontScale = LocalDensity.current.fontScale
    val kinds = store.miniGames.visibleKinds
    // 큰 글자: 한 열(반 폭 타일에서는 "오늘 최고 874점 · 3위"가 낱글자로 꺾인다). 보통은 2열 격자.
    val columns = if (fontScale >= 1.3f) 1 else 2
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        kinds.chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                row.forEach { kind -> MiniGameTile(store, kind, art, onOpen, Modifier.weight(1f)) }
                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun MiniGameTile(store: GamesStore, kind: MiniGameKind, art: MiniGameArt, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val hub = store.miniGames
    val colors = AingTheme.colors
    // 〔판 14〕 그룹이 막은 미니게임: 흐린 타일 + 자물쇠 + 까닭 한 줄(오늘 기록 줄 자리) · 눌러도 열리지 않는다.
    val lock = store.miniGameGroupLock(kind)
    val line = lock ?: GamesText.todayLine(hub.myTodayBest(kind), hub.myRank(kind), hub.boards[kind] ?: GamesMiniGameBoard(), kind)
    val shape = RoundedCornerShape(AingDimens.groupRadius)
    Column(
        modifier.clip(shape).background(colors.surface, shape).alpha(if (lock != null) 0.55f else 1f)
            .clickable(enabled = lock == null, role = Role.Button, onClickLabel = lock ?: "${kind.title} 게임을 열어요") { onOpen(GamesDestination.MiniGame(kind)) }
            .semantics(mergeDescendants = true) { }
            .testTag(GamesHubTags.tile(kind)),
    ) {
        Box {
            MiniGameTileArt(kind, art, Modifier.fillMaxWidth().height(112.dp))
            if (lock != null) {
                Box(
                    Modifier.align(Alignment.TopEnd).padding(8.dp).clip(RoundedCornerShape(50)).background(colors.surface).padding(6.dp)
                        .semantics { contentDescription = GameBlockText.lockedBadge },
                ) { AingIcon(AppIcon.LockFill, contentDescription = null, size = 16.dp, tint = colors.label) }
            }
        }
        Column(Modifier.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 13.dp), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(kind.title, style = rowTitleStyle(), color = colors.label)
            Text(line, style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2)
        }
    }
}

// MARK: 1:1 카드 셋 — 같은 모양(썸네일 60 · 제목 · 부제 · 칩 + 보조 한 줄 · 꺾쇠)

@Composable
private fun BoardGameCard(
    title: String,
    subtitle: String,
    chip: String?,
    detail: String?,
    blocked: Boolean,
    lock: String?,
    openHint: String,
    tag: String,
    modifier: Modifier,
    thumbnail: @Composable () -> Unit,
    onClick: () -> Unit,
) {
    val colors = AingTheme.colors
    // 〔판 14 · 그룹 게임 잠그기〕 그룹이 막은 게임: 자물쇠 + 까닭 한 줄 · 눌러도 들어가지 않는다(인계 §4). 바쁨(다른 판이 흐름)보다 앞선다 —
    //   바쁨은 판이 끝나면 풀리지만 막힘은 그룹이 풀 때까지 남으므로 오래 가는 까닭을 먼저 말한다.
    val locked = lock != null
    val chip = if (locked) GameBlockText.lockedBadge else chip
    val detail = lock ?: detail
    val disabled = blocked || locked
    InsetGroup(
        modifier.alpha(if (disabled) 0.55f else 1f)
            .clickable(enabled = !disabled, role = Role.Button, onClickLabel = lock ?: openHint, onClick = onClick)
            .semantics(mergeDescendants = true) { }
            .testTag(tag),
    ) {
        Row(Modifier.padding(horizontal = AingDimens.cardPadding, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            thumbnail()
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(title, style = rowTitleStyle(), color = colors.label)
                Text(subtitle, style = rowSubtitleStyle(), color = colors.label2)
                if (chip != null || detail != null) {
                    Row(Modifier.padding(top = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (chip != null) AingChip(chip, tint = if (locked) colors.label2 else colors.accent)
                        if (detail != null) Text(detail, style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2)
                    }
                }
            }
            AingIcon(if (locked) AppIcon.LockFill else AppIcon.ChevronRight, contentDescription = null, size = 18.dp, tint = colors.label3)
        }
    }
}

/**
 * 아잉 탱크 카드(12-08 — 혼자 판). 들어가면 시작 카드([처음부터] [N번째 판부터]). 칩 · 보조 줄이 없다. 그룹이 막았으면 다른 카드와 같은 잠금 꼴.
 */
@Composable
internal fun TankHubCard(facts: GamesHubTank, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    BoardGameCard(
        TankPhoneText.title, TankPhoneText.cardSubtitle, null, null, false, facts.lockReason(), TankPhoneText.cardOpenHint,
        GamesHubTags.TANK, modifier, { TankTabThumbnail() },
    ) { onOpen(GamesDestination.Tank) }
}

private fun gomokuRecordLine(record: GomokuRecord?): String? = record?.let { GomokuPhoneText.recordTitle + " " + "${it.wins}승 ${it.losses}패 ${it.draws}무" }

@Composable
private fun GomokuCard(store: GamesStore, facts: GamesHubBoardFacts, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    // 〔판 13 · G14〕 오목 신청만 — [GamesStore.badgeCount] 가 아니다(탭 배지에는 큐브 · 뒤집기 · 1:1 신청도 들어간다 · 아이폰 gomokuIncomingCount 와 같다).
    val incoming = store.gomokuIncomingCount
    val gomoku = store.context.gomoku
    // INV-GamesTab-805914bf 이식: 한 사람 한 판(B8) — **이 방향은 클라밖에 막는 데가 없다.** 서버의 오목 게이트는 체스·테트리스를 모르므로 다른 판이 흐르는 동안
    //   이 카드를 열어 두면 오목 로비의 [수락]으로 오목이 시작되고 판돈이 걸린 판이 조용히 시간패한다. 화면을 **아예 열지 않는 것**이 그 수락을 막는 유일한
    //   길이다(카드 비활성). 딥링크로 들어오는 같은 길은 GamesStore.routeStep 이 막는다 — 두 입구가 짝이다.
    val blockedBy = store.gomokuEntryBlock
    // AI 판은 받은 신청을 가리지 않는다 — 규칙과 까닭은 GamesText.hubShowsActiveMatch.
    val active = GamesText.hubShowsActiveMatch(store.hasActiveGomokuMatch, gomoku.isAIMatch, incoming)
    val line = GamesText.gomokuLine(incoming, active, facts.gomokuHasOutgoing, facts.gomokuInboxFailedEmpty)
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        active -> GamesText.activeMatchChip
        incoming > 0 -> GamesText.incomingChip(incoming)
        else -> null
    }
    val record = gomokuRecordLine(facts.gomokuRecord)
    // 칩이 없을 때: 보낸 신청 대기·받은함 실패는 그 한 줄이 먼저, 아니면 전적(모르면 안내 한 줄).
    val detail = when {
        blockedBy != null -> GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.gomoku)
        chip != null -> record
        facts.gomokuHasOutgoing || facts.gomokuInboxFailedEmpty -> line
        else -> record ?: line
    }
    BoardGameCard(
        GomokuPhoneText.title, GamesText.gomokuCardSubtitle, chip, detail, blockedBy != null, store.groupLock(GamesBusyGame.gomoku),
        if (blockedBy == null) "오목 대결 화면을 열어요" else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.gomoku) ?: "",
        GamesHubTags.GOMOKU, modifier, { GamesWoodThumbnail() },
    ) { onOpen(GamesDestination.Gomoku) }
}

@Composable
private fun ChessCard(store: GamesStore, facts: GamesHubBoardFacts, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    // INV-GamesTab-fc7ae480 이식: 막는 방향은 **양쪽이다** — 오목(·테트리스) 판이 흐르면 이 카드가 막히고, 체스 판이 흐르면 위 오목 카드가 막힌다.
    //   한 방향만 막으면 막히지 않은 쪽으로 들어가 다른 판을 시간패한다(판정 = GamesStore.chessEntryBlock 하나).
    val blockedBy = store.chessEntryBlock
    val incoming = facts.chessHasIncoming
    // 로봇 판은 사람의 신청을 가리지 않는다 — 오목 카드와 같은 규칙.
    val active = GamesText.hubShowsActiveMatch(store.hasActiveChessMatch, store.chess.isAIMatch, if (incoming) 1 else 0)
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        active -> GamesText.activeMatchChip
        incoming -> ChessPhoneText.incomingChip
        else -> null
    }
    val record = facts.chessRecord?.let { ChessPhoneText.recordTitle + " " + ChessPhoneText.record(it) }
    val detail = when {
        blockedBy != null -> GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.chess)
        chip != null -> record
        facts.chessHasOutgoing -> ChessPhoneText.outgoingLine
        else -> record ?: ChessPhoneText.idleLine
    }
    BoardGameCard(
        ChessPhoneText.title, ChessPhoneText.cardSubtitle, chip, detail, blockedBy != null, store.groupLock(GamesBusyGame.chess),
        if (blockedBy == null) ChessPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.chess) ?: "",
        GamesHubTags.CHESS, modifier, { GamesChessTabThumbnail() },
    ) { onOpen(GamesDestination.Chess) }
}

@Composable
private fun TetrisDuelCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    // INV-GamesTab-21bc525f 이식: 막는 방향은 **삼각이다**(P3) — 오목·체스 판이 흐르면 이 카드가 막히고, 테트리스 판이 흐르면 위 두 카드가 막힌다. 오목 쪽 서버
    //   게이트는 남을 모르므로 안 막은 입구로 들어가면 흐르던 테트리스 판이 15초 침묵으로 **판돈째 진다**(서버 D5). 판정 = GamesStore.tetrisEntryBlock.
    // INV-GamesTab-0a89f10e 이식: 칩과 보조 줄의 **서열은 GamesTetrisDuelCard 한 곳**이다(차단 > 진행 중 판 > 받은 신청 > 보낸 신청 > 전적 > 기본 한 줄) —
    //   여기서 삼항으로 다시 고르지 않는다(서열이 두 벌이 되어 한쪽만 고쳐진 채 초록으로 남는다).
    // INV-GamesTab-6bd4e9f1 이식: 막혔을 때 **두 자리를 다 그린다**(칩 = 왜 · 보조 줄 = 언제 풀리는지) — 폰엔 호버 툴팁이 없어 한 자리만 그리면 기다릴 끝을
    //   모른다. GamesTetrisDuelCard.chip·detail 이 막힘에 둘 다 값을 준다(BoardGameCard 는 둘 다 그린다).
    val blockedBy = store.tetrisEntryBlock
    BoardGameCard(
        TetrisPhoneText.title, TetrisPhoneText.cardSubtitle, GamesTetrisDuelCard.chip(store), GamesTetrisDuelCard.detail(store), blockedBy != null, store.groupLock(GamesBusyGame.tetris),
        if (blockedBy == null) TetrisPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.tetris) ?: "",
        GamesHubTags.TETRIS_DUEL, modifier, { GamesTetrisDuelTabThumbnail() },
    ) { onOpen(GamesDestination.TetrisDuel) }
}

/** 아잉 큐브 카드. 넷째 방향이다 — 다른 판이 흐르면 막힌다(판정 = GamesStore.rummyEntryBlock, 칩·보조 줄 = GamesRummyCard 한 곳). 받은 초대는 칩과 탭 배지 둘이 알린다. */
@Composable
private fun RummyCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    if (store.context.rummy == null) return
    val blockedBy = store.rummyEntryBlock
    BoardGameCard(
        RummyPhoneText.title, RummyPhoneText.cardSubtitle, GamesRummyCard.chip(store), GamesRummyCard.detail(store), blockedBy != null, store.groupLock(GamesBusyGame.rummy),
        if (blockedBy == null) RummyPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.rummy) ?: "",
        GamesHubTags.RUMMY, modifier, { GamesRummyTabThumbnail() },
    ) { onOpen(GamesDestination.Rummy) }
}

/**
 * 아잉 뒤집기 카드(판 7 — iOS 1.0.17 `reversiCard`). **다섯째 방향**이다 — 다른 넷 중 하나의 판이 흐르면 이 카드가 막히고(`reversiEntryBlock`), 리버시 판이 흐르면
 * 위 네 카드가 막힌다. 칩과 보조 줄의 서열은 `GamesReversiCard` 한 곳이다. 스토어가 없는 조립(떼어 내기 깃발 끔 · Windows)에는 **카드가 서지 않는다**.
 */
@Composable
private fun ReversiCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    if (store.reversi == null) return
    val blockedBy = store.reversiEntryBlock
    BoardGameCard(
        ReversiPhoneText.title, ReversiPhoneText.cardSubtitle, GamesReversiCard.chip(store), GamesReversiCard.detail(store), blockedBy != null, store.groupLock(GamesBusyGame.reversi),
        if (blockedBy == null) ReversiPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.reversi) ?: "",
        GamesHubTags.REVERSI, modifier, { GamesReversiTabThumbnail() },
    ) { onOpen(GamesDestination.Reversi) }
}

/**
 * 1:1 길건너 카드(판 8 — iOS 1.0.18 `crossyDuelCard`). 다른 1:1 판이 흐르면 막히고(`crossyDuelEntryBlock`), 받은 신청이 있으면 칩이 그 수를 말한다.
 * 스토어가 없는 조립(떼어 내기 깃발 끔 · Windows)에는 **카드가 서지 않는다**. 판돈 깃발이 꺼진 빌드는 수락할 수 없어 칩을 세지 않는다.
 */
@Composable
private fun CrossyDuelCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val duel = store.crossyDuel ?: return
    val blockedBy = store.crossyDuelEntryBlock
    val incoming = if (duel.duelsEnabled) duel.visibleIncomingInvites.size else 0
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveCrossyDuelMatch -> GamesText.activeMatchChip
        incoming > 0 -> "${CrossyDuelPhoneText.incomingTitle} $incoming"
        else -> null
    }
    BoardGameCard(
        CrossyDuelPhoneText.title, CrossyDuelPhoneText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.crossyDuel),
        if (blockedBy == null) CrossyDuelPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.crossyDuel) ?: "",
        GamesHubTags.CROSSY_DUEL, modifier, { GamesCrossyDuelTabThumbnail() },
    ) { onOpen(GamesDestination.CrossyDuel) }
}

/** 아잉 윷놀이 카드 — 열째 방향. 루비를 걸지 않아 판돈 깃발과 상관없이 받은 초대를 센다. 스토어가 없는 조립(떼어 내기 깃발 끔)에는 서지 않는다. */
@Composable
private fun YutCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val yut = store.yut ?: return
    val blockedBy = store.yutEntryBlock
    val incoming = yut.visibleInvites.size
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveYutMatch -> GamesText.activeMatchChip
        incoming > 0 -> "${com.yehsung.aingcheck.core.stores.yut.YutNoticeText.invitesTitle} $incoming"
        else -> null
    }
    BoardGameCard(
        com.yehsung.aingcheck.core.stores.yut.YutNoticeText.title, com.yehsung.aingcheck.core.stores.yut.YutNoticeText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.yut),
        if (blockedBy == null) com.yehsung.aingcheck.core.stores.yut.YutNoticeText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.yut) ?: "",
        GamesHubTags.YUT, modifier, { GamesYutTabThumbnail() },
    ) { onOpen(GamesDestination.Yut) }
}

/** 아잉 줄다리기 카드 — 아홉째 방향. 스토어가 없는 조립(떼어 내기 깃발 끔)에는 서지 않는다. */
@Composable
private fun TugCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val tug = store.tug ?: return
    val blockedBy = store.tugEntryBlock
    val incoming = if (tug.duelsEnabled) tug.visibleInvites.size else 0
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveTugMatch -> GamesText.activeMatchChip
        incoming > 0 -> "${com.yehsung.aingcheck.core.stores.tug.TugNoticeText.incomingHeading} $incoming"
        else -> null
    }
    BoardGameCard(
        com.yehsung.aingcheck.core.stores.tug.TugNoticeText.title, com.yehsung.aingcheck.core.stores.tug.TugNoticeText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.tug),
        if (blockedBy == null) com.yehsung.aingcheck.core.stores.tug.TugNoticeText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.tug) ?: "",
        GamesHubTags.TUG, modifier, { GamesTugTabThumbnail() },
    ) { onOpen(GamesDestination.Tug) }
}

/**
 * 1:1 언덕 드라이브 카드(2026-12-06). 스토어가 없는 조립(떼어 내기 깃발 끔 · Windows)과 **서버 문이 닫힌 앱**(규칙 5 — `hill_duel_android_min_build`
 * 가 이 versionCode 보다 크다)에는 카드가 서지 않는다 — 받은 신청 칩 · 탭 배지 · 방 칸도 함께 숨는다(코어 `visibleInvites` 가 빈 목록).
 */
@Composable
private fun HillDuelCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val hill = store.hillDuel ?: return
    if (!store.hillDuelEntryVisible) return
    val blockedBy = store.hillDuelEntryBlock
    val incoming = if (hill.duelsEnabled) hill.visibleInvites.size else 0
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveHillDuelMatch -> GamesText.activeMatchChip
        incoming > 0 -> "${com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText.incomingHeading} $incoming"
        else -> null
    }
    BoardGameCard(
        com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText.title, com.yehsung.aingcheck.core.stores.hillduel.HillDuelPhoneText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.hillDuel),
        if (blockedBy == null) com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.hillDuel) ?: "",
        GamesHubTags.HILL_DUEL, modifier, { GamesHillDuelTabThumbnail() },
    ) { onOpen(GamesDestination.HillDuel) }
}

/** 1:1 알까기 카드(판 8 — iOS 1.0.18 `alkkagiCard`). 일곱째 방향. 스토어가 없는 조립에는 서지 않는다. */
@Composable
private fun AlkkagiCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val alk = store.alkkagi ?: return
    val blockedBy = store.alkkagiEntryBlock
    val incoming = if (alk.duelsEnabled) alk.visibleIncomingInvites.size else 0
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveAlkkagiMatch -> GamesText.activeMatchChip
        incoming > 0 -> "${com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText.incomingTitle} $incoming"
        else -> null
    }
    BoardGameCard(
        com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText.title, com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.alkkagi),
        if (blockedBy == null) com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.alkkagi) ?: "",
        GamesHubTags.ALKKAGI, modifier, { GamesAlkkagiTabThumbnail() },
    ) { onOpen(GamesDestination.Alkkagi) }
}

/** 아잉 마작 카드(판 8 — iOS 1.0.18 `mahjongCard`). 여덟째 방향. 스토어가 없는 조립에는 서지 않는다. */
@Composable
private fun MahjongCard(store: GamesStore, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    val mj = store.mahjong ?: return
    val blockedBy = store.mahjongEntryBlock
    val incoming = if (mj.duelsEnabled) mj.visibleInvites.size else 0
    val chip = when {
        blockedBy != null -> GamesBusyText.entryBlock(blockedBy)
        store.hasLiveMahjongSeat -> GamesText.activeMatchChip
        incoming > 0 -> "${com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText.invitesTitle} $incoming"
        else -> null
    }
    BoardGameCard(
        com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongText.title, com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongPhoneText.cardSubtitle, chip, null, blockedBy != null, store.groupLock(GamesBusyGame.mahjong),
        if (blockedBy == null) com.yehsung.aingcheck.core.stores.mahjong.GamesMahjongPhoneText.cardOpenHint else GamesBusyText.entryBlockHint(blockedBy, GamesBusyGame.mahjong) ?: "",
        GamesHubTags.MAHJONG, modifier, { GamesMahjongTabThumbnail() },
    ) { onOpen(GamesDestination.Mahjong) }
}

/**
 * 아잉 박치기 축구 카드(12-06 — 아이폰 `bumpSoccerCard`). 들어가면 로비 · 컴퓨터와 연습(1:1 은 로비에 '곧 열려요' 자리만 — 1:1 화면이 들어오는 다음 물결에
 * 같은 입구에 붙는다). 칩 · 보조 줄이 없다(받은 신청이 아직 없다). 그룹이 막았으면 다른 카드와 같은 잠금 꼴([BoardGameCard] lock).
 */
@Composable
internal fun BumpSoccerHubCard(facts: GamesHubBumpSoccer, onOpen: (GamesDestination) -> Unit, modifier: Modifier) {
    BoardGameCard(
        BumpSoccerPhoneText.title, BumpSoccerPhoneText.cardSubtitle, facts.chip(), null, false, facts.lockReason(), BumpSoccerPhoneText.cardOpenHint,
        GamesHubTags.BUMP_SOCCER, modifier, { BumpSoccerTabThumbnail() },
    ) { onOpen(GamesDestination.BumpSoccer) }
}

// MARK: 오늘 내 순위

@Composable
private fun TodayRanks(store: GamesStore, art: MiniGameArt, onOpen: (GamesDestination) -> Unit, onOpenRankings: () -> Unit) {
    val hub = store.miniGames
    val colors = AingTheme.colors
    val kinds = store.miniGames.visibleKinds
    SectionHeader(GamesText.todayRankTitle, trailing = SectionTrailing.Action(GamesText.seeAllRankings, onOpenRankings), padded = true)
    InsetGroup {
        kinds.forEachIndexed { index, kind ->
            val board = hub.boards[kind] ?: GamesMiniGameBoard()
            val rank = hub.myRank(kind)
            // 〔판 14〕 막힌 게임 줄은 순위는 그대로 보이되 눌러도 게임이 열리지 않는다(자물쇠 — 까닭은 위 타일에).
            val lock = store.miniGameGroupLock(kind)
            GroupRow(
                dividerInset = if (index == kinds.size - 1) null else AingDimens.cardPadding + 30.dp + AingDimens.space3,
                modifier = Modifier.clickable(enabled = lock == null, role = Role.Button, onClickLabel = lock) { onOpen(GamesDestination.MiniGame(kind)) }
                    .semantics(mergeDescendants = true) { }.testTag(GamesHubTags.rankRow(kind)),
            ) {
                GamesGameIconSquare(kind, art)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text(kind.title, style = rowTitleStyle(), color = colors.label)
                    Text(GamesText.hubRankSubtitle(board, kind), style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2)
                }
                if (rank != null) Box(Modifier.semantics { contentDescription = "내 순위 ${rank}위" }) { RankBadge(rank) }
                if (lock != null) AingIcon(AppIcon.LockFill, contentDescription = GameBlockText.lockedBadge, size = 16.dp, tint = colors.label3)
            }
        }
    }
}

// MARK: 지금 대결 중(오목)

@Composable
private fun LiveMatches(facts: GamesHubBoardFacts, now: () -> SwiftDate) {
    val lives = facts.gomokuLiveMatches
    if (lives.isEmpty()) return
    SectionHeader(GomokuPhoneText.liveTitle, trailing = SectionTrailing.Label(GomokuPhoneText.liveCount(lives.size)), padded = true)
    InsetGroup {
        lives.forEachIndexed { index, live -> HubLiveMatchRow(live, now, isLast = index == lives.size - 1) }
    }
}

/**
 * "지금 대결 중" 한 줄(허브): 두 얼굴 vs · 이름 둘 · 판돈 · 경과 · 오른쪽 끝 관전자 수. 허브에는 [관전] 입구가 **없다**(관전은 오목 로비 자리에만
 * 서므로 허브에서 누르면 아무 일도 안 일어난 것처럼 보인다 — 입구는 오목 로비 하나).
 * INV-GamesComponents-836dfabe 이식: 관전자 수는 **주 스위치와 무관**하다 — 그 값은 로비 응답이 실어 온 사실(live.watchers)이고 관전에 들어갈 수
 *   있는가와는 다른 축이다. 그래서 허브(입구 없음)에서도 보인다.
 * INV-GamesComponents-4a509409 이식: 큰 글자 갈래와 좁은 폭 갈래가 겹쳐도 싸우지 않는다 — 두 갈래의 접힌 꼴이 **같은 한 꼴**(아래 stacked)이다.
 *   큰 글자(글자 배율 1.3 이상)면 곧장 접는다.
 */
@Composable
private fun HubLiveMatchRow(live: GomokuLiveMatch, now: () -> SwiftDate, isLast: Boolean) {
    val colors = AingTheme.colors
    val stacked = LocalDensity.current.fontScale >= 1.3f
    val elapsed = GomokuPhoneText.elapsedPhrase(now().timeIntervalSince(live.startedAt))
    val texts: @Composable () -> Unit = {
        Column(Modifier.semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(live.a.displayName + " · " + live.b.displayName, style = rowTitleStyle(), color = colors.label)
            Row(verticalAlignment = Alignment.CenterVertically) {
                StakeLine(live.stake.rawValue.toInt(), prefix = GomokuPhoneText.stakeTitle)
                Text(" · $elapsed", style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2)
            }
        }
    }
    val faces: @Composable () -> Unit = {
        Row(Modifier.clearAndSetSemantics { }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PersonAvatar(live.a.displayName, live.a.id, 30.dp, url = live.a.avatarURL, characterHint = live.a.characterID)
            Text("vs", style = MaterialTheme.typography.bodySmall, color = colors.label2)
            PersonAvatar(live.b.displayName, live.b.id, 30.dp, url = live.b.avatarURL, characterHint = live.b.characterID)
        }
    }
    GroupRow(dividerInset = if (isLast) null else AingDimens.cardPadding) {
        if (stacked) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                faces()
                texts()
                WatcherBadge(live.watchers.toInt())
            }
        } else {
            faces()
            Box(Modifier.weight(1f)) { texts() }
            WatcherBadge(live.watchers.toInt())
        }
    }
}

/** 시험용: 오목·체스 사실을 손으로 채운 꼴. */
data class GamesHubBoardFactsSnapshot(
    override val gomokuRecord: GomokuRecord? = null,
    override val gomokuHasOutgoing: Boolean = false,
    override val gomokuInboxFailedEmpty: Boolean = false,
    override val gomokuLiveMatches: List<GomokuLiveMatch> = emptyList(),
    override val chessRecord: ChessRecord? = null,
    override val chessHasIncoming: Boolean = false,
    override val chessHasOutgoing: Boolean = false,
) : GamesHubBoardFacts {
    override suspend fun refreshBoardGames() = Unit
}
