// 원본: Sources/CheckMobileKit/Now/NowTeamRosterScreen.swift:11 @ 23b91326 (NowTeamRosterScreen) · :102 (NowTeamRosterRowView)
//
// 우리 팀 전체 명단(지금 탭 [전체 보기] → push). 값과 정렬은 core 쪽 [NowTeamRosterRules] 다 — 이 화면은 그리기만 한다. 정본은 iOS 다(양쪽 폰이 같아야 한다).
// 값은 지금 탭이 받아 둔 것을 읽는다. 이 화면 때문에 도는 주기 조회는 없다 — 1분마다 다시 그리는 것은 폰이 세는 시간뿐이고, 서버는 기존 60초 주기와 당겨서 새로고침만 부른다.
// 〔다음 판 · 프로필 12-05〕 줄을 누르면 그 사람 프로필 시트만 열린다(폰 조립이 [profile] 을 넣고 그룹 문이 열렸을 때 — 내 줄도). 대화는 프로필의
// [메시지 보내기]를 거쳐서만 열리고, 내가 차단한 사람은 프로필에서 '차단한 사람' 모양(메시지 단추 없음)으로 걸러진다. 이 화면에 말 거는 단추는 없다.
//
// 〔판 10 · WP-06〕 group 모드: 머리 글자는 고른 그룹 이름, 재료는 그 그룹 `team_status_board`. 이 그룹에 근무를 보이지 않는 그룹원(보이기 끔 · 차단 사이 ·
// 정지)은 이름 · 얼굴만 — 주간 시간 · 막대 · 경과 줄이 없다(A-13, NowTeamRosterRow.workVisible).
// 〔판 10 · WP-22〕 정지된 다른 그룹원(board `suspended` — 계약 §13-7 11-26)은 이름 · 캐릭터 + '이용 정지' 꼬리표만, 근무 칸 없음(근무/쉬는 중 점 · 시간 · 막대 ·
// 경과 · 상태메시지 · 사진 없음). 정지된 내 줄은 그대로. 판정은 [TeamRosterRowRules] 한 곳(값은 NowTeamRosterRow).
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MobileRelativeTime
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.stores.now.NowLoadState
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowTeamRoster
import com.yehsung.aingcheck.core.stores.now.NowTeamRosterRow
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupSuspendedTag
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.PersonName
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.SectionHeader
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

object TeamRosterTags {
    const val SCREEN = "team-roster-screen"
    const val BACK = "team-roster-back"
    fun row(id: String): String = "team-roster-row-$id"
}

object TeamRosterLayout {
    /** 이 글꼴 배율부터 줄을 쌓는다(iOS `isAccessibilitySize` 자리 — 다른 화면의 쌓는 기준과 같은 값). */
    const val STACK_FONT_SCALE = 1.3f
}

/**
 * 〔판 10 · WP-22〕 명단 한 줄에 무엇을 그릴까(그리기만 — 값은 [NowTeamRosterRow]). 근무 칸(주간 시간 · 경과/끊김 · 막대 · 근무 점)은 근무가 보이고
 * 정지가 아닐 때만, '이용 정지' 꼬리표는 정지된 다른 그룹원에게만(내 줄은 늘 false). `work == null` 같은 짐작 없이 두 칸으로만 가른다.
 */
internal object TeamRosterRowRules {
    fun showsWorkCell(row: NowTeamRosterRow): Boolean = row.workVisible && !row.suspended

    fun showsSuspendedTag(row: NowTeamRosterRow): Boolean = row.suspended && !row.isMe

    fun presence(row: NowTeamRosterRow): PresenceStatus = when {
        !showsWorkCell(row) || !row.isWorking -> PresenceStatus.off
        row.isStale -> PresenceStatus.pending
        else -> PresenceStatus.working
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TeamRosterScreen(store: NowStore, onBack: () -> Unit, modifier: Modifier = Modifier, profile: PersonProfileDeps? = null) {
    val colors = AingTheme.colors
    val now = rememberNow(store.context.clock, everySeconds = 60)
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    var profileFor by remember { mutableStateOf<PersonProfileRequest?>(null) }
    var profileNotice by remember { mutableStateOf<String?>(null) }
    // 게이트를 값으로만 읽으면 바뀌어도 줄의 누름 의미가 다시 그려지지 않는다 — stateFlow 를 모은다(인계 §3 · 검토 B-7).
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val open: ((NowTeamRosterRow) -> Unit)? = if (profile != null && gate.groupsOpen) {
        { row ->
            if (profile.canOpen(row.id, store.groupsOpen)) {
                profileNotice = null
                profileFor = PersonProfileRequest(row.id, row.name, PersonProfileOrigin.Roster, store.boardGroupID, avatarURL = row.avatarURL?.absoluteString)
            }
        }
    } else null
    Column(modifier.fillMaxSize().background(colors.background).testTag(TeamRosterTags.SCREEN)) {
        // 〔WP-19〕 이름을 모르는 그룹은 '이 그룹'(문이 열렸을 때 — DV-09). legacy 는 판 9 '우리 팀'.
        TeamRosterTopBar(onBack, if (store.isGroupMode) store.membership?.teamName ?: NowText.ourLabel(store.groupsOpen) else NowText.ourTeam)
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    refreshing = true
                    try { store.refreshNow() } finally { refreshing = false }
                }
            },
            modifier = Modifier.fillMaxSize(),
        ) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                // 내용이 짧아도(빈 화면 · 실패) 화면 전체에서 당겨지게 스크롤 칸이 높이를 다 쓴다.
                Column(Modifier.widthIn(max = READABLE_WIDTH).fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space8)) {
                    profileNotice?.let {
                        InlineNotice(it, NoticeKind.Info, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).testTag(PersonProfileTags.NOTICE))
                    }
                    TeamRosterBody(store, now, open)
                }
            }
        }
    }
    val request = profileFor
    if (profile != null && request != null) {
        PersonProfileHost(profile, request, onDone = { line ->
            profileFor = null
            if (line != null) profileNotice = line
        })
    }
}

/** 머리: 뒤로 · 가운데 "우리 팀"(팀 이름은 아래 요약 줄이 말한다). 〔판 10〕 group 은 고른 그룹 이름. */
@Composable
private fun TeamRosterTopBar(onBack: () -> Unit, title: String = NowText.ourTeam) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 4.dp)) {
        IconButton(onClick = onBack, modifier = Modifier.align(Alignment.CenterStart).testTag(TeamRosterTags.BACK).semantics { contentDescription = "뒤로" }) {
            AingIcon(sf("chevron.left", AppIcon.ChevronLeft), null, size = 26.dp, tint = colors.label)
        }
        Text(
            title,
            style = MaterialTheme.typography.titleMedium,
            color = colors.label,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.Center).padding(horizontal = 52.dp).semantics { heading() },
        )
    }
}

@Composable
private fun TeamRosterBody(store: NowStore, now: SwiftDate, onOpen: ((NowTeamRosterRow) -> Unit)? = null) {
    if (store.hasNoTeam) {
        EmptyStateView(sf("person.2", AppIcon.Group), NowText.noTeamTitle, NowText.teamRosterNoTeamBody, modifier = Modifier.padding(horizontal = AingDimens.sideMargin))
    } else {
        when (store.teamLoadState) {
            NowLoadState.loading -> TeamRosterCard(Modifier.padding(top = 8.dp)) { LoadingRow() }
            NowLoadState.failed -> TeamRosterCard(Modifier.padding(top = 8.dp)) {
                LoadFailureRow(NowText.rosterUnavailable(store.groupsOpen), store.isRefreshing, retry = { store.refresh() })
            }
            NowLoadState.loaded -> TeamRosterLoaded(store, now, onOpen)
        }
    }
}

@Composable
private fun TeamRosterLoaded(store: NowStore, now: SwiftDate, onOpen: ((NowTeamRosterRow) -> Unit)? = null) {
    val colors = AingTheme.colors
    // 받아 둔 명단 위로 새로고침이 실패했다 — 값은 두고, 낡았을 수 있다는 것만 말한다(지금 탭과 같은 띠).
    store.notice?.let { InlineNotice(it, NoticeKind.Warning, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) }
    Text(
        NowText.teamRosterSummary(store.membership?.teamName, store.goalHours),
        style = MaterialTheme.typography.bodyMedium,
        color = colors.label2,
        modifier = Modifier.padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 12.dp, bottom = 8.dp),
    )
    val roster = store.teamRoster(now) ?: NowTeamRoster(emptyList(), emptyList())
    if (roster.isEmpty) {
        TeamRosterCard(Modifier.padding(top = 24.dp)) {
            Text(NowText.rosterEmpty(store.groupsOpen), style = MaterialTheme.typography.bodyMedium, color = colors.label2)
        }
    } else {
        TeamRosterGroup(NowText.teamRosterWorking, roster.working, now, onOpen)
        TeamRosterGroup(NowText.teamRosterResting, roster.resting, now, onOpen)
    }
}

/** 한 칸짜리 카드(불러오는 중 · 실패 · 빈 명단). */
@Composable
private fun TeamRosterCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(
        modifier.padding(horizontal = AingDimens.sideMargin).fillMaxWidth()
            .background(AingTheme.colors.surface, RoundedCornerShape(AingDimens.groupRadius)).padding(horizontal = 16.dp, vertical = 10.dp),
    ) { content() }
}

/** 한 묶음(절 머리 "근무 중 · 4명" + 카드 한 장). 비었으면 머리도 없다. */
@Composable
private fun TeamRosterGroup(title: String, rows: List<NowTeamRosterRow>, now: SwiftDate, onOpen: ((NowTeamRosterRow) -> Unit)? = null) {
    if (rows.isEmpty()) return
    val colors = AingTheme.colors
    SectionHeader(title, NowText.peopleCount(rows.size))
    Column(Modifier.padding(horizontal = AingDimens.sideMargin).fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius))) {
        rows.forEachIndexed { index, row ->
            key(row.id) {
                TeamRosterRow(row, now, onOpen?.let { { it(row) } })
                if (index < rows.size - 1) HorizontalDivider(Modifier.padding(start = 64.dp), thickness = AingDimens.hairline, color = colors.separator)
            }
        }
    }
}

/**
 * 명단 한 줄: 얼굴(근무 초록 · 끊김 앰버 · 쉬면 점 없음) · 이름 뒤 센터 · '나' · 오른쪽 주간 누적 / 상태메시지 · 경과(또는 끊김) / 목표 막대.
 * 큰 글자에서는 얼굴 옆 좁은 칸에 두면 "주 13시간 10분"이 줄을 민다 — 첫 줄은 얼굴 · 이름, 나머지는 아랫줄에 카드 폭 전부를 쓴다.
 * 톡백은 줄을 한 덩이로 [NowTeamRosterRow.spokenSummary] 만 읽는다(testTag 는 지워지지 않게 clearAndSetSemantics 왼쪽에 둔다).
 * 〔프로필 12-05〕 [onOpen] 이 있으면 누름 의미(버튼 · '프로필 보기')를 **블록 안에** 넣는다 — 블록 밖 clickable 의 의미는 지워져 톡백이 누르지 못한다.
 */
@Composable
internal fun TeamRosterRow(row: NowTeamRosterRow, now: SwiftDate, onOpen: (() -> Unit)? = null) {
    val stacked = LocalDensity.current.fontScale >= TeamRosterLayout.STACK_FONT_SCALE
    val presence = TeamRosterRowRules.presence(row)
    val rowModifier = Modifier.fillMaxWidth()
        .testTag(TeamRosterTags.row(row.id))
        .clearAndSetSemantics {
            contentDescription = row.spokenSummary(now)
            if (onOpen != null) {
                role = Role.Button
                onClick(label = PersonProfileText.openHint) { onOpen(); true }
            }
        }
        .then(if (onOpen != null) Modifier.clickable(onClick = onOpen) else Modifier)
        .padding(horizontal = 16.dp, vertical = 10.dp)
    if (stacked) {
        Column(rowModifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                PersonAvatar(row.name, row.id, row.avatarURL?.absoluteString, 36.dp, status = presence, characterHint = row.character)
                PersonName(row.name, row.center, Modifier.weight(1f), isMe = row.isMe, stacked = true)
                if (TeamRosterRowRules.showsSuspendedTag(row)) GroupSuspendedTag()
            }
            TeamRosterWeekText(row, wraps = true)
            TeamRosterDetails(row, now, statusLines = 3)
        }
    } else {
        Row(rowModifier, verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PersonAvatar(row.name, row.id, row.avatarURL?.absoluteString, 36.dp, status = presence, characterHint = row.character)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PersonName(row.name, row.center, Modifier.weight(1f), isMe = row.isMe)
                    if (TeamRosterRowRules.showsSuspendedTag(row)) GroupSuspendedTag()
                    TeamRosterWeekText(row, wraps = false)
                }
                TeamRosterDetails(row, now, statusLines = 1)
            }
        }
    }
}

/** 오른쪽 "주 8시간 5분". 목표를 넘기면 초록. 보통 크기는 이름 옆에서 줄지 않고, 큰 글자는 제 줄이 있으니 꺾인다. 〔판 10〕 근무가 보이지 않는 줄은 없다. */
@Composable
private fun TeamRosterWeekText(row: NowTeamRosterRow, wraps: Boolean) {
    if (!TeamRosterRowRules.showsWorkCell(row)) return
    val colors = AingTheme.colors
    Text(
        NowText.teamRosterWeek(row.weekSeconds),
        style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
        color = if (row.isGoalMet) colors.working else colors.label,
        maxLines = if (wraps) Int.MAX_VALUE else 1,
        softWrap = wraps,
    )
}

/** 상태메시지 · 경과(또는 끊김) · 목표 막대. 시작 시각을 모르면 경과 줄이 없다(0 으로 지어내지 않는다). */
@Composable
private fun TeamRosterDetails(row: NowTeamRosterRow, now: SwiftDate, statusLines: Int) {
    val colors = AingTheme.colors
    // 〔판 10〕 이 그룹에 근무를 보이지 않는 사람 · 〔WP-22〕 정지된 다른 그룹원 — 이름 · 얼굴만(A-13 — 상태메시지도 규칙이 비운다).
    if (!TeamRosterRowRules.showsWorkCell(row)) return
    row.statusMessage?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, maxLines = statusLines, overflow = TextOverflow.Ellipsis) }
    val elapsed = row.elapsedSeconds
    if (row.isStale) {
        Text(NowText.staleLastSeen(row.lastSeenAt?.let { MobileRelativeTime.text(it, now) }), style = MaterialTheme.typography.bodySmall, color = colors.pending)
    } else if (elapsed != null) {
        Text(NowText.teamRosterElapsed(elapsed), style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"), color = colors.label2)
    }
    Box(Modifier.fillMaxWidth().padding(top = 2.dp)) {
        ProgressBar(row.goalProgress, if (row.isGoalMet) colors.workingDot else colors.accent, height = 4.dp)
    }
}
