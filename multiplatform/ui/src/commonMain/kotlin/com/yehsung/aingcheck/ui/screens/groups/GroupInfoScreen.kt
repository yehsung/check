// 계약: server-contract.md §3-2 team_mine 한 줄(role · visibility · join_policy · admin_managed · member_count/member_cap · weekly_goal_hours · prefs ·
// invite · pending_requests · chat_unread · invite_by_members §13-7) · 역할표 · §13-6 B · §3-3 team_status_board · WBS WP-08 '그룹 상세(=정보)'
// 〔새 디자인 2단계〕 정본: .claude/mobile-design-1207/spec/SCREENS.md §6 '그룹 화면' · 시안 mock/a a-group(row.html css:165-191)
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupHomeRules
import com.yehsung.aingcheck.core.stores.groups.GroupHomeText
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupLoadState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoBand
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.stores.groups.GroupPrefField
import com.yehsung.aingcheck.core.stores.groups.GroupRankLine
import com.yehsung.aingcheck.core.stores.groups.GroupRankStatusKind
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.stores.now.NowFormat
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.CountBadge
import com.yehsung.aingcheck.ui.components.kit.GlassIconButton
import com.yehsung.aingcheck.ui.components.kit.InsetGroup
import com.yehsung.aingcheck.ui.components.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.components.kit.LoadingRow
import com.yehsung.aingcheck.ui.components.kit.ProgressBar
import com.yehsung.aingcheck.ui.components.kit.RankList
import com.yehsung.aingcheck.ui.components.kit.RankRow
import com.yehsung.aingcheck.ui.components.kit.RankRowDefaults
import com.yehsung.aingcheck.ui.components.kit.RankStatus
import com.yehsung.aingcheck.ui.components.kit.RowChevron
import com.yehsung.aingcheck.ui.components.kit.SectionHeader
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.shop.MeArtPaths
import com.yehsung.aingcheck.ui.shop.MeCharacterArt
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/**
 * 상세 화면이 여는 곳. [chatEntry] 는 [대화방 n] 단추 자리(WP-12) — 조립이 `TeamChatEntryButton(app.phone.teamChat, teamId, Modifier.weight(1f), …)`
 * 한 줄을 넣는다(안 읽은 수 · 알림 끈 방 회색은 대화방 스토어가 센다 · 대화방 문이 닫혔거나 내 방이 아니면 단추가 스스로 서지 않는다). null 이면 없음.
 * 〔새 디자인 2단계〕 3열 단추 줄 안에 선다 — 받는 값은 '좁은 칸이면 기호를 뺄까'(`showsIcon`).
 */
class GroupInfoActions(
    val onBack: () -> Unit,
    val openSettings: () -> Unit,
    val openInvite: () -> Unit,
    val openRequests: () -> Unit,
    val openMembers: () -> Unit,
    val chatEntry: (@Composable RowScope.(showsIcon: Boolean) -> Unit)? = null,
    /** 〔판 13 · 그룹 사진〕 사진 고르기 길(안드로이드 조립만 넘긴다 — 시험 · 미리보기는 null = 큰 표지를 누를 수 없다). */
    val pickGroupPhoto: (() -> Unit)? = null,
)

/** 〔새 디자인 2단계 · 그룹 화면〕 자리 값(시안 a-group). */
internal object GroupHomeLayout {
    /** 무대가 있을 때 카드 위 여백(css:165 `.hero.grpx{margin-top:44px}`). */
    val stageTop = 44.dp
    /** 무대 캐릭터 칸 · 카드 위로 보이는 높이(판 테가 입 바로 아래 — css:166-169). */
    val stageArt = 72.dp
    val stageVisible = 38.dp
    /** 무대 캐릭터 사이(오른쪽 끝에서 4 · 56 · 108). */
    val stageStep = 52.dp
    val stageEnd = 4.dp
    /** 3열 보조 단추(지금 탭 그룹 카드와 같은 값 — 사이 8 · 안쪽 10 · 칸이 110 보다 좁으면 기호를 뺀다). */
    val buttonGap = 8.dp
    val buttonPadding = 10.dp
    val iconColumnMin = 110.dp
    /** 머리줄 가운데 이름이 나타나는 스크롤 거리(카드 이름 줄을 지나면). */
    val titleAfterScroll = 120.dp
}

/**
 * 〔새 디자인 2단계 · SCREENS §6〕 그룹 화면: 머리(유리 원 뒤로 · 톱니 — 내리면 가운데 그룹 이름) → 무대(근무 중 최대 셋이 판 뒤) + 정보 판
 * (표지 52 · 이름 · '6명 · 공개 · 👑 그룹장' / 이번 주 그룹 평균 · 목표 % · 막대) → 내 근무 보임 띠 → 3열 [대화방 n][초대 n][알림 켬/꺼짐]
 * → '이번 주 순위 · n명 ›'(그룹원 화면) → 순위 줄(누르면 프로필). 옛 정보 표 · 메뉴 줄(초대 · 요청 · 그룹원 · 설정)은 없앴다 —
 * 요청 수 = [초대] 배지(요청 목록은 초대 시트 · 그룹 설정), 그룹원 = 순위 머리 'n명 ›', 설정 = 톱니.
 * 운영자 관리 그룹(소마)은 읽기만 — 초대 없이 안내 한 줄.
 */
@Composable
fun GroupInfoScreen(
    store: GroupSettingsStore,
    actions: GroupInfoActions,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    /**
     * 〔새 디자인 2단계 · 그룹 화면〕 이번 주 순위 · 그룹 평균 · 무대의 재료 — 그룹원 화면과 같은 `team_status_board` 스토어([GroupHomeRules]).
     * null 이면(시험 · 미리보기) 순위 · 평균 · 무대 없이 그린다(서버를 부르지 않는다).
     */
    board: GroupMembersStore? = null,
    /** 순위 줄을 누르면 그 사람 프로필(그룹원 화면과 같은 길). null 이면 누를 수 없는 줄. */
    profile: PersonProfileDeps? = null,
) {
    val colors = AingTheme.colors
    val gate = rememberServerGate(store.groups)
    val summary = store.summary
    val permissions = store.permissions(gate)
    // 그룹원 화면과 같은 때 받는다(인원 · 역할이 바뀌면 다시) — 화면에 돌아올 때마다 새로.
    if (board != null) LaunchedEffect(board, summary?.memberCount, summary?.role) { board.load() }
    val scrollState = rememberScrollState()
    val titleAfter = with(LocalDensity.current) { GroupHomeLayout.titleAfterScroll.roundToPx() }
    val showsTitle by remember(scrollable) { derivedStateOf { scrollable && scrollState.value > titleAfter } }
    var picked by remember { mutableStateOf<PersonProfileRequest?>(null) }
    var profileNotice by remember { mutableStateOf<String?>(null) }
    val name = GroupManageText.displayName(store.name)
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.INFO)) {
        GroupHomeHeader(if (showsTitle) name else "", actions)
        if (summary == null) return@Column
        val now = board?.let { rememberNow(it.context.clock, everySeconds = 60) }
        val home = if (board != null && now != null) {
            board.loadedAt?.let { at ->
                GroupHomeRules.build(
                    board.members, board.weekSecondsTotal, board.myUserID, goalHours = (store.weeklyGoalHours ?: 0L).toInt(),
                    loadedAt = at, now = now, presenceAt = board.presenceJudgedAt(now),
                )
            }
        } else null
        val scroll = if (scrollable) Modifier.verticalScroll(scrollState) else Modifier
        Column(
            Modifier.fillMaxWidth().then(scroll).padding(start = AingDimens.sideMargin, end = AingDimens.sideMargin, top = AingDimens.space2, bottom = AingDimens.space6),
        ) {
            val stage = home?.stage.orEmpty().filter { it.character?.let(MeArtPaths::isKnown) == true }
            Box(Modifier.fillMaxWidth().padding(top = if (stage.isEmpty()) AingDimens.space2 else GroupHomeLayout.stageTop)) {
                // 무대(C18 — 근무 중인 사람의 착용 캐릭터 · 판 뒤에 서서 위쪽만 보인다). 왼쪽부터 순위 순(시안: 1위가 가장 왼쪽). 그림은 꾸밈 — 말은 순위 줄이 한다.
                stage.forEachIndexed { i, row ->
                    val fromEnd = stage.size - 1 - i
                    MeCharacterArt(
                        row.character ?: return@forEachIndexed, GroupHomeLayout.stageArt,
                        Modifier.align(Alignment.TopEnd)
                            .offset(x = -(GroupHomeLayout.stageEnd + GroupHomeLayout.stageStep * fromEnd), y = -GroupHomeLayout.stageVisible)
                            .clearAndSetSemantics {}
                            .then(if (i == 0) Modifier.testTag(GroupManageTags.STAGE) else Modifier),
                    )
                }
                // 〔판 13 · 그룹 사진 #3〕 바꿀 수 있을 때만 표지를 눌러 사진을 고른다(스위치가 꺼지면 누를 수 없다).
                val pick = actions.pickGroupPhoto?.takeIf { store.photoCardShown(gate) && store.photoButtonsEnabled(gate) }
                GroupInfoCard(store, pick, home?.averageSeconds, board != null)
            }
            // 〔판 14 · 그룹 사진 필수 공통 §3〕 사진 없는 그룹 띠 — 그룹장 · 부그룹장 · 사진 문 열림 · 보이는 사진 없음(판정은 스토어 한 곳).
            // 앞머리 없는 판(Windows · 사진 없는 시험)은 표지와 같이 지금 그대로다. [올리기] = 설정 사진 바꾸기와 같은 길, [다시 올리기] = 든 사진을 바로.
            val band = if (groupPhotosShown()) store.photoBand(gate) else null
            if (band != null) {
                val canPress = store.photoButtonsEnabled(gate) || store.photoBusy
                val onButton: (() -> Unit)? = when (band) {
                    GroupPhotoBand.Failed -> { { store.clearPhotoNotice(); store.retryHeldPhoto(); Unit } }
                    GroupPhotoBand.Prompt, GroupPhotoBand.Hidden -> actions.pickGroupPhoto?.let { p -> { store.clearPhotoNotice(); p() } }
                    GroupPhotoBand.Locked -> null
                }?.takeIf { canPress }
                GroupPhotoBandView(band, onButton, busy = store.photoBusy, modifier = Modifier.padding(top = AingDimens.space3))
            }
            // 〔판 13 · 그룹 사진〕 큰 표지로 올리는 중 · 결과 한 줄은 정보 판 바로 아래(화면 맨 아래 한 줄은 안 보일 수 있다). 띠가 서 있으면 진행 글은 띠가 말한다.
            if (band == null) store.photoWork?.let {
                Text(GroupPhotoText.progress(it), style = AingType.type13, color = colors.label2, modifier = Modifier.padding(top = AingDimens.space2).testTag(GroupPhotoTags.PROGRESS))
            }
            store.photoNotice?.let {
                InlineNotice(it, if (store.photoNoticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.padding(top = AingDimens.space2).testTag(GroupPhotoTags.NOTICE))
            }
            if (summary.nameHidden == true) {
                InlineNotice(GroupManageText.nameHiddenNote, NoticeKind.Info, Modifier.padding(top = AingDimens.space2).testTag(GroupManageTags.NAME_HIDDEN_NOTE))
            }
            if (summary.adminManaged == true) {
                InlineNotice(GroupManageText.adminManagedNote, NoticeKind.Info, Modifier.padding(top = AingDimens.space2).testTag(GroupManageTags.ADMIN_NOTE))
            }
            ShowWorkBand(store, Modifier.padding(top = AingDimens.space3))
            GroupHomeButtons(store, actions, permissions.canShareInvite && gate.groupEntriesOpen, permissions.canManageRequests, summary.pendingRequests ?: 0L)
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.padding(top = AingDimens.space3).testTag(GroupManageTags.NOTICE)) }
            profileNotice?.let { InlineNotice(it, NoticeKind.Info, Modifier.padding(top = AingDimens.space3).testTag(PersonProfileTags.NOTICE)) }
            SectionHeader(GroupHomeText.weekRankingTitle) {
                // 'n명 ›' = 그룹원 화면(옛 메뉴 줄 '그룹원' 자리).
                val count = GroupHomeText.membersCount(summary.memberCount)
                Row(
                    Modifier.heightIn(min = AingDimens.minimumTarget)
                        .clickable(role = Role.Button, onClickLabel = GroupManageText.rowMembers, onClick = actions.openMembers)
                        .semantics { contentDescription = "${GroupManageText.rowMembers} $count" }
                        .testTag(GroupManageTags.ROW_MEMBERS),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(count, style = AingType.type13.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = colors.label3Text)
                    RowChevron()
                }
            }
            if (board != null) {
                val opensProfile = profile != null && gate.groupsOpen
                GroupRanking(board, home, now) { line ->
                    val p = profile
                    if (opensProfile && p != null && p.canOpen(line.row.id, gate.groupsOpen)) {
                        {
                            profileNotice = null
                            val member = board.members.firstOrNull { it.userId == line.row.id }
                            picked = PersonProfileRequest(
                                line.row.id, line.row.name, PersonProfileOrigin.Members, board.teamID,
                                avatarURL = if (member != null && board.isSuspendedOther(member)) null else member?.avatarUrl, character = line.row.character,
                            )
                        }
                    } else null
                }
            }
        }
    }
    val request = picked
    if (profile != null && request != null) {
        PersonProfileHost(profile, request, members = board, onDone = { line ->
            picked = null
            if (line != null) profileNotice = line
        })
    }
}

/** 머리줄(C12 꼴): 왼쪽 유리 원 뒤로 · 오른쪽 유리 원 톱니(그룹 설정 — 모든 그룹원) · 가운데 이름은 내린 뒤에만. */
@Composable
private fun GroupHomeHeader(title: String, actions: GroupInfoActions) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(top = 4.dp).padding(horizontal = 8.dp)) {
        GlassIconButton(AppIcon.ChevronLeft, GroupManageText.back, actions.onBack, modifier = Modifier.align(Alignment.CenterStart).testTag(GroupManageTags.BACK))
        if (title.isNotEmpty()) {
            Text(
                title, style = AingType.type17, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.Center).padding(horizontal = AingDimens.minimumTarget + AingDimens.space3).semantics { heading() },
            )
        }
        GlassIconButton(AppIcon.Settings, GroupManageText.settingsTitle, actions.openSettings, modifier = Modifier.align(Alignment.CenterEnd).testTag(GroupManageTags.GEAR))
    }
}

/**
 * 정보 판(C08 무대 판 · 안쪽 `stagePadding` 20): 표지 52(바꿀 수 있으면 눌러 사진 고르기) · 이름 `type22` 700 · '6명 · 공개 · 👑 그룹장'
 * / 구분선 / '이번 주 그룹 평균' + `type26` 500 + '/ 목표 40시간' · % `accent` · 막대. 평균을 모르면(board 를 받기 전 · 보인 사람 없음) '–'.
 */
@Composable
private fun GroupInfoCard(
    store: GroupSettingsStore,
    pick: (() -> Unit)?,
    averageSeconds: Int?,
    hasBoard: Boolean,
) {
    val colors = AingTheme.colors
    val summary = store.summary ?: return
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    val name = GroupManageText.displayName(store.name)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(colors.surface, shape).glassEdge(shape)
            .padding(start = AingDimens.stagePadding, end = AingDimens.stagePadding, top = 18.dp, bottom = AingDimens.stagePadding),
    ) {
        // 〔판 13 · 그룹 사진 #3〕 표지 말은 늘 숨긴다(옆 이름 글자 — CONTRACT §8-5-4). 바꿀 수 있을 때만 눌러 사진을 고른다 — 그때 단추 말은 할 일 '그룹 사진 바꾸기'.
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            val tap = if (pick != null) {
                Modifier
                    .clickable(role = Role.Button, onClickLabel = GroupPhotoText.changeAction) { store.clearPhotoNotice(); pick() }
                    .semantics { contentDescription = GroupPhotoText.changeAction }
            } else Modifier
            GroupPhotoIcon(store.displayPhotoPath, name, 52.dp, Modifier.testTag(GroupPhotoTags.INFO_ICON).then(tap))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(name, style = AingType.type22.copy(fontWeight = FontWeight.Bold), color = colors.label, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        GroupHomeText.infoLine(summary.memberCount, store.isPublic, summary.adminManaged == true),
                        style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 1,
                        modifier = if (summary.adminManaged == true) Modifier.testTag(GroupManageTags.ADMIN_BADGE) else Modifier,
                    )
                    GroupListText.roleBadge(summary.role)?.let { role ->
                        Text(" · ", style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2)
                        Row(Modifier.testTag(GroupManageTags.ROLE_BADGE), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            AingIcon(AppIcon.CrownFill, null, size = 14.dp, tint = colors.accent)
                            Text(role, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.accent, maxLines = 1)
                        }
                    }
                }
            }
        }
        Box(Modifier.padding(top = 14.dp).fillMaxWidth().height(AingDimens.hairline).background(colors.separator))
        val goal = store.weeklyGoalHours
        val percent = GroupHomeRules.goalPercent(averageSeconds, goal)
        val average = averageSeconds?.let(NowFormat::hoursMinutesText) ?: GroupHomeText.unknownAverage
        Row(
            Modifier.fillMaxWidth().padding(top = 12.dp).testTag(GroupManageTags.AVERAGE).semantics(mergeDescendants = true) {},
            verticalAlignment = Alignment.Bottom,
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(GroupHomeText.groupAverageTitle, style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2)
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        if (hasBoard) average else GroupHomeText.unknownAverage,
                        style = AingType.type26.copy(fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), color = colors.label, maxLines = 1,
                    )
                    GroupHomeText.goalSuffix(goal)?.let {
                        Text(it, style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 1, modifier = Modifier.padding(bottom = 3.dp))
                    }
                }
            }
            if (percent != null) {
                Text("$percent%", style = AingType.type13Strong.copy(fontFeatureSettings = "tnum"), color = colors.accent, modifier = Modifier.padding(bottom = 4.dp))
            }
        }
        if (percent != null) ProgressBar(percent / 100.0, Modifier.padding(top = 10.dp))
    }
}

/** 내 근무 보임 띠(카드 아래 한 줄 — '이 그룹에 내 근무가 보여요 [끄기]' / '…안 보여요 [켜기]'). 누르면 내 설정 show_work 를 바꾼다(낙관). */
@Composable
private fun ShowWorkBand(store: GroupSettingsStore, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val on = store.showWork
    val saving = store.isSaving(GroupPrefField.ShowWork)
    val shape = RoundedCornerShape(AingDimens.radiusBand)
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(shape)
            .background(colors.surface, shape)
            .glassEdge(shape)
            .padding(start = 14.dp, end = 4.dp)
            .testTag(GroupManageTags.SHOW_WORK_LINE),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        AingIcon(if (on) AppIcon.Visibility else AppIcon.VisibilityOff, null, size = 20.dp, tint = if (on) colors.working else colors.label2)
        Text(
            if (on) GroupManageText.showWorkOnLine else GroupManageText.showWorkOffLine,
            style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = colors.label, maxLines = 2,
            modifier = Modifier.weight(1f),
        )
        Box(
            Modifier
                .heightIn(min = AingDimens.minimumTarget)
                .clickable(enabled = !saving, role = Role.Button) { store.setShowWork(!on) }
                .padding(horizontal = 12.dp)
                .testTag(GroupManageTags.SHOW_WORK_LINE_BUTTON),
            contentAlignment = Alignment.Center,
        ) {
            Text(if (on) GroupManageText.turnOff else GroupManageText.turnOn, style = AingType.type15Strong, color = if (saving) colors.label3Text else colors.accent)
        }
    }
}

/** 3열 보조 단추 md 44(C04 · 사이 8): [대화방 n] · [초대 n](요청 수 — 그룹장 · 부그룹장) · [알림 켬/꺼짐]. 칸이 좁으면 기호를 뺀다(지금 탭 그룹 카드와 같다). */
@Composable
private fun GroupHomeButtons(store: GroupSettingsStore, actions: GroupInfoActions, showsInvite: Boolean, showsRequests: Boolean, pending: Long) {
    val muted = store.notifyMuted
    val saving = store.isSaving(GroupPrefField.NotifyMuted)
    BoxWithConstraints(Modifier.fillMaxWidth().padding(top = AingDimens.space3)) {
        val icons = (maxWidth - GroupHomeLayout.buttonGap * 2) / 3 >= GroupHomeLayout.iconColumnMin
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(GroupHomeLayout.buttonGap)) {
            actions.chatEntry?.invoke(this, icons)
            if (showsInvite) {
                val badge = if (showsRequests && pending > 0) pending else 0L
                AingButton(
                    GroupHomeText.invite, actions.openInvite, Modifier.weight(1f).testTag(GroupManageTags.ROW_INVITE),
                    kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = if (icons) AppIcon.PersonAdd else null, maxLines = 1,
                    horizontalPadding = GroupHomeLayout.buttonPadding,
                    contentDescription = if (badge > 0) "${GroupHomeText.invite}, ${GroupManageText.rowRequests} ${badge}개" else GroupHomeText.invite,
                    trailing = if (badge > 0) ({ _ -> CountBadge(badge.coerceAtMost(999).toInt()) }) else null,
                )
            }
            AingButton(
                if (muted) GroupHomeText.notifyOff else GroupHomeText.notifyOn, { store.setNotifyMuted(!muted) },
                Modifier.weight(1f).testTag(GroupManageTags.NOTIFY_BUTTON),
                kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, enabled = !saving,
                icon = if (icons) (if (muted) AppIcon.NotificationsOff else AppIcon.Notifications) else null, maxLines = 1,
                horizontalPadding = GroupHomeLayout.buttonPadding, contentDescription = GroupHomeText.notifySpoken(muted),
            )
        }
    }
}

/** 이번 주 순위(C16 줄 · 묶음 목록). 받는 중 · 실패 · 아무도 안 보임은 카드 안 한 줄. [opener] 가 null 을 주면 누를 수 없는 줄. */
@Composable
private fun GroupRanking(
    board: GroupMembersStore,
    home: com.yehsung.aingcheck.core.stores.groups.GroupHome?,
    now: com.yehsung.aingcheck.core.wire.SwiftDate?,
    opener: (GroupRankLine) -> (() -> Unit)?,
) {
    val colors = AingTheme.colors
    val lines = home?.ranking.orEmpty()
    InsetGroup(Modifier.testTag(GroupManageTags.RANKING)) {
        when {
            home == null && board.loadState == GroupLoadState.Failed -> LoadFailureRow(GroupManageText.membersFailed, { board.load() })
            home == null -> LoadingRow()
            lines.isEmpty() -> Text(
                GroupHomeText.rankingEmpty, style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = colors.label2,
                modifier = Modifier.fillMaxWidth().padding(AingDimens.cardPadding),
            )
            else -> RankList(lines.mapNotNull { it.rank }.maxOrNull()) { lines.forEachIndexed { i, line ->
                val row = line.row
                val next = lines.getOrNull(i + 1)
                // 내 줄 위아래 구분선은 숨긴다(css:191).
                val divider = if (next == null || row.isMe || next.row.isMe) null else RankRowDefaults.dividerInset
                val status = GroupHomeRules.status(row)
                val presence = when (status?.second) {
                    GroupRankStatusKind.Working -> PresenceStatus.working
                    GroupRankStatusKind.Stale -> PresenceStatus.pending
                    else -> null
                }
                RankRow(
                    rank = line.rank,
                    name = row.name,
                    description = now?.let { GroupHomeRules.spoken(line, it) } ?: row.name,
                    face = {
                        PersonAvatar(
                            row.name, row.id, row.avatarURL?.absoluteString, RankRowDefaults.faceSize, status = presence,
                            ringColor = if (row.isMe) colors.mineHighlight.compositeOver(colors.surface) else colors.surface, characterHint = row.character,
                        )
                    },
                    modifier = Modifier.testTag(GroupManageTags.rankRow(row.id)),
                    value = if (line.rank != null) GroupHomeRules.value(row) else null,
                    isMine = row.isMe,
                    mineLabel = if (row.isMe) GroupHomeText.me else null,
                    status = when {
                        line.rank == null -> ({ RankStatus(PersonProfileText.myWorkHidden, colors.label2) })
                        status == null -> null
                        else -> ({
                            val (text, kind) = status
                            when (kind) {
                                GroupRankStatusKind.Working -> RankStatus(text, colors.working, dot = true)
                                GroupRankStatusKind.Stale -> RankStatus(text, colors.pending, dot = true)
                                GroupRankStatusKind.Resting -> RankStatus(text, colors.label2)
                            }
                        })
                    },
                    dividerInset = divider,
                    onClick = opener(line),
                    onClickLabel = PersonProfileText.openHint,
                )
            } }
        }
    }
}
