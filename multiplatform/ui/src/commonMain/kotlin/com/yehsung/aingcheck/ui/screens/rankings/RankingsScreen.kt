// 원본: Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift:452-463·506-547 @ 1a5eeca6 ([오늘 | 역대] — 폰 경로)
// 원본: Sources/CheckMobileKit/Rankings/RankingsTab.swift @ 3bd04bd (큰 제목 + 판 부제 + 세그먼트 셋)
// 원본: Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift @ 3bd04bd (팀 리그 · AI 토큰 · 미니게임 판, 행, 기간 넘기기, 게임 메뉴, 어제 1등, 상품 줄)
// 원본: Sources/CheckMobileKit/Components/RankBoardParts.swift @ 3bd04bd (행 문법 · ChampionRow) · MobileRankComponents.swift(RankBadge · 메달)
// 〔판 10 · WP-10〕 layout-B.md 순위 탭: 맨 위 [전체 | 내 그룹](판마다 — 리그 = 그룹 리그/사람별, 토큰 · 미니게임 = 전체/내 그룹) · 그룹 칩(지금 탭과 함께 움직임) ·
//   그룹 리그(서버 순위 · is_mine 여러 줄 · 센터 칩 없음 · '우리만 봐요' · 그룹 이름 신고) · 사람별(PersonRankingSection) · 전체 순위 켜기 카드.
//   문이 닫히면(legacy) 판 9 화면 그대로 — 범위 칸 · 칩 · 사람별 · 신고 깃발 · 켜기 카드가 없다.
//
// 순위 탭(SPEC-ios §3.4 · 시안 B 05·06). 하위 화면은 없다. 딥링크 `aingcheck://rankings/<board>` 는 세그먼트를 고른다(RankingsBoardRestore).
// 미니게임 판의 [오늘|역대] 전환과 메뉴의 길건너는 폰 경로(isPhone)에서만 — Windows 플라이아웃은 오늘 순위 · 셋 그대로다(v1 동결).
// 판정은 스토어(RankingsStore · RankingsText)와 RankingsScreenRules 에 있다. 이 파일은 그리기만 한다.
package com.yehsung.aingcheck.ui.screens.rankings

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.stores.rankings.isPastWeek
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.ui.components.AingPullRefresh
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupReportFlowSheet
import com.yehsung.aingcheck.ui.screens.groups.groupReportFirstStep
import com.yehsung.aingcheck.ui.screens.groups.groupReportFlagLabel
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
import com.yehsung.aingcheck.core.wire.models.MiniGameWinner
import com.yehsung.aingcheck.core.wire.models.TeamLeaderboardEntry
import com.yehsung.aingcheck.core.wire.models.TokenBoardEntry
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesBoardScopePicker
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.CenterBadge
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.settingscommon.InitialAvatar
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LargeTitle
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

object RankingsTags {
    const val SEGMENT_PREFIX = "rankings-segment:"
    /** 〔판 14 · §6-2〕 고른 그룹이 모든 게임을 막았을 때 미니게임 순위 자리 한 줄. */
    const val MINIGAME_ALL_BLOCKED = "rankings-minigame-all-blocked"
    const val SECTION_PREFIX = "rankings-section:"

    /** 〔판 10〕 범위 칸(`rankings-scope:all` · `rankings-scope:group`). */
    const val SCOPE_PREFIX = "rankings-scope:"

    /** 〔판 10〕 그룹 칩(`rankings-group-chip:<team_id>` · 모든 그룹 = `rankings-group-chip:all`). */
    const val CHIP_PREFIX = "rankings-group-chip:"
    const val ALL_GROUPS_CHIP = "rankings-group-chip:all"
    const val OPT_IN_CARD = "rankings-opt-in"
    const val OPT_IN_BUTTON = "rankings-opt-in-button"
    const val PEOPLE = "rankings-people"
    const val LEAGUE_NOTE = "rankings-league-note"

    /** 〔판 10〕 리그 줄 신고 깃발(`rankings-report:<team_id>`). */
    const val REPORT_PREFIX = "rankings-report:"
}

/**
 * 순위 탭 화면.
 * @param me 내 행 얼굴(RankingsScreenRules.myFace — 나 탭·지금 탭·위젯 스냅숏이 이미 아는 값. 새 서버 호출 없음).
 * @param onSelectBoard 세그먼트를 바꿨다 — 스토어에 걸고, 껍데기는 저장 상태(프로세스 죽음 복원)에도 적는다.
 * @param isPhone 안드로이드 폰 경로가 켠다(기본 꺼짐 — Windows 플라이아웃은 지금 그대로): 미니게임 메뉴의 길건너 · [오늘 | 역대] 전환.
 */
@Composable
fun RankingsScreen(
    store: RankingsStore,
    me: RankingsMyFace,
    scope: CoroutineScope,
    onSelectBoard: (RankingsBoard) -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    isPhone: Boolean = false,
    /** 〔다듬기 3〕 사람별 순위 줄(내 줄 빼고)을 누르면 뜨는 사람 시트의 재료(폰 조립). null 이면 줄을 누를 수 없다(Windows · 스냅숏). */
    person: RankingsPersonDeps? = null,
    /** 〔판 13 · B04〕 당겨서 새로고침(폰 조립이 넘긴다 — 아이폰 RankingsTab `.refreshable`). null 이면 당기기 없음(Windows 플라이아웃 · 스냅숏). */
    onPullRefresh: (suspend () -> Unit)? = null,
    /**
     * 〔판 13 · 그룹 사진〕 그룹 표지(리그 줄 둥근 네모 · 그룹 칩 · 사람 머리)와 리그 깃발의 사진 신고를 켤까. 안드로이드 폰 조립만 켠다 — Windows 는
     * 꺼진 채 리그 얼굴이 원 그대로다(계약 §8-2-4 · Windows v1 기능 동결).
     */
    groupPhotos: Boolean = false,
) {
    val colors = AingTheme.colors
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    // 당기기는 스크롤 칸이 있을 때만. 틀이 서면 바깥 [modifier] 는 틀이 받고 스크롤 칸은 틀을 다 채운다(짧은 판에서도 당겨지게).
    val pull = onPullRefresh?.takeIf { scrollable }
    // 〔판 10〕 문(모드 · 기능) · 내 그룹 · 고른 그룹은 세션 흐름이다 — 읽어 두어야 켜는 날 · 칩 고르기에 화면이 다시 그려진다.
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    // 질의(모드 · 범위 · 그룹)가 바뀌면 보이는 판을 다시 맞춘다(받는 판단은 스토어 한 곳 — 신선하면 아무것도 안 한다).
    val queryKey = listOf(gate.mode, gate.groupsOpen, gate.globalRankOpen, profile?.selectedGroupID, store.board, store.currentScope)
    LaunchedEffect(queryKey) { if (store.isTabVisible) store.refreshIfStale() }
    // 〔새 디자인 3단계〕 폰 경로는 새 모양(PhoneRankingsScreen.kt) — Windows 플라이아웃(isPhone 꺼짐)은 아래 옛 몸 그대로(v1 동결).
    if (isPhone) {
        AingPullRefresh(pull, modifier) {
            PhoneRankingsBody(
                store, me, scope, onSelectBoard,
                (if (pull != null) Modifier.fillMaxSize() else modifier).background(colors.background).then(scroll),
                person, groupPhotos,
            )
        }
        return
    }
    AingPullRefresh(pull, modifier) { Column(
        (if (pull != null) Modifier.fillMaxSize() else modifier).background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin).padding(bottom = AingDimens.space6),
    ) {
        LargeTitle(RankingsScreenText.tabTitle, store.boardSubtitle)
        // 〔판 10〕 B안 맨 위 [전체 | 내 그룹] + 그룹 칩(group · 문이 열렸을 때만 — legacy 는 판 9 화면).
        if (store.showsScopePicker) RankingsScopePicker(store, Modifier.padding(top = 12.dp))
        if (store.showsGroupChips) RankingsGroupChips(store, Modifier.padding(top = 10.dp), groupPhotos = groupPhotos)
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(top = 14.dp)) {
            val boards = RankingsScreenRules.boards
            boards.forEachIndexed { index, board ->
                SegmentedButton(
                    selected = store.board == board,
                    onClick = { onSelectBoard(board) },
                    shape = SegmentedButtonDefaults.itemShape(index, boards.size),
                    modifier = Modifier.testTag(RankingsTags.SEGMENT_PREFIX + board.rawValue),
                    icon = {},
                ) { Text(RankingsText.segmentTitle(board, gate.groupWording), maxLines = 1) }
            }
        }
        Box(Modifier.testTag(RankingsTags.SECTION_PREFIX + store.board.rawValue)) {
            when (store.board) {
                RankingsBoard.league ->
                    if (store.showsPeople) PersonRankingSection(store, me, scope, person, groupPhotos = groupPhotos) else RankingsLeagueSection(store, scope, groupPhotos)
                RankingsBoard.tokens -> RankingsTokenSection(store, me, scope)
                RankingsBoard.minigame -> RankingsMiniGameSection(store, me, scope, isPhone)
            }
        }
    } }
}

object RankingsScreenText {
    /** 탭 이름(Swift `AingTab.rankings.title`). */
    const val tabTitle: String = "순위"
    const val gameMenuLabel: String = "게임 종류"
}

// ---------------------------------------------------------------- 공용 조각

/** 판 머리(제목 19~20 bold + 오른쪽 부속). 위 18 · 아래 8. */
@Composable
internal fun SectionHeader(title: String, leading: (@Composable () -> Unit)? = null, trailing: @Composable () -> Unit = {}) {
    Row(
        Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 18.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 〔판 13 · 그룹 사진 #21〕 머리 글자 앞 그림(사람별 순위 머리의 그룹 표지만 넘긴다 — 없으면 지금 그대로).
        if (leading != null) {
            leading()
            Spacer(Modifier.width(8.dp))
        }
        Text(title, style = MaterialTheme.typography.titleLarge, color = AingTheme.colors.label, modifier = Modifier.weight(1f).semantics { heading() })
        trailing()
    }
}

/** 빈 목록·불러오는 중·실패(인셋 그룹 한 장). */
@Composable
internal fun EmptyCard(state: RankingsEmptyCardState, onRetry: () -> Unit) {
    if (!state.isLoading && !state.showsRetry && com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign.current) {
        // 〔새 디자인 4단계 · §10 C19〕 폰: 비었음 = 카드 밖 가운데 빈 화면(트로피 기호 + 한 줄 — 옛 카드 속 회색 한 줄). 글 그대로.
        // 불러오는 중 · 실패는 카드 안 공용 줄 그대로. Windows 는 옛 카드.
        com.yehsung.aingcheck.ui.components.kit.EmptyState(state.text, icon = AppIcon.Trophy)
        return
    }
    InsetGroup {
        Box(Modifier.padding(AingDimens.cardPadding)) {
            when {
                state.isLoading -> LoadingRow(state.text)
                state.showsRetry -> LoadFailureRow(state.text, RankingsText.retry, onRetry = onRetry)
                else -> Text(state.text, style = MaterialTheme.typography.bodyMedium, color = AingTheme.colors.label2)
            }
        }
    }
}

/** 순위 원(1–3 메달 · 그 밖 숫자만). */
@Composable
internal fun RankBadge(rank: Int) {
    val colors = AingTheme.colors
    val medal = RankingsScreenRules.medal(rank)
    val (fill, ink) = when (medal) {
        RankingsMedal.Gold -> colors.gold to colors.goldInk
        RankingsMedal.Silver -> colors.silver to colors.silverInk
        RankingsMedal.Bronze -> colors.bronze to colors.bronzeInk
        null -> Color.Transparent to colors.label2
    }
    Box(Modifier.size(24.dp).background(fill, CircleShape), contentAlignment = Alignment.Center) {
        Text("$rank", style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold), color = ink, maxLines = 1)
    }
}

/**
 * 행 얼굴: 나도 남도 공용 아바타(사진 → 착용 캐릭터 → 모를 때만 이니셜) — 대표 12-06 #d_ZyQZSTg31DEm '목록·순위는 나도 사진'.
 * 내 줄([me])은 내 착용값을, 사람별 줄은 줄이 실은 착용값([characterHint])을 힌트로 넘긴다. 내 줄도 근무 링 · 표정은 달지 않는다(판정 J7 — '나' 칩과
 * 강조 칠은 줄이 그대로 둔다).
 */
@Composable
internal fun RowFace(name: String, userID: String, url: String?, size: Dp, me: RankingsMyFace?, characterHint: String? = null) {
    PersonAvatar(name, userID, url, size, characterHint = if (me != null) me.characterId ?: DEFAULT_CHARACTER else characterHint)
}

internal const val DEFAULT_CHARACTER = "aing"

/** 이름 + 센터 배지 + 칩. */
@Composable
internal fun NameLine(name: String, centerServerValue: String?, chips: List<RankingsChip>, modifier: Modifier = Modifier, groupWording: Boolean = false) {
    val colors = AingTheme.colors
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Text(name, style = MaterialTheme.typography.titleSmall, color = colors.label, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
        CenterBadge(RankingsScreenRules.centerServerValue(centerServerValue))
        chips.forEach { chip ->
            when (chip) {
                RankingsChip.Me -> AingChipLabel(RankingsText.meChip, tint = colors.onAccentFill, background = colors.accentFill)
                RankingsChip.MyTeam -> AingChipLabel(RankingsText.myChip(groupWording), tint = colors.accent)
                RankingsChip.PrivateUsage -> AingChipLabel(RankingsText.privateChip, tint = colors.label2, background = colors.fill)
                RankingsChip.PrivateOurs -> AingChipLabel(RankingsText.privateOursChip, tint = colors.label2, background = colors.fill)
            }
        }
    }
}

/** 얇은 진행 막대(트랙 fill + 채움). */
@Composable
internal fun ThinBar(fraction: Double, brush: Brush, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Box(modifier.fillMaxWidth().height(6.dp).background(colors.fill, CircleShape)) {
        val f = fraction.coerceIn(0.0, 1.0).toFloat()
        if (f > 0f) Box(Modifier.fillMaxWidth(f).height(6.dp).background(brush, CircleShape))
    }
}

/** 행 한 줄(그룹 안 — 내 행·우리 팀은 강조 칠). */
@Composable
internal fun RankRow(
    rank: Int,
    isMine: Boolean,
    isLast: Boolean,
    faceBase: Dp,
    minHeight: Dp = 0.dp,
    content: @Composable () -> Unit,
    face: @Composable () -> Unit,
    description: String,
    /** 〔판 10〕 줄 안 단추(신고 깃발)를 화면 읽기에 열어 두는 자리 — 줄은 한 문장으로 읽히므로 단추는 사용자 지정 동작으로 건다. */
    actions: List<CustomAccessibilityAction> = emptyList(),
    /** 〔다듬기 3〕 줄을 누르면(사람별 순위의 사람 시트). null 이면 누를 수 없는 줄 — 그림은 같다. */
    onClick: (() -> Unit)? = null,
    tag: String? = null,
    /** 화면 읽기의 누름 이름(프로필 시트를 여는 줄은 '프로필 보기'). null 이면 지금처럼. */
    onClickLabel: String? = null,
) {
    val colors = AingTheme.colors
    val divider = if (isLast) RowDivider.None else RowDivider.Inset(AingDimens.cardPadding + 24.dp + 10.dp + faceBase + 10.dp)
    val tap = onClick
    val tapped = if (tap != null) Modifier.clickable(role = Role.Button, onClickLabel = onClickLabel, onClick = tap) else Modifier
    Box(
        Modifier.fillMaxWidth().then(if (tag != null) Modifier.testTag(tag) else Modifier)
            .background(if (isMine) colors.accentTint else Color.Transparent).then(tapped).clearAndSetSemantics {
                contentDescription = description
                if (actions.isNotEmpty()) customActions = actions
                if (tap != null) {
                    role = Role.Button
                    onClick(label = onClickLabel) { tap(); true }
                }
            },
    ) {
        GroupRow(divider = divider, minHeight = minHeight, padding = androidx.compose.foundation.layout.PaddingValues(horizontal = AingDimens.cardPadding, vertical = 12.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                RankBadge(rank)
                face()
                Box(Modifier.weight(1f)) { content() }
            }
        }
    }
}

/** 기간 넘기기 알약(‹ ›). 보이는 높이 30 · 누름 영역 44. */
@Composable
internal fun PeriodStepper(canStepBack: Boolean, canStepForward: Boolean, backLabel: String, forwardLabel: String, previous: () -> Unit, next: () -> Unit) {
    val colors = AingTheme.colors
    Row(Modifier.background(colors.fill, CircleShape), verticalAlignment = Alignment.CenterVertically) {
        StepperArrow(AppIcon.ChevronLeft, backLabel, canStepBack, previous)
        Box(Modifier.width(1.dp).height(16.dp).background(colors.separator))
        StepperArrow(AppIcon.ChevronRight, forwardLabel, canStepForward, next)
    }
}

@Composable
internal fun StepperArrow(icon: AppIcon, label: String, enabled: Boolean, action: () -> Unit) {
    val colors = AingTheme.colors
    Box(
        Modifier
            .widthIn(min = 44.dp)
            .heightIn(min = 30.dp)
            .clickable(enabled = enabled, role = Role.Button, onClick = action)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        AingIcon(icon, contentDescription = null, size = 18.dp, tint = if (enabled) colors.label else colors.label3)
    }
}

// ---------------------------------------------------------------- 팀 리그

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RankingsLeagueSection(store: RankingsStore, scope: CoroutineScope, groupPhotos: Boolean = false) {
    val colors = AingTheme.colors
    val now = store.leagueNow
    val page = store.leagueDisplayPage
    val entries = page.entries
    val state = store.leagueState
    val isPast = store.isLeaguePastWeek
    val report = rememberLeagueReport()
    Column {
        SectionHeader(store.leagueTitle) {
            if (store.showsLeagueWeekNavigation) {
                PeriodStepper(
                    store.canStepLeagueWeekBack, store.canStepLeagueWeekForward, RankingsText.previousWeek, RankingsText.nextWeek,
                    previous = { store.stepLeagueWeek(-1) }, next = { store.stepLeagueWeek(1) },
                )
            }
        }
        // 머리와 목록 사이 한 줄은 이번 주에도 늘 그린다(과거 주에만 생기면 ‹ 를 누를 때마다 목록이 튄다).
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp).padding(bottom = 8.dp)) {
            val note = RankingsText.leagueWeekNote(isPast, page.myTeamMissing, store.groupsOpen)
            Text(note ?: "", style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.weight(1f))
            Text(RankingsText.leagueAverageHint, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        // 〔판 10〕 머리 한 줄(group): 여러 그룹 근무는 그룹마다.
        store.leagueHeaderNote?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 8.dp).testTag(RankingsTags.LEAGUE_NOTE))
        }
        store.leagueNotice?.let {
            InlineNotice(it, if (store.leagueNoticeIsError) NoticeKind.Warning else NoticeKind.Info, Modifier.padding(bottom = 8.dp))
        }
        if (entries.isEmpty()) {
            EmptyCard(RankingsScreenRules.leagueEmpty(state, page.unfilteredCount.toInt(), isPast, store.league.isEmpty(), store.groupsOpen)) { scope.launch { store.loadLeague() } }
        } else {
            if (state.hasFailed) InlineNotice(RankingsText.leagueFailedText(isPast), NoticeKind.Warning, Modifier.padding(bottom = 8.dp))
            // 〔판 10〕 내 그룹 줄이 여럿이라 맨 위 · 맨 아래 줄도 강조될 수 있다 — 강조 바탕이 둥근 모서리 밖으로 새지 않게 자른다(group 만 —
            // 〔WP-19〕 legacy 는 판 9 그림 그대로).
            val groupWording = store.groupsOpen
            InsetGroup(if (groupWording) Modifier.clip(RoundedCornerShape(AingDimens.groupRadius)) else Modifier) {
                entries.forEachIndexed { index, entry ->
                    val targets = store.reportTargets(entry, groupPhotos)
                    LeagueRow(
                        store.leagueDisplayRank(index, entry), entry, store.isMine(entry), store.isPrivateOurs(entry), index == entries.lastIndex, now,
                        onReport = if (store.canReport(entry, groupPhotos)) ({ report.open(store, entry, groupReportFirstStep(targets)) }) else null,
                        groupWording = groupWording,
                        reportLabel = groupReportFlagLabel(targets),
                        groupPhoto = groupPhotos && groupWording,
                    )
                }
            }
        }
    }
    LeagueReportSheetHost(report, store, scope)
}

/** 리그 줄 그룹 신고 시트 상태(Windows 깃발 · 폰 길게 누르기가 함께 쓴다). 〔판 13 · 그룹 사진〕 걸음 = "pick" · team_name · team_photo. */
@androidx.compose.runtime.Stable
internal class LeagueReportState {
    var target by mutableStateOf<TeamLeaderboardEntry?>(null)
    var step by mutableStateOf<String?>(null)
    var sending by mutableStateOf(false)

    fun open(store: RankingsStore, entry: TeamLeaderboardEntry, firstStep: String?) {
        store.dismissLeagueNotice()
        step = firstStep
        target = entry
    }
}

@Composable
internal fun rememberLeagueReport(): LeagueReportState = remember { LeagueReportState() }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LeagueReportSheetHost(report: LeagueReportState, store: RankingsStore, scope: CoroutineScope) {
    val colors = AingTheme.colors
    val step = report.step
    val target = report.target
    if (target != null && step != null) {
        // 〔다듬기 3〕 공개 찾기와 같은 그룹 신고 시트(이유 넷 · '기타' 직접 적기 200자) — 보냈으면 닫히고 결과는 위 한 줄.
        // 〔판 13〕 이름 · 사진 둘이면 '무엇을 신고할까요?' 고르기 먼저, 하나면 그 시트로 바로.
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!report.sending) report.target = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            GroupReportFlowSheet(
                step = step,
                teamID = target.id,
                quoteName = RankingsText.leagueName(target),
                photoPath = target.photoPath,
                isSending = report.sending,
                notice = store.leagueNotice?.takeIf { store.leagueNoticeIsError },
                suspended = store.context.serverGate.isSuspended,
                onStep = { report.step = it },
                onSubmit = { kind, reason, detail ->
                    report.sending = true
                    scope.launch {
                        val sent = store.reportGroupName(target.id, reason, detail, kind)
                        report.sending = false
                        if (sent) report.target = null
                    }
                },
                onClose = { report.target = null },
            )
        }
    }
}

@Composable
private fun LeagueRow(
    rank: Int,
    entry: TeamLeaderboardEntry,
    isMyTeam: Boolean,
    privateOurs: Boolean,
    isLast: Boolean,
    now: com.yehsung.aingcheck.core.wire.SwiftDate,
    onReport: (() -> Unit)? = null,
    /** 〔WP-19〕 그룹 화면 문이 열렸다 — '내 그룹' 칩 · 센터 칩 없음(RG-01). 닫힌 동안(legacy)은 판 9 줄 그대로('우리 팀' · 센터 칩). */
    groupWording: Boolean = false,
    /** 〔판 13〕 깃발 읽는 말(TalkBack 동작 · 깃발 두 곳이 같은 값 — 둘 "그룹 신고" · 사진 하나 "그룹 사진 신고" · 이름 하나 "그룹 이름 신고"). */
    reportLabel: String = GroupListText.reportName,
    /** 〔판 13 · 그룹 사진 #11〕 얼굴을 그룹 표지(둥근 네모 — 사진 없으면 첫 글자)로. 꺼지면(Windows · legacy) 지금처럼 원. */
    groupPhoto: Boolean = false,
) {
    val colors = AingTheme.colors
    RankRow(
        rank, isMine = isMyTeam, isLast = isLast, faceBase = 36.dp,
        description = RankingsText.leagueRowAccessibility(rank, entry, isMyTeam, now, privateOurs, groupWording),
        actions = if (onReport != null) listOf(CustomAccessibilityAction(reportLabel) { onReport(); true }) else emptyList(),
        // 〔판 10 · 검토〕 운영자가 가린 바깥 그룹 이름(서버 null)은 빈 줄 대신 '이름을 가린 그룹'.
        face = {
            if (groupPhoto) GroupPhotoIcon(entry.photoPath, RankingsText.leagueName(entry), 36.dp)
            else InitialAvatar(RankingsText.leagueName(entry), 36.dp)
        },
        content = {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    // 〔판 10〕 group 은 센터 칩을 뺀다(리그에 센터 칸 없음 — RG-01). 〔WP-19〕 legacy 는 판 9 처럼 센터 칩을 그린다.
                    NameLine(
                        RankingsText.leagueName(entry), if (groupWording) null else entry.center, RankingsScreenRules.leagueChips(isMyTeam, privateOurs),
                        Modifier.weight(1f), groupWording,
                    )
                    Spacer(Modifier.width(8.dp))
                    Text(RankingsText.leagueValue(entry), style = MaterialTheme.typography.labelLarge, color = colors.label, maxLines = 1)
                    if (onReport != null) {
                        Box(
                            Modifier.size(32.dp).clickable(role = Role.Button, onClick = onReport)
                                .semantics { contentDescription = reportLabel }.testTag(RankingsTags.REPORT_PREFIX + entry.id),
                            contentAlignment = Alignment.Center,
                        ) { AingIcon(AppIcon.Flag, contentDescription = null, size = 16.dp, tint = colors.label3) }
                    }
                }
                Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (!entry.isPastWeek(now) && entry.workingCount > 0) {
                        Box(Modifier.size(6.dp).background(colors.workingDot, CircleShape))
                    }
                    Text(RankingsText.leagueSubtitle(entry, now), style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
                Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    val brush = when (RankingsText.leagueBarKind(entry, isMyTeam)) {
                        RankingsText.LeagueBarKind.done -> Brush.linearGradient(listOf(colors.workingDot, colors.workingDot))
                        RankingsText.LeagueBarKind.gauge -> Brush.horizontalGradient(colors.gaugeStops)
                        RankingsText.LeagueBarKind.accent -> Brush.linearGradient(listOf(colors.accentFill, colors.accentFill))
                    }
                    ThinBar(entry.goal.progress, brush, Modifier.weight(1f))
                    Text(RankingsText.leaguePercentText(entry), style = MaterialTheme.typography.labelMedium, color = colors.label2, modifier = Modifier.widthIn(min = 34.dp))
                }
            }
        },
    )
}

// ---------------------------------------------------------------- AI 토큰

@Composable
private fun RankingsTokenSection(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope) {
    val colors = AingTheme.colors
    val state = store.tokenState
    val entries = store.tokenBoard
    val isCurrent = store.isCurrentTokenMonth
    Column {
        SectionHeader(store.tokenTitle) {
            PeriodStepper(
                canStepBack = true, canStepForward = !isCurrent, RankingsText.previousMonth, RankingsText.nextMonth,
                previous = { store.stepTokenMonth(-1) }, next = { store.stepTokenMonth(1) },
            )
        }
        if (store.showsOptInCard) {
            RankingsOptInCard(store, scope)
        } else if (entries.isEmpty()) {
            EmptyCard(RankingsScreenRules.tokenEmpty(state, isCurrent)) { scope.launch { store.loadTokens() } }
        } else {
            if (state.hasFailed) InlineNotice(RankingsText.tokenFailed, NoticeKind.Warning, Modifier.padding(bottom = 8.dp))
            val todayKey = if (isCurrent) store.todayKey else null
            val top = entries.maxOfOrNull { it.total } ?: 0L
            InsetGroup {
                entries.forEachIndexed { index, entry ->
                    val isMe = RankingsScreenRules.isMe(entry.userID, store.myUserID)
                    TokenRow(
                        index + 1, entry, isMe, if (isMe) me else null,
                        RankingsScreenRules.tokenChips(isMe, store.myTokenUsagePublic), todayKey,
                        RankingsText.tokenBarFraction(entry.total, top), index == entries.lastIndex,
                    )
                }
            }
        }
    }
}

@Composable
private fun TokenRow(
    rank: Int,
    entry: TokenBoardEntry,
    isMe: Boolean,
    me: RankingsMyFace?,
    chips: List<RankingsChip>,
    todayKey: String?,
    barFraction: Double,
    isLast: Boolean,
) {
    val colors = AingTheme.colors
    RankRow(
        rank, isMine = isMe, isLast = isLast, faceBase = 36.dp,
        description = RankingsText.tokenRowAccessibility(rank, entry, isMe, RankingsChip.PrivateUsage in chips, todayKey),
        face = { RowFace(entry.name, entry.userID, entry.avatarURL?.absoluteString, 36.dp, me) },
        content = {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    NameLine(entry.name, entry.center, chips, Modifier.weight(1f))
                    Spacer(Modifier.width(8.dp))
                    Text(RankingsText.tokenTotalCompact(entry), style = MaterialTheme.typography.labelLarge, color = colors.label, maxLines = 1)
                }
                val tools = RankingsTokenCaption.toolUsageLabel(entry)
                if (tools != null || todayKey != null) {
                    // 한 줄에 다 들어가면 도구 줄 … 오늘 +N, 안 들어가면 오늘 +N 을 아래 줄로(iOS ViewThatFits — 한 줄 고정은 'Claude 44.3억 ·…' 로 잘렸다).
                    LineOrStack(Modifier.padding(top = 2.dp), gap = 8.dp) {
                        Text(tools ?: "", style = MaterialTheme.typography.bodySmall, color = colors.label2, maxLines = 1)
                        if (todayKey != null) {
                            val grew = entry.todayDelta(todayKey) > 0
                            Text(
                                RankingsText.tokenTodayCompact(entry, todayKey),
                                style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold),
                                color = if (grew) colors.aiToken else colors.label2,
                                maxLines = 1,
                            )
                        }
                    }
                }
                ThinBar(barFraction, Brush.linearGradient(listOf(colors.aiToken, colors.aiToken)), Modifier.padding(top = 8.dp))
            }
        },
    )
}

/** 도구 줄(Claude · Codex). 서버값 그대로(공유 Codex 비율은 서버값만 — 기억 shared-codex-split-lives-only-in-the-server). */
internal object RankingsTokenCaption {
    fun toolUsageLabel(entry: TokenBoardEntry): String? = com.yehsung.aingcheck.core.stores.rankings.TokenBoardText.toolUsageLabel(entry)
}

// ---------------------------------------------------------------- 미니게임 — [오늘] 어제 1등 · 오늘 순위 · 상금 + 정족수 / [역대] 역대 순위(같은 행 + 작은 날짜) · 규칙 + 날짜 두 줄

@Composable
private fun RankingsMiniGameSection(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope, isPhone: Boolean) {
    val colors = AingTheme.colors
    val state = store.miniGameState
    val entries = store.miniGameBoard
    val showsAllTime = isPhone && store.miniGameScope == MiniGameBoardScope.allTime
    // 〔판 14 · CONTRACT-GGL §6-2〕 고른 그룹이 막은 게임은 메뉴에서 숨기고, 보던 게임이 빠지면 첫 게임으로 옮긴다.
    val kinds = RankingsScreenRules.miniGameKinds(isPhone, store.miniGameHiddenKinds)
    LaunchedEffect(kinds, store.miniGameKind) { RankingsScreenRules.miniGameKindFallback(store.miniGameKind, kinds)?.let { store.select(it) } }
    Column {
        SectionHeader(if (isPhone) store.miniGameScope.boardTitle else RankingsText.miniGameRankTitle) {
            if (kinds.isNotEmpty()) GameMenu(store.miniGameKind, kinds) { store.select(it) }
        }
        if (kinds.isEmpty()) {
            InlineNotice(GameBlockText.rankingAllBlocked, NoticeKind.Info, Modifier.testTag(RankingsTags.MINIGAME_ALL_BLOCKED))
            return@Column
        }
        if (isPhone) GamesBoardScopePicker(store.miniGameScope, Modifier.padding(start = 4.dp, bottom = 12.dp)) { store.select(it) }
        if (store.showsOptInCard) {
            RankingsOptInCard(store, scope)
            return@Column
        }
        if (showsAllTime) {
            RankingsMiniGameAllTime(store, me, scope)
            return@Column
        }
        val winner = store.miniGameWinner
        if (winner != null) ChampionRow(winner, store.yesterdayChampionTitle, store.miniGameKind, Modifier.padding(bottom = 12.dp))
        if (entries.isEmpty()) {
            EmptyCard(RankingsScreenRules.miniGameEmpty(state)) { scope.launch { store.loadMiniGame() } }
        } else {
            InsetGroup {
                entries.forEachIndexed { index, entry ->
                    val isMe = RankingsScreenRules.isMe(entry.userID, store.myUserID)
                    MiniGameRow(index + 1, entry, isMe, if (isMe) me else null, index == entries.lastIndex, store.miniGameKind)
                }
            }
        }
        Column(Modifier.padding(horizontal = 4.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            PrizeLine()
            // 〔판 10〕 상금은 전체 순위를 켠 사람끼리(⚑1) — group 의 [내 그룹] 표에서는 사람 수로 지급 조건을 말하지 않는다.
            store.miniGamePrizeNote?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2) }
            if (store.showsMiniGameQuorum) {
                RankingsScreenRules.quorumLine(store.knowsMiniGamePlayerCount, store.miniGamePlayers)?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
            }
        }
    }
}

/** [역대] 표: 어제 1등·상금·정족수는 오늘 판의 것이라 없다. 실패해도 그린 줄이 있으면 줄을 그대로 둔다. */
@Composable
private fun RankingsMiniGameAllTime(store: RankingsStore, me: RankingsMyFace, scope: CoroutineScope) {
    val colors = AingTheme.colors
    val entries = store.miniGameAllTime
    if (entries.isEmpty()) {
        EmptyCard(RankingsScreenRules.miniGameAllTimeEmpty(store)) { scope.launch { store.loadMiniGameAllTime() } }
    } else {
        InsetGroup {
            entries.forEachIndexed { index, entry ->
                val isMe = RankingsScreenRules.isMe(entry.userID, store.myUserID)
                MiniGameRow(index + 1, entry.rankRowEntry, isMe, if (isMe) me else null, index == entries.lastIndex, store.miniGameKind, entry.dayCaption)
            }
        }
    }
    Column(Modifier.padding(horizontal = 4.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(GamesMiniGameText.allTimeRuleCaption, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        Text(GamesMiniGameText.allTimeDayCaption, style = MaterialTheme.typography.bodySmall, color = colors.label2)
    }
}

/** 게임 고르기 메뉴 알약(회색 알약 30 · 누름 영역 44). */
@Composable
private fun GameMenu(selected: MiniGameKind, kinds: List<MiniGameKind>, select: (MiniGameKind) -> Unit) {
    val colors = AingTheme.colors
    var expanded by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier
                .heightIn(min = 44.dp)
                .clickable(role = Role.DropdownList) { expanded = true }
                .semantics { contentDescription = "${RankingsScreenText.gameMenuLabel}, ${selected.title}" },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                Modifier.background(colors.fill, CircleShape).heightIn(min = 30.dp).padding(start = 12.dp, end = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(selected.title, style = MaterialTheme.typography.labelLarge, color = colors.label2, maxLines = 1)
                AingIcon(AppIcon.ExpandMore, contentDescription = null, size = 16.dp, tint = colors.label2)
            }
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            kinds.forEach { kind ->
                DropdownMenuItem(text = { Text(kind.title) }, onClick = {
                    expanded = false
                    select(kind)
                })
            }
        }
    }
}

/** 어제 1등 한 줄(왕관 원 + "어제 1등" / 이름·배지 · 점수 + 획득 칩). */
@Composable
private fun ChampionRow(winner: MiniGameWinner, title: String, kind: MiniGameKind, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val award = RankingsScreenRules.championAward(winner.awarded)
    val description = buildList {
        add(title)
        add(winner.name)
        CenterLabel.display(RankingsScreenRules.centerServerValue(winner.center))?.let { add(it) }
        add(RankingsText.score(winner.score, kind))
        if (award != null) add("루비 ${award}개 받음")
    }.joinToString(", ")
    InsetGroup(modifier.clearAndSetSemantics { contentDescription = description }) {
        GroupRow(divider = RowDivider.None, padding = androidx.compose.foundation.layout.PaddingValues(horizontal = AingDimens.cardPadding, vertical = 12.dp)) {
            Box(Modifier.size(36.dp).background(colors.gold, CircleShape), contentAlignment = Alignment.Center) {
                AingIcon(AppIcon.CrownFill, contentDescription = null, size = 20.dp, tint = colors.crownInk)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(title, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(winner.name, style = MaterialTheme.typography.titleSmall, color = colors.label, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
                    CenterBadge(RankingsScreenRules.centerServerValue(winner.center))
                    Text(RankingsText.score(winner.score, kind), style = MaterialTheme.typography.labelLarge, color = colors.label2, maxLines = 1)
                }
            }
            if (award != null) AingChipLabel("+$award ${RankingsScreenText.awardedSuffix}", tint = colors.working)
        }
    }
}

private val RankingsScreenText.awardedSuffix: String get() = "받음"

@Composable
private fun MiniGameRow(rank: Int, entry: MiniGameBoardEntry, isMe: Boolean, me: RankingsMyFace?, isLast: Boolean, kind: MiniGameKind, dateCaption: String? = null) {
    val colors = AingTheme.colors
    RankRow(
        rank, isMine = isMe, isLast = isLast, faceBase = 30.dp, minHeight = 48.dp,
        description = RankingsText.miniGameRowAccessibility(rank, entry, isMe, kind, dateCaption),
        face = { RowFace(entry.name, entry.userID, entry.avatarURL?.absoluteString, 30.dp, me) },
        content = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                NameLine(entry.name, entry.center, if (isMe) listOf(RankingsChip.Me) else emptyList(), Modifier.weight(1f))
                Spacer(Modifier.width(4.dp))
                // 날짜는 점수 앞에 한 단 흐리게 — [게임] 탭과 같은 자리·같은 무게다.
                if (dateCaption != null) {
                    Text(dateCaption, style = MaterialTheme.typography.labelSmall, color = colors.label3Text, maxLines = 1)
                    Spacer(Modifier.width(6.dp))
                }
                Text(RankingsText.score(entry.bestScore, kind), style = MaterialTheme.typography.labelLarge, color = colors.label, maxLines = 1)
            }
        },
    )
}

/** "자정에 1·2·3등에게 루비 [보석]20 · [보석]10 · [보석]5". 소리는 한 문장(prizeCaption). */
@Composable
private fun PrizeLine() {
    val colors = AingTheme.colors
    val gem = LocalScreenArt.current.ruby(14f)
    Row(
        Modifier.clearAndSetSemantics { contentDescription = RankingsText.prizeCaption },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Text(RankingsScreenText.prizeLead, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        RankingsText.rubyPrizes.forEachIndexed { index, amount ->
            if (index > 0) Text("·", style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                RubyIcon(gem, 14.dp)
                Text("$amount", style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
    }
}

private val RankingsScreenText.prizeLead: String get() = "자정에 1·2·3등에게 루비"

/**
 * 두 조각을 한 줄(왼쪽 · 오른쪽 끝)에 놓되, 둘의 제 폭 합 + [gap] 이 칸을 넘으면 세로로 쌓는다(iOS `ViewThatFits(in: .horizontal)` 자리).
 * 첫 조각이 그래도 넘치면 칸 폭으로 자른다(한 줄 · 말줄임 없음).
 */
@Composable
internal fun LineOrStack(modifier: Modifier = Modifier, gap: Dp, content: @Composable () -> Unit) {
    androidx.compose.ui.layout.Layout(content, modifier) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val natural = measurables.map { it.maxIntrinsicWidth(constraints.maxHeight.coerceAtMost(10_000)) }
        val gapPx = gap.roundToPx()
        val fits = natural.sum() + gapPx * (measurables.size - 1).coerceAtLeast(0) <= constraints.maxWidth
        val placeables = measurables.map { it.measure(loose) }
        if (fits || placeables.size < 2) {
            val height = placeables.maxOfOrNull { it.height } ?: 0
            layout(constraints.maxWidth, height) {
                placeables.firstOrNull()?.place(0, 0)
                if (placeables.size > 1) placeables.last().let { it.place(constraints.maxWidth - it.width, 0) }
            }
        } else {
            val height = placeables.sumOf { it.height } + 2.dp.roundToPx()
            layout(constraints.maxWidth, height) {
                var y = 0
                placeables.forEach { p ->
                    p.place(0, y)
                    y += p.height + 2.dp.roundToPx()
                }
            }
        }
    }
}
