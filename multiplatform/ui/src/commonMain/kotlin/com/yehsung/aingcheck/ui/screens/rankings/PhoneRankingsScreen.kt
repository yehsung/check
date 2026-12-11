// 정본: .claude/mobile-design-1207/handoff/stage3-4-1211.md §1 · 시안 mock/s34-1211(a-r1 근무 전체 · a-r4 그룹 사람별 · a-r5 AI 토큰 · a-r6 미니게임)
//
// 〔새 디자인 3단계 · 순위〕 폰 순위 탭 몸(RankingsScreen 이 isPhone 이면 여기로 온다). 머리 ScreenHeader '순위' → 판 고르기 [근무│AI 토큰│미니게임] →
// 판마다 기간 줄 + 목록. 스토어 · 판정 · 신고 시트 · 사람 시트는 Windows 경로와 같이 쓴다(그리기만 다르다).
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.draw.blur
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.ViewConfiguration
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.InsetGroup
import com.yehsung.aingcheck.ui.components.kit.ScreenHeader
import com.yehsung.aingcheck.ui.components.kit.SegmentedPicker
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesBoardScopeTags
import com.yehsung.aingcheck.ui.screens.groups.groupReportFirstStep
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 폰 순위 탭 몸. [modifier] 는 바탕 · 스크롤까지 받은 값(RankingsScreen 이 만든다). */
@Composable
internal fun PhoneRankingsBody(
    store: RankingsStore,
    me: RankingsMyFace,
    scope: CoroutineScope,
    onSelectBoard: (RankingsBoard) -> Unit,
    modifier: Modifier,
    person: RankingsPersonDeps?,
    groupPhotos: Boolean,
) {
    // 〔B11a〕 길게 눌러 줄이 떠 있는 동안 뒤 순위 몸은 흐림 4(덮개 · 떠오른 줄 · 메뉴는 위 겹 창).
    val lift = remember { mutableStateOf<LeagueLift?>(null) }
    Column(modifier.fillMaxWidth().then(if (lift.value != null) Modifier.blur(4.dp) else Modifier).padding(bottom = AingDimens.space6)) {
        // 〔B11d〕 범위는 머리 오른쪽 알약 '전체 ▾' 메뉴 — 옛 [전체 │ 내 그룹] 세그먼트 · 그룹 칩 줄은 없다(문이 닫히면 알약도 없다).
        ScreenHeader(RankingsScreenText.tabTitle) { if (store.showsScopePicker) PhoneScopePill(store) }
        Column(Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin)) {
            SegmentedPicker(
                options = RankingsScreenRules.boards.map { it to RankingsText.boardTitle(it) },
                selection = store.board,
                onSelect = onSelectBoard,
                modifier = Modifier.padding(top = 4.dp),
                optionModifier = { Modifier.testTag(RankingsTags.SEGMENT_PREFIX + it.rawValue) },
                large = true,
            )
            Box(Modifier.testTag(RankingsTags.SECTION_PREFIX + store.board.rawValue)) {
                when (store.board) {
                    RankingsBoard.league ->
                        if (store.showsPeople) PersonRankingSection(store, me, scope, person, groupPhotos = groupPhotos, phone = true)
                        else PhoneLeagueSection(store, scope, groupPhotos, lift)
                    RankingsBoard.tokens -> PhoneTokenSection(store, me, scope)
                    RankingsBoard.minigame -> PhoneMiniGameSection(store, me, scope)
                }
            }
        }
    }
}

/** 판 아래 작은 설명 한 줄(13/500 `label2` · 좌우 4) — 지난 주 기준 · 역대 규칙 등. */
@Composable
internal fun PhoneCaption(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.padding(horizontal = 4.dp), style = AingType.type13, color = AingTheme.colors.label2)
}

// ---------------------------------------------------------------- 근무(그룹 리그)

@Composable
private fun PhoneLeagueSection(store: RankingsStore, scope: CoroutineScope, groupPhotos: Boolean, lift: MutableState<LeagueLift?>) {
    val now = store.leagueNow
    val page = store.leagueDisplayPage
    val entries = page.entries
    val state = store.leagueState
    val isPast = store.isLeaguePastWeek
    val groupWording = store.groupsOpen
    val report = rememberLeagueReport()
    Column {
        PhonePeriodLine(RankingsText.leaguePeriod(store.leagueWeekKey, now)) {
            if (store.showsLeagueWeekNavigation) {
                PhonePeriodStepper(
                    store.canStepLeagueWeekBack, store.canStepLeagueWeekForward, RankingsText.previousWeek, RankingsText.nextWeek,
                    previous = { store.stepLeagueWeek(-1) }, next = { store.stepLeagueWeek(1) },
                )
            }
        }
        store.leagueNotice?.let {
            InlineNotice(it, if (store.leagueNoticeIsError) NoticeKind.Warning else NoticeKind.Info, Modifier.padding(bottom = 8.dp))
        }
        if (entries.isEmpty()) {
            EmptyCard(RankingsScreenRules.leagueEmpty(state, page.unfilteredCount.toInt(), isPast, store.league.isEmpty(), store.groupsOpen)) { scope.launch { store.loadLeague() } }
        } else {
            if (state.hasFailed) InlineNotice(RankingsText.leagueFailedText(isPast), NoticeKind.Warning, Modifier.padding(bottom = 8.dp))
            InsetGroup {
                // 〔B11a〕 0.5초 길게 누르기(기본 문턱 대신 — 시안 · 아이폰과 같은 길이).
                val base = LocalViewConfiguration.current
                val slow = remember(base) { object : ViewConfiguration by base { override val longPressTimeoutMillis: Long get() = LONG_PRESS_MS } }
                CompositionLocalProvider(LocalViewConfiguration provides slow) {
                    entries.forEachIndexed { index, entry ->
                        val rank = store.leagueDisplayRank(index, entry)
                        val reportable = store.canReport(entry, groupPhotos)
                        val firstStep = if (reportable) groupReportFirstStep(store.reportTargets(entry, groupPhotos)) else null
                        PhoneLeagueRow(
                            rank = rank,
                            entry = entry,
                            isMyTeam = store.isMine(entry),
                            privateOurs = store.isPrivateOurs(entry),
                            showsDivider = phoneDivider(index, entries.lastIndex) { i -> store.isMine(entries[i]) } != null,
                            now = now,
                            groupWording = groupWording,
                            groupPhoto = groupPhotos && groupWording,
                            onReport = if (reportable) ({ report.open(store, entry, firstStep) }) else null,
                            onLift = if (reportable) ({ topLeft, size -> lift.value = LeagueLift(entry, rank, topLeft, size, firstStep) }) else null,
                        )
                    }
                }
            }
        }
        // 지난 주를 볼 때만 한 줄(인원 기준 · 내 그룹이 없던 주) — 이번 주의 긴 설명은 없다(§1-3).
        RankingsText.leagueWeekNote(isPast, page.myTeamMissing, groupWording)?.let { PhoneCaption(it, Modifier.padding(top = 10.dp)) }
    }
    lift.value?.let { lifted ->
        PhoneLiftOverlay(
            lifted,
            onDismiss = { lift.value = null },
            onReport = {
                lift.value = null
                report.open(store, lifted.entry, lifted.firstStep)
            },
        ) {
            PhoneLeagueRow(
                rank = lifted.rank, entry = lifted.entry, isMyTeam = false, privateOurs = store.isPrivateOurs(lifted.entry), showsDivider = false, now = now,
                groupWording = groupWording, groupPhoto = groupPhotos && groupWording, onReport = null, lifted = true,
            )
        }
    }
    LeagueReportSheetHost(report, store, scope)
}

private const val LONG_PRESS_MS = 500L

// ---------------------------------------------------------------- AI 토큰

@Composable
private fun PhoneTokenSection(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope) {
    val state = store.tokenState
    val entries = store.tokenBoard
    val isCurrent = store.isCurrentTokenMonth
    Column {
        PhonePeriodLine(RankingsText.tokenPeriod(store.tokenMonth, store.context.clock.now(), isCurrent)) {
            PhonePeriodStepper(
                canStepBack = true, canStepForward = !isCurrent, RankingsText.previousMonth, RankingsText.nextMonth,
                previous = { store.stepTokenMonth(-1) }, next = { store.stepTokenMonth(1) },
            )
        }
        if (store.showsOptInCard) {
            PhoneOptInCard(store, scope)
        } else if (entries.isEmpty()) {
            EmptyCard(RankingsScreenRules.tokenEmpty(state, isCurrent)) { scope.launch { store.loadTokens() } }
        } else {
            if (state.hasFailed) InlineNotice(RankingsText.tokenFailed, NoticeKind.Warning, Modifier.padding(bottom = 8.dp))
            val todayKey = if (isCurrent) store.todayKey else null
            val mine = { i: Int -> RankingsScreenRules.isMe(entries[i].userID, store.myUserID) }
            InsetGroup {
                entries.forEachIndexed { index, entry ->
                    val isMe = mine(index)
                    PhoneTokenRow(
                        index + 1, entry, isMe, if (isMe) me else null,
                        RankingsScreenRules.tokenChips(isMe, store.myTokenUsagePublic), todayKey,
                        phoneDivider(index, entries.lastIndex, mine),
                    )
                }
            }
        }
    }
}

// ---------------------------------------------------------------- 미니게임

@Composable
private fun PhoneMiniGameSection(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope) {
    val state = store.miniGameState
    val entries = store.miniGameBoard
    // 〔판 14 · CONTRACT-GGL §6-2〕 고른 그룹이 막은 게임은 칩 줄에서 숨기고, 보던 게임이 빠지면 첫 게임으로 옮긴다.
    val kinds = RankingsScreenRules.miniGameKinds(true, store.miniGameHiddenKinds)
    LaunchedEffect(kinds, store.miniGameKind) { RankingsScreenRules.miniGameKindFallback(store.miniGameKind, kinds)?.let { store.select(it) } }
    Column {
        if (kinds.isEmpty()) {
            InlineNotice(GameBlockText.rankingAllBlocked, NoticeKind.Info, Modifier.padding(top = 14.dp).testTag(RankingsTags.MINIGAME_ALL_BLOCKED))
            return@Column
        }
        PhoneGameChips(store.miniGameKind, kinds, Modifier.padding(top = 14.dp)) { store.select(it) }
        SegmentedPicker(
            options = MiniGameBoardScope.entries.map { it to it.label },
            selection = store.miniGameScope,
            onSelect = { store.select(it) },
            modifier = Modifier.padding(top = 12.dp).width(180.dp),
            optionModifier = { Modifier.testTag(GamesBoardScopeTags.segment(it)) },
        )
        if (store.showsOptInCard) {
            Box(Modifier.padding(top = 12.dp)) { PhoneOptInCard(store, scope) }
            return@Column
        }
        if (store.miniGameScope == MiniGameBoardScope.allTime) {
            PhoneMiniGameAllTime(store, me, scope)
            return@Column
        }
        val winner = store.miniGameWinner
        if (winner != null) PhoneChampionRow(winner, store.yesterdayChampionTitle, store.miniGameKind, Modifier.padding(top = 12.dp))
        val listTop = if (winner != null) 10.dp else 12.dp
        if (entries.isEmpty()) {
            Box(Modifier.padding(top = listTop)) { EmptyCard(RankingsScreenRules.miniGameEmpty(state)) { scope.launch { store.loadMiniGame() } } }
        } else {
            val mine = { i: Int -> RankingsScreenRules.isMe(entries[i].userID, store.myUserID) }
            InsetGroup(Modifier.padding(top = listTop)) {
                entries.forEachIndexed { index, entry ->
                    val isMe = mine(index)
                    PhoneMiniGameRow(index + 1, entry, isMe, if (isMe) me else null, store.miniGameKind, phoneDivider(index, entries.lastIndex, mine))
                }
            }
        }
        // 맨 아래 한 줄(지금 상금 글의 짧은 꼴) — 참여 인원은 정족수를 보이는 표에서만. 화면 읽기는 지급 조건까지 다 읽는다.
        val quorum = if (store.showsMiniGameQuorum) RankingsScreenRules.quorumLine(store.knowsMiniGamePlayerCount, store.miniGamePlayers) else null
        val players = if (store.showsMiniGameQuorum) RankingsText.prizePlayers(store.knowsMiniGamePlayerCount, store.miniGamePlayers) else null
        PhonePrizeLine(players, spokenExtra = quorum, modifier = Modifier.padding(top = 12.dp))
        // 〔판 10〕 상금은 전체 순위를 켠 사람끼리(⚑1) — group 의 [내 그룹] 표에서만 한 줄 더.
        store.miniGamePrizeNote?.let { PhoneCaption(it, Modifier.padding(top = 4.dp)) }
    }
}

/** [역대] 표: 어제 1등 · 상금은 오늘 판의 것이라 없다. 같은 줄 + 점수 앞 작은 날짜 · 아래 규칙 두 줄. */
@Composable
private fun PhoneMiniGameAllTime(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope) {
    val entries = store.miniGameAllTime
    if (entries.isEmpty()) {
        Box(Modifier.padding(top = 12.dp)) { EmptyCard(RankingsScreenRules.miniGameAllTimeEmpty(store)) { scope.launch { store.loadMiniGameAllTime() } } }
    } else {
        val mine = { i: Int -> RankingsScreenRules.isMe(entries[i].userID, store.myUserID) }
        InsetGroup(Modifier.padding(top = 12.dp)) {
            entries.forEachIndexed { index, entry ->
                val isMe = mine(index)
                PhoneMiniGameRow(
                    index + 1, entry.rankRowEntry, isMe, if (isMe) me else null, store.miniGameKind, phoneDivider(index, entries.lastIndex, mine),
                    dateCaption = entry.dayCaption,
                )
            }
        }
    }
    Column(Modifier.padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        PhoneCaption(GamesMiniGameText.allTimeRuleCaption)
        PhoneCaption(GamesMiniGameText.allTimeDayCaption)
    }
}

/**
 * 전체 순위 켜기 카드(폰 · 아이폰 16d876b7 `GroupGlobalOptInCard` 와 같은 꼴 — SCREENS §4): 면 카드 안쪽 16 · 한 줄 `type15` 500 + 설명 `type13` `label2` +
 * 주 단추 50 가득 + 설정 안내 `type12` `label3Text`. 설명 · 안내는 남긴다(켜면 다른 그룹 사람에게 무엇이 보이는지 — 고르기 전에 읽어야 한다).
 * Windows 플라이아웃은 옛 [OptInCard] 그대로(v1 동결).
 */
@Composable
internal fun PhoneOptInCard(store: RankingsStore, scope: CoroutineScope) {
    val c = AingTheme.colors
    val saving = store.switches.saving.isNotEmpty()
    InsetGroup(Modifier.testTag(RankingsTags.OPT_IN_CARD)) {
        Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(RankingsText.optInTitle, style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = c.label)
            Text(RankingsText.optInBodyPhone, style = AingType.type13, color = c.label2)
            AingButton(
                if (saving) RankingsText.optInSaving else RankingsText.optInButton, { scope.launch { store.optInGlobal() } },
                Modifier.padding(top = 6.dp).testTag(RankingsTags.OPT_IN_BUTTON), fillsWidth = true, enabled = !saving,
            )
            Text(RankingsText.optInSettingsHint, style = AingType.type12Regular, color = c.label3Text)
            store.switches.notice?.let { InlineNotice(it, NoticeKind.Error) }
        }
    }
}
